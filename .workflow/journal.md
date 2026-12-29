# Task journal

branch: fix/scripts/submodule-moved-by-main
tier: L
command: build
phase: l/chunk-2/test
base: 7cf0bfb
started: 2026-12-29T08:59:58Z
verify_red_streak: 0
spec: .workflow/specs/2026-12-29-submodule-moved-by-main.md
approved: 7cf0bfb

## Intent

Build the approved spec .workflow/specs/2026-12-29-submodule-moved-by-main.md: its *Why*, *What* and *Decisions* hold the intent.

## Open findings

- chunk 1's step review, read and not tried: since git 2.54 `git add` leaves out a submodule whose `ignore` is `all` in .gitmodules, so the `git add -- <path>` that the refusals advise may do nothing there. Tried on 2.51.1 only. For the checkpoint.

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
