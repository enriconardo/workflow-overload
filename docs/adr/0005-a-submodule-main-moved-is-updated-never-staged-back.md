# 0005: A submodule main moved is updated, never staged back

- Status: accepted
- Date: 2026-12-29

## Context

Git records a submodule as a commit, and moves that record without moving the submodule's checkout. The scripts commit the whole working tree, so a checkout left behind by a merge, a pull or a restart is recorded as if the task had moved the submodule back, and the task's merge undoes main's move. In the working tree a checkout left behind and a deliberate move look the same: only the history says who moved it.

## Decision

A script that takes main in brings the checkout of each submodule that main alone moved to main's commit, with `git submodule update --checkout --recursive`, never with `--force` or `--init`. A move of the task alone is kept. When both moved it forward and one commit contains the other, the later one is taken, and the script says so. When both changed it and the commits diverge, or one side moved it back or removed it; when main removed one that has a checkout here; or when the update fails, the script stops and the human settles it; `verify.sh` and `commit.sh` refuse a sync that holds a submodule not settled. A submodule without a checkout is recorded at main's commit and not downloaded. No script deletes a submodule's folder. Nor do these let git do it: when main has a file, a symlink or a folder at the path of one that has a checkout here, opening, syncing and restarting refuse before they change the working tree; undoing a sync refuses the same when it is the branch that has it, and integrating when it is main that has it and the task that put the submodule there, even with no work in it to lose. `restart.sh`, which discards the task's attempt, discards a submodule move the attempt committed with it, and ends in spite of a failed update, which it prints and logs.

## Alternatives

- **Refusing each time main moved a submodule**: simpler, and never on the network, but a manual step at each move.
- **Stopping whenever both moved it, even when one commit contains the other**: a question with an obvious answer, and a state file to remember that it is open.
- **Doing nothing**: integrated work is lost in silence.

## Consequences

Opening, syncing and restarting a task may fetch from a submodule's remote. When it cannot be reached, opening and syncing stop, and restarting goes on and says so. An update can overwrite a file the submodule ignores when the new commit tracks it, as any git checkout does. A new script that moves HEAD to take main in must follow the same rule.
