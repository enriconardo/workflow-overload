# Task journal

branch: fix/server/admin-robustness
tier: S
command: task
phase: close/write
base: 3f03bba
started: 2026-12-28T09:23:49Z
verify_red_streak: 0

## Intent

Problem: three defects of the telemetry's admin client, `server/admin.py`, open in the backlog: a lone surrogate in a report crashes every print of it and so every `/defects` round; a hand-edited cursor file crashes `runs --new` with a traceback; `runs --since` prints nothing when no run matches.

Goal: fix the three, one commit each with a test that fails without it, and remove their entries from the backlog.

Constraints: the server and its schema do not change (no deploy): the client strips surrogates in `clean()`, so reports already stored are covered. `runs --new` keeps `new runs: 0`, `--json` keeps `[]`.

Decisions of the owner ("sì a entrambe"): the three items as one S; `0 runs` prints with `--per-run --since` too, so `test_no_run_prints_nothing` changes.

Backlog items worked:

- **A lone surrogate in a report stops every `/defects` round.** `server/schema.py` accepts a lone surrogate in free text (`what: "x\ud800y"`); `admin.py`'s `print_reports` (`ensure_ascii=False`) then raises `UnicodeEncodeError` in `reports` and in `claim`, the latter after the server moved the reports to `taken`, and `packet.py` exits 1 every round until the report is purged. Anyone can post one. The schema should refuse surrogates, or the client print them escaped. Source: final review of `feature/repo/defects-skill` (code-reviewer).

- **`admin.py runs --new` on a hand-edited cursor file.** A `runs-cursor.json` whose `record_ids` holds anything but strings crashes `runs --new` with a traceback. `stored_cursor` should check that every element is a string and exit 1 naming the file, as it does for a file that does not parse. Source: final review of `feature/server/runs-cursor` (code-reviewer).

- **`admin.py runs` prints nothing when no run matches.** `runs --since 2000-01-01` on a database with no run prints no line, where `reports` prints `0 reports`; a `0 runs` line would tell an empty answer from a failed one. Source: acceptance of the telemetry triage plan, step 4.


## Open findings

## Lesson candidates

## Backlog candidates

- `server/admin.py` module docstring: its last paragraph omits surrogates and `runs --since` omits `0 runs` (code-reviewer; proposed as a fix in this task's close instead).
- The server crashes on a lone surrogate in a defect's `rule`, `phase` or `agent`: `schema.validate` accepts it, `Store.add` (`server/store.py:113-123`) raises `UnicodeEncodeError`; dropped connection instead of a 400, no refusal counted (code-reviewer, reproduced).
- The config's `check` runs its suites one after the other: 319 to 330 s per verify, of which `unittest server` 84 s and `unittest tests` 19 s; they are independent and could run at the same time (main agent).

## Log

- 2026-12-28T09:23:49Z opened on 3f03bba of main
- 2026-12-28T09:45:50Z close-review-b79b560909c4: .git/overload/kept/fix/server/admin-robustness/close-review-b79b560909c4.md
- 2026-12-28T09:45:50Z final review round 1 on b79b560909c4849fb6745cb0ea5a907af7f00b69: 0 blocking
- 2026-12-28T09:50:50Z checkpoint: the owner's go: «sì, correggi la docstring, aggiungi entrambi i candidati e fai il merge»
