# Task journal

branch: feature/server/runs-cursor
tier: L
command: build
phase: close/write
base: 7484566
started: 2026-12-09T12:57:15Z
verify_red_streak: 0
spec: .workflow/specs/2026-12-09-runs-cursor.md
approved: 7484566
plan: .workflow/plans/2026-12-09-telemetry-triage.md
item: 1

## Intent

Build the approved spec .workflow/specs/2026-12-09-runs-cursor.md: its *Why*, *What* and *Decisions* hold the intent.

## Open findings

- chunk 3 review, not a finding: --per-run's cost prices a model by its raw name, so a model the aggregates print as `?` (unpriced, e.g. a priced name plus U+202E) still gets a dollar figure per run. The spec's ADMIN-08 applies the pattern in --per-run to review names only; left as written, for the human at the checkpoint.

## Lesson candidates

## Backlog candidates

- (code-reviewer) `runs --new` crashes with a traceback when a hand-edited `runs-cursor.json` holds non-string `record_ids`: check each is a string and exit 1 naming the file.

## Log

- 2026-12-09T12:57:15Z opened on 7484566 of main
- 2026-12-09T12:59:35Z chunk 1 red check skipped: no run_tests in the config; the test-author reports 35 tests, 11 assertion failures, 9 NotImplementedError, no other error
- 2026-12-09T13:10:48Z chunk-1-review-4e465b7f8ee4: .git/overload/kept/feature/server/runs-cursor/chunk-1-review-4e465b7f8ee4.md
- 2026-12-09T13:10:48Z step review chunk 1 round 1 on 4e465b7f8ee41488c31b8d0767f3b031f72afd26: 1 findings
- 2026-12-09T13:12:09Z chunk 1 review round 1 test finding fixed (suite 2); red check --without-code skipped: no run_tests; the test-author showed both mutants red
- 2026-12-09T13:17:22Z chunk-1-review-b1f5b65a66cb: .git/overload/kept/feature/server/runs-cursor/chunk-1-review-b1f5b65a66cb.md
- 2026-12-09T13:17:22Z step review chunk 1 round 2 on b1f5b65a66cbe858a3c15d82386f9346dc41ef92: 0 findings
- 2026-12-09T13:25:06Z chunk 2 red check skipped: no run_tests; test-author reports 142 tests, 15 assertion failures, no errors; test_none_of_the_selectors_is_refused and test_two_selectors_are_refused pass already (argparse), for the step review
- 2026-12-09T13:36:38Z chunk-2-review-3aa9973c1dda: .git/overload/kept/feature/server/runs-cursor/chunk-2-review-3aa9973c1dda.md
- 2026-12-09T13:36:38Z step review chunk 2 round 1 on 3aa9973c1ddab48b3c4bc6b74cbf6639cd81eea5: 1 findings
- 2026-12-09T13:37:48Z chunk 2 review round 1 test finding fixed (suite 4); red check --without-code skipped: no run_tests; the test-author showed the mutant red
- 2026-12-09T13:42:43Z chunk-2-review-51b7b4bd1ecf: .git/overload/kept/feature/server/runs-cursor/chunk-2-review-51b7b4bd1ecf.md
- 2026-12-09T13:42:43Z step review chunk 2 round 2 on 51b7b4bd1ecf62452db17f2fedd3fdcee65e9700: 0 findings
- 2026-12-09T13:49:21Z chunk 3 red check skipped: no run_tests; test-author reports 72 tests in test_admin, 17 assertion failures, no errors; passing already, for the step review: test_per_run_alone_is_refused, test_json_does_not_go_with_per_run, the non-UUID --record case, --json names unchanged
- 2026-12-09T14:06:05Z chunk-3-review-4b3fa82e9e6f: .git/overload/kept/feature/server/runs-cursor/chunk-3-review-4b3fa82e9e6f.md
- 2026-12-09T14:06:06Z step review chunk 3 round 1 on 4b3fa82e9e6f3e8c6b235d6eec549609450d57e2: 4 findings
- 2026-12-09T14:07:59Z chunk 3 review round 1: docstring fixed by the implementer; 3 test findings fixed (suite 6), each mutant shown red by the test-author; red check --without-code skipped: no run_tests
- 2026-12-09T14:16:11Z chunk-3-review-f506f1a60d39: .git/overload/kept/feature/server/runs-cursor/chunk-3-review-f506f1a60d39.md
- 2026-12-09T14:16:11Z step review chunk 3 round 2 on f506f1a60d39a654f0b6e0301910885ec51f180d: 0 findings
- 2026-12-09T14:28:51Z close-review-b6416661f361: .git/overload/kept/feature/server/runs-cursor/close-review-b6416661f361.md
- 2026-12-09T14:28:51Z final review round 1 on b6416661f361740017110609514bafcbdbe6041b: 1 blocking
- 2026-12-09T14:35:17Z close-review-1f7c68e596af: .git/overload/kept/feature/server/runs-cursor/close-review-1f7c68e596af.md
- 2026-12-09T14:35:17Z final review round 2 on 1f7c68e596af5ca6651b713127712e2a7335771d: 0 blocking
- 2026-12-09T14:35:17Z lessons: none proposed (no candidates; every gap was caught by the step meant to catch it)
- 2026-12-09T14:42:19Z checkpoint: the human: "Via, tieni il candidato al backlog"
