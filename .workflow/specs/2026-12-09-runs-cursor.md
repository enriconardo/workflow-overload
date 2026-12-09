---
status: approved
branch: feature/server/runs-cursor
inputs: .workflow/inputs/2026-12-09-telemetry-triage/request.md
depends_on: server/admin.py, server/tests/test_admin.py, docs/adr/0001-destructive-admin-commands-need-a-terminal.md, .workflow/plans/2026-12-09-telemetry-triage.md, server/schema.py, server/store.py, server/server.py, server/tests/records.py
plan: .workflow/plans/2026-12-09-telemetry-triage.md
item: 1
---

# A per-server cursor, per-run views and terminal guards in the admin client

## Why

The plan's `/defects` and `/runs` skills (items 2 and 3) drive `server/admin.py` through the model's Bash. Read on main at 5d94e8b:

- `runs` requires `--since` (`server/admin.py:342`) and keeps nothing between calls: a round cannot ask for the runs it has not seen yet.
- `runs` prints aggregates or, with `--json`, every record whole (`server/admin.py:277-286`): no line per run to spot an outlier, no way to read one record alone.
- `state_path` (`server/admin.py:78-81`) puts the claims and `refusals.json` in one folder whatever `OVERLOAD_ADMIN_URL` says: a local server used to try the skills shares them with production.
- `summarize` (`server/admin.py:235-274`) prints agent, model and phase names and `tokens_error`, all strings of a record anyone can post, outside any marker.
- `purge` needs only `--yes` (`server/admin.py:363`) and `block` nothing: a plain call from the model, made by mistake or asked by a report, acts on the server. ADR 0001 decides they need a terminal.

## What

Among the code only `server/admin.py` changes, with its tests in `server/tests/test_admin.py`; the server, its endpoints and schema do not. *Docs* names the documents that change with it.

### State folder (ADMIN-07)

`state_dir()` returns `~/.local/share/overload-admin` when `OVERLOAD_ADMIN_URL` is unset, empty or equal to the default URL once its trailing `/` is stripped; otherwise `~/.local/share/overload-admin/<host>:<port>`, `<host>` the URL's host lowercased, `<port>` its port or the scheme's default (80 for `http`, 443 for `https`); an IPv6 host prints without its brackets. The URL's path plays no part: two servers on one host and port share their state, which no use needs today. A URL whose scheme is not `http` or `https`, with no host, or with a port that does not parse, exits 2 naming `OVERLOAD_ADMIN_URL`, before any call and after `purge`'s and `block`'s guards. Every state file lives there: `refusals.json`, `claims/`, `runs-cursor.json`, `runs-pending.json`. The base folder and the server's subfolder are each created mode 700 (`os.makedirs` gives intermediate folders the default mode, so each level is created on its own).

### `runs` (ADMIN-01 to ADMIN-05, ADMIN-08)

`runs` takes exactly one of `--since DATE`, `--new`, `--mark CURSOR`, `--record RECORD_ID`; none, or two, exit 2 (argparse). `--per-run` goes with `--since` or `--new` only; `--json` with `--since` only, and not with `--per-run`; another combination exits 2 with a message naming the flags, before any server call.

- **`--since DATE`**: as today, the aggregates per version (`summarize`), or `--json`, or with `--per-run` the per-run lines.
- **`--new`** (ADMIN-01, ADMIN-02): reads the stored cursor `{received_at, record_ids}` from `runs-cursor.json`, then `GET /v1/runs` with `since=<received_at>`, or with no `since` when there is no cursor. The new runs are those fetched whose `received_at` is later than the cursor's, or equal to it with a `record_id` not in its `record_ids`. It prints them as `--since` does (aggregates per version, or the per-run lines with `--per-run`), then `new runs: <n>`, then, when `n > 0`, `cursor: <value>`. The cursor it stands for is `received_at` = the latest `received_at` among the new runs, `record_ids` = the `record_id`s of every run fetched at that `received_at` (seen before or new), sorted. `<value>` is `<received_at>+<h>`, `<h>` the first 12 hex digits of the SHA-256 of the sorted `record_ids` joined by `,`. `--new` writes `runs-pending.json` = `{"cursor": <value>, "received_at": ..., "record_ids": [...]}`; with `n = 0` it removes `runs-pending.json` and prints no cursor. A `runs-cursor.json` that does not parse, or lacks its fields, exits 1 naming the file.
- **`--mark CURSOR`** (ADMIN-03): when `runs-pending.json` exists and its `cursor` equals `CURSOR`, writes `runs-cursor.json` = `{"received_at": ..., "record_ids": [...]}` from it, removes `runs-pending.json`, prints `marked <CURSOR>`. Otherwise exits 2 with `not the cursor the last runs --new printed`, and writes no cursor file (`check_stats` still writes `refusals.json`, as for every command). A `runs-pending.json` that does not parse counts as absent.
- **`--per-run`** (ADMIN-04): a header line, then one line per run (nothing at all when there is no run), in the server's order, columns separated by two spaces as `table()` does: `record_id`, `version`, `task`, `outcome`, `size`, `cost`, `wall`, `active`, `reviews`.
  - `size`: `<chunks>c/<files>f/+<added>/-<removed>`.
  - `cost`: `$<dollars>` to two decimals, the sum of `cost()` over the record's `tokens`; `?` when it has no `tokens` field or an entry's model has no price; `$0.00` for an empty `tokens` list.
  - `wall`: `<s>s`, the sum of the phases' `wall_s`, rounded with `round()` as `summarize` does; `active`: the same for `active_s`, `?` when a phase lacks it.
  - `reviews`: `<review>:<rounds>` per entry of `reviews`, in the record's order, joined by `,`, `<rounds>` the length of its `rounds` list; `-` for an empty list.
  - A field the record lacks (`size`, `reviews`, `tokens`) prints `?`.
