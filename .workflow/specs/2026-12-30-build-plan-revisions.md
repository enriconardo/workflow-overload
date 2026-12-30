---
status: approved
branch: feature/skill/build-plan-revisions
inputs: none
depends_on: plugins/overload/scripts/integrate.sh, plugins/overload/scripts/spec.py, plugins/overload/scripts/lib.sh, plugins/overload/scripts/commit.sh, plugins/overload/scripts/sync.sh, plugins/overload/scripts/journal.sh, plugins/overload/scripts/telemetry.py, plugins/overload/shared/close.md, plugins/overload/shared/rules.md, plugins/overload/shared/escalate.md, plugins/overload/shared/resume.md, plugins/overload/shared/review-rounds.md, plugins/overload/skills/task/SKILL.md, plugins/overload/skills/task/phases/change.md, plugins/overload/skills/task/phases/plan.md, plugins/overload/skills/task/phases/l-plan.md, plugins/overload/skills/build/SKILL.md, plugins/overload/skills/build/phases/l-chunk.md, plugins/overload/agents/plan-reviewer.md, README.md, tests/plan.test.sh, tests/test_telemetry.py, tests/scripts.test.sh, .workflow/backlog.md
---

# The task that ends an item writes its plan revisions into the plan

## Why

What an item of a plan finds for the other items becomes a line of its spec's *Plan revisions*, or a `revision:` line of the journal's log. The item's checkpoint lists it, and the human must then open a task of its own, `/overload:task <plan> <the change>`, to write it in the plan. In the plan studied, 13 of 18 changes were such tasks: $25.33, 13 sessions and 22 interruptions, for revisions the human had already seen (docs/studies/2026-12-30-planning-overhead.md, finding 6 and recommendation 1). Their review is worth its price: it found something in 4 of the 13, so it stays.

## What

"The ending task" is the task that ticks an item: an S on an item, or the build of an item's spec. "A revision" below is what it found for the rest of the plan.

### The step: `shared/close.md`, phase `close/revision`

A subsection of step 4, *The plan's revisions — phase `close/revision`*, which the ending task runs before the checkpoint's message. The numbers of the steps do not change. An item's spec task, a plan task, a change and an acceptance never enter it. With no revision to write, the task goes straight to the checkpoint.

1. **Collect** the log's `revision:` lines and, in a build, the spec's *Plan revisions*. Left out: one the log shows settled (below), and one the plan on main holds already, which the checkpoint says.
2. **Set apart**, for a task of its own, a revision that removes an item whose spec main holds approved, or that touches an item open on another branch. The task's branch does not list the open items: `integrate.sh` is what finds one, and both cases are guards, since the scripts open one item at a time in a clone.
3. **Write** the others in the plan, uncommitted, with what depends on them. What they may change, and how items are numbered, is what `phases/change.md` says of a revision (*What it may change*); that file belongs to the task skill, so the rule moves to `shared/plan-revision.md`, which both read. The task's own item stays unticked until `close/write`, but counts as ticked for the rule: its code is on the branch, and a requirement it closes stays as it is. A decision record the revision calls for is written or changed with it, a new one with `git add -N`, so that `git diff HEAD` shows it. Then `plan.sh check <plan>`, until it finds nothing.
4. **Review**: the `overload:plan-reviewer` agent, with the plan's path, the journal's `map` when it has one, the plan's `inputs`, the decision records the revision writes, the config's `rules`, the number of the item the task ends, the command that shows the revision (`git diff HEAD -- <plan> <records>`), and the paths of the specs on main of the items it changes. The `overload:code-explorer` runs first only when the revision adds or changes items whose code the main agent does not know. Rounds, kept files and log lines are the plan review's, as `shared/review-rounds.md` says.
5. **Settle** each objection as a plan task does: accepted and fixed, or rejected with its reason under *Open findings*. A question only the human can answer waits for the checkpoint's message: it is no stop of its own.
6. **After the third round**, a revision with an accepted blocking objection still open leaves the plan, with those that depend on it, and is set apart with the objection. This is no escalation: the task goes on to its checkpoint. `plan.sh check` runs again on what stays, which gets no other round: the checkpoint says so.

**A revision is settled** when the log says what became of it, a line each: `revision written: <the change>` once committed, `revision dropped: <the change>`, `revision set apart: <the change>`, with `<the change>` as the `revision:` line or the spec writes it. The step, entered again after the code went back or main moved, takes up only those not settled. The last line on a revision counts. A go given in the answer that sends the code back is logged too, `revision approved: <the change>`: the next checkpoint lists that revision as approved, and asks again only if its text changed. A merge that changed the plan is the exception: it sends the written revisions through 4 to 6 again (*The commit*).

### The checkpoint

Its last point becomes, on an ending task: each revision written in the plan, in one line, by the item, requirement or decision it changes and why; the specs of changed items kept for their build's review; the plan reviewer's open and rejected objections, and its questions; the revisions set apart, each with why and its command, `/overload:task <plan> <the change>`. On an item's spec task the revisions are listed as today, and its build writes them.

The human's answer, for each revision:

