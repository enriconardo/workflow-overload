# Task journal

branch: docs/repo/readme-layout
tier: S
command: task
phase: close/write
base: 2de0434
started: 2026-12-21T13:20:14Z
verify_red_streak: 0

## Intent

Problem: the README's *Layout* lags CLAUDE.md's: it lacks `server/tests/`, `docs/adr/` and `docs/studies/`, all present in the repository.

Goal: the README's *Layout* lists the same entries as CLAUDE.md's, with the same text and order: `  tests/  its tests` under `server/`, `docs/adr/  decision records, one per lasting decision` after `docs/`, `docs/studies/  the studies of the backlog, one per study` after `docs/analyses/`.

Constraints: docs only; nothing else in the README changes. The human confirmed tier S.

Backlog item worked (.workflow/backlog.md):
- **The README's *Layout* follows CLAUDE.md's.** It lacks `docs/studies/`, `docs/adr/` and `server/tests/`. Source: final review of the study of the threshold of an L's chunks (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-21T13:20:14Z opened on 2de0434 of main
- 2026-12-21T13:31:11Z close-review-010eb7fb149e: .git/overload/kept/docs/repo/readme-layout/close-review-010eb7fb149e.md
- 2026-12-21T13:31:11Z final review round 1 on 010eb7fb149e: 0 blocking
- 2026-12-21T13:38:01Z human at checkpoint: "sì, procedi col merge"
