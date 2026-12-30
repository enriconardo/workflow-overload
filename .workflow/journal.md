# Task journal

branch: fix/scripts/integrate-replaced-submodule
tier: S
command: task
phase: close/write
base: 1dddd7d
started: 2026-12-30T11:17:11Z
verify_red_streak: 0

## Intent

Problem: when a task puts a submodule in place of a file (or symlink, or folder) of main, integrate.sh's `git switch` to main puts the file back and deletes the submodule's checkout; the merge then leaves an empty folder. Uncommitted changes and untracked files in the submodule are lost in silence, exit 0.

Goal: integrate.sh refuses before it changes anything, whenever such a submodule has a checkout here, as opening, syncing and restarting already do.

Constraints: reuse lib.sh's `keep_replaced_submodules`; a refusal leaves main and the working tree as they were; once the checkout is emptied as the message says, the integration goes through. A test in tests/scripts.test.sh that fails without the change.

Decisions of the owner: refuse always, even when the submodule holds no work to lose ("si" to the proposal of "sempre", over refusing only when there is work to lose). Tier S. ADR 0005 is extended to name integrate.sh, and the backlog item is removed.

Backlog item worked, as the file writes it:

- **`integrate.sh` loses a submodule's work when the task put it in place of a file of main.** Its `git switch` to main puts the file back and deletes the submodule's checkout, and the merge then leaves an empty folder: uncommitted changes and untracked files in the submodule are lost in silence, exit 0. Reproduced. `lib.sh`'s `keep_replaced_submodules` finds the case, but here the task itself wanted the replacement: to settle first whether to refuse always, or only when the submodule holds work to lose. ADR 0005 names the scripts that already refuse. Source: final review of `fix/scripts/submodule-replaced-by-main` (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

- A step back of the clock can make a phase's `wall_s` negative in the run record, which the server refuses (400, `phases[3].wall_s: not a number`). `test_telemetry_end_sends_the_task_s_run_record`, on the real clock, went red once in the task's first verify, green alone 3 of 3 and in the next verify; `tests/helpers.sh`'s `t_clock` would steady the test, `telemetry.py` would need a floor at zero. `phases()` adds `at - since` with no floor, so the record of a real run is lost the same way. `test_telemetry_a_blocked_version_stops_sending` went red once too, in a later verify (3 posts for 2), green alone: it orders its outbox by `date +%s`, and a step back puts the other version first (inferred). Source: main agent. Evidence: happened (the test).
- dropped: `commit.sh` refuses, with "the staged tree differs from the verified one", a submodule put at a tracked folder's path in one commit: `work_tree_hash` starts from HEAD's tree and stages the folder's files. Nothing is lost; two commits pass. Source: main agent. Evidence: reproduced.
- fixed: the tests of integrate.sh's refusal check the work in the submodule, and cover a symlink; the README names the path in `git submodule update --init`. Source: code-reviewer.
- dropped: `shared/close.md` does not say that the folder is empty after the merge and how to get it back. Source: code-reviewer. Evidence: read.
- dropped: with `submodule.recurse=true`, integrating a new submodule leaves it without a checkout, exit 0; nothing is lost. Source: code-reviewer. Evidence: reproduced.

## Log

- 2026-12-30T11:17:11Z opened on 1dddd7d of main
- 2026-12-30T11:24:43Z close-review-edb068dd2152: .git/overload/kept/fix/scripts/integrate-replaced-submodule/close-review-edb068dd2152.md
- 2026-12-30T11:24:43Z final review round 1 on edb068dd2152: 0 blocking
- 2026-12-30T11:28:40Z small fixes: 691daa4
- 2026-12-30T13:08:27Z checkpoint: go; "sì, procedi e aggiungi il candidato al backlog"
