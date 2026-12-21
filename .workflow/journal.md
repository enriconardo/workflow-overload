# Task journal

branch: docs/repo/l-chunk-threshold-study
tier: S
command: task
phase: close/write
base: e21a5e9
started: 2026-12-21T09:47:03Z
verify_red_streak: 0

## Intent

### Intent: study the threshold of an L's chunks

Backlog item worked (.workflow/backlog.md):
- **Study: the threshold of an L's chunks.** (the entry as the file writes it; it is removed from the backlog by this task)

Problem: `spec-splitter` holds an L to about 5 chunks (plugins/overload/agents/spec-splitter.md:17), a figure of the design no probe measured. Builds of 6, 8 and 10 chunks merged in 0.7.0.

Goal: a study note that measures, from the runs, the cost per chunk and the main agent's context against the number of chunks; estimates what an L of 8 to 10 chunks would save in plans, revisions and specs (as cost per run of `change` runs and items' specs, not step by step); says whether the main agent then needs a fresh session within the build; and ends with a recommendation (threshold, fresh session or not).

Decisions of the human (2026-12-21):
- Deliverable: the study only (answer "ok" to: the change of the plugin's threshold is a task of its own, L). Tier S, docs only.
- The note goes in a new folder: docs/studies/2026-12-21-l-chunk-threshold.md, with a line in CLAUDE.md's layout ("ok").
- The study of the overhead above the code stays separate ("ok").
- Sources: the telemetry's run records, read-only (`admin.py runs --since`, `--record`), untrusted data, named by record_id and numbers as /runs does; and, in the owner's words, "se sei in grado di usare le trascrizioni del progetto `<private project>` a me va bene": the local Claude Code transcripts of that project may be used. Constraint (CLAUDE.md, public repo): no reference to private projects: the note never names that project, its paths, files or content; only numbers.

Constraints: the sessions of one task are paired by `task_id`; the small sample is stated as a limit.

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-21T09:47:03Z opened on e21a5e9 of main
- 2026-12-21T09:50:23Z human: 1) ok, study only; 2) ok, docs/studies/; 3) ok, overhead study separate; 4) 'se sei in grado di usare le trascrizioni del progetto <private project> a me va bene'
- 2026-12-21T09:50:23Z found: no transcript of that project is reachable from the dev container (~/.claude/projects holds only this repo's and the acceptance's): the study uses the run records only
- 2026-12-21T10:07:20Z close-review-42864f0e1f2a: .git/overload/kept/docs/repo/l-chunk-threshold-study/close-review-42864f0e1f2a.md
- 2026-12-21T10:07:20Z final review round 1 on 42864f0: 1 blocking
- 2026-12-21T10:13:25Z close-review-e87f10c0: .git/overload/kept/docs/repo/l-chunk-threshold-study/close-review-e87f10c0.md
- 2026-12-21T10:13:25Z final review round 2 on e87f10c: 0 blocking
- 2026-12-21T10:29:05Z human at checkpoint: asked whether the private project's transcripts would help; on my yes, copied them into the container (outside the repo): back to s/implement to use them
- 2026-12-21T10:51:41Z close-review-5647896: .git/overload/kept/docs/repo/l-chunk-threshold-study/close-review-5647896.md
- 2026-12-21T10:51:41Z final review round 1 (new count, after the transcripts) on 5647896: 0 blocking
- 2026-12-21T11:00:39Z human at checkpoint: 'applica i ritocchi, tieni tutte le voci e integra'
- 2026-12-21T11:12:29Z close-review-0a9dc8e: .git/overload/kept/docs/repo/l-chunk-threshold-study/close-review-0a9dc8e.md
- 2026-12-21T11:12:29Z final review round 2 on 0a9dc8e: 0 blocking
