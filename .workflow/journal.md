# Task journal

branch: feature/hooks/test-author-read-guard
tier: L
command: build
phase: l/chunk-3/test
base: 5326710
started: 2026-12-22T15:39:45Z
verify_red_streak: 0
spec: .workflow/specs/2026-12-22-test-author-read-guard.md
approved: 5326710

## Intent

Build the approved spec .workflow/specs/2026-12-22-test-author-read-guard.md: its *Why*, *What* and *Decisions* hold the intent.

## Open findings

## Lesson candidates

## Backlog candidates

- `spec.py opens ²` crashes with a ValueError traceback: its number check uses `isdigit()`, which accepts Unicode digits that `int()` refuses (found by chunk 1's step review; the fix was kept out of the chunk's scope).
- guard.sh's `tests_glob` matching: a range whose end is `[` before a named class (`a[a-[:digit:]]c.py`) — git reads `[` as the range's end and the rest as literals, the guard reads `-` as a literal followed by `[:digit:]` and matches `a-c.py`, `a1c.py`, `aac.py` (fails open). Found by chunk 2's round-5 review, after the owner's limit ("riprova con il limite").
- The workflow's `skills/build/phases/l-chunk.md` step 3: "Cases missing: to the test-author" gives it no mutant, which its *After the code* needs; chunk 2 spent a review round to get them (a defect of the plugin, for the checkpoint; telemetry off).

## Log

- 2026-12-22T15:39:45Z opened on 5326710 of main
- 2026-12-22T15:41:19Z chunk 1 red check skipped: no run_tests in the config; test-author reports 8 of 10 new tests red (7 NotImplementedError, 1 assertion), the 2 CLI refusal subtests already green
- 2026-12-22T15:49:31Z chunk-1-review-71de9f6144e1: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-1-review-71de9f6144e1.md
- 2026-12-22T15:49:31Z step review chunk 1 round 1 on 71de9f6144e193861ebd5ca3d8fc9f8be5b2f820: 5 findings
- 2026-12-22T15:56:35Z chunk-1-review-48a5c4056e3b: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-1-review-48a5c4056e3b.md
- 2026-12-22T15:56:35Z step review chunk 1 round 2 on 48a5c4056e3b1626098218c00a3aa37810d06bfb: 2 findings
- 2026-12-22T16:02:51Z chunk-1-review-37449f3e4193: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-1-review-37449f3e4193.md
- 2026-12-22T16:02:51Z step review chunk 1 round 3 on 37449f3e419377329b266e566eaafe7888491367: 0 findings
- 2026-12-22T16:12:32Z chunk 2 red check skipped: no run_tests in the config; test-author reports 13 of 13 new tests red on an assertion (tests/run.sh read_guard)
- 2026-12-22T16:33:35Z chunk-2-review-bdbb9d8e223e: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-2-review-bdbb9d8e223e.md
- 2026-12-22T16:33:35Z step review chunk 2 round 1 on bdbb9d8e223eaa63997ca06bb0f4eb0704277419: 3 findings
- 2026-12-22T16:38:19Z chunk 2: implementer reported 2 cases missing (bracket-class tests_glob, non-ASCII path in HEAD); test-author stopped: after the code it needs a mutant diff, which only the step review supplies; sent to step review round 2 to get them as test findings
- 2026-12-22T16:46:41Z chunk-2-review-95b0c48a7953: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-2-review-95b0c48a7953.md
- 2026-12-22T16:46:41Z step review chunk 2 round 2 on 95b0c48a7953d7c75f0bfd7bca98cf2db155f68d: 3 findings
- 2026-12-22T17:04:55Z chunk-2-review-9fecbe59c297: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-2-review-9fecbe59c297.md
- 2026-12-22T17:04:55Z step review chunk 2 round 3 on 9fecbe59c2976275f9950c8fad4bd1b8fe9c5e37: 6 findings; third round reached, escalated to the owner
- 2026-12-22T17:24:07Z owner on chunk 2's escalation: "retry" — one more round limited to round 3's six findings (three tests from the mutants, three small glob fixes), then a review of that diff
- 2026-12-22T17:57:00Z chunk 2 round 4 reviewer stalled (no output for 17 min); stopped on the owner's "si" and relaunched on the same tree
- 2026-12-22T18:01:00Z chunk-2-review-8cd08bc44a3e: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-2-review-8cd08bc44a3e.md
- 2026-12-22T18:01:00Z step review chunk 2 round 4 on 8cd08bc44a3ee68fe935e267a3e704fae9c9eac2: 5 findings; the granted round ended without converging, escalated to the owner again
- 2026-12-22T18:38:45Z owner on chunk 2's second escalation: "riprova con il limite" — one round: the one test killing round 4's four mutants and the reversed-range fix; any further glob edge case found after goes to the backlog candidates, not to another round
- 2026-12-22T18:52:29Z chunk-2-review-a582335664c4: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-2-review-a582335664c4.md
- 2026-12-22T18:52:29Z step review chunk 2 round 5 on a582335664c444974b22fc7168d33dc4f6defce4: 2 findings (tests of this round's range fix, sent to the test-author within the owner's limit, no further review round); 1 glob edge case to the backlog candidates
- 2026-12-22T18:54:24Z chunk 2 round 5 test findings fixed by the test-author (suite 8, each mutant red); no further review round, per the owner's limit