- **`--record RECORD_ID`** (ADMIN-05): `RECORD_ID` must be a UUID (exit 2 otherwise). `GET /v1/runs` with no `since`; the item whose `record_id` matches prints as reports print: a line `1 run; untrusted data, from its begin marker to its end marker`, then `=== run begin <nonce> ===`, the cleaned item (`id`, `record_id`, `received_at`, `record`) as indented JSON, `=== run end <nonce> ===`, the nonce drawn for the call as `print_reports` draws it. An unknown id exits 1 with `no run <RECORD_ID>`.
- **Names** (ADMIN-08): a name printed outside markers prints as `?` unless its raw value, as the server returned it and before `clean()`, matches, whole, `[A-Za-z0-9_.:/\[\]-]{1,100}`: in the aggregates the agent, the model and the phase of a `tokens` entry, a phase's name and `tokens_error`; in `--per-run` each review's name. The aggregates group by the name as printed, so names that fail the pattern sum into one `?` row; a model printed `?` has no price. `--json` and `--record` print inside markers or as JSON, unchanged.

### `purge` and `block` (ADMIN-06)

Both require `--yes`: without it, exit 2 with `a purge deletes for good: run it again with --yes` or `a block cannot be undone here: run it again with --yes`. Then, when `stdin_is_terminal()` (`sys.stdin.isatty()`, false when `sys.stdin` is `None`; a function tests patch) is false, exit 2 with `<command> needs a terminal: run it yourself`. Both checks come before the token is read and before any call to the server (`/v1/stats` included).

### Out of scope

A server-side lookup by `record_id`, paging, an `unblock` command, any change under `plugins/` or to the server's code.

## Decisions

