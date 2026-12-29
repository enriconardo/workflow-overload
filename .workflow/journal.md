# Task journal

branch: fix/scripts/submodule-moved-by-main
tier: L
command: task
phase: close/check
base: 337a77c
started: 2026-12-29T08:18:20Z
verify_red_streak: 0

spec: .workflow/specs/2026-12-29-submodule-moved-by-main.md

## Intent

### Problem

When main moves a submodule (its gitlink changes), git moves the pointer but not the submodule's checkout, which stays at the old commit. The task's scripts stage what the checkout holds (`git add -A`), so the task's next commit records the old commit again, and its merge undoes main's move: nothing said, a green verify, since the verified tree and the commit hold the same old gitlink. It happens after `sync.sh`'s merge and after `branch.sh`'s pull (the backlog says both were reproduced); from reading the code, not run, also after `restart.sh` recreates the branch from main.

### Goal

A task never silently undoes a submodule move that main made. A submodule the task moves on purpose is still taken.

### Decisions of the human

The human delegated the choice of the backlog item ("scegli uno o più elementi del backlog da risolvere"), then confirmed tier L and the proposal below ("sì, procedi con il task L").

- Moved by main alone: the script updates the submodule's checkout itself, with `git submodule update`, never `--force`. When the update fails (a commit that cannot be fetched, local changes in the way), the script stops and names the command to run.
- Moved by the task alone: the checkout stays as it is, and is committed as today.
- Moved by both: the script stops and the human chooses the commit; never resolved silently.
- Not initialized: it stays so, and main's commit is recorded; nothing is downloaded for it.
- Added or removed by main: covered only so that main's move is not undone; no automatic initialization, no folder deleted. When a folder left behind would be added back, the script stops and says so.

### Constraints

- Scripts need only bash, git and python3; their output is short.
- The rules of 0.8.0 hold: changes inside a submodule do not block a task; a submodule that moved is seen by every step, even when git's config or `.gitmodules` ignores it.
- An update may need the network.
- A stale checkout and a deliberate move look the same in the working tree: only who moved the gitlink tells them apart.

### To probe, inferred from the code and not run

- Not initialized, and moved or added by main: `work_tree_hash` starts from HEAD's tree and `commit.sh` from the real index, so `commit.sh` would refuse every time.
- Removed by main: git may leave the folder, which `git add -A` would add back.
- Moved on both sides: git may merge on its own when one commit is an ancestor of the other; in a conflict, staging may settle it silently with the checkout's commit.
- What `submodule.recurse=true` changes in pull, merge and switch.

### Backlog item

- **A task reverts a submodule that main moved.** When main moves a submodule, neither `sync.sh`'s merge nor `branch.sh`'s pull updates the submodule's checkout, which stays at the old commit: `git add -A`, in `work_tree_hash` and in `commit.sh`, then records the old commit again, and the task's merge undoes main's move with nothing said and a green verify. Reproduced both ways in a throwaway repository. To decide: update the checkout after main is taken in, or refuse while it differs from what main holds. Source: final review of `fix/scripts/submodule-status-and-stale-refs` (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-29T08:18:20Z opened on 337a77c of main
- 2026-12-29T08:18:20Z map: .git/overload/kept/fix/scripts/submodule-moved-by-main/map.md
- 2026-12-29T08:22:21Z probe: git 2.51.1 answers taken into the spec's Decisions
- 2026-12-29T08:23:28Z size: 2 chunks, fits one L
- 2026-12-29T08:27:06Z spec-review-4ed55f03e1ae: .git/overload/kept/fix/scripts/submodule-moved-by-main/spec-review-4ed55f03e1ae.md
- 2026-12-29T08:27:06Z spec review round 1 on 4ed55f03e1ae5d847d869cc1a067de935959c236: 2 blocking
- 2026-12-29T08:27:06Z spec review round 1: every objection and gap accepted; objection 1 asked to the human (take git's result when one commit contains the other, or stop), objection 2 to the prober
- 2026-12-29T08:29:01Z probe-2: .git/overload/kept/fix/scripts/submodule-moved-by-main/probe-2.md
- 2026-12-29T08:29:01Z waiting for the human: both moved a submodule and one commit contains the other, take the later one (proposed) or stop; then revise the spec and ADR 0005 from spec-review-4ed55f03e1ae and probe-2, and run review round 2
- 2026-12-29T08:31:06Z human, on a submodule both moved: "sì, prendi il più avanzato e fermati solo se divergenti"
- 2026-12-29T08:34:15Z spec-review-9a1546005803: .git/overload/kept/fix/scripts/submodule-moved-by-main/spec-review-9a1546005803.md
- 2026-12-29T08:34:15Z spec review round 2 on 9a15460058032748e0855fa2296230aabf8c6df8: 1 blocking
- 2026-12-29T08:34:15Z spec review round 2: every objection and gap accepted; for the checkpoint: a submodule one side moved back stops too, beyond the human's 'only divergent'
- 2026-12-29T08:36:52Z spec-review-2609b711ec90: .git/overload/kept/fix/scripts/submodule-moved-by-main/spec-review-2609b711ec90.md
- 2026-12-29T08:36:52Z spec review round 3 on 2609b711ec90fb799045b38004bb44b6a1910e26: 0 blocking
- 2026-12-29T08:36:52Z spec review round 3: the 5 minor objections accepted and fixed, no new round
- 2026-12-29T08:37:40Z split: 3 chunks, fits one L
- 2026-12-29T08:37:40Z lessons: none proposed
- 2026-12-29T08:37:41Z dropped: commit.sh's git reset -q on a staged tree that differs may end a sync's merge under way (main agent, read, not verified; integrate.sh would refuse the branch, nothing lost)
- 2026-12-29T08:39:26Z human, at the checkpoint: "sì, approvo la spec con l'eccezione, procedi con il merge"
