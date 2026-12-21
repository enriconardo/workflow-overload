# Task journal

branch: feature/scripts/spec-chunk-count
tier: L
command: task
phase: close/check
base: bca71d3
started: 2026-12-21T13:55:53Z
verify_red_streak: 0

spec: .workflow/specs/2026-12-21-spec-chunk-count.md

## Intent

### Intent

Backlog item (.workflow/backlog.md), as written:
- **A spec task's record holds its spec's chunk count.** The run record of a spec task has no `size`, so a spec's cost cannot be tied to its size, nor a spec task to its build: the study of the threshold of an L's chunks bracketed it from transcripts. The splitter's count at the size step and at the split, in the record, would. Source: docs/studies/2026-12-21-l-chunk-threshold.md, *Limits*.

Problem: a spec task's record does carry `size` (integrate.sh emits it for every task), but its `chunks` counts the spec's done chunks, always 0 for a spec task; the size step's count is free text in the journal that nothing reads; the split logs no count. The record holds no link between a spec task and its build.

Goal: a spec task's record holds the splitter's count at the size step and at the split, and a spec task's record and its build's record can be tied together.

Decisions of the human (2026-12-21):
- Shape (option proposed and accepted, "ok"): in a spec task's record `size.chunks` is the number of chunks written in the spec's *Chunks* at the merge (the split's count), instead of the done ones; a new optional field `counted_chunks: INT`, from the last `size: <k> chunks` journal line, through an event `journal.sh log` emits; a "cannot count" leaves no number.
- Link: "usiamo un identificativo comune" — a common identifier of the spec in the spec task's record and its build's record (not the spec's name, which is the project's).
- Release: "nessuna release per ora, la farò più avanti accorpando anche altre modifiche" — no version bump, no new fixtures folder in this task.
- Tier: L.

Constraints: scripts bash/git/python3 stdlib; server/schema.py accepts every release's fixtures for good; script changes start with a test in tests/scripts.test.sh, server changes with one in server/tests/; the server must accept the new fields before a client sends them.

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-21T13:55:53Z opened on bca71d3 of main
- 2026-12-21T13:55:53Z map: .git/overload/kept/feature/scripts/spec-chunk-count/map.md
- 2026-12-21T13:57:35Z size: 3 chunks, fits one L
- 2026-12-21T14:00:15Z spec-review-90727527ee0f: .git/overload/kept/feature/scripts/spec-chunk-count/spec-review-90727527ee0f.md
- 2026-12-21T14:00:15Z spec review round 1 on 90727527ee0fa457a72fad317f9a390c135eebab: 3 blocking
- 2026-12-21T14:00:36Z spec-review-90727527ee0f: .git/overload/kept/feature/scripts/spec-chunk-count/spec-review-90727527ee0f.md
- 2026-12-21T14:03:33Z spec-review-f0072f776ce8: .git/overload/kept/feature/scripts/spec-chunk-count/spec-review-f0072f776ce8.md
- 2026-12-21T14:03:34Z spec review round 2 on f0072f776ce8a55001e4287823e02c0d4bb200e5: 1 blocking
- 2026-12-21T14:05:20Z spec-review-6f74a6967744: .git/overload/kept/feature/scripts/spec-chunk-count/spec-review-6f74a6967744.md
- 2026-12-21T14:05:20Z spec review round 3 on 6f74a6967744a7137ad4f67a17ea1516dcf8faae: 0 blocking
- 2026-12-21T15:51:05Z human: "approvo, ADR accepted, entrambi i candidati nel backlog"
