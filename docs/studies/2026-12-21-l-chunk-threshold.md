# Study: the threshold of an L's chunks

`spec-splitter` holds an L to about 5 chunks (`plugins/overload/agents/spec-splitter.md`); past it, a spec becomes a plan or a revision of one. The figure is the design's: the 0.6.0 probe saw no item past it (`docs/probes/2026-11-17-plan-probe.md`). This study measures it against the runs: the cost per chunk and the main agent's context against the number of chunks, what a larger L would save in specs and revisions, and whether the main agent needs a fresh session within a build.

## Sample and method

- **Run records**: the 68 kept on 2026-12-21, all of 0.7.0, one install, `claude-opus-5-5` at effort `medium`, received from 2026-12-09 to 2026-12-18. Read with `admin.py runs --since 2000-01-01 --per-run` and `runs --record`. They give the cost of a spec task's parts: 8 spec tasks (`item` or `spec` runs with `spec` reviews, 09d0982f and 7e5cb951 paired by `task_id`).
- **Transcripts**: the Claude Code sessions of the project the runs come from, 106 from 2026-11-25 to 2026-12-21, plugin 0.6.0 to 0.7.0, read locally and not committed; named here by nothing but numbers. They give 18 builds, 8 of them the builds of the run records (same cost to the cent), the splitter's counts with the human's answers in 19 spec tasks, and two builds resumed from the journal in a new session. A call's phase is the last one a script printed or `journal.sh set phase` set before it; an agent's cost goes to the phase it was launched in.
- **Dollars**: `admin.py`'s prices, flat in the context's size: cache read $0.20 a million tokens, a 1h cache write $8.
- **Main agent's context**: a call's `input + cache_read + cache_write`; a chunk's is the mean over its calls. A build's **growth** is the slope of that mean against the chunk's rank. Its **surcharge** is what its calls in chunk k read above chunk 1's context: the sum over chunks of `calls × (context_k − context_1) × $0.20/M`.

## Findings

### 1. The cost per chunk does not rise with the number of chunks

| build | version | chunks | cost | per chunk | main context, chunk 1 → last | growth per chunk | peak | surcharge |
|---|---|---|---|---|---|---|---|---|
| | 0.6.0 | 5 | $3.99 | $0.80 | 58k → 87k | 7k | 111k | $0.10 (3%) |
| | 0.6.4 | 5 | $11.93 | $2.39 | 68k → 148k | 20k | 173k | $0.92 (8%) |
| | 0.6.4 | 5 | $30.16 | $6.03 | 120k → 282k | 38k | 327k | $2.36 (8%) |
| resumed at chunk 2 | 0.6.4 | 5 | $9.58 | $1.92 | 60k → 124k | 16k | 157k | $0.46 (5%) |
| | 0.7.0 | 5 | $8.52 | $1.70 | 63k → 128k | 15k | 155k | $0.50 (6%) |
| a8e42f02 | 0.7.0 | 5 | $16.26 | $3.25 | 68k → 144k | 19k | 185k | $0.69 (4%) |
| 6d4e899c | 0.7.0 | 5 | $12.05 | $2.41 | 67k → 188k | 30k | 216k | $0.82 (7%) |
| 27bbb61a | 0.7.0 | 5 | $17.36 | $3.47 | 83k → 205k | 29k | 227k | $1.07 (6%) |
| | 0.6.1 | 6 | $12.25 | $2.04 | 63k → 151k | 17k | 178k | $0.96 (8%) |
| | 0.6.4 | 6 | $12.82 | $2.14 | 67k → 167k | 19k | 201k | $0.84 (7%) |
| resumed at chunk 5 | 0.6.4 | 6 | $19.23 | $3.21 | 68k → 76k | 2k | 197k | $1.34 (7%) |
| 8d4c78f3 | 0.7.0 | 6 | $11.77 | $1.96 | 69k → 157k | 18k | 182k | $0.56 (5%) |
| d04dddf6 + a5bca627 | 0.7.0 | 6 | $28.39 | $4.73 | 68k → 262k | 41k | 309k | $2.08 (7%) |
| | 0.6.0 | 7 | $39.25 | $5.61 | 76k → 311k | 36k | 348k | $5.09 (13%) |
| 6d415887 | 0.7.0 | 8 | $21.78 | $2.72 | 71k → 238k | 23k | 302k | $2.06 (9%) |
| | 0.6.1 | 9 | $13.18 | $1.46 | 78k → 170k | 11k | 193k | $0.97 (7%) |
| 225f7205 + 57d038b2 | 0.7.0 | 10 | $24.80 | $2.48 | 68k → 201k | 14k | 237k | $1.71 (7%) |
| b06f3110 | 0.7.0 | 10 | $32.82 | $3.28 | 74k → 312k | 25k | 352k | $4.01 (12%) |

