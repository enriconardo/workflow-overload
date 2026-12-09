# Task journal

branch: feature/server/runs-cursor
tier: L
command: task
phase: close/check
base: 5d94e8b
started: 2026-12-09T10:11:55Z
verify_red_streak: 0
plan: .workflow/plans/2026-12-09-telemetry-triage.md
item: 1

spec: .workflow/specs/2026-12-09-runs-cursor.md

## Intent

### Intent: item 1 of .workflow/plans/2026-12-09-telemetry-triage.md

Plan: .workflow/plans/2026-12-09-telemetry-triage.md, item 1, "Cursor, per-run views and guards in the admin client".
Covers and closes ADMIN-01, ADMIN-02, ADMIN-03, ADMIN-04, ADMIN-05, ADMIN-06, ADMIN-07, ADMIN-08.

Problem: `server/admin.py runs` has no memory of what was already analysed, no per-run view, no single record; its state is shared by every server it talks to; it prints the runs' free names outside any marker; nothing stops a plain call to `purge` or `block`. The `/defects` and `/runs` skills (items 2 and 3) need these.

Goal: the plan's ADMIN-01..08: `runs --new` / `--mark <cursor>` (cursor per server in `runs-cursor.json`), `--per-run`, `--record <record_id>` inside nonce markers, terminal check on `purge` and `block`, state in a host:port subfolder for a non-default `OVERLOAD_ADMIN_URL`, strict pattern for names printed outside markers.

Constraints: only `server/admin.py` changes (no other server code, no deploy, nothing under `plugins/`); tests first, in their own commit, in `server/tests/test_admin.py`; python3 standard library only; `runs --since` becomes optional where `--new`, `--mark` or `--record` stand for it; existing tests of `purge` and `block` patch the terminal check (ADR 0001).

Decisions of the human (2026-12-09), on the plan's open points and on what the map found:
- `block` also requires `--yes`, as `purge` does ("Sì, anche --yes"): there is no `unblock` command.
- `--per-run` prints review rounds per review (e.g. `step:2,final:1`), not as a total ("Per review"); review names go through ADMIN-08's pattern.
- `tokens_error`, printed outside markers in the aggregates, goes through ADMIN-08's pattern too ("Sì, stesso pattern"), an extension of ADMIN-08.
- Tier L confirmed.

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-09T10:11:55Z opened on 5d94e8b of main
- 2026-12-09T10:11:55Z map: .git/overload/kept/feature/server/runs-cursor/map.md
- 2026-12-09T10:11:57Z human: block also takes --yes ("Sì, anche --yes"); --per-run prints review rounds per review ("Per review"); tokens_error goes through ADMIN-08's pattern ("Sì, stesso pattern"); tier L confirmed
- 2026-12-09T10:14:19Z size: 2 chunks, fits one L
- 2026-12-09T10:17:54Z spec-review-76f4c939a692: .git/overload/kept/feature/server/runs-cursor/spec-review-76f4c939a692.md
- 2026-12-09T10:17:54Z spec review round 1 on 76f4c939a692a07c6d48810305d3d17881d3f8af: 1 blocking
- 2026-12-09T10:18:30Z revision: item 3's acceptance must load later seed runs with a later received_at than the marked cursor (spec review round 1)
- 2026-12-09T10:19:54Z spec-review-3baf1475db4a: .git/overload/kept/feature/server/runs-cursor/spec-review-3baf1475db4a.md
- 2026-12-09T10:19:54Z spec review round 2 on 3baf1475db4a9f0939356de6b1adb34e76ef63ed: 0 blocking
- 2026-12-09T10:20:50Z split: 3 chunks, all test-first, fits one L
- 2026-12-09T10:20:56Z lessons: none, the spec review caught what it found
- 2026-12-09T10:22:18Z human: "vai avanti" — spec approved
