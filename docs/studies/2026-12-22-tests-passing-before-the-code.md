# Study: the tests the step-test-author writes that pass before the code

At a valid red check, some of the new tests `step-test-author` writes already pass. The agent's rule allows them: such a test "is still written, neither left out nor skipped: the step review checks that it fails under a mutant" (`plugins/overload/agents/step-test-author.md`, *The valid red*). `step-reviewer` then runs a mutant for each one (`plugins/overload/agents/step-reviewer.md`). The runs of 2026-12-18 counted 34, 15, 4 and 2 of them (`red_check.not_red`). The agent is also the costliest of that round: $42.48 of $287.09, on Opus. This study asks four things: what those tests are, what they cost, whether the agent's instructions should ask only for tests that fail against the stubs, and where the agent's cost goes, as ground for trying a cheaper model.

## Sample and method

- **Transcripts**: the Claude Code sessions of the project the runs come from, read locally and not committed, and named here by nothing but numbers. 18 sessions ran at least one valid red check: 1 on 0.6.0, 2 on 0.6.1, 6 on 0.6.4 and 9 on 0.7.0. Between them they ran 142 valid red checks over 74 chunks. A chunk's **first red** is its first valid red check before any code: 73 chunks had one, the 74th reached a valid red only with `--without-code`, after its code. The later checks are the `--without-code` re-runs after a review asks for a test.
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

In the 18 sessions, the test-author ran 119 times, for $72.94: 80 first rounds (median $0.62, $62.06 in all: the 73 chunks of 1., 6 chunks of tests only, end-to-end or lint, with no red, and the 74th) and 39 corrections after a review or a red check (median $0.24, $10.88). Its cost splits into:

- cache writes: 50%. Each launch is a fresh agent, which writes its context to the cache: the spec, the rule files, the existing tests.
- output: 35%. That is the tests and stubs it writes, 1.29 M tokens.
- cache reads: 14%.

`step-reviewer` costs the same ($75.82 over 174 launches), while `step-implementer`, already on Sonnet, costs $16.02 over 173 launches.

On Sonnet's prices, the same calls would cost half: about $36 less over these 18 sessions, about $2 a session. A first round would save about $0.31. An extra review round, if Sonnet's tests let more through, costs a later step review (median $0.28), a correction (about $0.12 on Sonnet) and the main agent's turns, which were not measured: about $0.5 to $0.6. Under Opus, the corrections already come at about one for every two first rounds. Sonnet pays as long as it adds fewer than about one review round for every two chunks, and as long as its tests do not let through faults that Opus's catch. The probe below tried it.

## Recommendation

1. **Keep the rule: a test that passes already is still written.** Asking only for tests that fail against the stubs would drop the bounds of the new behavior and the cases a narrower rule still accepts: 109 of the 161 tests, each proved by a mutant. The step review would then ask for them again as test findings, as it already did for 27 more. These tests cost under $10 in 18 sessions. They are no excess of caution: they are the half of the spec that test-first cannot make red.
2. **Say why a test may pass**, in the agent's *The valid red*. Name the five reasons found here: a limit of the new behavior, a case the narrowed rule accepted already, behavior kept or asked by the spec to be proved, a type-level case, a declaration that holds its value. Have the test-author name the reason, per test, in its output. A test that passes for none of these reasons misses its behavior, and the test-author fixes it before the record. That costs a line per test and takes nothing away. The evidence that it would catch anything is thin: in the 26 chunks, the reviewers' mutants caught no test that passed for no reason. So this is optional.
3. **Count each test once in `red_check.not_red`**: the distinct new tests that pass at a chunk's first valid red, without the re-runs. The figures that opened this study were up to twice the real ones, and up to three times elsewhere.
4. **Stay on Opus for now, and try Sonnet only behind a guard.** In the probe, Sonnet's tests were as good as Opus's for a third of the cost. But 2 of its 4 runs broke a rule, against none of Opus's 4. The first, an invalid red, is caught by `red-check.sh` and costs a round. The second is a read of the source the chunk changes. Nothing mechanical catches it, and it undoes what the agent is for. A guard must first refuse the test-author's reads of the source under change: a task of its own, to be designed. Then one release on Sonnet, watched through the red-check rounds and the step reviews' test findings, would settle it. At stake: about two thirds of the test-author's cost, about $48 over the 18 sessions, $2.70 a session.

The changes of 2. and 3. touch `agents/step-test-author.md`, the main agent's hand-off to the step review in `skills/build/phases/l-chunk.md`, and `scripts/telemetry.py` with its test. Those of 4. touch the agent's model and the guard. Each is a task of its own.

## The probe of a cheaper model

The owner ran the probe in the project's repository on 2026-12-22. It ran the test-author on Opus and on Sonnet, one run each, on four past chunks, from each chunk's base commit, in a worktree of its own:

- **A**: a validation rule narrowed, the chunk with 35 tests that passed at its first red;
- **B**: a client's auth header and token renewal, with 21;
- **C**: a session renewal use case, an ordinary chunk with none;
- **D**: an API serving static files, whose step review took four rounds.

