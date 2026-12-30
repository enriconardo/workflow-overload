# Study: the overhead above the code

Before a build writes a line, a change goes through an exploration, a plan and its review, a spec, its probe, its size, its review and its split, and every plan or spec task has a checkpoint and a close of its own. Each step answers a failure seen once; nobody had measured what each one catches against what it costs. This study does, step by step, and asks what would catch the same fault later and at what price; which steps can merge; and which could apply only past a size. No step is dropped without the evidence of what it caught.

In short: planning costs about half as much as the builds it prepares, and most of it earns its place. **The spec review is the largest cost and the last step to cut**: it found a real blocking fault in 24 of 30 specs, small ones included. Two things can go without losing a control:

- **the separate task that writes an item's findings into the plan**: 13 of the 18 changes to a plan, each a session with a checkpoint of its own;
- **the second run of the splitter**: one split before the review does the work of the size and of the split, and puts the chunks, which nobody reviews today, in front of the reviewer.

## Sample and method

- **Transcripts**: the Claude Code sessions, read locally and not committed. **Project A** is the one the telemetry's runs come from, named here by nothing but numbers: 42 planning tasks, 2026-11-25 to 2026-12-30, plugin 0.6.0 to 0.8.0. **Project B** is this repository: 10, 2026-12-09 to 2026-12-29, 0.7.0 and 0.8.0. The builds that followed, 23 sessions in A and 7 in B, were read for the spec's faults that came out in them.
- **The 52 tasks**: 28 wrote a spec; 4 started as a spec and became a revision of the plan; 18 changed a plan; 1 wrote a plan; 1 dropped one. A's own plan was written before the transcripts begin.
- **Dollars**: `admin.py`'s prices. The totals of the tasks that also have a run record agree with it.
- **A call's step** is the last phase set or printed, or the last planning agent launched, before it. The exploration counts under *brainstorm*.
- **Active time**: the time in which the main agent, a tool or an agent was working. Waiting for the human is left out.
- **An interruption** is a message from the human after the first, or a question they answered. The owner put interruptions first, then dollars, where the two conflict.
- **What a review caught**: every blocking objection was read, with what the main agent did about it. Where the fault would have come out later is a judgment, made by one reader.

## Findings

### 1. Where the money, the time and the interruptions go

The 52 tasks cost $256.31, against $480.23 for the builds: 53% of their cost, on top of it. They took 15.4 hours of active time and 155 interruptions.

| step | tasks | cost | share | median | active, median | interruptions |
|---|---|---|---|---|---|---|
| brainstorm, with the exploration | 52 | $45.39 | 18% | $0.90 | 2.0 min | 49 |
| plan, spec or drop: the writing | 49 | $17.40 | 7% | | | 3 |
| probe | 22 | $23.74 | 9% | $1.11 | 5.0 min | 2 |
| size | 26 | $11.24 | 4% | $0.36 | 0.8 min | 10 |
| **spec review** | 30 | **$79.85** | **31%** | $2.22 | 7.0 min | 4 |
| plan review | 23 | $27.27 | 11% | $0.89 | 1.6 min | 9 |
| split | 30 | $11.28 | 4% | $0.32 | 1.3 min | 0 |
| lessons | 27 | $2.36 | 1% | $0.08 | 0.1 min | 0 |
| **checkpoint** | 51 | $19.56 | 8% | $0.27 | 0.5 min | **64** |
| close | 52 | $18.21 | 7% | $0.16 | 0.4 min | 14 |

A spec task costs $5.71 at the median, with 19 minutes of active time and 3 interruptions; a change of a plan $2.11, 6 minutes and 2. The cost of a spec has not moved between versions: $5.87 on 0.6, $5.63 on 0.7, $6.27 on 0.8 (4 specs).

### 2. The spec review: 50 real blocking faults in 30 specs

It raised 55 blocking objections. Five are not faults of the spec (4.). The other 50:

| what the fault was | objections | where it would have come out |
|---|---|---|
| a test no correct code could pass, two parts that contradict each other, an existing test or check that turns red | 22 | in the build, which stops for a correction of the spec |
| behavior that is wrong though the build follows the spec: a race, a leak, a command that breaks, a decision of the human quoted by half | 17 | after the merge, in use, or never: the build's reviewers judge against the spec |
| a test or a hand check that cannot fail | 6 | the tests, perhaps in the step review's mutants; the hand checks, nowhere |
| a decision record contradicted or left wrong | 5 | perhaps in the final review; otherwise it stays |

