# Task journal

branch: fix/scripts/integrate-replaced-submodule
tier: S
command: task
phase: close/check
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

## Log

- 2026-12-30T11:17:11Z opened on 1dddd7d of main
