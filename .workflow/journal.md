# Task journal

branch: feature/hooks/test-author-read-guard
tier: L
command: build
phase: close/write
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
- guard.sh's Bash read check: `cat src/a.py>out.txt` passes, since the spec's characters after a path do not include `>` or `<` (as specified; found by chunk 3's round-1 review).
- guard.sh's Grep check: a negated glob naming a directory (`!src`) is refused, though ripgrep would skip that directory and read no protected file (fails closed; found by chunk 3's round-2 review, not run against ripgrep).
- guard.sh: a content Grep of a folder above the root (`..`) passes the commonpath check though it holds protected files (code-reviewer).
- guard.sh: every test-author call runs `git ls-tree -r HEAD` over the whole repository; the chunk's paths as pathspecs would keep it cheap (code-reviewer).
- step-test-author.md: the line before the hook's sentence still invites reading the type declarations of the code the chunk changes; could say those the chunk does not name (code-reviewer).
- guard.sh: the whole hook input goes to Python in one environment variable, capped near 128 KB on Linux; a larger Bash heredoc makes python3 fail to start and the guard allows the call, a typed commit included (code-reviewer; predates this change).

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
- 2026-12-22T19:02:03Z chunk 3 red check skipped: no run_tests in the config; tests/run.sh test_read_guard: 8 of the 9 new tests red on an assertion, the commit test (case 15) already green
- 2026-12-22T19:29:20Z chunk-3-review-5c4bfc7bcc4f: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-3-review-5c4bfc7bcc4f.md
- 2026-12-22T19:29:20Z step review chunk 3 round 1 on 5c4bfc7bcc4fad21a2b798c77c6c5bc78a77a6e7: 8 findings (2 code, 6 test), all accepted; the negated glob read as refusing (fail closed), every brace group expanded
- 2026-12-22T19:43:41Z chunk-3-review-c83ac8f02166: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-3-review-c83ac8f02166.md
- 2026-12-22T19:43:41Z step review chunk 3 round 2 on c83ac8f02166e362c44462d617b13f34ab8ca15f: 2 findings (tests)
- 2026-12-22T19:51:22Z chunk-3-review-a7bf155f7f4f: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-3-review-a7bf155f7f4f.md
- 2026-12-22T19:51:22Z step review chunk 3 round 3 on a7bf155f7f4f71e624557f845cca92b46d924e2a: 0 findings
- 2026-12-22T19:57:15Z chunk 4 (no test-first) names tests/scripts.test.sh for cases 24, 25, but that file is in the test-author's recorded suite: suite.sh check refuses the implementer's change to it (probed). Workaround: the test-author writes cases 24, 25 first (red on the code before the chunk), then the implementer does the rest; a workflow defect for the checkpoint
- 2026-12-22T20:09:01Z chunk-4-review-78bee84176b7: .git/overload/kept/feature/hooks/test-author-read-guard/chunk-4-review-78bee84176b7.md
- 2026-12-22T20:09:01Z step review chunk 4 round 1 on 78bee84176b7f3dd2ec18e01257521847767051f: 0 findings
- 2026-12-22T20:24:10Z close-review-0153e1c: .git/overload/kept/feature/hooks/test-author-read-guard/close-review-0153e1c.md
- 2026-12-22T20:24:10Z final review round 1 on 0153e1c: 0 blocking
- 2026-12-22T20:27:10Z owner at the checkpoint: "ok, continua"; backlog: "All 8 + workflow defects"; go to merge