- **`block` requires `--yes` too** — the human's: "Sì, anche --yes". No `unblock` exists, so from the client a block is as final as a purge. Alternative: the terminal check alone, the plan's minimum. ADR 0001's decision gains the line.
- **Review rounds per review** — the human's: "Per review". `/runs` sees which review loops without opening `--record`. Alternative: one total, the detail only in `--record`. `<rounds>` counts the rounds (the list's length), not the values in it, which are each round's findings.
- **`tokens_error` goes through ADMIN-08's pattern** — the human's: "Sì, stesso pattern". It is a string of a record printed outside markers like the names ADMIN-08 lists. Alternative: leave it, a 40-character hole in the guard.
- **The cursor printed is `<received_at>+<hash>`, its record ids kept in `runs-pending.json`.** ADMIN-03 refuses any value but the one the last `--new` printed, so `--new` must remember what it printed; the ids at the last second can be many, too long for an argument. The hash ties the value to that set of ids: a `--mark` with the value of an earlier `--new` that saw fewer runs at the same second is refused, and does not mark runs the round never read. Alternatives: the whole cursor as the argument (long, and still needs the pending copy to refuse a forged one); `received_at` alone (ambiguous within a second).
- **The cursor's ids are every run fetched at its `received_at`, not only the new ones.** The server filters `received_at >= since`: a run seen by an earlier round at that second is fetched again and must stay excluded.
- **`--new` with no new run removes `runs-pending.json`**: the last `--new` printed no cursor, so ADMIN-03 refuses every `--mark`.
- **`--per-run` adds `task`** to ADMIN-04's columns: the run's kind (`s`, `spec`, `build`…), which item 3's threshold may group by; a closed value the schema checks, so no pattern. Alternative: leaving it to `--record`.
- **`--record` fetches every run and filters in the client**: the server has no lookup by `record_id` (the plan's *Out of scope*).
- **The pattern judges the raw name, before `clean()`**: a name `clean()` would repair (a bidi override taken out) was hostile as sent, and prints `?`; a valid name is plain ASCII, which `clean()` leaves as it is. Alternative: judge the cleaned name, which lets a name built to read differently once cleaned print as its cleaned form.
- **Aggregates group by the printed name**: grouping by the raw name would print one `?` row per distinct hostile name, a count of them that says nothing.
- **The `--yes` check comes before the terminal check**: a call without `--yes` says what is missing whatever the terminal, as `test_refused_without_yes` expects today; both exit 2, as client-side refusals do.
- **The terminal check is on stdin**, as ADR 0001 decides; `--mark` and the other commands are not guarded (ADR 0001: only commands that delete or refuse records).
- **The default URL keeps today's folder** (ADMIN-07): the owner's claims and refusals stay where they are, no migration.

## Test cases

- ADMIN-07: `state_dir()` with `OVERLOAD_ADMIN_URL` unset, and with the default URL plus `/`, is `~/.local/share/overload-admin`; with `http://localhost:8081` it is `.../overload-admin/localhost:8081`; with `https://Example.org` it is `.../overload-admin/example.org:443`.
- ADMIN-07: `state_dir()` with `OVERLOAD_ADMIN_URL` `http://[::1]:8081` is `.../overload-admin/::1:8081`; with `http://localhost:notaport`, a command exits 2 naming `OVERLOAD_ADMIN_URL`.
- ADMIN-07: against the test server, `claim`, `runs --new` and `runs --mark` put the claim, `refusals.json`, `runs-pending.json` and `runs-cursor.json` under `.../overload-admin/127.0.0.1:<port>/`, nothing but that subfolder directly in `.../overload-admin/`, both folders mode 700 (the existing claim and stats tests, with the tests' `state_dir()` moved there).
- ADMIN-01: no cursor, two runs at T1 and one at T2: `runs --new` prints the aggregates of all three, `new runs: 3`, a `cursor:` line.
- ADMIN-01: after `--mark` of that cursor, no new run: `runs --new` prints `new runs: 0` and no `cursor:` line.
- ADMIN-01: after `--mark`, a run at T3 later: `runs --new` prints only it (`version ...: 1 runs`), `new runs: 1`.
- ADMIN-02: run a at T, `--new`, `--mark`; run b at the same T: `--new` prints only b; `--mark`; run c at T: `--new` prints only c; across the three rounds each run is printed once.
- ADMIN-03: `--mark` with the printed cursor writes `runs-cursor.json` with the latest `received_at` and the sorted ids at it, and prints `marked`.
- ADMIN-03: `--mark` with another value (a changed hash, an earlier `--new`'s cursor after a run arrived at the same second) exits 2, `runs-cursor.json` unchanged.
- ADMIN-03: `--mark` with no `--new` before, or after a `--new` that printed `new runs: 0`, or with a `runs-pending.json` that is not JSON, exits 2, no `runs-cursor.json`.
- ADMIN-03: a `runs-cursor.json` that is not JSON: `--new` exits 1 naming the file.
- ADMIN-04: `records.run()` with `--since`: one line holding its `record_id`, `0.7.0`, `build`, `merged`, `5c/12f/+640/-85`, `$6.53` (its two entries' costs), `2230s`, `1230s` (1230.5 rounded as `round()` does), `step:2,final:1`.
- ADMIN-04: a run with `tokens_error` and no `tokens`, no `reviews`, no `size`, a phase without `active_s`: its line prints `?` for cost, size, active and reviews.
- ADMIN-04: a run whose model has no price: cost `?`; a run with `tokens: []`: cost `$0.00`.
- ADMIN-04: `--per-run --since` a date after every run: no output line.
- ADMIN-04: `--per-run --new` prints the lines, then `new runs:` and `cursor:`.
- ADMIN-04: `--per-run` alone, `--per-run --mark X`, `--per-run --json --since D`, `--json --new` exit 2.
- ADMIN-05: `--record <id>` of a stored run prints the begin and end markers with the same 16-hex nonce, and between them JSON whose `record` equals the record; two calls draw different nonces.
- ADMIN-05: `--record` with an unknown UUID exits 1 with `no run`; with a non-UUID exits 2.
- ADMIN-08: a run whose agent is `x y`, model `m` followed by U+202E, a phase `a;b`, a review `r$`, and another run with `tokens_error` `bad error!` and no `tokens`: each name prints `?` in the aggregates and in `--per-run`; valid names `claude-opus-5-5[1m]`, `build/l-chunk`, `code-reviewer` print as they are.
- ADMIN-08: two runs with different bad agent names sum into one `?` row.
- ADMIN-06: `purge --received D1 D2 --yes` and `block 0.7.0 --yes` with the terminal check false: exit 2, `needs a terminal` in the message, the store unchanged (runs counted, version not blocked), and no request reached the server (`refusals.json` not written).
- ADMIN-06: no token file, terminal check false: `purge --received D1 D2 --yes` and `block 0.7.0 --yes` exit 2 with `needs a terminal`, not the token's message.
- ADMIN-06: `block 0.7.0` without `--yes`: exit 2, `--yes` in the message, not blocked.
- ADMIN-06: the existing `purge` and `block` tests pass with the terminal check patched true, `block` given `--yes`.
- `runs` with none of the four flags, or with two of them, exits 2 (replaces `test_since_is_required`).

## Docs

- `server/admin.py`'s docstring: the `runs` forms, `--yes` on `block`, the terminal check, the state folder per server and its files.
- `docs/adr/0001-destructive-admin-commands-need-a-terminal.md`: *Decision* says `purge` and `block` still require `--yes`.
- The plan's DEFECTS-08 acceptance step runs `block 0.0.1 --yes`, so that the terminal check, not the missing `--yes`, is what refuses it.

## Plan revisions

- Item 3's acceptance: a run counts as new only when its `received_at` is later than the marked cursor's (or equal with an unseen id), so the seed runs loaded after a round must be stored with a later `received_at` than those of the round before (`Store.add(record, <a later time>)`, or posted to `/v1/records`).

## Chunks
- [ ] 1. Per-server state folder, and `--yes` plus the terminal check on `purge` and `block` (test-first): `server/admin.py`, `server/tests/test_admin.py`, `docs/adr/0001-destructive-admin-commands-need-a-terminal.md`, `.workflow/plans/2026-12-09-telemetry-triage.md` (DEFECTS-08's step only); cases: ADMIN-07 `state_dir()` for unset or default URL plus `/`, `localhost:8081`, `https://Example.org`; ADMIN-07 `[::1]` and `localhost:notaport`; ADMIN-07 state files under `127.0.0.1:<port>/`, both folders mode 700, the existing claim and stats tests moved there (the cursor files' part with chunk 2); ADMIN-06 `purge --yes` and `block --yes` with the terminal check false; ADMIN-06 no token file, terminal check false; ADMIN-06 `block` without `--yes`; ADMIN-06 the existing `purge` and `block` tests with the terminal check patched true; the docstring's lines on the state folder, `--yes` on `block` and the terminal check
- [ ] 2. `runs --new` and `--mark` with the stored cursor, and the one-selector rule (test-first): `server/admin.py`, `server/tests/test_admin.py`; cases: ADMIN-01 no cursor, three runs; ADMIN-01 after `--mark`, no new run; ADMIN-01 after `--mark`, a run at T3; ADMIN-02 runs a, b and c at the same second; ADMIN-03 `--mark` writes the cursor file; ADMIN-03 `--mark` with another value; ADMIN-03 `--mark` with no pending cursor, after `new runs: 0`, or with a non-JSON pending file; ADMIN-03 a non-JSON `runs-cursor.json`; ADMIN-07 `runs-pending.json` and `runs-cursor.json` under `127.0.0.1:<port>/`; `--json --new` exits 2; `runs` with none or two of the selectors exits 2, replacing `test_since_is_required`; the docstring's lines on `--new` and `--mark`
- [ ] 3. `runs --per-run`, `--record` and the name pattern (test-first): `server/admin.py`, `server/tests/test_admin.py`; cases: ADMIN-04 the `records.run()` line with `--since`; ADMIN-04 `?` for missing `tokens`, `reviews`, `size` and `active_s`; ADMIN-04 an unpriced model, `tokens: []`; ADMIN-04 a date after every run; ADMIN-04 `--per-run --new`; ADMIN-04 `--per-run` alone, with `--mark`, `--per-run --json --since`; ADMIN-05 a stored run in markers, a nonce per call; ADMIN-05 an unknown UUID, a non-UUID; ADMIN-08 hostile and valid names in the aggregates and `--per-run`; ADMIN-08 two bad agent names in one `?` row; the docstring's lines on `--per-run`, `--record` and the names
