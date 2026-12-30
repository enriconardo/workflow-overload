# Task journal

branch: fix/hooks/grep-above-root
tier: S
command: task
phase: close/write
base: b54c5ca
started: 2026-12-30T08:44:32Z
verify_red_streak: 0

## Intent

### Intent

Problem: `guard.sh` keeps `step-test-author` from reading the source its chunk changes (ADR 0003), but a Grep with `output_mode: content` whose `path` is a folder above the root (`..`, or the root's absolute parent) passes: the `commonpath` check lets through every folder that is not inside the root, those that contain it included.

Goal: such a Grep is denied as one of the root is. Still allowed: a folder outside the root that does not contain it, a `glob` that leaves the source out, `files_with_matches` and `count`.

Constraints: a test in `tests/scripts.test.sh` that fails without the change comes first. The guard still fails open on what it cannot read.

Decisions of the human ("confermo, tier S e rimuovi entrambe le voci"):
- tier S;
- both backlog items below are removed: the first because this task fixes it, the second without implementing it. Measured on a repository of 100000 files, `git ls-tree` takes about 14 ms on the whole tree and 2 ms with pathspecs, and with pathspecs a chunk path outside the repository makes it fail and list nothing, which would drop the protection in silence.

Backlog items, as `.workflow/backlog.md` writes them:

- **`guard.sh`: a content Grep of a folder above the root.** A Grep whose `path` is `..` or the root's absolute parent passes the `commonpath` check, though the folder holds protected files. Source: final review of `feature/hooks/test-author-read-guard` (code-reviewer).

- **`guard.sh`: `git ls-tree` over the whole repository.** Every test-author call runs `git ls-tree -r HEAD` on the whole tree; the chunk's paths as pathspecs would keep it cheap in a large repository. Source: final review of `feature/hooks/test-author-read-guard` (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

- fixed: the new test did not cover `count` above the root (code-reviewer, reproduced).
- dropped: `glob_hits` matches a glob with a slash below the searched folder, ripgrep from its working directory: `path: src`, `glob: src/*.py` passes (code-reviewer, reproduced on purpose; the real Grep tool not probed).
- dropped: `glob_hits` reads several patterns in one glob (`*.py,*.md`) as one literal pattern, and the Grep passes (code-reviewer, reproduced on purpose; the real Grep tool not probed).

## Log

- 2026-12-30T08:44:32Z opened on b54c5ca of main
- 2026-12-30T08:48:36Z close-review-6bf439edfb56: .git/overload/kept/fix/hooks/grep-above-root/close-review-6bf439edfb56.md
- 2026-12-30T08:48:36Z final review round 1 on 6bf439edfb567776e0abfc337a82d678caa04a7e: 0 blocking
- 2026-12-30T08:50:10Z small fixes: d7f4129
- 2026-12-30T08:52:15Z checkpoint: go, "via al merge e aggiungi la voce sui glob"
