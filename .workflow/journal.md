# Task journal

branch: fix/scripts/submodule-status-and-stale-refs
tier: S
command: task
phase: close/write
base: 734be03
started: 2026-12-28T14:52:39Z
verify_red_streak: 0

## Intent

### Problem

Two bugs of the plugin's scripts, both items of `.workflow/backlog.md`.

1. The comparisons that miss a moved submodule. With `diff.ignoreSubmodules = all`, or `submodule.<name>.ignore = all` in git's config or `.gitmodules`, `git status --porcelain` and `git diff` show nothing for a moved submodule, while the tree verify records holds the move (reproduced with git 2.51.1 in a throwaway repository). `commit.sh` then refuses a verified change as "nothing to commit".
2. The refs of a branch deleted by hand pass to a new one of the same name: `branch.sh` clears neither `refs/overload/suite/<branch>` nor `refs/overload/base/<branch>`, and the kept files and green lists stay too.

### Goal

- The comparisons the backlog item names in `commit.sh`, `branch.sh`, `integrate.sh`, `sync.sh` and `restart.sh`, and `status.sh`'s dirty listing, see a moved submodule whatever git's config ignores.
- `branch.sh` clears what a deleted branch of the same name left (suite and base refs, `kept/<branch>`, the green lists), through one function in `lib.sh` that `integrate.sh` uses too, and says so in one line.

### Decisions of the human

"confermo, tier S con dirty e pulizia automatica":
- `--ignore-submodules=dirty`: a moved submodule counts; changes inside a submodule, not committed there, do not, since a commit of the project cannot record them. They no longer block opening, syncing, restarting or integrating a task.
- `branch.sh` clears the leftovers without asking, and prints a line that says it. The old branch's recorded suites are lost.

### Constraints

- Two commits, one per bug, each with tests in `tests/scripts.test.sh` that fail without the fix.
- The two backlog items are removed at the close.

### Backlog items

- **The other comparisons that miss a moved submodule.** (`.workflow/backlog.md`)
- **`branch.sh`: the refs of a branch deleted by hand pass to a new one of the same name.** (`.workflow/backlog.md`)

## Open findings

## Lesson candidates

## Backlog candidates

- the review's five suggestions: verified-integrate not cleared, branch.sh's refusal without the list, s-path.md and README wording, the generic "Cleared" line (code-reviewer)
- main moves a submodule, a task takes main in: git add -A may revert the move; not run (code-reviewer)
- restart.sh: a committed submodule move stays in the working tree unsaid (code-reviewer)
- telemetry/tasks/<branch> outlives a branch deleted by hand (code-reviewer, main agent)
- integrate.sh:278: the size's numstat misses a hidden submodule move (code-reviewer)

## Log

- 2026-12-28T14:52:39Z opened on 734be03 of main
- 2026-12-28T15:01:07Z close-review-df37e00: .git/overload/kept/fix/scripts/submodule-status-and-stale-refs/close-review-df37e00.md
- 2026-12-28T15:01:07Z final review round 1 on df37e00: 0 blocking
- 2026-12-28T15:04:20Z checkpoint: go, "sì, procedi così, backlog a 26 voci e merge": fix the docs, keep one candidate (main moves a submodule), drop 14 items, merge
