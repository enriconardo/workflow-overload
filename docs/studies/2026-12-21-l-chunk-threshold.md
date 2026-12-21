# Study: the threshold of an L's chunks

`spec-splitter` holds an L to about 5 chunks (`plugins/overload/agents/spec-splitter.md`); past it, a spec becomes a plan or a revision of one. The figure is the design's: the 0.6.0 probe saw no item past it (`docs/probes/2026-11-17-plan-probe.md`). This study measures it against the runs of 0.7.0: the cost per chunk and the main agent's context against the number of chunks, what a larger L would save in specs and revisions, and whether the main agent needs a fresh session within a build.

## Sample and method

- **Runs**: the 68 run records kept on 2026-12-21, all of 0.7.0, one install, `claude-opus-5-5` at effort `medium`, received from 2026-12-09 to 2026-12-18. Read with `admin.py runs --since 2000-01-01 --per-run` and `runs --record`.
- **Builds**: 8 tasks, those with chunks or `step` reviews. Two of them span two sessions, paired by `task_id`: d04dddf6 and a5bca627, 225f7205 and 57d038b2; the second session of each is `resumed` at `close/checkpoint`. Every figure of a build below is its sessions' sum.
- **Specs and revisions**: the 8 spec tasks (`item` or `spec` runs with `spec` reviews, 09d0982f and 7e5cb951 paired), and the 7 merged `change` runs with a cost (727bb710, $0.00, left out).
- **Dollars**: `admin.py`'s prices, flat in the context's size: cache read $0.20 a million tokens, a 1h cache write $8.
- **Main agent's context in a phase**: its `input + cache_read + cache_write` over its `calls`, the mean context of a call. The **surcharge** of a build is what its main agent's calls in chunk k read above chunk 1's context: the sum over chunks of `calls × (context_k − context_1) × $0.20/M`.

## Findings

### 1. The cost per chunk does not rise with the number of chunks

| build | chunks | files | cost | per chunk | main agent | main context, chunk 1 → last | growth per chunk | surcharge | active |
|---|---|---|---|---|---|---|---|---|---|
| 6d4e899c | 5 | 32 | $12.05 | $2.41 | $4.75 | 66k → 188k | 30k | $0.83 (7%) | 0.9 h |
| a8e42f02 | 5 | 24 | $16.26 | $3.25 | $7.14 | 67k → 153k | 21k | $0.71 (4%) | 0.9 h |
| 27bbb61a | 5 | 16 | $17.36 | $3.47 | $5.77 | 82k → 205k | 30k | $1.08 (6%) | 1.1 h |
| 8d4c78f3 | 6 | 26 | $11.77 | $1.96 | $3.98 | 68k → 157k | 18k | $0.58 (5%) | 1.8 h |
| d04dddf6 + a5bca627 | 6 | 27 | $28.39 | $4.73 | $10.72 | 67k → 262k | 41k | $2.11 (7%) | 2.2 h |
| 6d415887 | 8 | 34 | $21.78 | $2.72 | $8.30 | 70k → 238k | 23k | $2.07 (10%) | 1.7 h |
| 225f7205 + 57d038b2 | 10 | 67 | $24.80 | $2.48 | $8.91 | 67k → 201k | 15k | $1.74 (7%) | 1.6 h |
| b06f3110 | 10 | 54 | $32.82 | $3.28 | $12.04 | 73k → 311k | 25k | $4.03 (12%) | 4.2 h |

The 5-chunk builds cost $2.41 to $3.47 a chunk (median $3.25), the 6- to 10-chunk ones $1.96 to $4.73 (median $2.72). Within a build, a chunk's cost follows its content, not its rank: the costliest chunk is the 4th in five builds (of 5, 5, 6, 6 and 10 chunks), the 2nd, the 7th and the last in the others. The agents a chunk runs start fresh, so their load does not grow with the build.

5 of the 8 builds went past 5 chunks and merged. The records do not say whether the splitter counted fewer at the spec's size step or the human went on past its verdict.

### 2. What grows is the main agent's context, linearly

Every build's main agent starts its first chunk at 66k to 82k tokens and gains 15k to 41k a chunk (median 24k), with no compaction in any build: 311k in the last chunk of b06f3110, 352k at its close. Its calls per chunk stay flat (the builds' medians range from 9 to 17.5), so the reads of chunk k grow with k, and the surcharge with the square of the number of chunks: `a × n(n−1)/2`, where `a = calls × growth × $0.20/M` is $0.077 for the median build (16 calls, 24k) and $0.135 for the steepest (d04dddf6, 16.5 calls, 41k). Measured, it is 4% to 12% of a build, $4.03 at most.

The opening and close of a build, besides `close/checkpoint`, grow too: $1.52 to $1.85 at 5 chunks, $1.51 and $2.32 at 6, $2.87 to $3.00 at 8 and 10, mostly `close/review` on a larger diff at a larger context. Two builds of 5 chunks cost about as much in opening and close as one of 10.

### 3. What a larger L saves is small

Splitting a change of 10 chunks into two items of 5:

- **saves** the surcharge that the second half reads above the first: `a × n²/4`, $1.9 for the median build, $3.4 for the steepest;
- **costs** one more spec task: $5.63 median ($3.99 to $8.93), of which $1.55 ($1.27 to $2.07) is fixed (opening, checkpoint, close) and the rest (`l/spec`, `l/spec-review`, `l/probe`, `l/size`, `l/split`) grows with the spec; and, when the split comes as a revision of a plan, one `change` run: $2.87 median ($2.08 to $5.66);
- costs nothing measurable in a build's opening and close (2.).

