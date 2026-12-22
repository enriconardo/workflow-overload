# Study: the tests the step-test-author writes that pass before the code

At a valid red check, some of the new tests `step-test-author` writes already pass. The agent's rule allows them: such a test "is still written, neither left out nor skipped: the step review checks that it fails under a mutant" (`plugins/overload/agents/step-test-author.md`, *The valid red*). `step-reviewer` then runs a mutant for each one (`plugins/overload/agents/step-reviewer.md`). The runs of 2026-12-18 counted 34, 15, 4 and 2 of them (`red_check.not_red`). The agent is also the costliest of that round: $42.48 of $287.09, on Opus. This study asks four things: what those tests are, what they cost, whether the agent's instructions should ask only for tests that fail against the stubs, and where the agent's cost goes, as ground for trying a cheaper model.

## Sample and method

- **Transcripts**: the Claude Code sessions of the project the runs come from, read locally and not committed, and named here by nothing but numbers. 18 sessions ran at least one valid red check: 1 on 0.6.0, 2 on 0.6.1, 6 on 0.6.4 and 9 on 0.7.0. Between them they ran 142 valid red checks over 74 chunks. A chunk's **first red** is its first valid red check before any code. The later checks are the `--without-code` re-runs after a review asks for a test.
- **The tests that pass**: a red check prints how many new tests already pass and the file that lists them. The step reviewer reads that file. The names come from its transcripts, and its report says what its mutants did to each test.
- **Run records**: the four the backlog entry cites, read with `admin.py runs --record`, for `red_check` and its pairing with the sessions: same `valid` count, same sum.
- **Dollars**: `admin.py`'s prices, the same as `docs/probes/transcript-costs.py`'s. Opus costs $4 per million input tokens, $0.20 per million cache reads and $20 per million output tokens; Sonnet costs half that. A subagent's cache write costs the input's price × 1.25. An agent's cost is the sum over its API calls, each counted once by its message id.

## Findings

### 1. One new test in seven passes at the first red, concentrated in a few chunks

73 chunks had a first red. They wrote 1,183 new tests, and 161 of them passed already, 13.6%. 26 chunks had at least one such test, and 47 had none. Five chunks hold 100 of the 161, with 35, 21, 18, 13 and 13 each.

The review rounds added 27 more tests that pass without the chunk's code, in 7 chunks. In one chunk, the reviewer asked over four rounds for 13 cases of the same kind, and they all passed at the re-run.

**The telemetry counts these tests more than once.** `red_check.not_red` sums the count of every valid red check, the `--without-code` re-runs included, and each re-run lists again the tests already counted. The backlog's figures count these distinct tests:

| run | `not_red` | distinct tests |
|---|---|---|
| a8e42f02 | 34 | 17 |
| d04dddf6 | 15 | 8 |
| 6d415887 | 4 | 2 |
| b06f3110 | 2 | 2 |

Elsewhere the gap is wider: a build recorded 113 for 59 distinct tests, and another 67 for 23.

### 2. What they are: the bounds of the new behavior, rarely an accident

Each of the 161 first-red tests, judged from its name, its spec and its reviewer's report:

| category | tests | chunks | example |
|---|---|---|---|
| **limit**: the new behavior must not apply there, and before the chunk it did not | 56 | 11 | a header added to some requests is absent on the others; a request that is not to be renewed is sent once; a path outside the new static files still answers the JSON 404 |
| **accepted before**: a rule the chunk narrows already accepted the case | 53 | 2 | names with apostrophes, accents or a final dot, accepted by the old length-only rule and by the new allow-list |
| **kept**: behavior the code already had, which the chunk keeps or the spec asks to prove | 37 | 9 | a validation error from the existing contract; a log that already held no secret, which the spec asked to prove; a config fact that already held |
| **type-level**: only a typecheck can fail it, so it passes at run time by construction | 11 | 8 | a call missing a required part does not compile |
| **declaration**: a constant or a list the stub step had to write with its value | 4 | 2 | error codes added to a list; a constant's value |

No test is a duplicate of another chunk's in the strict sense. Two groups come close: 18 tests of the second "accepted before" chunk repeat the first's list of names, at another layer, as a parity check; and in one chunk 13 "kept" tests cover what the chunks before it built.

The backlog's three hypotheses do not fit what was found. Behavior the repository already has is the "kept" category, 37 tests. Cases a stub happens to satisfy are 4 tests, and the agent's rule asks for those stubs. Duplicates are none in the strict sense. Most of these tests (109 of 161) state where the chunk's new behavior stops, or what the narrower rule still accepts. Those cases hold before the chunk by nature: test-first gives them no red.

### 3. Their mutants: every test checked fails when its behavior breaks

The step reviewers' reports speak of these tests in 23 of the 26 chunks; the other 3 say nothing of them. In all 23, each test that passed at the red went red under at least one mutant that broke what it covers. The reports put it in nearly the same words: "Each of the 21 tests that passed already at the red check went red under at least one mutant that breaks its behavior". The type-level tests went red under `tsc` after a type mutant. Two exceptions:

- One test of a path-escape case stays green whatever the chunk's code does: a library re-encodes the path before the chunk's guard sees it. The reviewer judged that no mutant of the chunk could break it, so it was no finding.
- One type-level test covered one wrong call but not another. That was a test finding on its coverage, not on its passing.

