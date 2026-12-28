# Task journal

branch: feature/skill/backlog-candidate-filter
tier: S
command: task
phase: close/review
base: 8d2d9b6
started: 2026-12-28T15:20:14Z
verify_red_streak: 0

## Intent

Problem: every non-blocking finding of the final review becomes a backlog candidate, so the human sorts at each checkpoint cases nobody has met; on 2026-12-28 the owner pruned fourteen of them (33e41ef).

Goal: filter the backlog candidates before the checkpoint. The owner's request: "un difetto è candidato solo se è successo davvero o se fa perdere lavoro, dati o soldi; quelli piccoli sulle righe toccate dal task si correggono subito, in un solo giro; gli altri si scartano, una riga ciascuno al checkpoint; il revisore dice per ogni rilievo se è successo, riprodotto o solo letto; funzionalità e studi li decide l'umano".

Decisions the owner confirmed ("procedi"), tier S:
1. "Happened" means in real use or during the task, not provoked on purpose by the reviewer: a defect reproduced but without a loss is dropped.
2. A loss of work, data or money that was only read in the code stays a candidate, its label in sight.
3. A security defect already there, with a plausible vector, counts as a loss.
4. One round: the small fixes go in one commit, then verify, with no new review for them, and are listed at the checkpoint. When a blocking finding calls for a new round anyway, that round sees them; the new small findings of that round are dropped.
5. Small: one right fix, a few lines, no choice of behavior. A defect on the task's lines that is not small follows the general rule, candidate or dropped.
6. The filter holds for defects of every source, the main agent's included. A problem the human accepts with skip and a lesson that stays red are always candidates, already decided by the human. /defects and /runs are out of scope.
Features and studies all reach the human as candidates. The human can take back a dropped finding at the checkpoint. The filter is stated in one place, shared/close.md; the reviewer labels its findings.

Constraints: instructions and docs only, no script; phases and agents imperative, short, one place per rule; the README describes the new behavior.

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-28T15:20:14Z opened on 8d2d9b6 of main
- 2026-12-28T15:24:40Z close-review-5f9e23bc13cb: .git/overload/kept/feature/skill/backlog-candidate-filter/close-review-5f9e23bc13cb.md
- 2026-12-28T15:24:40Z final review round 1 on 5f9e23bc13cb953a5f08428f88a6439090883945: 0 blocking
