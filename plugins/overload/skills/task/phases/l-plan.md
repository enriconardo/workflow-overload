# L path: the spec

Produces a reviewed spec, split into chunks, that the human approves before any production code. The task ends there, with the spec on main; `/overload:build` builds it, from main, in a session of its own. The spec is all that session gets: the journal stays on this branch, and goes with its merge.

## 1. Spec — phase `l/spec`

A line of the journal's log, "before the next commit, run …", that a restart left is settled first: run its command, once the cause is settled.

You write it, because you hold the discussion with the human: an agent given a summary would lose the intent. Start from the explorer's map, which the spec reviewer and the splitter read too: if the brainstorming logged none, run the `overload:code-explorer` agent now, as `phases/brainstorm.md` says, and keep the file it saved: `journal.sh keep map <path>`. Write it at `.workflow/specs/<YYYY-MM-DD>-<description>.md`, or, with inputs (the journal's *Inputs*), at `.workflow/specs/<slug>.md`, named as their folder, and record its path: `journal.sh set spec <path>`. The inputs stay the source and the spec translates them: each point of an input becomes a behavior of *What* or a case of *Test cases*, or is named out of scope in *What*.

```
---
status: draft
branch: <branch>
inputs: <the inputs' paths, or none>
depends_on: <the files the spec rests on, comma-separated>
plan: <for an item of a plan: the plan's path; no line otherwise>
item: <for an item of a plan: its number; no line otherwise>
---

# <What changes, in a line>

## Why
The problem, and how it was seen: a commit, a finding, a failing test, a measured cost. An assertion is not a sighting.

## What
The behavior after the change, for a caller: signatures, errors, defaults, what is out of scope.

## Decisions
Each decision, the alternatives weighed (doing nothing included) and why this one. A decision of the human is marked as theirs, with their words.

## Test cases
The cases that prove the behavior, each one line: input, expected result.

## Docs
The files that describe this behavior and change with it (a README, API docs, a guide), or none.

## Plan revisions
For an item of a plan only: each change the reviews found that later items need, a line each, or none. The build writes them into the plan before its checkpoint.

## Chunks
- [ ] 1. <title> (test-first | no test-first | tests only): the files, the test cases it covers[; signatures: the existing declarations whose signature changes][; dependencies: the packages it adds][; inputs: those its code must match as they are]
```

**The spec of a plan's item** (the journal's `plan` and `item`) builds that item and no more. It cites by ID the requirements the item covers, in *What* and *Test cases*; for a requirement the item closes, a test case proves it across the items, which the test-author writes before the code like any other. Its *Docs* names the plan when the item changes how one of its acceptance steps is run. Where the plan cites a draft for the item, a spec dropped when it was turned into the plan, start from it at a path of your own: a dropped file never goes back.

**What the build needs from the journal** goes in the spec before each spec review round, so that the reviewer judges it too: the human's decisions and rulings that bear on the code, in *Decisions*, marked as theirs with their words; a ruling on one chunk, in that chunk's line. On an item of the plan, each `revision:` line of the log goes in *Plan revisions*, those of an S turned L included: the build reads the spec, and the journal goes with the merge.

`depends_on` names the files the chunks name and those of the explorer's map, so that a build can tell whether main changed them since the approval. Write it with the chunks (5). A dependency no file holds (a contract with another system, the behavior of a service or a library) goes in *Decisions*, in words: no script sees it change, and the build shows it to the human when main has moved.

A decision that outlives the task also gets a decision record, in a folder of the config's `rules` that already holds decision records. With no such folder, write none and create none: the human hears it at the checkpoint (7), with `/overload:setup`, which proposes one.

**Chunk types.** Test-first: a new or changed behavior of the public API, domain logic, a bug, whose tests fail at runtime against its stubs. Tests only: tests with their fixtures and helpers, no other file, for behavior already there. No test-first: a refactor (the existing tests stay green unchanged), wiring (tested afterwards by the implementer), docs, config, a chunk whose code is only declarations (types, interfaces: its stub is its code, and its tests fail only in the type checker).

## 2. Probe — phase `l/probe`, only when the spec rests on external facts not yet checked

Versions, APIs, a dependency's behavior. Run the `overload:prober` agent with the questions, one per line. It answers each with the commands it ran and their output. Update the spec, and note in *Decisions* what the probe settled.

## 3. Size — phase `l/size`