So these tests are not worthless: each is a bound the spec states, and a mutant proved it bites. Without them, an implementation that goes too far would pass: a header on every request, a renewal of every 401, an allow-list that refuses an apostrophe. What test-first cannot give them is a red, and the mutant takes its place.

### 4. What they cost: little

- **Writing them**: the test-author's first rounds on the 73 chunks cost $58.97. Given each chunk's share of passing tests, the passing tests' part is $5.53, 9%. That is an upper bound: the largest groups are cases of one parametrized test. The chunk with 35 such tests cost $0.38 in all.
- **Their mutants**: a first step review costs a median $0.63 on a chunk with passing tests and $0.46 on one without. But the first group's chunks are larger, with a median of 22 new tests against 8. The difference ($0.17 a chunk, about $4 over 25 chunks) is an upper bound on what their mutants add. Most were killed by mutants the reviewer ran for the other tests anyway, and a later round mutates them only when they change (`step-reviewer.md`).

Across the 18 sessions, these tests cost under $10, out of $149 for the test-author and the step reviewer together.

### 5. Where the test-author's cost goes

In the 18 sessions, the test-author ran 119 times, for $72.94: 80 first rounds (median $0.62, $62.06 in all) and 39 corrections after a review or a red check (median $0.24, $10.88). Its cost splits into:

- cache writes: 50%. Each launch is a fresh agent, which writes its context to the cache: the spec, the rule files, the existing tests.
- output: 35%. That is the tests and stubs it writes, 1.29 M tokens.
- cache reads: 14%.

`step-reviewer` costs the same ($75.82 over 174 launches), while `step-implementer`, already on Sonnet, costs $16.02 over 173 launches.

On Sonnet's prices, the same calls would cost half: about $36 less over these 18 sessions, about $2 a session. A first round would save about $0.31. An extra review round, if Sonnet's tests let more through, costs a later step review (median $0.28), a correction (about $0.12 on Sonnet) and the main agent's turns, which were not measured: about $0.5 to $0.6. Under Opus, the corrections already come at about one for every two first rounds. Sonnet pays as long as it adds fewer than about one review round for every two chunks, and as long as its tests do not let through faults that Opus's catch. Only a probe can say whether that holds. The study proposes one, in *The probe of a cheaper model* below.

## Recommendation

1. **Keep the rule: a test that passes already is still written.** Asking only for tests that fail against the stubs would drop the bounds of the new behavior and the cases a narrower rule still accepts: 109 of the 161 tests, each proved by a mutant. The step review would then ask for them again as test findings, as it already did for 27 more. These tests cost under $10 in 18 sessions. They are no excess of caution: they are the half of the spec that test-first cannot make red.
2. **Say why a test may pass**, in the agent's *The valid red*. Name the five reasons found here: a limit of the new behavior, a case the narrowed rule accepted already, behavior kept or asked by the spec to be proved, a type-level case, a declaration that holds its value. Have the test-author name the reason, per test, in its output. A test that passes for none of these reasons misses its behavior, and the test-author fixes it before the record. That costs a line per test and takes nothing away. The evidence that it would catch anything is thin: in the 26 chunks, the reviewers' mutants caught no test that passed for no reason. So this is optional.
3. **Count each test once in `red_check.not_red`**: the distinct new tests that pass at a chunk's first valid red, without the re-runs. The figures that opened this study were up to twice the real ones, and up to three times elsewhere.
4. **Decide the model on the probe, not on these figures.** The tests that pass are not where the cost goes. What would make the agent cheaper is a cheaper price per token, which the probe tries.

The changes of 2. and 3. touch `agents/step-test-author.md`, the main agent's hand-off to the step review in `skills/build/phases/l-chunk.md`, and `scripts/telemetry.py` with its test: tasks of their own.

## The probe of a cheaper model

Pending: the owner runs a probe in the project's repository and gives back its output. On four past chunks, it runs the test-author on Opus and on Sonnet in the same conditions, from the chunk's base commit:

- one chunk with 35 tests that passed at its first red;
- one with 21;
- an ordinary chunk with none;
- one whose step review took four rounds.

It measures, for each run and for the build's own suite: the red, the category of each test that passes, whether the tests pass on the chunk's real code, a mutation score on 8 to 12 mutants written once per chunk before either run, the spec's cases covered, and the tokens.

## Limits

- One project, one model at one effort, four versions (0.6.0 to 0.7.0), and 18 sessions. The confidence is medium for the categories, and low for the costs of 4., which are upper bounds.
- The categories come from each test's name, its spec and its reviewer's report, not from running each test again. A test's border between "limit" and "kept" is a judgment.
- The cost of a single test is not measured. 4. spreads each chunk's cost over its tests, which overstates parametrized cases.
- The reviewers' reports say whether a mutant broke a test, not how many mutants were written for these tests alone.

## Sources

Run records: a8e42f02-e72a-5d2f-bf82-c7d46b786da8, d04dddf6-4739-599b-8011-0d3bd735bcdc, 6d415887-8b68-5f2f-9aaa-579538f78919, b06f3110-311e-566f-898f-90bfa617ee03, and for the pairing 8d4c78f3-81c3-588e-8c2f-151dfce0f114, 27bbb61a-655a-56c6-898c-c6cb933d6984, 225f7205-c221-507b-b5ef-6be64637a09e.

Transcripts: the project's sessions, read locally, not committed.
