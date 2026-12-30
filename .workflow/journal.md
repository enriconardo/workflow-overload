# Task journal

branch: docs/repo/planning-overhead-study
tier: S
command: task
phase: close/write
base: ff192ce
started: 2026-12-30T14:24:38Z
verify_red_streak: 0

## Intent

Problem: before a build writes a line, a change goes through an exploration, a plan and its review, a spec, its size, its review and its split, and each plan or spec task has a close of its own. Each step answers a failure seen once; summed, they weigh on a personal project. Nobody has measured what each step catches against what it costs.

Goal: a study in `docs/studies/`, like the four before it, that says step by step what the steps above the code caught, what they cost, and where and at what price the same fault would have come out later; then recommends which to drop, merge, apply only past a size, or keep. No step is dropped without the evidence of what it caught.

Constraints:
- Docs only: the study and the backlog. No phase, agent or script changes in this task.
- The project the runs come from stays anonymous: numbers only, never its name, paths or content, in the study, the commits or the backlog.
- Transcripts are read locally and not committed.

Decisions of the human (2026-12-30, "ok tutto" to the proposals):
- Tier S.
- A saving is measured in dollars, active time and the human's interruptions (checkpoints and questions); where they conflict, interruptions come first, then dollars.
- Past data only, no new probes: where they do not settle a step, the study proposes the probe as work of its own.
- In scope: exploration, plan, plan revisions, spec, and the close of those tasks. Out of scope: the build, except the spec's faults that came out in it, and an S's ceremony, which has its own backlog entry.
- The study stops at recommendations: changes to the phases become backlog candidates the human picks at the checkpoint, and the entry worked here is closed.
- The human copies the other project's transcripts after 2026-12-21, so that 0.8.0 is covered too.

Backlog item worked:

- **Study: the overhead above the code, reduced soundly.** Before a build writes a line, a change goes through a plan and its review, a spec, its size, its review and its split: in this round the spec phases (`l/spec`, `l/spec-review`, `l/size`, `l/split`, `l/probe`, `l/checkpoint`) cost about $38 over 9 runs, about $4.30 a spec, the plan phases with plan-reviewer about $13, and the 9 `change` runs $26.49; `l/size` alone, with spec-reviewer and spec-splitter, $7.05. Each step answers a failure seen once; summed, they weigh on a personal project. To study, step by step: what it caught in the closed tasks (spec rounds' blocking objections, plan reviews' objections, sizes that changed the tier), what it costs, and what would catch it later and at what price; which steps could merge (the size measured within the spec review, the split at the build's opening) or apply only past a size; "soundly": no step dropped without the evidence of what it caught. The study of the threshold of an L's chunks (docs/studies/2026-12-21-l-chunk-threshold.md) measured a split's cost: about $6 to $7 and two checkpoints, mostly the session that counts the spec and writes the revision. Source: the aggregates of the runs of 2026-12-18 (/runs, docs/analyses/2026-12-18.md, and the owner's discussion of it).

## Open findings

## Lesson candidates

## Backlog candidates

- A build writes its plan revisions into the plan, reviewed before its checkpoint (feature; source: the study, recommendation 1)
- One split before the spec review, in place of the size step and the split (feature; source: the study, recommendation 2; closes the reviewer's false objection on the empty Chunks)
- Probe: the spec reviewer on Sonnet, against the known faults (study; source: the study, recommendation 4)
- dropped: line 56 of the study, one of A's specs counted at 3 chunks by the size step and 5 at the split (code-reviewer, round 2): the sentence speaks of the split's count; its only blocking objection was the empty Chunks, no real fault

## Log

- 2026-12-30T14:24:38Z opened on ff192ce of main
- 2026-12-30T14:40:43Z close-review-3b249d5f8a73: .git/overload/kept/docs/repo/planning-overhead-study/close-review-3b249d5f8a73.md
- 2026-12-30T14:40:43Z final review round 1 on 3b249d5: 2 blocking
- 2026-12-30T14:43:27Z close-review-5c8c3ab0bd85: .git/overload/kept/docs/repo/planning-overhead-study/close-review-5c8c3ab0bd85.md
- 2026-12-30T14:43:27Z final review round 2 on 5c8c3ab: 0 blocking
- 2026-12-30T14:43:27Z small fixes: 5c8c3ab (round 1's five suggestions, with its two blocking findings)
- 2026-12-30T15:19:38Z human at the checkpoint: "aggiungi tutte e tre le voci e procedi col merge": the three backlog candidates kept, the merge has the go, no push
