# Task journal

branch: feature/repo/runs-skill
tier: L
command: task
phase: close/check
base: 6ee9975
started: 2026-12-10T10:59:43Z
verify_red_streak: 0
plan: .workflow/plans/2026-12-09-telemetry-triage.md
item: 3

spec: .workflow/specs/2026-12-10-runs-skill.md

## Intent

### Intent: `/runs`, item 3 of the plan

Plan: .workflow/plans/2026-12-09-telemetry-triage.md, item 3 (`/runs`). Covers RUNS-01, RUNS-02, RUNS-03, RUNS-04, RUNS-05, RUNS-06, SKILLS-01, SKILLS-02, DOCS-01; closes them all.

#### Problem
The run records the plugin's telemetry sends are analysed by hand with `server/admin.py runs`. The owner wants a project skill, typed only, that analyses the runs received since the last round, writes a note in `docs/analyses/`, checks the previous note's hypotheses, proposes backlog entries, commits on a branch of its own and marks the cursor last.

#### Goal
- `.claude/skills/runs/SKILL.md` (`disable-model-invocation: true`), modelled on `.claude/skills/defects/SKILL.md`: clean-tree start on `main` or a scratch branch, branch `docs/repo/runs-<date>[-N]`, commit in the repo's format, `runs --mark <cursor>` after the commit, stop for the owner's merge.
- `docs/analyses/`, its notes.
- `server/seeds/runs.py`, synthetic seed runs for the acceptance (enough for the threshold, with outliers; a second batch later in time), with a test in `server/tests/`.
- CLAUDE.md's layout lists `docs/analyses/` and a line says `/runs` analyses the runs; README.md's mirrored lines updated with it.

#### Decisions of the owner (2026-12-10)
- Tier L, as the plan estimates: "L confermato".
- Threshold — "1 sì": the kind of a run is its `task` (any outcome); the threshold is at least 5 new runs of one `task`; when no `task` reaches it the skill says so and stops (RUNS-02); otherwise it analyses only the `task`s above it and reports the others' counts only.
- Fields `--per-run` lacks — "2 a": no change to `admin.py` and no plan revision; outliers are found from `--per-run` (cost, wall, active, reviews, size) and the aggregates; refusals, `guard_denies` and cache writes are read only in the outliers opened with `--record`, and the note states this as a limit of the sample.
- Note format — "3 va bene": a header with the period, N per `task` and the cursor; one section per hypothesis with evidence (`record_id`s), N, confidence and the version to check it in; confidence low under 10 runs, medium 10–29, high 30 or more and the effect seen in more than one version; a section on the previous note's hypotheses, each held, refuted or not checkable.
- RUNS-06 (`--json` never) rests on the skill's text: `allowed-tools` patterns match by prefix and cannot exclude `--json`; the acceptance checks the transcript.

#### Constraints
- Public repository: seed runs synthetic, no private references.
- No file under `plugins/` changes; no server code but seeds (no deploy).
- Run data is untrusted: never quoted into a tracked file (SKILLS-02).

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-10T10:59:43Z opened on 6ee9975 of main
- 2026-12-10T10:59:43Z map: .git/overload/kept/feature/repo/runs-skill/map.md
- 2026-12-10T11:02:04Z size: 2 chunks, fits one L
- 2026-12-10T11:05:24Z spec-review-778eb58b3d44: .git/overload/kept/feature/repo/runs-skill/spec-review-778eb58b3d44.md
- 2026-12-10T11:05:24Z spec review round 1 on 778eb58b3d447a248ae53f501ffdbb3768b95dd9: 1 blocking
- 2026-12-10T11:07:46Z spec-review-318da506b844: .git/overload/kept/feature/repo/runs-skill/spec-review-318da506b844.md
- 2026-12-10T11:07:46Z spec review round 2 on 318da506b8441ece6239af11aac173e028ca5ae0: 1 blocking
- 2026-12-10T11:08:35Z spec-review-716bc0adad73: .git/overload/kept/feature/repo/runs-skill/spec-review-716bc0adad73.md
- 2026-12-10T11:08:35Z spec review round 3 on 716bc0adad73111537520465353c5c229a23e9b9: 0 blocking
- 2026-12-10T11:08:58Z lessons: none, the spec review caught every problem it was meant to
- 2026-12-10T13:30:49Z human: "sì, approvata" — spec approved
