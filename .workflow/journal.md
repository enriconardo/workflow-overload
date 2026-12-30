# Task journal

branch: feature/skill/build-plan-revisions
tier: L
command: task
phase: close/check
base: 7135f6b
started: 2026-12-30T15:26:59Z
verify_red_streak: 0

spec: .workflow/specs/2026-12-30-build-plan-revisions.md

## Intent

### Intent: a build writes its plan revisions into the plan

Problem: what an item of a plan finds for the other items becomes a line of its spec's *Plan revisions* or a `revision:` line of the journal's log. The human sees it at the item's checkpoint, and must then open a task of its own, `/overload:task <plan> <the change>`, to write it in the plan: 13 of the 18 changes of a plan studied, $25.33, 13 sessions and 22 interruptions.

Goal: before its checkpoint, the task that ends an item writes those revisions into the plan, runs the plan reviewer on their diff, and puts them, with any question the reviewer raises, in its one checkpoint message. On the human's go it commits them on their own, in the same merge.

Tier: L, confirmed by the human.

Decisions, proposed by the main agent and confirmed by the human ("confermo L e i quattro consigli, procedi con la spec"):

1. It holds for an S item too, not only for a build: same close (`shared/close.md`), same check of `integrate.sh`.
2. Reach: such a revision may add, change, split or remove items not ticked, and touch the requirements and decisions that depend on them. A task of its own stays when the revision removes an item that has an approved spec on main, when it touches an item open on another branch, or when the plan reviewer still has blocking objections at its third round. It also stays, as the backlog says, for a revision the human asks for or wants to discuss, and for an item split at its triage or its size.
3. At the checkpoint: a revision the human drops leaves the plan before the commit, and the build stays whole; a change of wording only is made and the task goes on; a change of substance gets another round of the plan review, and only the revision is shown again; one the human wants to discuss is taken out, and they get the command for the task of its own.
4. The revisions found while an L item's spec is written wait for its build, as today: changing the plan under an approved spec cost one build about $2.60 of review and correction at its opening.

Constraints: `integrate.sh` refuses today a task that changes another item of the plan. Ticked items never change. The project's rules: CLAUDE.md, docs/adr/. A change to a script starts with a test that fails without it.

Backlog item worked (`.workflow/backlog.md`), as written:

- **A build writes its plan revisions into the plan.** What an item finds for the others becomes a line of its spec's *Plan revisions*, and the human then opens a task to write it in the plan: 13 of the 18 changes of a plan studied, $25.33, 13 sessions and 22 interruptions, for revisions already seen at the item's checkpoint. To do: before its checkpoint the build writes them, runs the plan reviewer on their diff and puts them, with its questions, in its one message; on the human's go it commits them on their own, in the same merge. A task of its own stays for a revision the human asks for or wants to discuss, and for an item split at its triage or its size. To settle: `integrate.sh` refuses a build that changes another item; a revision the human drops must leave the build whole; another item may be open on a branch. Expected: about $0.70 a revision, a session and 1 to 2 interruptions. An L. Source: docs/studies/2026-12-30-planning-overhead.md, recommendation 1.

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-30T15:26:59Z opened on 7135f6b of main
- 2026-12-30T15:26:59Z map: .git/overload/kept/feature/skill/build-plan-revisions/map.md
- 2026-12-30T15:28:40Z size: 3 chunks, fits one L
- 2026-12-30T15:31:44Z spec-review-a6d6dd2b1f59: .git/overload/kept/feature/skill/build-plan-revisions/spec-review-a6d6dd2b1f59.md
- 2026-12-30T15:31:46Z spec review round 1 on a6d6dd2b1f594dde5ad175e07f54924e917a4001: 1 blocking
- 2026-12-30T15:31:46Z spec review round 1: all nine objections accepted; gap 'a dropped spec takes its Plan revisions with it' rejected: the section stays in the dropped file, as today
- 2026-12-30T15:33:45Z spec-review-2e14cc4d4d29: .git/overload/kept/feature/skill/build-plan-revisions/spec-review-2e14cc4d4d29.md
- 2026-12-30T15:33:45Z spec review round 2 on 2e14cc4d4d2997ea7c24916518afa7f39e15a109: 0 blocking
- 2026-12-30T15:33:46Z spec review round 2: the five minor objections and both gaps accepted and fixed, no new round
- 2026-12-30T15:34:00Z split: 3 chunks, fits one L; lessons: none proposed
- 2026-12-30T15:40:09Z checkpoint: the human approves the spec as it is: 'approvo la spec, committa e procedi con il merge'; no lessons, no backlog items
