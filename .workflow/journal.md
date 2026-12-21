# Task journal

branch: feature/agents/l-of-ten-chunks
tier: S
command: task
phase: close/write
base: 78c8488
started: 2026-12-21T11:30:41Z
verify_red_streak: 0

## Intent

### Intent

Problem: `spec-splitter` holds an L to about 5 chunks; the study docs/studies/2026-12-21-l-chunk-threshold.md found no rise in cost per chunk up to 10, no compaction, a split costing about $6–7 and two checkpoints, and the human already going on with one spec up to 10 chunks. The triage's files alarm (about 15 files) is already below what a 5-chunk L touches.

Goal: raise the threshold of an L to about 10 chunks in `plugins/overload/agents/spec-splitter.md` and the README's *Size*; keep "saying so when the count is near the threshold"; restate the triage's alarm in `plugins/overload/skills/task/phases/brainstorm.md` and the README to about 30 files.

Decisions of the human: tier S; "circa 30 file" for the alarm; "niente release per ora" (no version bump).

Backlog item worked (.workflow/backlog.md):
- **An L of about 10 chunks.** `spec-splitter` holds an L to about 5 chunks; the study found no rise in the cost per chunk up to 10, no compaction, a split costing about $6 to $7 and two checkpoints, and the human already going on with one spec up to 10. Raise the threshold to about 10 in `agents/spec-splitter.md` and the README's *Size* and checkpoint, keeping "near the threshold" (the size step's count moves by up to 2 at the split), and restate the triage's alarm of about 15 files in `skills/task/phases/brainstorm.md`, already below what a 5-chunk L touches. Source: docs/studies/2026-12-21-l-chunk-threshold.md.

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-21T11:30:41Z opened on 78c8488 of main
- 2026-12-21T11:42:27Z close-review-436c5fb: .git/overload/kept/feature/agents/l-of-ten-chunks/close-review-436c5fb.md
- 2026-12-21T11:42:27Z final review round 1 on 436c5fb: 0 blocking
- 2026-12-21T11:47:36Z human at checkpoint: "sistemalo qui, poi merge" (fix the 'seven chunks' label here, then merge)
- 2026-12-21T11:58:00Z close-review-d456cd4: .git/overload/kept/feature/agents/l-of-ten-chunks/close-review-d456cd4.md
- 2026-12-21T11:58:00Z final review round 2 on d456cd4: 0 blocking