- **The price of the later catch is known for the first kind.** The builds hold 10 corrections of a spec. From the stop to the human's go each cost $1.00 to $3.04, median $1.92, and 2 interruptions, before any code was written again. The 22 would have cost about $42 and some 44 interruptions, against 4 interruptions for all the reviews.
- **The other 28 have no later step that surely sees them.** That is what the rest of the $79.85 buys.
- **What the review let through** is those 10 corrections: 5 gaps in what the spec defined, 1 fact of a dependency nobody had probed, 1 test that could not pass, 1 wrong reason, 1 cut into chunks (4.), and 1 plan that changed under an approved spec.

**No size below which it finds nothing.** Of the 5 specs of 2 or 3 chunks counted at the split, 4 had a real blocking fault; of the 8 of 8 chunks or more, 7 did. The small ones are all B's: A had none so small.

**The later rounds earn their cost too.** The 37 runs after a task's first cost $24.81. Since 0.6.4 a later round reads only what changed, and in 6 cases it still found a real blocking fault, at least four of them in text the fix had just written or left half done. A spec reviewed anew after its checkpoint had 2 more. In A, from 0.7.0 on, 9 second rounds out of 9 found none; in B 4 of 7 did. Nothing in the first round tells which will.

### 3. The probe changes the spec in most cases

22 tasks ran it. In at least 15 the answer changed the spec: a version that does not work with the others, an option that must be set, a browser that behaves differently, a git command that fails earlier than thought. The one correction of a build that came from an unknown dependency was a fact no probe had asked for. Later, such a fact costs a correction (2.) or is found in use.

### 4. Size and split are one job, done twice

**The count seldom decides.** 26 tasks ran it. It was beyond the limit of 5 chunks in 10, and each time it stopped to ask: 7 times the answer was one spec anyway, twice a split, and once the work itself changed. 0.8.0 raised the limit to about 10, and none of its 4 specs asked.

**But it must stay before the review.** Of the 4 specs that became a revision of the plan, two were reviewed before anyone counted them, as 0.6.1 did: $27.15 the two. The other two were counted first: $10.93.

**The split then does it again.** It runs the same agent on the same spec: 11 times out of 24 it gave the count of the size step, 11 times one or two chunks more, twice one less.

**Nobody reviews the chunks.** They are written after the last round, and it shows on both sides:

- The reviewer is told to check the chunks' types and finds the section empty. It made that a blocking objection in 5 specs, in 4 of them the only one of its round. The main agent rejected it each time. Two reports of it are already on the telemetry server.
- A cut that was wrong went through: one build stopped because a chunk could not be green without the next, one cut was redone by hand before the checkpoint, and one build met a chunk whose files the workflow could not handle (in the backlog). In 3 tasks a spec came back to review with its chunks written: the reviewer checked them, and found a blocking fault in one and a minor one in another.

### 5. The plan review: useful, also on revisions

On the one new plan it raised 8 blocking objections in its first three rounds. On the 22 revisions it raised 10, in 9 of them:

| | objections | where it would have come out |
|---|---|---|
| an item too large for one spec | 4 | at the item's size step, after its spec is drafted |
| a decision left without its record, or with a wrong one | 3 | perhaps in an item's review |
| a choice a decision record had rejected | 1 | at the item's spec |
| an item that breaks the test of a closed requirement | 1 | at the item's spec, or in its build |
| two items in an order that leaves users with a dead end | 1 | at the acceptance |

