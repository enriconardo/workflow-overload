---
status: approved
branch: feature/scripts/spec-chunk-count
inputs: none
depends_on: server/schema.py, server/tests/test_schema.py, server/tests/records.py, plugins/overload/scripts/telemetry.py, tests/test_telemetry.py, plugins/overload/scripts/lib.sh, plugins/overload/scripts/journal.sh, plugins/overload/skills/task/phases/l-plan.md, tests/scripts.test.sh, plugins/overload/scripts/branch.sh, plugins/overload/scripts/integrate.sh, plugins/overload/scripts/status.sh, plugins/overload/scripts/telemetry.sh, plugins/overload/scripts/restart.sh, plugins/overload/agents/spec-splitter.md, README.md, docs/adr/0002-spec-id-is-an-hmac-of-the-spec-path.md
---

# A spec task's record holds its spec's chunk counts and an id it shares with its build's

## Why

The backlog item (`.workflow/backlog.md`): a spec's cost could not be tied to its size, nor a spec task to its build. The study `docs/studies/2026-12-21-l-chunk-threshold.md` (*Sample and method*, lines 7-8) took the splitter's counts from transcripts and paired a spec task's records by `task_id` alone. Read on main at bca71d3:

- `integrate.sh:265-273` emits `merged` with `chunks`, `files`, `added`, `removed` for every task, and `telemetry.py:335-337` makes it the record's `size`. `chunks` counts the spec's chunks marked done (`spec_chunks`, `lib.sh:521-535`): in a spec task none is, so its record says `chunks: 0` whatever the spec holds.
- The size step logs `size: <k> chunks, <verdict>` (`phases/l-plan.md` step 3) as free text: `journal.sh log` (`journal.sh:78-89`) turns only review lines into events, so the count before the review never reaches a record.
- No field of a run record names the spec: a spec task's records and its build's share no value but the clone's `install_id`.
- `server/schema.py` refuses a record with a field it does not know (`RUN_OPTIONAL`, `:81-100`).

## What

The record of a run, for a caller of the server and a reader of the README:

- **`size.chunks`** of a task whose journal has `command: task` and a `spec`: the number of chunks in the spec's *Chunks* at the merge, done or not, which is the split's count. A build keeps the count of its done chunks, which at its merge is every chunk (`integrate.sh:74-78`). `files`, `added`, `removed` are unchanged.
- **`counted_chunks`**, optional, an int ≥ 0: the splitter's count at the size step, the `<k>` of the last line matching `^size: ([0-9]+) chunks?(,|$)` (plain ERE) the task logged through `journal.sh log` in the session. A `size: cannot count: …` line emits nothing. Absent when the session logged none.
- **`spec_id`**, optional, a lowercase UUID string (`schema.py`'s `UUID`): the same value in the records of the spec task and of its build, in every session of either that has a spec in its journal, when both run in the same clone. Absent when the session's task names no spec.

**The id.** `spec_id` is `str(uuid.UUID(bytes=HMAC-SHA256(key, path)[:16], version=4))`, where `path` is the spec's path relative to the repository's root with any leading `./` removed (`.workflow/specs/<name>.md`), and `key` is the content of `<telemetry folder>/spec_key`, a random UUID written by the first call that needs it, as `install_id` is. The key never leaves the clone. `lib.sh` gains `telemetry_spec_id <path>`: it prints the id, writing the key when missing, and prints nothing and fails when the telemetry folder cannot be had; its HMAC runs in `python3` alone. **It is called only under `telemetry_on`**, never as an argument of a bare `telemetry_event`: with telemetry off no key, no folder is written.

**Events**, each only with telemetry on:

- `journal.sh log` of a line matching `^size: ([0-9]+) chunks?(,|$)` emits `size_count chunks=<k>`.
- `journal.sh set spec <path>` emits `spec spec_id=<id>`.
- `branch.sh`'s `task_open` of a build (`command=build`, with a spec; not an acceptance) carries `spec_id=<id>`.
- `integrate.sh`'s `merged` carries `spec_id=<id>` when the journal has a `spec`.
- `status.sh`'s `command` event (`task`, `build`, `setup`) carries `spec_id=<id>` when the journal has a `spec`: a fresh session (`startup`, `clear`) opens its first window at that event, and its `session_start` falls before it, dropped.
- `telemetry.sh start`'s `session_start` carries `spec_id=<id>` when the journal has a `spec`: a session that resumes or forks (`resume`, `fork`, which open a window themselves) holds its id with no command.

**`telemetry.py`'s `run_fields`**, over the task's events of the session's windows from its last `task_open` on, that event included, if it has one there (a restart that turns a spec task into a plan opens anew, so that session's plan record carries neither field): `counted_chunks` from the last `size_count` event (`count()` as for `size`); `spec_id` from the last event that carries one matching the UUID form. A malformed value is left out, never sent.