- **go**: it is committed.
- **drop**: it leaves the plan, with what was written only for it; a new decision record is deleted, with its entry in git's index; `plan.sh check` again. With every revision dropped, `git status --short` shows neither the plan nor a record, and the build is whole.
- **a change of wording**: made, without another round.
- **a change of substance** (an item's scope, order, tier or requirements, a decision; the answer to a reviewer's question, when it changes the text so): back to `close/revision`, from 3, with a new count of rounds; then a message with the revision alone, not the whole checkpoint again.
- **to discuss**: set apart, as above.

When a drop leaves a revision that depended on the dropped one, that is a change of substance of the one that stays.

When the human sends the **code** back (one more chunk, a correction, `s/implement`), the uncommitted revision must not enter the code's commits, which stage the whole tree, nor stop `sync.sh`, which refuses a dirty tree. Before the phase changes, the revision's diff (`git diff HEAD -- <plan> <records>`, new records included; never the journal, which would stop it from applying) is kept, `journal.sh keep plan-revision <file>`; the plan and the records go back to HEAD's, and a new record is deleted with its index entry. At the next `close/revision` it is applied again (`git apply --intent-to-add`, so that a new record shows in `git diff HEAD`), or written again when it does not apply; it gets another round only if it, or the plan, changed since the last one.

### The commit: phase `close/write`

The revision is the first commit of the step, on its own, after a green verify; then the lessons, the backlog items, and the last commit with the spec's `done` and the item's tick, as today. The tick and the unknowns the item answers are not part of the revision's commit.

When main moves after that commit, the task goes through step 1 again as today. If the merge changed the plan, the plan is reviewed again at `close/revision`, the revision then being `git diff <base> -- <plan>`, which also holds the item's own tick and the unknowns it answered. An item main added meanwhile keeps its number, and the task's new items are renumbered from main's highest. When this changes the revision's text beyond a number, the human sees it alone and gives their go before it is committed, on its own; a renumbering is committed and told in the merge's line. A revision that leaves the plan there, blocked at the third round, leaves it in a commit of its own, and is logged `revision set apart`. If the merge did not change the plan, the step has nothing to do.

### `integrate.sh`

On an ending task, the block that today refuses any other item changed accepts what `spec.py revision` finds, with these refusals, main left as it was:

- another item ticked by the task, one it adds included: `the task ticks item <n> of <plan>, which is not its own: the task that ends an item ticks it.`
- another item changed or removed while it is open on another branch: `item <n> of <plan> is open on branch <branch>: a revision changes no item a task works.`
- another item removed while main holds its spec approved: `item <n> of <plan> goes, and main holds its spec <spec> approved: a task of its own removes it, /overload:task <plan>.`

