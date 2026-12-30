# Task journal

branch: feature/server/runs-per-task
tier: S
command: task
phase: close/write
base: fff870b
started: 2026-12-30T10:47:58Z
verify_red_streak: 0

## Intent

Problem: `/runs` reads runs one record per session. A task worked on in several sessions sends several records, so the medians per `task` come out too low; a spec's size and cost cannot be set beside its build's; the runs of `task` `item` mix specs and builds, so the median falls among the specs and almost every build is an outlier.

Goal: three backlog items, solved together in `server/admin.py`, `server/tests/test_admin.py` and `.claude/skills/runs/SKILL.md`.

Decisions, confirmed by the owner ("confermo"):
- `runs --per-run` gains the columns `task_id`, `resumed`, `spec_id`, `counted_chunks`.
- A new view `runs --per-task`, with `--since` or `--new`: one line per `task_id`, its sessions' costs, times and review rounds summed. `/runs` takes its medians from it, with no sums by hand.
- `/runs` divides the `item` runs in three kinds by their reviews: `item/build` with a `step` review, otherwise `item/spec` with a `spec` review, otherwise `item`. The threshold of 5 holds for each kind.
- `task_id` and `spec_id` print as their first 8 characters; `record_id` stays whole, since `--record` needs it.
- Known limit: a task whose sessions fall in two rounds is summed by `--new --per-task` over the new ones only; the round's note says so.

Constraints: no change to the server, the schema or the installed plugin. Python 3 standard library only. Names from records print outside markers only when plain (`?` otherwise). A change to `server/` starts with a failing test in `server/tests/`.

Backlog items worked, as the file writes them:

- **`admin.py runs --per-run`: the sessions of one task together.** A task worked on in several sessions seems to send one record per session: the merged one carries the whole branch's size with only its own session's cost, the earlier ones stay `open`, and the medians per `task` come out too low. The records hold a `task_id` and `resumed`, which the table does not print: a column for each, or one line per `task_id` with the costs and times summed, would confirm the pairs and show a task's full cost. Source: runs 57d038b2-5d7b-5e7d-9d93-136bed43dec7, a5bca627-3d3d-5ece-ba5d-00bb82f52338, 225f7205-c221-507b-b5ef-6be64637a09e, d04dddf6-4739-599b-8011-0d3bd735bcdc, 8891b1c9-a4e1-5f6f-9e98-6e683311bf9d (/runs, docs/analyses/2026-12-18.md).
- **`/runs`: separate medians for an item's spec and its build.** A run of `task` `item` is either the item's spec ($3.52 to $8.93) or its build ($12.05 to $32.82), so the median falls among the specs and almost every build is an outlier. Step 5 of `.claude/skills/runs/SKILL.md` could take an item's medians apart by its reviews, `spec` or `step`, or the record could say which command opened the run. Source: runs b06f3110-311e-566f-898f-90bfa617ee03, d04dddf6-4739-599b-8011-0d3bd735bcdc, 225f7205-c221-507b-b5ef-6be64637a09e, 6d415887-8b68-5f2f-9aaa-579538f78919, 27bbb61a-655a-56c6-898c-c6cb933d6984, a8e42f02-e72a-5d2f-bf82-c7d46b786da8, 6d4e899c-cf27-5223-9bb3-50673369858d (/runs, docs/analyses/2026-12-18.md).
- **`admin.py runs --per-run`: a spec task beside its build.** The run records are to carry `counted_chunks` and `spec_id` (`.workflow/specs/2026-12-21-spec-chunk-count.md`), which `--per-run` does not print: a column for each, or a view that groups by `spec_id` the spec task's runs and its build's with their costs summed, would set a spec's size beside its cost and its build's without reading records one by one. Source: checkpoint of `feature/scripts/spec-chunk-count`.

## Open findings

## Lesson candidates

## Backlog candidates

- dropped: telemetry.py run_fields, `resumed` is false for a task taken up after /clear or in a fresh session, though the README says "whether the session resumed a task" (code-reviewer; reproduced, no loss).
- fixed: a plan's line showed its dropped spec's spec_id and counted; two missing tests (code-reviewer; 410e91d).

## Log

- 2026-12-30T10:47:58Z opened on fff870b of main
- 2026-12-30T10:55:15Z close-review-5d2b168ee7e9: .git/overload/kept/feature/server/runs-per-task/close-review-5d2b168ee7e9.md
- 2026-12-30T10:55:15Z final review round 1 on 5d2b168ee7e992156cf29799d138b35e17f41917: 1 blocking
- 2026-12-30T10:58:28Z small fixes: 410e91d
- 2026-12-30T10:59:22Z close-review-410e91dc5cfd: .git/overload/kept/feature/server/runs-per-task/close-review-410e91dc5cfd.md
- 2026-12-30T10:59:22Z final review round 2 on 410e91dc5cfd52546c3ee32e07fb1be687afcfe8: 0 blocking
- 2026-12-30T11:11:04Z checkpoint: go, "procedi con il merge"; no lessons, no backlog items