One L of 10 chunks therefore saves between −$1.9 (spec work all size-dependent, no revision, the steepest growth) and $6.6 (spec work all fixed, a revision, the median growth); about $2.5 in the middle case (the fixed part, a revision, the median growth), under 10% of a 10-chunk build. Beside the dollars, it saves one spec checkpoint and one revision's checkpoint of the human.

Splitting pays where the surcharge it saves passes what it costs. In the middle case, `a × n²/4 > $4.42` (the fixed part and a revision): past about 15 chunks at the median growth, 11 at the steepest. In every case, `a × n²/4 > $8.50` (a whole spec task and a revision): past about 21 and 16.

### 4. No sign of the main agent degrading up to 10 chunks

In the 8 builds: the final review's first round found nothing in all of them; no escalation; one `guard_denies` in 4 builds, of 5, 5, 6 and 10 chunks. In the 8- and 10-chunk builds, step reviews found something in 9 of the 14 chunks of the first halves and 8 of the 14 of the second halves. These are weak signs: the step reviews judge the fresh agents' work, and the records hold nothing that measures the main agent's own orchestration in a long context.

### 5. A fresh session within the build pays only after a long wait

A planned fresh session halfway through a 10-chunk build, resuming from the journal and reading back the spec and the diff (assumed about 100k tokens written, $0.80), would save $0.4 (225f7205 + 57d038b2) to $1.8 (b06f3110) of reads in the second half: `(context_6 − context_1) × (the main agent's calls in chunks 6 to 10, plus about 15 at the close) × $0.20/M − $0.80`, the session starting chunk 6 at chunk 1's context: under 6% of the build, against what the conversation loses. Not worth a rule.

After a wait over an hour the whole context is written to the cache again, and the price grows with the chunk index: 3 of the 8 builds re-wrote 171k to 287k tokens at `close/checkpoint`, $1.57 to $2.78 for the phase. Two of them are the resumed sessions, whose context (medians 236k and 308k) shows the resume loaded the whole conversation. This is *A cheaper return to a build after a long wait*, with more weight on a larger L.

### 6. The files alarm of the triage is already below a 5-chunk L

The triage proposes a plan when the map counts more than about 15 files to change (`skills/task/phases/brainstorm.md`). The three 5-chunk builds touched 16, 24 and 32 files, tests included; the 8 builds 3.2 to 6.7 files a chunk. The map does not count tests, but the alarm and the threshold do not describe the same size.

## Recommendation

1. **Raise the threshold to about 10 chunks.** Up to 10, measured: no rise in the cost per chunk, no compaction, no sign of degradation, a saving of about $2.5 an avoided split in the middle case. Above 10 nothing is measured, and the cost alone would allow more: in the middle case splitting pays only past about 11 chunks at the steepest growth, 15 at the median. The limit is what was measured, not the cost.
2. **No fresh session within a build by rule.** The long wait's case goes to *A cheaper return to a build after a long wait*.
3. **Restate the triage's files alarm** with the new threshold, in the same change.
4. **Check after the next release**, with more builds past 5 chunks: a build past 10, if one comes, tests the extrapolation of 2. and 3.

The change of the threshold touches `agents/spec-splitter.md`, the README's *Size* and checkpoint, and the triage's alarm in `skills/task/phases/brainstorm.md`: a task of its own.

## Limits

- 8 builds, one install, one model at one effort, one version, ten days: the confidence is low.
- A spec task's record does not hold its spec's chunk count, so the cost of a spec is not tied to its size; 3. brackets it instead.
- The prices are flat in the context's size; a price that rises past a context size would raise the surcharge of the larger builds.
- The main agent's quality in a long context is seen only through reviews, escalations and denials (4.).
- The estimate of 5. assumes the size of a resume's reading back; no resume from the journal within a build was measured.

## Sources

Builds: 6d4e899c-cf27-5223-9bb3-50673369858d, a8e42f02-e72a-5d2f-bf82-c7d46b786da8, 27bbb61a-655a-56c6-898c-c6cb933d6984, 8d4c78f3-81c3-588e-8c2f-151dfce0f114, d04dddf6-4739-599b-8011-0d3bd735bcdc, a5bca627-3d3d-5ece-ba5d-00bb82f52338, 6d415887-8b68-5f2f-9aaa-579538f78919, 225f7205-c221-507b-b5ef-6be64637a09e, 57d038b2-5d7b-5e7d-9d93-136bed43dec7, b06f3110-311e-566f-898f-90bfa617ee03.

Spec tasks: 89cc8146-90ce-54f3-87f5-edd736476fe5, 406a603d-4e23-5cfc-81cc-92725d694816, bab3e6e2-bd18-5443-8b78-99835bc8d541, e814e093-314d-5298-95e2-69b207678a82, 22c7709d-44a5-5e71-8555-3e0db4727b04, 09d0982f-10a4-565a-b3f5-fc959b925a6c, 7e5cb951-cfa9-585c-89b8-74b49809532f, 2bb68b07-b528-52bc-85a2-494f57d765ee, cc9dc06c-7fc2-585d-889a-a6a33e134842.

Revisions: 816be7c3-5a08-576c-b5ce-aea2916c0ace, 752ee982-3bbb-58c2-9d55-6debab8daf2a, 25cf0b63-560e-516b-8097-52052420d219, 2428525d-616d-58a7-8a96-bdac8ad68d6b, 9ae9363a-9e2a-5fa9-9d42-64dcc668edc2, 293f9df4-2469-59e2-8690-34163055f2a0, a0b874b1-1436-5399-8662-63caa1828ae8.