Run the `overload:spec-splitter` agent in count mode, with the spec's path and the map's path (the journal's `map`), and log what it returns: `journal.sh log "size: <k> chunks, <verdict>"`, or `size: cannot count: <what is missing>`. Keep the line's form: a script reads the count from it. Its chunk lines are a count, not the chunks: they stay out of *Chunks* and `depends_on`, which the split writes (5).

- **Fits one L**: go on to the review, without a question.
- **Cannot count**: back to 1, to write what it names, without a question.
- **Beyond an L, on an item's spec**: propose, with the revision as the default answer: "beyond an L: I take it to a revision of the plan", citing the human's earlier refusal when the intent records one. On their yes, `restart.sh --plan`, as step 7 says.
- **Beyond an L, on a spec of no plan, with no plan open** (the status's *open plan*): ask, proposing a plan; on their yes, `restart.sh --plan`, as step 7 says.
- **Beyond an L, on a spec of no plan, with a plan open**: ask whether to go on with the spec or wait for the plan to end.
- **On "wait"**, the task stays in `l/size`, and the question comes back, with the plan's state, when the task resumes.

The stop is a question, not a checkpoint: no lessons, no backlog. Log the human's answer; on "go on", to 4.

## 4. Spec review — phase `l/spec-review`

Run the `overload:spec-reviewer` agent with the spec's path, the map's path (the journal's `map`), the inputs' paths, the decision records the spec writes, the plan's path for an item of a plan, and the config's `rules`. Never a summary of the discussion. Each round, and what a later one gets, as `shared/review-rounds.md` says.

For each objection: accept it and fix the spec, or reject it with a reason, which goes under *Open findings*. One that a later item of the plan needs, accepted, goes in *Plan revisions*. A new question about external facts goes back to 2; a question only the human can answer goes to them now. The loop ends when the reviewer's last round raises no blocking objection you accept. A minor one you fix, or reject, without another round; an accepted blocking one fixes the spec and calls for another round. At most three rounds, then `shared/escalate.md`; past the third, every round ends there again while a blocking objection stays open.

## 5. Split — phase `l/split`

Run the `overload:spec-splitter` agent with the spec's path and the map's path (the journal's `map`), even for one chunk. It returns its count and verdict, then the fewest chunks, each able to leave the repository green alone, each with its type. Write them in the spec's *Chunks*, and `depends_on`.

## 6. Lessons — phase `l/lessons`

As `shared/close.md` step 3 says, on this task's planning: the spec's checkpoint is the task's only one, and the lessons go to it.

## 7. Summary and checkpoint — phase `l/checkpoint`

One message to the human, the task's only checkpoint: what changes according to the spec, how it splits into chunks and their types, the decision record if any, and a decision left without one because `rules` holds no folder of them (`/overload:setup` proposes one), the facts the prober checked, the plan's unknowns the spec task ticked, each with its answer, the spec reviewer's objections still open and those you rejected, each with its title and reason, the spec's *Plan revisions*, the risks and the questions; then, as `shared/close.md` step 4 says, the backlog candidates, the findings its filter dropped, the lessons the critic kept, the workarounds that changed the result, and the reports to the maintainer. Then stop and wait.

**When the splitter's verdict is beyond an L**, the spec is too large for one build, and the checkpoint proposes, before anything else, to turn it into a plan. A spec of no plan becomes a plan, unless a plan is open (the status's *open plan*): then it stays a spec, and the human hears why. An item's spec becomes a revision of its plan, which splits the item: never a plan in the plan.

The human approves the spec and picks the lessons and backlog items to keep, or sends the spec back for corrections (to 1, then 4), or the requirements back to the brainstorming, or has it turned into a plan: `bash <scripts>/restart.sh --plan "<reason>"`. It leaves the spec's draft at its path, named in the journal as `draft`, for the plan to start from, and sets the task to the plan's first phase; go on with `phases/plan.md` from 1, and on an item, with the differences of *A revision* in `phases/change.md`. Log their words.

## 8. Commit the spec

On an item of the plan, first copy into *Plan revisions* each `revision:` line of the log not there yet. Set `status: approved`, then verify and commit the spec, its decision record and its inputs. On an item whose tier the human changed from the plan's estimate, at its triage or by turning L, the same commit corrects the estimate in the item's line of the plan, and nothing else there. The commit moves the phase to `close/check`: go on with `shared/close.md` from 1. On a task of docs only, its verify moves the phase on to the writing of the lessons and backlog items the human picked, with no final review; a task that holds more has the whole close.