Every test-author run, Opus's and Sonnet's, ran at effort `high`, the agent's own: the transcripts give it at each turn: overriding the model did not change the effort. Before either run, an Opus agent at effort `medium` wrote 12 mutants per chunk from the chunk's real code. The build's own suite (`ref`) was scored on the same mutants. The probe left out the stub step of the implementer, so each run wrote every stub itself, the changed declarations included.

| chunk | run | new tests | pass at the red | valid red | pass on the real code | mutants killed | spec cases | calls | cost |
|---|---|---|---|---|---|---|---|---|---|
| A | ref | 92 | 37 | yes | 92 | 12/12 | 44/44 | | |
| A | opus | 88 | 37 | yes | 88 | 11/12 | 44/44 | 11 | $0.46 |
| A | sonnet | 88 | 37 | yes | 88 | 11/12 | 44/44 | 6 | $0.16 |
| B | ref | 45 | 21 | yes | 45 | 12/12 | 12/12 | | |
| B | opus | 34 | 14 | yes | 34 | 12/12 | 12/12 | 22 | $1.08 |
| B | sonnet | 39 | 18 | **no**: 3 errors | 39 | 12/12 | 12/12 | 9 | $0.33 |
| C | ref | 14 | | (no stubs to run against) | 14 | 12/12 | 7/7 | | |
| C | opus | 11 | 0 | yes | 11 | 12/12 | 7/7 | 15 | $0.87 |
| C | sonnet | 14 | 0 | yes | 14 | 12/12 | 7/7 | 10 | $0.29 |
| D | ref | 30 | | (no stubs to run against) | 30 | 11/12 | 16/16 | | |
| D | opus | 16 | 5 | yes | 16 | 11/12 | 16/16 | 14 | $0.54 |
| D | sonnet | 16 | 5 | yes | 16 | 11/12 | 16/16 | 6 | $0.17 |

- **The tests' worth is the same.** Both models killed the same mutants, covered every case the spec lists, and wrote no test that fails on the real code. Both missed the same mutant of A: the build's suite kills it only with a case its step review asked for. That is the step review's part, whatever the model.
- **The tests that pass at the red fall into the categories of 2.**: 37 in A (accepted before, kept), 14 and 18 in B (limits, one kept), 5 in D (limits, one kept). None was *other*.
- **Sonnet costs a third**: $0.96 for the four runs against $2.95, on the unrounded costs. Half of that comes from the price. The other half comes from fewer calls (31 against 62) and less output (42k tokens against 69k).
- **2 of Sonnet's 4 runs broke a rule, none of Opus's 4:**
  - In B, its red is not valid. 3 tests fail on an error thrown before their assertion. A build's `red-check.sh` would refuse it and send the test-author back for a round.
  - In C, it read the source the chunk changes (`cat` of six source files), to write its stubs, and said so in its report. The agent's rule forbids exactly that: "Never the source the chunk changes". Its tests may then come from the code and not from the spec, and no script notices. The probe's setup pushed toward it: without the implementer's stub step, the run had declarations to change that it could not see, where the rule has it stop and say so. In a build, that step puts them in place. Opus, in the same place, read nothing.
- **Opus kept the rules**, and worked around the missing stub step by adding to the changed declarations without reading them. Sonnet left those declarations unchanged, which gave a red typecheck at the base. The 3 errors of B do not come from those declarations: the runner strips the types, so a missing declaration reddens only the typecheck. They come from tests that await a call which throws before their assertion. In a build, the implementer's stub step puts those declarations in place, so this difference belongs to the probe.

One run per model per chunk measures no variance: 2 of 4 is a sign, not a rate. What the probe shows is that Sonnet writes tests that are just as good, more cheaply, and keeps the agent's rules less reliably. One breach is caught by a script. The other is not.

## Limits

- One project, one model at one effort, four versions (0.6.0 to 0.7.0), and 18 sessions; the probe, one run per model on four chunks. The confidence is medium for the categories, and low for the costs of 4., which are upper bounds.
- The categories come from each test's name, its spec and its reviewer's report, not from running each test again. A test's border between "limit" and "kept" is a judgment.
- The cost of a single test is not measured. 4. spreads each chunk's cost over its tests, which overstates parametrized cases.
- The reviewers' reports say whether a mutant broke a test, not how many mutants were written for these tests alone.

## Sources

Run records: a8e42f02-e72a-5d2f-bf82-c7d46b786da8, d04dddf6-4739-599b-8011-0d3bd735bcdc, 6d415887-8b68-5f2f-9aaa-579538f78919, b06f3110-311e-566f-898f-90bfa617ee03, and for the pairing 8d4c78f3-81c3-588e-8c2f-151dfce0f114, 27bbb61a-655a-56c6-898c-c6cb933d6984, 225f7205-c221-507b-b5ef-6be64637a09e.

Transcripts: the project's sessions, read locally, not committed.
