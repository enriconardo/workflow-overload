# Review rounds

A reviewer's later round judges what changed since the round before: a round that judges everything again finds new things to say each time, and never converges in three. The work under review may be uncommitted (a spec, a plan, a correction, a chunk), so a round names a tree of the working tree, which `journal.sh tree` writes, the journal left out and untracked files in; the final review, on a committed tree, names its HEAD.

## Each round

1. Before the reviewer runs, `bash <scripts>/journal.sh tree`: it prints the tree's hash, the round's `<tree>`. The final review takes HEAD instead.
2. When it answers, write its output as it came to a file outside the repository and keep it, `journal.sh keep <name> <file>`, so that a round after a `/clear` finds it; then log the round. `<t>` is the first 12 characters of `<tree>` or `<sha>`: a name that a new count, a new correction or a restarted chunk does not reuse.

| Review | Kept as | Logged as |
|---|---|---|
| spec (`phases/l-plan.md` 4) | `spec-review-<t>` | `spec review round <n> on <tree>: <k> blocking` |
| plan (`phases/plan.md` 2; `close/revision`, `shared/close.md` 4) | `plan-review-<t>` | `plan review round <n> on <tree>: <k> blocking` |
| a spec correction (`phases/l-chunk.md`) | `correction-review-<t>` | `correction review round <n> on <tree>: <k> blocking` |
| step, chunk `<c>` (`phases/l-chunk.md` 5) | `chunk-<c>-review-<t>` | `step review chunk <c> round <n> on <tree>: <k> findings` |
| final (`shared/close.md` 2) | `close-review-<t>` | `final review round <n> on <sha>: <k> blocking` |

`<n>` counts the rounds toward the limit of three. Sent back at a checkpoint, the document or the code starts a new count from 1, and the rounds still go on from the last one logged.

## A later round

The previous round is the last one of the same review logged on this task; for a correction, of the same correction, logged after its `spec correction:` line (`phases/l-chunk.md`): a new one starts from a first round. For a step review, of the same chunk since it last started: a chunk restarted by `shared/resume.md` starts from a first round, its work stashed.

Give the reviewer, on top of its first round's inputs:

- the findings of the previous round that you accepted, copied as its kept file holds them; for the final review, those you fixed. Those you rejected, and in the final review those that need judgment or that the backlog filter made candidates or dropped, are for the human, not for the reviewer again;
- what changed since: `git diff <previous tree> <tree>`, on no path, since a decision record, a document or a dropped spec changes with the fix; the final review, `<sha>..HEAD` instead. A correction's `git diff HEAD -- <spec>` and a revision's `git diff <base> -- <plan>`, or `git diff HEAD -- <plan> <records>` at `close/revision`, stay among its inputs, beside it;
- for a step review, the red check's tests that passed already, each one not on the previous round's list marked new.

A first round instead, its inputs only, when the previous round's kept file is missing, its tree is gone (`git cat-file -e <tree>` fails), the inputs, the map or the decision records the document rests on changed since, or the human asks for one.
