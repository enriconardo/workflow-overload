# Task journal

branch: refactor/scripts/red-check-chunk-files
tier: S
command: task
phase: close/write
base: 3d379de
started: 2026-12-29T17:02:21Z
verify_red_streak: 0

## Intent

Problem: red-check.sh takes its files from `suite.sh files`, which lists every chunk's of the branch. The earlier chunks' files, in HEAD and unchanged, run twice at each red check and tell it nothing; and the names of HEAD's tests are found again at each red check of a chunk, though HEAD does not move within one.

Goal: the red check runs only the files of the chunk's suite, the newest record made on this HEAD, as `suite.sh check` tells them apart; the names of HEAD's tests are kept in the state folder, by branch, HEAD and file, from a valid red only, and the chunk's later red checks reuse them, running first only the files with none kept. They are cleared where the green lists are.

Constraints: `suite.sh files` stays as it is, for verify and the implementer. What makes a red valid does not change. The backlog's other item, no red check after a finding's mutant, is out of scope.

Decisions of the human ("confermo S e le due scelte, procedi"):
- tier S;
- with no record on this HEAD (a red check right after a chunk's commit) the red check refuses, and says that the test-author records the chunk's suite first;
- a file that does not load in HEAD's run, or is missing from its report, gets no kept names even on a valid red: its list would be incomplete, and it runs again the next time.

Backlog item worked:
- **The red check runs only the chunk's files, and keeps the old tests' names.** `red-check.sh` takes its files from `suite.sh files`, which lists every chunk's: the earlier chunks' files, in `HEAD` and unchanged, run twice at each red check and tell it nothing. To do, in one change: run only the files of the records made on this `HEAD`, as `suite.sh check` already tells them apart; keep the names of `HEAD`'s tests in the state folder, by `HEAD` and file and from a valid red only, for the chunk's later red checks. `suite.sh files` stays as it is, for verify and the implementer. Expected, in the project measured: about 40% of the red check's time, 1.7% of a build's active time, 5% in its slowest build. Source: docs/studies/2026-12-29-red-check.md, recommendations 1 and 2.

## Open findings

## Lesson candidates

## Backlog candidates

- fixed: a test name with a blank line stopped the chunk's later red checks (code-reviewer), 34ed39c
- fixed: wording of red-check.sh's header (code-reviewer), 34ed39c
- dropped: suite.sh record refuses a test path that holds a space, git status without -z (code-reviewer), reproduced on purpose, no loss

## Log

- 2026-12-29T17:02:21Z opened on 3d379de of main
- 2026-12-29T17:10:15Z close-review-8dbaa26c869e: .git/overload/kept/refactor/scripts/red-check-chunk-files/close-review-8dbaa26c869e.md
- 2026-12-29T17:10:15Z final review round 1 on 8dbaa26c869e76da24f392f2e7841af801e71b0f: 0 blocking
- 2026-12-29T17:11:44Z small fixes: 34ed39c
- 2026-12-29T17:15:39Z checkpoint: go, "sì, procedi con il merge"