The 5-chunk builds cost $0.80 to $6.03 a chunk (median $2.40), the 6- to 10-chunk ones $1.46 to $5.61 (median $2.60). Within a build, a chunk's cost follows its content, not its rank: the costliest chunk is the 4th in 7 builds, the last in 2. The agents a chunk runs start fresh, so their load does not grow with the build. 10 of the 18 builds went past 5 chunks, and all merged.

### 2. What grows is the main agent's context, linearly

A build's main agent starts its first chunk at 58k to 83k tokens (one at 120k) and gains 2k to 41k a chunk, median 19k; the 2k is the build resumed from the journal at chunk 5 (5.), the others gain 7k or more. The peak goes from 111k to 352k, and none of the 106 sessions was compacted. Its calls per chunk stay flat (the builds' medians range from 7 to 25, median 16.5), so the reads of chunk k grow with k, and the surcharge with the square of the number of chunks: `a × n(n−1)/2`, where `a = calls × growth × $0.20/M` is $0.063 for the median build (16.5 calls, 19k) and $0.139 for the steepest (17 calls, 41k). Measured, it is 3% to 13% of a build, $5.09 at most.

The opening and close of a build, besides `close/checkpoint`, grow too, in the run records: $1.52 to $1.85 at 5 chunks, $1.51 and $2.32 at 6, $2.87 to $3.00 at 8 and 10, mostly `close/review` on a larger diff at a larger context. Two builds of 5 chunks cost about as much in opening and close as one of 10.

### 3. The human already goes past the threshold, up to 10 chunks

In the 19 spec tasks whose journal logs the splitter's count, it was beyond an L 15 times, in 14 of them; the human's answer:

- **split the item** through a revision of the plan 4 times, at 9, 10, 14 and 16 chunks;
- **went on with one spec** 7 times, at 6, 6, 7, 7, 8, 9 and 10 chunks, once more at 6 with a plan open, where the rule keeps the spec;
- 3 times the count fell to 5 on its own, at the split or after the spec's rewrite.

The size step's count and the split's differ by −1 to +2 (8 → 10, 7 → 8, 5 → 6 twice, 6 → 5 twice). A split does not keep the count either: an item counted at 9 became two of 5 and 8 chunks, built as such.

### 4. What a larger L saves is the split's revision

Two items of one plan were counted at 10 chunks in 0.7.0. One was split in two; the other was kept whole, after two earlier revisions had cut it:

| | count and revision | specs | builds |
|---|---|---|---|
| split, built as 5 + 5 | $5.27 | $4.30 + $5.68 = $9.98 | $8.52 + $16.26 = $24.78 |
| kept, built as 10 | none | $8.93 | $24.80 |

