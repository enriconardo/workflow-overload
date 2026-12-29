# Task journal

branch: fix/scripts/submodule-moved-by-main
tier: L
command: build
phase: l/chunk-3/test
base: 7cf0bfb
started: 2026-12-29T08:59:58Z
verify_red_streak: 0
spec: .workflow/specs/2026-12-29-submodule-moved-by-main.md
approved: 7cf0bfb

## Intent

Build the approved spec .workflow/specs/2026-12-29-submodule-moved-by-main.md: its *Why*, *What* and *Decisions* hold the intent.

## Open findings

- chunk 1's step review, read and not tried: since git 2.54 `git add` leaves out a submodule whose `ignore` is `all` in .gitmodules, so the `git add -- <path>` that the refusals advise may do nothing there. Tried on 2.51.1 only. For the checkpoint.
- chunk 2's step review, not proved by a test: the `mkdir -p` in sync.sh for a submodule in conflict whose folder does not exist, which the spec asks for; git 2.51.1 already creates the folder. For the checkpoint.

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-29T08:59:58Z opened on 7cf0bfb of main
- 2026-12-29T09:04:59Z chunk 1: red check skipped, no run_tests; the test-author reports 15 of 17 new tests failing on assertions, cases 5 and 13 pass already
- 2026-12-29T09:12:48Z chunk 1: suite 2 adds three cases the implementer found missing (spec lines 35, 47, 72), written after the code and green, no red shown; red check skipped, no run_tests
- 2026-12-29T09:34:32Z step review chunk 1 round 1 on 400cf7a22e38d8290ef5ec886a22d2339fcfcb9b: 5 findings
- 2026-12-29T09:34:34Z chunk-1-review-400cf7a22e38: .git/overload/kept/fix/scripts/submodule-moved-by-main/chunk-1-review-400cf7a22e38.md
- 2026-12-29T09:40:42Z chunk-1-review-5187c7a6d563: .git/overload/kept/fix/scripts/submodule-moved-by-main/chunk-1-review-5187c7a6d563.md
- 2026-12-29T09:40:42Z step review chunk 1 round 2 on 5187c7a6d56372a1d66041748223b322b306bb18: 0 findings
- 2026-12-29T09:45:15Z chunk 2: red check skipped, no run_tests; the test-author reports 17 of 18 new tests failing on assertions, case 9 passes already
- 2026-12-29T09:56:25Z chunk-2-review-41bf1d46ab5b: .git/overload/kept/fix/scripts/submodule-moved-by-main/chunk-2-review-41bf1d46ab5b.md
- 2026-12-29T09:56:26Z step review chunk 2 round 1 on 41bf1d46ab5b4cc9fca1d1bd1ee1cc1b917e3404: 5 findings
- 2026-12-29T10:04:50Z chunk-2-review-b6934625b968: .git/overload/kept/fix/scripts/submodule-moved-by-main/chunk-2-review-b6934625b968.md
- 2026-12-29T10:04:50Z step review chunk 2 round 2 on b6934625b968e9cdf2bb61245d777d787c726619: 0 findings
