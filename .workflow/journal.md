# Task journal

branch: docs/repo/chunk-verify-study
tier: S
command: task
phase: close/write
base: 9ccbd69
started: 2026-12-29T14:58:40Z
verify_red_streak: 0

## Intent

Problem: `verify.sh` runs the config's whole `check` after each chunk's code and after each correction a review asks for. In one build of 10 chunks it ran 32 times for 3966 s of wall time.

Goal: a study in `docs/studies/`, as the two before it, that answers:
- whether a chunk can be verified on its own tests and those of the files it changes, with the whole `check` left to `close/check`;
- what that would let slip to the close, and what fixing it there would cost;
- whether a correction that touches only tests needs more than those tests.

Constraints:
- docs only: the study and the backlog; no change to the plugin;
- the repository is public: the other project's transcripts (`~/transcripts`) are read locally, not committed, and the project stays anonymous: numbers, run record ids and the plugin's terms only;
- since 0.8.0 `check` is skipped when only workflow files changed (ADR 0004): the gain is measured on what remains.

Decisions of the owner ("confermo S e le proposte, nessun transcript più recente"):
- tier S;
- the gain is measured mainly in waiting time; dollars only for the corrections moved to the close;
- the study stops at the recommendation; changes to the plugin are new backlog items, for the owner to approve at the checkpoint;
- intermediate designs are in scope, such as the whole `check` once per chunk before its commit and only the chunk's tests in the correction rounds, which keeps every commit green;
- no transcripts newer than 2026-12-21 for the other project: the effect of 0.8.0's skip there is estimated.

Backlog item worked, as the file writes it:

- **Study: the chunk's verify on the chunk's tests, the whole `check` at the close.** `verify.sh` runs the config's whole `check` after each chunk's code and again after each correction a review asks for, and `commit.sh` refuses a tree it did not check: a build of 10 chunks ran it 32 times, 3966 s of its wall time; others 651, 564 and 270 s. To study: a chunk verified on its own tests and those of the files it changes, through `run_tests`, with the whole `check` left to `close/check`; what that would let slip to the close (a chunk breaking another area's tests) and what fixing it there would cost; whether a correction that touches only tests needs more than those tests. Source: runs b06f3110-311e-566f-898f-90bfa617ee03, d04dddf6-4739-599b-8011-0d3bd735bcdc, 6d415887-8b68-5f2f-9aaa-579538f78919, a8e42f02-e72a-5d2f-bf82-c7d46b786da8 (/runs, docs/analyses/2026-12-18.md, and the owner's discussion of it).

## Open findings

## Lesson candidates

## Backlog candidates

- `verify.sh` runs twice the recorded tests that `check` runs: after `check`, or its skip, run only the recorded files of `integrate_tests_glob`. About 4% of a build's active time in the project measured, 11% in its slowest build; amends ADR 0004, and the setup must make sure the glob names every test `check` leaves out; to settle, what then shows by name that a recorded test ran, on a chunk of tests only or a test added after the code. Source: docs/studies/2026-12-29-chunk-verify.md, 2. and 6. (main agent, a feature).
- Study: the red check's time. About 4300 s in 153 runs in that project, 1749 s in run b06f3110; it runs a file that exists in HEAD twice. Source: the same study, recommendation 4 (main agent, a study).

## Log

- 2026-12-29T14:58:39Z opened on 9ccbd69 of main
- 2026-12-29T15:09:46Z close-review-ba2646a: .git/overload/kept/docs/repo/chunk-verify-study/close-review-ba2646a.md
- 2026-12-29T15:09:46Z final review round 1 on ba2646a: 0 blocking
- 2026-12-29T15:11:06Z small fixes: 31518c7
- 2026-12-29T16:01:06Z human at the checkpoint: "sì, fai il merge e aggiungi entrambi i candidati al backlog"
