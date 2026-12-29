# Task journal

branch: docs/repo/red-check-study
tier: S
command: task
phase: close/write
base: 39414a1
started: 2026-12-29T16:08:25Z
verify_red_streak: 0

## Intent

### Study: the red check's time

Problem: in the project the runs come from, `red-check.sh` took about 4300 s in 153 runs, 1749 s in run b06f3110-311e-566f-898f-90bfa617ee03 alone, more than verify's repeated tests. It runs a recorded file that exists in `HEAD` twice, once as `HEAD` has it, to tell the old tests from the new.

Goal: a study in `docs/studies/` that says how much of the time that first run is, whether the old tests' names can come from elsewhere, and what a red check after a review's correction needs to run again; it ends with a recommendation.

Constraints: docs only, no change to the plugin; changes it recommends are backlog candidates for the checkpoint. Public repository: nothing names the other project, its files or people. Local transcripts are read, never committed.

Decisions of the owner ("confermo S e le proposte"):
- tier S;
- weigh whether the red check after a review is still needed at all, not only how to shorten it: the test-author already shows the new test's red with the mutant; read the invalid reds one by one for what would be lost;
- measure waiting time first, dollars only where a choice adds or removes agents' rounds;
- the study stops at the recommendation.

Known before the start: a first count finds 117 red checks for about 3500 s, to reconcile with 153 and 4300 s; the script prints no time per run, so the first run's share is an estimate.

Backlog item worked: "**Study: the red check's time.** In the project measured `red-check.sh` took about 4300 s in 153 runs, more than the repeated tests of verify, and 1749 s in run b06f3110-311e-566f-898f-90bfa617ee03 alone. It runs a recorded file that exists in `HEAD` twice, once as `HEAD` has it, to tell the old tests from the new. To study: how much of the time is that first run, whether the old tests' names can come from elsewhere, and what a red check after a review's correction needs to run again. Source: docs/studies/2026-12-29-chunk-verify.md, recommendation 4."

## Open findings

## Lesson candidates

## Backlog candidates

- **The red check runs the chunk's files only, and keeps the old tests' names for the chunk.** `red-check.sh` takes its files from `suite.sh files`, every chunk's: the earlier chunks' unchanged files run twice at each red check. Run those of the records made on this HEAD, as `suite.sh check` tells them apart, and keep the names of HEAD's tests, by HEAD and file, from a valid red only, for the chunk's later red checks. Saves about 40% of the red check's time, 1590 of 3940 s. Source: the study, recommendations 1 and 2 (main agent). A feature.
- **No red check after a finding whose mutant showed the red.** `l-chunk.md` step 5, and `review-rounds.md`, whose later step review gets the red check's list with the new tests marked: the list would stay the first red check's. 58 such runs found no weak test and refused two good ones. About 710 s more. Lost: the refreshed list (it grew in 8 runs, with no finding on a listed test) and a sight of the tests the test-author did not mean to change; the reviewer's mutants on every changed test cover both, but for a test loosened through a shared helper. Source: the study, recommendation 3 (main agent). A feature.
- **A second intermittent red: `test_defects_packet.Groups`.** Its `setUpClass` failed once in `tests/check.sh`: `git commit -m "touch the readme"` exited 1 right after the file was written and added, on a machine running two checks at once; green on the next run. Exit 1 with no error is git's "nothing to commit", which a clock that steps back could cause, as in *An intermittent red*: not proved. Source: main agent. Evidence: happened.
- dropped: the study's line 67, a sentence out of place and type-level cases said to have no mutant (code-reviewer, read; found after the one round of small fixes).
- dropped: the study's line 79, a test loosened through a shared helper is not a changed test (code-reviewer, read; found after the one round of small fixes).

## Log

- 2026-12-29T16:08:25Z opened on 39414a1 of main
- 2026-12-29T16:27:39Z close-review-0bb3eb8: .git/overload/kept/docs/repo/red-check-study/close-review-0bb3eb8.md
- 2026-12-29T16:27:39Z final review round 1 on 0bb3eb8: 1 blocking
- 2026-12-29T16:27:39Z small fixes: c5aeef5, in one commit with the blocking fix, since they touch the same section
- 2026-12-29T16:27:39Z verify red once: my edit changed the tree while it ran, and two verifies overlapped; test_defects_packet.Groups setUpClass also failed in it, a git commit that exited 1; green right after on the next tree
- 2026-12-29T16:28:13Z close-review-c5aeef5: .git/overload/kept/docs/repo/red-check-study/close-review-c5aeef5.md
- 2026-12-29T16:28:13Z final review round 2 on c5aeef5: 0 blocking
- 2026-12-29T16:30:29Z human at the checkpoint: 'sì, correggi le due righe, aggiungi i candidati e fai il merge'
