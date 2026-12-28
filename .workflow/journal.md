# Task journal

branch: fix/scripts/submodule-diffs-and-digits
tier: S
command: task
phase: close/write
base: 066adea
started: 2026-12-28T14:29:45Z
verify_red_streak: 0

## Intent

Problem: two defects of the scripts let a wrong state through or crash.

1. The `git diff` calls that compare two trees lack `--ignore-submodules=none`: with `diff.ignoreSubmodules = all` in git's config a moved submodule is not listed. In verify.sh a `check` that moves one is green instead of red; in lib.sh, `docs_only` and `acceptance_without_fixes` take the task for docs only or without fixes, which skips the final review (and check_integrate for docs only); in commit.sh the refusal of a tree a hook changed lists no file.
2. spec.py tests numbers with `isdigit()`, true for digits `int()` refuses (`²`): a `ValueError` traceback instead of a refusal, in `opens`, an item's `item:`, `depends on` and `--started`.

Goal: all four diffs see a moved submodule whatever git's config; all four number checks refuse what is not an ASCII number, as `sources` does already, through one check. Tests that fail without each fix.

Decisions of the owner ("confermo, procedi con il task S"):
- tier S; both fixes extended to every site above, beyond what the backlog names;
- the backlog item on integrate.sh's raw journal path is removed: not a defect, since in_project moves to the repository's root, where `<rev>:./<path>` resolves;
- out of scope: the multi-line OVERLOAD_CHECK (its behavior is to be decided) and guard.sh's items.

Backlog items the task works or removes, as the file writes them:

- **`integrate.sh` reads a spec from its raw journal path.** `integrate.sh:80` runs `git cat-file -e "refs/heads/$main:$spec"` with the journal's `spec` as written: a `./`-prefixed path is read relative to the current directory and works only from the repository's root. Strip the leading `./`, as `branch.sh` does. Source: final review of `feature/scripts/spec-chunk-count` (code-reviewer).

- **`spec.py opens` crashes on a Unicode digit.** Its number check uses `isdigit()`, which accepts digits that `int()` refuses: `spec.py opens <plan> ²` ends in a `ValueError` traceback instead of a refusal. `isascii() and isdigit()`, as the `sources` command does. Source: step review of chunk 1 of `feature/hooks/test-author-read-guard`.

- **`verify.sh`: a `check` that moves a submodule can pass as green.** The `git diff` that lists the files `check` changed has no `--ignore-submodules=none`: with `diff.ignoreSubmodules = all` in git's config the list is empty though the tree differs, and the verify is green instead of red. Read in the code, not run. To add the flag, as in `only_workflow_files`, with a test whose `check` moves a submodule. Source: final review of `fix/scripts/verify-clock` (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

- The remaining comparisons without --ignore-submodules=none: git diff in commit.sh:75, :93 and branch.sh:230; git status --porcelain in commit.sh:50, branch.sh:120, integrate.sh:45, sync.sh:43, restart.sh:127. Read, not run. To check too: submodule.<name>.ignore = all with work_tree_hash's git add -A. Source: main agent and code-reviewer.

## Log

- 2026-12-28T14:29:45Z opened on 066adea of main
- 2026-12-28T14:30:40Z found: the same git diff without --ignore-submodules=none in commit.sh:75 and :93 (the phase after a commit) and branch.sh:230 (a spec's expiry), out of the confirmed scope: backlog candidate
- 2026-12-28T14:33:59Z close-review-75c947a11ffa: .git/overload/kept/fix/scripts/submodule-diffs-and-digits/close-review-75c947a11ffa.md
- 2026-12-28T14:33:59Z final review round 1 on 75c947a11ffa: 0 blocking
- 2026-12-28T14:39:19Z checkpoint: go to merge and amend the merge's subject, keep the backlog candidate: "sì, procedi con il merge e aggiungi la voce al backlog"
