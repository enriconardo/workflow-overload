# Task journal

branch: fix/scripts/run-record-counts
tier: S
command: task
phase: close/write
base: 680525b
started: 2026-12-28T14:43:11Z
verify_red_streak: 0

## Intent

Problem: two defects of the numbers in the telemetry's run record.

1. `red_check.not_red` sums the new tests that pass over every valid `red_check` event, re-runs included, so a test is counted once per red check: 5 tests over three valid red checks of one chunk give 15.
2. `count()` in telemetry.py keeps any int >= 0, while the server's INT caps at MAX_INT (10**12): an out-of-range `size` or `counted_chunks` gets the whole record refused with 400, never retried.

Goal: `not_red` counts the new tests that pass at each chunk's first valid red check; an out-of-range value never costs the record. A test that fails without each fix.

Decisions of the owner ("confermo, procedi con il task S"):
- tier S; these two backlog items only;
- red-check.sh puts the chunk's number in its event; `valid` goes on counting every valid red check;
- a record covers one session, so the event also says when the chunk already had a valid red, so that a `--without-code` run in a resumed session is not counted again;
- out of range, `counted_chunks` is left out, and `size` whole, since the server requires its four fields; the rest of the record is sent;
- the server's schema does not change; records already received do not change.

Backlog items the task works, as the file writes them:

- **`count()` against the server's `MAX_INT`.** `telemetry.py`'s `count()` keeps any int ≥ 0, and `telemetry_write` turns up to 16 digits into an int, while `server/schema.py`'s `INT` caps at `MAX_INT` (10**12): an out-of-range `size` or `counted_chunks` gets the whole run record refused with 400, never retried. `count()` should leave such a value out, for both fields. Source: step review of chunk 1 and final review of `feature/scripts/spec-chunk-count`.
- **`red_check.not_red` counts a test once per red check.** `telemetry.py:321` sums the new tests that pass over every valid `red_check` event, the `--without-code` re-runs included, which list again the tests already counted: 34 in a build were 17 distinct tests, 15 were 8, and elsewhere 113 were 59. It should count the distinct new tests that pass at a chunk's first valid red check, with a test in `tests/` and `server/tests/` if the schema changes. Source: `docs/studies/2026-12-22-tests-passing-before-the-code.md`, recommendation 3.

## Open findings

## Lesson candidates

## Backlog candidates

- `branch.sh` leaves the suite and base refs of a branch deleted by hand to a new branch of the same name (code-reviewer)
- a chunk whose first valid red is a `--without-code` run is counted again in a later session (code-reviewer)

## Log

- 2026-12-28T14:43:11Z opened on 680525b of main
- 2026-12-28T14:47:33Z close-review-6ee7af6f914e: .git/overload/kept/fix/scripts/run-record-counts/close-review-6ee7af6f914e.md
- 2026-12-28T14:47:33Z final review round 1 on 6ee7af6f914e76d90c4f871ef32b3f174e53bfb4: 0 blocking
- 2026-12-28T14:48:15Z checkpoint: go from the owner ("confermo, procedi con il merge"); backlog: candidate 1 kept, candidate 2 dropped; no lessons
