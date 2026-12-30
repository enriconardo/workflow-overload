# Task journal

branch: feature/skill/build-plan-revisions-build
tier: L
command: build
phase: close/integrate
base: 1574631
started: 2026-12-30T16:20:37Z
verify_red_streak: 0
spec: .workflow/specs/2026-12-30-build-plan-revisions.md
approved: 1574631

## Intent

Build the approved spec .workflow/specs/2026-12-30-build-plan-revisions.md: its *Why*, *What* and *Decisions* hold the intent.

## Open findings

## Lesson candidates

## Backlog candidates

- The guard that keeps the test-author from the source under change let through a `git diff ... --stat`, `--stat` after the paths, that printed integrate.sh's whole diff (main agent, from the test-author's report on chunk 1; happened).
- Already in the backlog, met again: `l-chunk.md`, missing cases reach the test-author without a mutant (chunk 1; the main agent made the mutant).
- fixed: resume.md, a resumed checkpoint could send a reviewed revision back to its review (code-reviewer; read).
- fixed: integrate.sh reads main's specs only when an item is removed (code-reviewer; read).
- fixed: integrate.sh's header comment, its wrap (code-reviewer; read).
- dropped: `git diff --name-only` without `-z` quotes a non-ASCII path (code-reviewer, step-reviewer; reproduced on purpose): integrate.sh:183 refuses a plan's draft named so, :167 an acceptance (read); `verify.sh --integrate` sends a docs-only task to `close/review`, likely lib.sh:712; the same listing in branch.sh, commit.sh, restart.sh, suite.sh, sync.sh, verify.sh, not tried. No loss.
- dropped: README.md, *Escalation*, says every loop comes to the human at its third round, without the exception of `close/revision` (code-reviewer; read), on a line the task did not change.

## Log

- 2026-12-30T16:20:37Z opened on 1574631 of main
- 2026-12-30T16:22:57Z chunk 1: red check skipped, no run_tests; the test-author ran the suite: 11 red on assertions, 2 new tests pass already (test_integrate_an_ending_task_changes_no_ticked_item, test_integrate_an_ending_task_numbers_its_new_items_after_the_last)
- 2026-12-30T16:38:02Z chunk-1-review-efa75e076989: .git/overload/kept/feature/skill/build-plan-revisions-build/chunk-1-review-efa75e076989.md
- 2026-12-30T16:38:02Z step review chunk 1 round 1 on efa75e0769890e0b6ddc1c35ff39e7771d421046: 4 findings
- 2026-12-30T16:38:13Z chunk 1 review round 1: all 4 findings accepted (non-ASCII spec path read as not approved; 3 tests); to the test-author first, with the non-ASCII cases, then the implementer
- 2026-12-30T16:41:46Z chunk 1: the test-author saw integrate.sh's diff and the mutants by mistake; its tests rest on the spec, the next step review judges them. Three non-ASCII tests red, to the implementer
- 2026-12-30T16:44:10Z chunk 1: the implementer names a case missing (a spec of main that cannot be read refuses the merge); to the test-author with the mutant /tmp/tmp.hyz9XNoxSU/4.diff
- 2026-12-30T16:52:28Z chunk-1-review-eaf6e5a15e0d: .git/overload/kept/feature/skill/build-plan-revisions-build/chunk-1-review-eaf6e5a15e0d.md
- 2026-12-30T16:52:28Z step review chunk 1 round 2 on eaf6e5a15e0d62c829370e19caaf049902cbd3c4: 2 findings
- 2026-12-30T16:52:28Z chunk 1 review round 2: both findings accepted (the changed-specs listing skips a non-ASCII path; a removal's blocking spec not proven the item's own); test-author, then implementer
- 2026-12-30T16:54:04Z chunk 1 round 2: tests recorded (suite 5), 2 red on the listing; test_integrate_a_revision_task_drops_a_removed_item_s_spec_at_a_non_ascii_path passes already; to the implementer
- 2026-12-30T17:00:45Z chunk-1-review-680ab3ee4971: .git/overload/kept/feature/skill/build-plan-revisions-build/chunk-1-review-680ab3ee4971.md
- 2026-12-30T17:00:45Z step review chunk 1 round 3 on 680ab3ee4971f179bf9ae6adf19bedd7a4b73fb7: 0 findings
- 2026-12-30T17:01:21Z chunk 2: red check skipped, no run_tests; the test-author ran the module: 1 red on its assertion, none of the new passes already
- 2026-12-30T17:05:19Z chunk-2-review-6f960e0ee628: .git/overload/kept/feature/skill/build-plan-revisions-build/chunk-2-review-6f960e0ee628.md
- 2026-12-30T17:05:19Z step review chunk 2 round 1 on 6f960e0ee62825e6f775319180da334c5b8cf2ce: 0 findings
- 2026-12-30T17:08:49Z chunk 3: the implementer tried close.md's set-aside commands only in part; the main agent ran them whole in a throwaway clone (diff HEAD, checkout HEAD, rm -f, apply --intent-to-add): the kept diff comes back identical
- 2026-12-30T17:13:28Z chunk-3-review-d646cfbe1264: .git/overload/kept/feature/skill/build-plan-revisions-build/chunk-3-review-d646cfbe1264.md
- 2026-12-30T17:13:28Z step review chunk 3 round 1 on d646cfbe1264c4c286da27c8eb955959d565c614: 4 findings
- 2026-12-30T17:13:28Z chunk 3 review round 1: all 4 findings accepted (S turned L with a revision uncommitted; the merge's own diff; the settled rule's exception; to discuss leaves the plan); to the implementer
- 2026-12-30T17:18:15Z chunk-3-review-c8b115bf0812: .git/overload/kept/feature/skill/build-plan-revisions-build/chunk-3-review-c8b115bf0812.md
- 2026-12-30T17:18:15Z step review chunk 3 round 2 on c8b115bf0812bd6f6acf69e485e0cc062a341249: 0 findings
- 2026-12-30T17:21:33Z close-review-c10da6039: .git/overload/kept/feature/skill/build-plan-revisions-build/close-review-c10da6039.md
- 2026-12-30T17:21:33Z final review round 1 on c10da60394d67a6d9d3803c2e54761072f7c971f: 0 blocking
- 2026-12-30T17:24:53Z small fixes: 7c0b0b5; no lesson candidate
- 2026-12-30T17:28:04Z checkpoint: the human's go, "yes", to: merge locally with the subject [skill] feat: merge feature/skill/build-plan-revisions-build, delete the branch, no push; the guard's backlog candidate added; the README's Escalation sentence fixed; the filename finding stays dropped