- The builds cost the same: the split's surcharges ($0.50 + $0.69) saved $0.52 against the single build's $1.71.
- The two specs cost $1.05 more than the one: the spec work grows with the spec, and a second spec task adds little beyond its fixed part (opening, checkpoint, close: $1.55 median in the run records' spec tasks, $1.27 to $2.07).
- What the split costs is the session that drafts the spec up to its count, then writes the revision: $5.27 here (a revision that split another item too), $5.66 for the other split of 0.7.0, counted at 9.

A split costs about $6.3 to $7.2 (that session and a spec's fixed part), and two checkpoints of the human, the revision's and the second spec's. It pays where the surcharge it saves, `a × n²/4`, passes that: past about 20 chunks at the median growth, 13 to 14 at the steepest.

### 5. A fresh session within the build is cheap, and pays on a large build

Two builds of 0.6.4 resumed from the journal in a new session, at chunk 2 and at chunk 5. The new session spent $0.16 and $0.18 before its first chunk's call, and began it at 44k and 48k tokens, about 60k within ten calls as it read its inputs back, where the old one had stopped at 65k and 197k; both builds merged. A fresh session halfway through each of the five builds whose context passed 300k, at chunk 3 to 6, would have saved $1.42 to $3.30 net of that cost, 5% to 10% of the build; in the other 10-chunk build, which peaked at 237k, $1.26, 5%. The model: every main agent's call from the fresh session's first chunk to the close, the close's included, reads `min(context − 48k, context at that chunk − 48k)` fewer tokens, its context growing as before; counted on the chunks' calls only, the saving is 4% to 8%.

After a wait of over an hour the whole context is written to the cache again: 8 calls in 7 of the 18 builds, after pauses of 1.7 hours to 3.5 days, wrote 53k to 285k tokens, $0.42 to $2.28 each. A new session from the journal would have written about 20k. This is *A cheaper return to a build after a long wait*. In the run records, the two sessions `resumed` at `close/checkpoint` (context medians 236k and 308k) are resumes of the old conversation, which loaded it whole.

What a new session loses of the conversation is not measured: the two resumes finished their builds, with no sign either way.

### 6. No sign of the main agent degrading up to 10 chunks

In the 8 builds of the run records: the final review's first round found nothing in all of them; no escalation; one `guard_denies` in 4 builds, of 5, 5, 6 and 10 chunks. In the 8- and 10-chunk builds, step reviews found something in 9 of the 14 chunks of the first halves and 8 of the 14 of the second halves. These are weak signs: the step reviews judge the fresh agents' work, and nothing measured here judges the main agent's own orchestration in a long context.

### 7. The files alarm of the triage is already below a 5-chunk L

The triage proposes a plan when the map counts more than about 15 files to change (`skills/task/phases/brainstorm.md`). The three 5-chunk builds of the run records touched 16, 24 and 32 files, tests included; the 8 builds 3.2 to 6.7 files a chunk. The map does not count tests, but the alarm and the threshold do not describe the same size.

## Recommendation

1. **Raise the threshold to about 10 chunks.** Up to 10, measured: no rise in the cost per chunk, no compaction, no sign of degradation; an avoided split saves about $6 to $7 and two checkpoints. The human's own answers already draw the line there: on with one spec up to 10, a split from 9. The cost alone would allow more (splitting pays past about 13 chunks at the steepest growth), but above 10 nothing is measured. Keep "saying so when the count is near the threshold": the size step's count moves by up to 2 at the split.
2. **Offer a fresh session within a large build, never impose it.** A resume from the journal costs about $0.17 and works at about 60k tokens: at a chunk's boundary on a build whose context passes about 300k it saves 5% to 10%, and after a wait over an hour it saves the re-write of the whole context. The second case is *A cheaper return to a build after a long wait*; the first can join it.
3. **Restate the triage's files alarm** with the new threshold, in the same change.
4. **Check after the next release**: a build past 10, if one comes, tests the extrapolation of 2. and 4.

The change of the threshold touches `agents/spec-splitter.md`, the README's *Size* and checkpoint, and the triage's alarm in `skills/task/phases/brainstorm.md`: a task of its own.

## Limits

- One project, one model at one effort: 18 builds and 19 spec tasks, of four versions (0.6.0 to 0.7.0) whose phases changed between them. The confidence is low to medium.
- The split and the kept item of 4. have the same count but not the same code, and the revision of the split served another item too.
- The prices are flat in the context's size; a price that rises past a context size would raise the surcharge of the larger builds.
- The main agent's quality in a long context is seen only through reviews, escalations and denials (6.), and the loss of a fresh session not at all (5.).

## Sources

Run records of the builds: 6d4e899c-cf27-5223-9bb3-50673369858d, a8e42f02-e72a-5d2f-bf82-c7d46b786da8, 27bbb61a-655a-56c6-898c-c6cb933d6984, 8d4c78f3-81c3-588e-8c2f-151dfce0f114, d04dddf6-4739-599b-8011-0d3bd735bcdc, a5bca627-3d3d-5ece-ba5d-00bb82f52338, 6d415887-8b68-5f2f-9aaa-579538f78919, 225f7205-c221-507b-b5ef-6be64637a09e, 57d038b2-5d7b-5e7d-9d93-136bed43dec7, b06f3110-311e-566f-898f-90bfa617ee03.

Spec tasks: 89cc8146-90ce-54f3-87f5-edd736476fe5, 406a603d-4e23-5cfc-81cc-92725d694816, bab3e6e2-bd18-5443-8b78-99835bc8d541, e814e093-314d-5298-95e2-69b207678a82, 22c7709d-44a5-5e71-8555-3e0db4727b04, 09d0982f-10a4-565a-b3f5-fc959b925a6c, 7e5cb951-cfa9-585c-89b8-74b49809532f, 2bb68b07-b528-52bc-85a2-494f57d765ee, cc9dc06c-7fc2-585d-889a-a6a33e134842.

Transcripts: the project's sessions, read locally, not committed.
