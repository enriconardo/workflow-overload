# Task journal

branch: feature/hooks/test-author-read-guard
tier: L
command: task
phase: close/write
base: 7757177
started: 2026-12-22T12:44:17Z
verify_red_streak: 0

spec: .workflow/specs/2026-12-22-test-author-read-guard.md

## Intent

### Intent

Backlog item (.workflow/backlog.md):
- **A guard on step-test-author's reads of the source under change, then Sonnet.** The agent's rule is "Never the source the chunk changes", and nothing mechanical enforces it: in the probe, 1 of Sonnet's 4 runs read six source files, and 0 of Opus's 4. With a guard on those reads, try the agent on Sonnet (a third of the cost, tests as good in the probe): a second probe with the implementer's stub step in place, 2 or 3 runs per model per chunk and Opus at effort `medium` as a third arm, or one release on Sonnet watched through the red-check rounds and the step reviews' test findings. Source: `docs/studies/2026-12-22-tests-passing-before-the-code.md`, recommendation 4, and `docs/probes/2026-12-22-test-author-sonnet.md`.

Problem: `overload:step-test-author` must never read the source the chunk changes; nothing mechanical enforces it.

Goal: a hook guard that refuses the test-author's reads of the current chunk's source files, then the agent moved to Sonnet, one release watched.

Decisions of the owner (2026-12-22): tier L; guard and Sonnet together in one spec ("L, guardia e Sonnet (effort high) insieme"); Sonnet at effort `high`; the model switch is the last chunk, and the release is watched through the red-check rounds and the step reviews' test findings (not a second probe). The owner accepted these proposals ("vanno bene le tue proposte"):
- protected files: the backticked paths of the current chunk's line that match neither `tests_glob` nor `integrate_tests_glob`, any `:lines` suffix dropped; files the chunk creates do not exist yet and need nothing; only the current chunk;
- Bash: refuse a command that names a protected path, except an append (`>>`) to it; a heuristic against an inadvertent read, not against evasion;
- on refusal: deny with the reason (source of the chunk: append the stub without reading it), so the agent goes on.
Not settled: whether refusals are counted in telemetry (the spec proposes).

Constraints: hooks silent without `.workflow/journal.md`; only bash, git, python3 stdlib; scripts find files from BASH_SOURCE; the guard applies to the test-author only (main agent and implementer read those files legitimately). Unknowns for a probe: whether PreToolUse input for a subagent's call carries `agent_type`/`agent_id`; whether a plugin agent's frontmatter `hooks:` is honored.

## Open findings

## Lesson candidates

## Backlog candidates

- guard.sh refuses any Bash command whose text holds the words of a commit, even inside a heredoc that writes a file (seen 2026-12-22 writing the spec with a python heredoc): its regex matches text, not a command word.
- branch.sh accepted a branch name outside the project's `<type>/<scope>/<description>` convention; renamed by hand (git branch -m, journal and kept folder moved). Workflow defect for the maintainer: branch.sh does not check the name against the rules, and a rename leaves the kept folder behind.

## Log

- 2026-12-22T12:44:17Z opened on 7757177 of main
- 2026-12-22T12:44:17Z map: .git/overload/kept/feature/hooks/test-author-read-guard/map.md
- 2026-12-22T12:47:08Z probe (spec task): Claude Code 2.1.332: subagent PreToolUse input carries agent_type 'probe:reader' (namespaced) and agent_id, absent on main agent calls; Read|Grep|Glob matcher fires for subagents; plugin agent frontmatter hooks: ignored; deny with reason reaches the subagent, which goes on; cwd is the project root
- 2026-12-22T12:49:10Z size: 4 chunks, fits one L
- 2026-12-22T12:53:49Z spec-review-b60fb90cb8da: .git/overload/kept/feature/hooks/test-author-read-guard/spec-review-b60fb90cb8da.md
- 2026-12-22T12:53:49Z spec review round 1 on b60fb90cb8daeb5e40009e69234c5f1aa92e367f: 2 blocking
- 2026-12-22T12:59:07Z spec-review-4e46074ae05d: .git/overload/kept/feature/hooks/test-author-read-guard/spec-review-4e46074ae05d.md
- 2026-12-22T12:59:07Z spec review round 2 on 4e46074ae05dcd3ca64ddf58f5a329817878ba61: 0 blocking
- 2026-12-22T14:22:20Z owner at the checkpoint: "approvo, guard_deny va bene, tieni entrambi i candidati"
- 2026-12-22T14:37:40Z close-review-2a98300: .git/overload/kept/feature/hooks/test-author-read-guard/close-review-2a98300.md
- 2026-12-22T14:37:40Z final review round 1 on 2a98300: 0 blocking
- 2026-12-22T14:59:38Z owner at the close checkpoint: "sì, sistema il piano e aggiungi la voce al backlog": spec back for the final review's suggestions 1-5 (Bash probe included); backlog candidate of the Sonnet watch kept
- 2026-12-22T15:00:48Z probe 2 (spec task): subagent Bash input carries agent_type/agent_id, absent on main; subagent effort is {level} of the agent's own effort or the session's; subagent session_id equals the main agent's; Read file_path reaches the hook absolute, Grep path as written (relative)
- 2026-12-22T15:03:42Z spec-review-742a02a45e8c: .git/overload/kept/feature/hooks/test-author-read-guard/spec-review-742a02a45e8c.md
- 2026-12-22T15:03:42Z spec review round 1 on 742a02a45e8c5b10da481266b2a924176c1c88bc: 2 blocking
- 2026-12-22T15:05:46Z spec-review-8b36566b950d: .git/overload/kept/feature/hooks/test-author-read-guard/spec-review-8b36566b950d.md
- 2026-12-22T15:05:46Z spec review round 2 on 8b36566b950dd49ae2979f9ec3912bfc8fd52b36: 1 blocking
- 2026-12-22T15:06:34Z spec-review-2d2f3758d638: .git/overload/kept/feature/hooks/test-author-read-guard/spec-review-2d2f3758d638.md
- 2026-12-22T15:06:34Z spec review round 3 on 2d2f3758d638d85626b99d564267602573dd0a4f: 0 blocking
- 2026-12-22T15:12:11Z owner at the checkpoint: "si" (corrected spec approved)
- 2026-12-22T15:24:15Z close-review-01d7f7d: .git/overload/kept/feature/hooks/test-author-read-guard/close-review-01d7f7d.md
- 2026-12-22T15:24:15Z final review round 2 on 01d7f7d: 0 blocking