An item found too large at its spec costs $5.27 to $5.66, its draft and the revision that splits it (the [threshold's study](2026-12-21-l-chunk-threshold.md), 4.). A plan review costs $0.89. The 5 revisions known to add at most 10 lines had no blocking objection, but 5 are too few to draw a line, and their reviews cost $3.33 in all.

### 6. Thirteen tasks only carried an item's findings into the plan

A task that works an item may not change the plan for the others. What it finds becomes a line of the spec's *Plan revisions* or of the log, which the build's checkpoint lists, and the human then opens a task to write it: 13 of the 18 changes of a plan, 11 after an item's build and 2 between its spec and its build. They cost $25.33, median $1.83, with 22 interruptions and 13 sessions to open.

- Their review found something in 4 of the 13, for $11.05.
- The other $14.28 went to reading the plan and the skill again, opening a branch, a checkpoint and a close.
- The human had already seen the revision at the item's own checkpoint. At the second one they mostly approved it as it was, or answered the plan reviewer's question.
- One of the 2 written before the build changed the plan under an approved spec: that build opened with a review of what had expired and a correction, about $2.60.

### 7. The checkpoint, the lessons and the close

**The checkpoint** is where most interruptions are, and the one place where the human sees the whole spec. No spec was sent back for a fault the human found in it. In 3 of the 28 specs their answer still changed something: data to save from the start, a rule to widen, a fact to probe first. The answer came at the median after 4 minutes. A build costs $13 at the median in A, so one approval before it is not much to ask.

**The lessons** step proposed one lesson in 52 tasks, and the human refused it. It costs $0.08 when it runs and stops at once when there is nothing to propose: there is nothing to save.

**The close** of a planning task costs about $0.16. Two of B's specs cost far more, because their diff also held a probe's results, which do not count as docs that decide: their 5 final reviews found nothing blocking, and their suggestions sent the specs back to review 3 times.

### 8. What the exploration catches cannot be measured

The explorer's map costs about $0.30 and is read by the spec reviewer and the splitter. No transcript shows what a task would have missed without it.

## What each change would save

Computed on the 52 tasks; none was tried.

| change | dollars | interruptions | what it loses |
|---|---|---|---|
| **a. The build applies its plan revisions**, reviewed before its checkpoint | about $9 | up to 22, and 13 sessions | the approval of the revision's text on its own |
| **b. One split, before the review**, in place of size and split | about $8 | 0; a wrong cut found later costs 2 | the cut is made before the review's fixes, and is updated by hand |
| c. The size within the spec review | about $11 | 0 | a review spent on a spec that is then split (4.) |
| d. The split at the build's opening | 0 | 0 | the human approves a spec without its chunks, still unreviewed |
| e. No spec review under a size | up to $2.22 a spec | adds about 2 for each fault it no longer finds | the faults of 2.: no such size was found |
| f. No later rounds | $24.81 | adds some | 11 blocking faults, 8 of them since 0.6.4 |
| g. No plan review of a build's revisions | $11.05 | about 3 | 5 blocking faults, in 4 revisions |

- **a.** counts the $14.28 of 6., less about $0.40 a revision for the same edits at the end of a build, where the main agent's context is large.
- **b.** counts the size step where the split ran too, less a few cents a spec to keep the chunks in step with the review's fixes.

The two together are about 7% of the planning's dollars and at most 14% of its interruptions: about 5 of the 22 were not about the revision (a session resumed, a push asked for), and might have come anyway. The 10 stops of the size step (4.) are already gone with 0.8.0.

## Recommendation

1. **Let the build write its plan revisions into the plan.** Before its checkpoint it writes them, runs the plan reviewer on their diff and puts them, with any question the reviewer raises, in the one message the human answers anyway; on their go it commits them on their own, in the same merge. A separate task stays for a revision the human asks for, for an item split at its triage or its size, and for one the human wants to discuss. To settle in its design: `integrate.sh` refuses today a build that changes another item; a revision that the human drops must leave the build whole; another item may be open on a branch. It changes what a user of the plugin sees, so it is an L.
2. **Split once, before the review.** The splitter's one run gives the count and the chunks. Beyond an L it stops as the size step does today; otherwise the chunks go in the spec and the reviewer judges them with the rest. A fix that adds a case or a file updates its chunk, and the next round reads it in the diff. The splitter runs again only when a fix changes the design. It touches `l-plan.md`, `spec-splitter.md`, `spec-reviewer.md` and the script that reads the count from the journal, and it removes the reviewer's false objection.
3. **Keep the spec review as it is**: every spec, every round.
4. **Probe a cheaper spec reviewer instead.** The first rounds cost about $33 and run on Opus. The faults it found are known: a replay of about ten of these specs with Sonnet, against that list, would say what it misses. At half the price per token it could save about $0.55 a spec. It is a probe of its own.
5. **Keep the probe, the plan review, the checkpoint and the explorer.** Leave the lessons and the close alone.

## Limits

- Two projects, one user, one main plan: A's tasks are not independent of one another. The writing of a plan was seen once.
- One reader sorted the objections, and did not try them. That a fault of the first kind would have stopped the build is likely, not shown; the build may have settled some without a correction.
- The faults the review let through are those the builds found. Those still in the code are not counted, so nothing here says how many it misses.
- The price of a correction leaves out the code written again, so it is a lower bound.
- The limit of an L and the rounds' rules changed between versions: the stops of the size step belong to the old limit.
- A step's cost follows the last phase set. Where the main agent set it late, a few calls count for the step before.

## Sources

The studies this one rests on: [2026-12-21-l-chunk-threshold.md](2026-12-21-l-chunk-threshold.md), for the price of a split. The analysis it starts from: [2026-12-18.md](../analyses/2026-12-18.md).

Transcripts: the two projects' sessions, read locally, not committed.