**`server/schema.py`**: `RUN_OPTIONAL` gains `counted_chunks: INT` and `spec_id: string(36, UUID)`. A bad value is malformed (400), as for every known field. Old records, and the 0.7.0 fixtures, stay valid.

**The size step** in `phases/l-plan.md` keeps its log line's form, now read by a script: the phase says so, so that the line is not reworded.

**Out of scope**: a release (no version bump, no `server/fixtures/<version>/` folder); `admin.py`'s views (`--per-run` columns) and `/runs`, which read records as they are. Main stays at `version` 0.7.0 while it sends the new fields: the server is deployed with this change before main's plugin runs anywhere with telemetry on; until then such a clone's records are refused with 422 and retried.

## Decisions

- **`size.chunks` of a spec task becomes the split's count** rather than a new field: the done count is always 0 there, so the field carried nothing. The human, to this shape: "ok". Weighed: a field `spec_chunks: {counted, split}` leaving `size.chunks` at 0, two places for one meaning.
- **`counted_chunks` from the journal's log line**, the line the size step already writes, rather than a new script call in the phase: one place for the count, and a test proves the parse. The last line wins: the step reruns after a "cannot count" or a restart. `chunks?`, since the main agent retypes the splitter's line.
- **A common identifier**: the human, "usiamo un identificativo comune". An HMAC of the path under a per-clone key; the alternatives and the reasons in `docs/adr/0002-spec-id-is-an-hmac-of-the-spec-path.md`.
- **On `command` and `session_start` too**, rather than only the events that set or use the spec: a record is per task and session, and a task taken up in a new session would carry no id, joined only by `task_id`. `command` covers a fresh session, whose `session_start` falls before its first window; `session_start` a resumed or forked one, which may run no command.
- **From the last `task_open` on**: a build's `task_open` is the only event of its first session that holds the id (its `session_start` and `command` run on main, with no journal); a restart to a plan keeps the `task_id`, and its plan record should not carry the spec's counts.
- **No release in this task**: the human, "nessuna release per ora, la farò più avanti accorpando anche altre modifiche".
- **The key file is created on demand**, as `install_id` is, rather than at setup: nothing to migrate in a clone that already has telemetry.
- **A build's `merged` is tried with every chunk done** (correction in the build, chunk 3): `integrate.sh` refuses a build with a chunk not ticked (`integrate.sh:74-78`), so a build cannot merge with two of three chunks done and its done count is always its spec's total at the merge. The case first written, `chunks` 2 at a merge with two of three done, cannot be set up. The human, to this correction: "si".

## Test cases

Scripts (`tests/scripts.test.sh`):

- `journal.sh log "size: 3 chunks, fits one L"` with telemetry on: a `size_count` event with `chunks` 3; `size: 1 chunk, fits one L`: `chunks` 1; `size: 12 chunksmith`: no event; `size: cannot count: the map`: no event.
- With telemetry off: `journal.sh log "size: 3 chunks, fits one L"`, `journal.sh set spec <path>` and `branch.sh` of a build leave no telemetry folder.
- `journal.sh set spec .workflow/specs/a.md` with telemetry on: a `spec` event whose `spec_id` is a lowercase UUID; `./.workflow/specs/a.md` gives the same id; another path, another id; a second clone (another telemetry folder) gives another id for the same path.
- A spec task with a spec of three unchecked chunks, integrated with telemetry on: the `merged` event has `chunks` 3 and the same `spec_id` as the `spec` event.
- A build of that spec opened with `branch.sh`: its `task_open` carries the same `spec_id`; integrated with its three chunks done: `merged` has `chunks` 3 and that `spec_id`.
- `telemetry.sh start` on a branch whose journal has a spec: `session_start` carries its `spec_id`; on an S task: none.
- `status.sh task` on a branch whose journal has a spec, telemetry on: its `command` event carries the spec's `spec_id`; telemetry off: no telemetry folder.
- An acceptance or an S task: no `spec_id` on its events.

