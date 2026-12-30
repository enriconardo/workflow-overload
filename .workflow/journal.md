# Task journal

branch: fix/scripts/submodule-replaced-by-main
tier: S
command: task
phase: close/write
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

- integrate.sh:286 `git switch main` deletes the checkout of a submodule the task put in place of a file of main: uncommitted changes and untracked files lost, exit 0 (code-reviewer, reproduced). With it, ADR 0005's "nor lets git do it" is too broad: narrow it, or fix integrate.sh.
- fixed: sync.sh --abort deleted such a checkout (426d43b); the stale upstream branch in branch.sh, two missing tests, README on branch.sh (31a8b1d)
- dropped: main_from_upstream takes a stale tracking ref when main's upstream branch is gone (code-reviewer, reproduced, no loss)
- dropped: restart.sh stops half-way when git stash push fails on a submodule staged over a committed file (code-reviewer, reproduced, no loss)
- dropped: s-path.md and README do not say restart.sh refuses also for what the branch has, during a sync; an un-wrapped comment in lib.sh (code-reviewer, read)

## Log

- 2026-12-30T09:25:59Z opened on b527073 of main
- 2026-12-30T09:32:31Z final review round 1 on 2fabfbecf778680448a222b463c0ec912fc0ce4a: 1 blocking
- 2026-12-30T09:32:45Z close-review-2fabfbecf778: .git/overload/kept/fix/scripts/submodule-replaced-by-main/close-review-2fabfbecf778.md
- 2026-12-30T09:37:46Z small fixes: 31a8b1d
- 2026-12-30T09:39:18Z close-review-31a8b1dea530: .git/overload/kept/fix/scripts/submodule-replaced-by-main/close-review-31a8b1dea530.md
- 2026-12-30T09:39:18Z final review round 2 on 31a8b1dea5300455f9f3762ed34a1aedc2900450: 0 blocking
- 2026-12-30T09:39:53Z checkpoint: the human said "sì, procedi così": narrow the ADR sentence, add the integrate.sh item, remove the solved item, merge and delete the branch, no push
