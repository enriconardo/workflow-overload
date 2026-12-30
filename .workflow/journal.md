# Task journal

branch: fix/scripts/submodule-replaced-by-main
tier: S
command: task
phase: close/review
base: b527073
started: 2026-12-30T09:25:59Z
verify_red_streak: 0

## Intent

Problem: `branch.sh`'s pull and `restart.sh`'s `git switch --force` lose a submodule's work, in silence, when main puts something else at its path. Probed on git 2.51.1, with local changes and untracked files in the submodule:

- main puts a file or a symlink there: both delete the submodule's folder, its `.git` included when that is a directory (the whole repository, local-only commits with it);
- main puts a folder of files there: the pull fails with git's raw error and loses nothing; the switch overwrites the files of the same name;
- main only removes it: both leave the folder; `branch.sh` refuses the task, `restart.sh` names the folder.

Goal: both scripts refuse before they touch anything, when a submodule with a checkout is about to be replaced by a file, a symlink or a folder, also when the file takes the place of a folder that contains the submodule. The message names the submodule and how to empty it, with `git submodule deinit`, as `sync.sh` does. ADR 0005 already says no script deletes a submodule's folder.

Constraints:

- In `restart.sh` the check comes before the abort of a sync under way and before the stash. It covers the reverse too: the attempt put a submodule where main has a file.
- bash, git and python3 only; a test that fails first for each case.

Decisions, confirmed by the human ("vai") as proposed:

- A plain removal by main stays as it is today in both scripts: nothing is lost, and tests cover it.
- The refusal holds also for a submodule with no local changes, as in `sync.sh`: it may hold ignored files or local-only commits.
- Tier S.

Backlog item worked: **`branch.sh` and `restart.sh` lose a submodule's work when main puts a file at its path.**

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-30T09:25:59Z opened on b527073 of main
- 2026-12-30T09:32:31Z final review round 1 on 2fabfbecf778680448a222b463c0ec912fc0ce4a: 1 blocking
- 2026-12-30T09:32:45Z close-review-2fabfbecf778: .git/overload/kept/fix/scripts/submodule-replaced-by-main/close-review-2fabfbecf778.md