Record (`tests/test_telemetry.py`):

- `run_fields` from `size_count chunks=2`, `size_count chunks=4`, `merged chunks=4 …`, `spec spec_id=<uuid>`: `counted_chunks` 4, `size.chunks` 4, `spec_id` the uuid.
- `spec_id` "x": no `spec_id`; no `size_count`: no `counted_chunks`.
- A session of `session_start` (source `startup`, `spec_id=<uuid>`), then `command spec_id=<uuid>`, then phases: `spec_id` the uuid; the same with source `resume`, the task's `task_id` on its `session_start` (as a script on the task's branch writes it), and no command: `spec_id` the uuid.
- `task_open spec_id=<uuid>` (a build), then phases, no merge: `spec_id` the uuid.
- `size_count chunks=3`, `spec spec_id=<uuid>`, then `task_open` (a restart): neither field.

Server (`server/tests/test_schema.py`, `server/tests/records.py`):

- The full run record of `records.py` gains `counted_chunks: 3` and `spec_id: <uuid>`: accepted.
- `counted_chunks: -1`, `counted_chunks: "3"`, `spec_id: "abc"`, an uppercase UUID: refused with 400.
- The 0.7.0 fixtures: still accepted (the existing test).

## Docs

- `README.md`:
  - *What is sent*: `size`'s chunks are, for a spec task, its spec's chunks at the split; the size step's count; `spec_id`, "an HMAC of the spec's path under a key that never leaves the clone, the same for a spec task and its build".
  - *Never sent*: the spec's name is not; `spec_id` is a keyed hash of it.
  - The telemetry folder's row (`.git/overload/telemetry/`) and *Erasing it*: `spec_key`, whose deletion starts new spec ids.
- `plugins/overload/skills/task/phases/l-plan.md` step 3: the log line's form is read by a script.
- `docs/adr/0002-spec-id-is-an-hmac-of-the-spec-path.md`: written with this spec.

## Chunks
- [x] 1. The server accepts `counted_chunks` and `spec_id`, and `run_fields` builds them (test-first): `server/schema.py`, `server/tests/test_schema.py`, `server/tests/records.py`, `plugins/overload/scripts/telemetry.py`, `tests/test_telemetry.py`; cases: Record (all five `run_fields` cases) and Server (all three cases)
- [x] 2. `telemetry_spec_id`, the `size_count` and `spec` events from `journal.sh`, and the size step's note (test-first): `plugins/overload/scripts/lib.sh`, `plugins/overload/scripts/journal.sh`, `plugins/overload/skills/task/phases/l-plan.md`, `tests/scripts.test.sh`; cases: Scripts 1 (`journal.sh log` of a `size:` line) and Scripts 3 (`journal.sh set spec`, the id's forms)
- [x] 3. `spec_id` on the build's `task_open`, `merged`, `command` and `session_start`, and `size.chunks` of a spec task (test-first): `plugins/overload/scripts/branch.sh`, `plugins/overload/scripts/integrate.sh`, `plugins/overload/scripts/status.sh`, `plugins/overload/scripts/telemetry.sh`, `tests/scripts.test.sh`; cases: Scripts 2 (telemetry off, no folder), 4 (spec task `merged`), 5 (build `task_open` and `merged`), 6 (`telemetry.sh start`), 7 (`status.sh task`) and 8 (acceptance or S task, no `spec_id`)
- [x] 4. The README describes the new record fields and the `spec_key` file (no test-first): `README.md`; cases: none
