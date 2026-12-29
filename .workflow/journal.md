# Task journal

branch: fix/scripts/submodule-moved-by-main
tier: L
command: build
phase: close/write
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

- `branch.sh` loses a submodule's work when the upstream puts a file at its path: git's own pull deletes the folder in silence, local changes and untracked files included, and the whole repository, local-only commits included, when its `.git` is a directory; the task then opens. Reproduced by chunk 3's step review, the local changes with a plain `git pull --ff-only` too: it was there before this task, and the spec does not say what to do. `sync.sh` refuses the same case before its merge. `restart.sh`'s `switch --force` does the same and exits 0. Source: step review of chunk 3 and code-reviewer; evidence: reproduced; loses work.
- fixed: lib.sh:238, the line on a submodule without a checkout said "main's commit is recorded" when it can be the task's (code-reviewer, reproduced).
- dropped: sync.sh:53, `--abort` leaves, unnamed, a submodule the task renamed and main moved at main's commit (code-reviewer, reproduced; no loss).
- dropped: lib.sh:277, a submodule the task moved and main replaced with a folder of files: the "kept" command records it at `module~HEAD` (code-reviewer, reproduced; no loss).
- dropped: lib.sh:223, main moves a submodule and changes its URL: the failed update's message does not mention `git submodule sync` (code-reviewer, reproduced; no loss; what to advise is a choice).
- dropped: README.md:224 does not say that opening a task now updates submodules and can refuse (code-reviewer, read; line outside the diff).
- dropped: four one-line mutants no test catches: `--ignore-submodules=none` at branch.sh:174 and sync.sh:98, `:(literal)` at sync.sh:156, the `U` filter at lib.sh:294 (code-reviewer; test gap or equivalent code, not settled).

- update of the entry *An intermittent red: `test_telemetry_end_sends_the_task_s_tokens`*, seen during this task: red once in chunk 3's verify and once in 5 runs alone, then 0 of 16 on main's 7cf0bfb and 0 of 16 on this tree. Both reds are its first assertion, the calls per phase: once every call counted in `close/checkpoint` instead of `s/implement`, once one call of `main` and the reviewer's missing. Both are consistent with a clock step between the calls and the phase's change; not proved.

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
- 2026-12-29T10:08:12Z chunk 3: red check skipped, no run_tests; the test-author reports 15 of 18 new tests failing on assertions; pass already: case 30, a restart with no checkout, a restart on a sync it cannot undo
- 2026-12-29T10:15:00Z chunk 3: verify red on test_telemetry_end_sends_the_task_s_tokens alone, the backlog's known intermittent red; verify run again on the same code
- 2026-12-29T10:21:21Z chunk-3-review-0a8dabc847f2: .git/overload/kept/fix/scripts/submodule-moved-by-main/chunk-3-review-0a8dabc847f2.md
- 2026-12-29T10:21:21Z step review chunk 3 round 1 on 0a8dabc847f208096c85a6775dcf34eca1006608: 2 findings
- 2026-12-29T10:25:33Z chunk-3-review-e7b08b8e5196: .git/overload/kept/fix/scripts/submodule-moved-by-main/chunk-3-review-e7b08b8e5196.md
- 2026-12-29T10:25:33Z step review chunk 3 round 2 on e7b08b8e5196b37ad66469f65842ad9fbfc366d6: 0 findings
- 2026-12-29T10:34:15Z close-review-ad62110cd3ce: .git/overload/kept/fix/scripts/submodule-moved-by-main/close-review-ad62110cd3ce.md
- 2026-12-29T10:34:15Z final review round 1 on ad62110cd3ce6018b524c5f3a8eb44705dd86f01: 0 blocking
- 2026-12-29T10:36:27Z small fixes: a93efb3
- 2026-12-29T10:41:18Z checkpoint: the human's go, 'si': both backlog items kept, the resolved entry removed, the spec done, merge into local main and delete the branch, no push; no lessons