A ticked item changed or removed, and new items misnumbered, stay refused by `spec.py revision`; its own item must still be ticked. An item's spec task is still refused any other item, with a message that says where its revisions go: `the task changes item <n> of <plan>: an item's spec task leaves the plan's revisions to its build, in the spec's Plan revisions.`

The revision task (the journal's `change`) shares the checks of ticks and open branches, so that it too refuses a new item added ticked, which it lets through today. Its other messages do not change.

### The rest

- `agents/plan-reviewer.md`: its description names `/overload:build` too; its *Input* says the map may be missing on a revision an item's task writes, that the diff's command may start from `HEAD`, and that the item the task ends counts as ticked, its code being on the branch: its tick in the diff is no fault, and a requirement it closes stays proven.
- `shared/rules.md`, *An item of the plan*: the ending task writes the revisions at its close; an item's spec task never does; which ones take a task of their own. *Three rounds at most* names the exception: a revision still blocked at its third round is set apart, and goes to the human at the checkpoint. `shared/escalate.md` says the same where it lists the loops.
- `skills/task/SKILL.md`, its opening paragraph, and `skills/task/phases/change.md`: the latter's opening, "changes only through a task of its own", makes room, as the former's "changes only through a task too" does, for the revisions an item's task writes, which the human approves at that task's checkpoint; *What it may change* goes to `shared/plan-revision.md`.
- `shared/resume.md`: `close/revision` resumes from its start, an uncommitted diff of the plan being the revision under way, its next round a later one on the last logged; `close/write` with the revision uncommitted commits it first, as the log's answer says.
- `shared/review-rounds.md`: the plan's row names `close/revision` too, and *A later round* gives the revision's diff in both forms, from `<base>` and from `HEAD`.
- `scripts/telemetry.py`, `checkpoints()`: `close/revision` after a checkpoint counts as changes, not as a go. The server's records do not change: phase names are free there.
- `skills/task/phases/l-plan.md`: the template's *Plan revisions* says the build writes them into the plan before its checkpoint. Before the spec review, and again before the spec's commit, each `revision:` line of the log is copied there, those of an S turned L included: the build reads the spec, and the journal goes with the merge.

### Out of scope

A revision the human asks for, and the split of an item at its triage or its size, stay tasks of their own. Requirements, decisions and acceptance steps changed by a task are still compared by no script: the plan reviewer judges them. A spec dropped before its build keeps its *Plan revisions* in its file, as today, and no step proposes them.

## Decisions

- **An S on an item does it too** — the human's: "confermo L e i quattro consigli". It logs the same lines, and has the same close and the same check of `integrate.sh`; leaving it out would add a distinction and keep the separate task for the smallest items. It rests on that shared code, not on the measure: none of the 13 came from an S.
- **Which revisions take a task of their own** — the human's, same words: an item with an approved spec removed, an item open on another branch touched, a blocking objection open at the third round; and those the human wants to discuss. The first would have a build drop another spec; the second would change work under way; the third shows the revision needs a discussion. In one clone the scripts let neither of the first two arise; their checks in `integrate.sh` are cheap guards.
- **What the human's answer does** — the human's, same words: drop, wording, substance, discussion, as in *What*.
- **An item's spec task leaves its revisions to the build** — the human's, same words. A plan changed under an approved spec cost one build about $2.60 at its opening.
- **The revision stays uncommitted until the go.** Committed before the checkpoint, a drop would need a revert or a rewritten history, and an unapproved decision would sit on the branch. Uncommitted, a drop is a checkout; the price is putting it aside when the code goes back, which happens seldom.
- **A phase of its own**, not a part of `close/checkpoint`: a session interrupted during the review resumes there, and the telemetry shows what the revisions cost, which is what the study measured. It is a subsection of step 4, since other files name the steps of `close.md` by number.
- **After the lessons, before the message**: the final review and its fixes may still find revisions, so the step comes after them and runs once.
- **The plan reviewer without an explorer by default**: a build seldom has a map, and running the explorer each time would add about $0.30 to a revision. The reviewer reads the code itself.
- **`shared/plan-revision.md`** rather than a copy in `close.md`: a build has no `phases/change.md`, and the project keeps one place per rule.
- **Doing nothing** keeps a session and one or two interruptions for each revision.
- No decision record: the behavior is described in the README and can be changed back by a task like this one.

## Test cases

In `tests/plan.test.sh`, on the plan of its helpers, with a third item where a case needs one:

1. S on item 1, item 2's text changed and item 3 added, item 1 ticked: integrates, and main's plan holds the three.
2. The build of item 1's spec, the same changes: integrates.
3. S on item 1 that removes item 2, not ticked, with no spec: integrates.
4. S on item 1 that ticks item 2: refused, `the task ticks item 2`.
5. S on item 1 that adds item 3 already ticked: refused, `the task ticks item 3`.
6. S on item 1 that changes item 2, open on another branch (a branch and its record under `.git/overload/items/` made by hand, since `branch.sh` opens one item at a time): refused, naming the branch. The same for removing it.
7. S on item 1, opened before item 2's approved spec is committed on main and taken in with `sync.sh`, that removes item 2: refused, naming the spec. Changing it instead: integrates, the spec still approved.
8. S on item 2, item 1 ticked on main, that changes item 1: refused by `spec.py revision`, `item 1 is ticked and the revision changes it`.
9. S on item 1 that changes item 2 and leaves item 1 unticked: refused, `item 1 of <plan> is not ticked`.
10. The spec task of item 1 that changes item 2: refused, with the message that names the build.
11. A revision task that adds an item already ticked: refused, `ticks item`; its existing refusals keep their messages.
12. After each refusal main is at the same commit.

In the tests of `telemetry.py`:

13. Phases `close/checkpoint`, `close/revision`, `close/checkpoint`, `close/write`: one go, one change, `back_to` `close/revision`.

Existing: `test_integrate_an_s_item_needs_its_tick_and_no_other_item_changed` ticks item 2 and expects the old message; its assertion and its name change with the behavior. `test_every_phase_a_skill_or_a_phase_names_exists` covers the new shared file.

## Docs

- `README.md`: the item's paragraph (*what it finds that changes later items*), *Changing a plan or a spec on main*, the flow diagram, the *Close* list (checkpoint, writing, `integrate.sh`), and the agents' list where it says when the plan reviewer runs.
- The header comment of `integrate.sh`.
- `.workflow/backlog.md`: the entry *A build writes its plan revisions into the plan* goes, at the build's close.
- `CHANGELOG.md` waits for the release.

## Chunks

- [x] 1. `integrate.sh` accepts an ending task's plan revision, with its refusals (test-first): plugins/overload/scripts/integrate.sh (block and header comment), tests/plan.test.sh (`test_integrate_an_s_item_needs_its_tick_and_no_other_item_changed` included, its assertion and its name); cases 1 to 12
- [ ] 2. `checkpoints()` counts `close/revision` after a checkpoint as changes (test-first): plugins/overload/scripts/telemetry.py, tests/test_telemetry.py; case 13
- [ ] 3. The ending task writes its revisions into the plan at its close (no test-first): plugins/overload/shared/close.md, plugins/overload/shared/plan-revision.md (new), plugins/overload/shared/rules.md, plugins/overload/shared/escalate.md, plugins/overload/shared/resume.md, plugins/overload/shared/review-rounds.md, plugins/overload/agents/plan-reviewer.md, plugins/overload/skills/task/SKILL.md, plugins/overload/skills/task/phases/change.md, plugins/overload/skills/task/phases/l-plan.md, README.md; no new case, the existing tests of the phases' and files' names stay green
