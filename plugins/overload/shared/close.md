# Close

Every task ends here: an S task, the spec task of an L, a plan task, a change of a plan or spec, a build, a plan's acceptance: the slow tests, one final review, one round of lessons, the human's go, the merge. On S, on a task that decides on main (a spec, a plan, a change), and in an acceptance, you fix what the review finds; in a build of a spec the `overload:step-implementer` does, from a test that reproduces the finding. A task that decides on main, of docs only (specs, plans, their inputs, rules files, the backlog), has neither the slow tests nor the final review: its reviewer judged the spec or plan and its decision records, the human approved it at its checkpoint, which was its only one. An acceptance without fixes runs the slow tests and has no final review: it brings no code.

## 1. Sync and integration check — phase `close/check`

1. `bash <scripts>/sync.sh`: when main moved since the branch started or last took it in, it merges main into the branch without committing, and the journal's `base` becomes main's commit. A conflict goes to `shared/escalate.md`; on the human's go, resolve it on the branch. So does a submodule the script could not settle: record the human's choice with the command it prints for that state. While one is unsettled, never `git add -A` by hand: it would settle it in silence. A merge already under way (an interrupted session): finish it, from 2.
2. `bash <scripts>/verify.sh --integrate`: `check`, then the config's `check_integrate`, the tests too slow for every commit. With no `check_integrate` it runs `check` alone. `check` is skipped when nothing it tests changed since its last green run; `check_integrate` still runs. Red: fix it (you, or the step-implementer in a build of a spec, from a test that reproduces it when the failing test does not already) and verify with `--integrate` again; the script stops you at the third red in a row (`shared/escalate.md`). After a sync, a red may come from main rather than the branch: run the same command on main alone, in a worktree under a folder made with `mktemp -d` (`git worktree add --detach <dir> <main>`, removed afterwards). Red there too, it is another task's regression: `shared/escalate.md`, and the human decides.
3. Commit: the merge, with its fixes, as one commit (`Merge branch '<main>' into <branch>`, unless the project's rules say otherwise); otherwise each fix on its own. A green `verify.sh --integrate` on a committed tree, or the commit of the tree it checked, moves the phase to `close/review`; on a task that decides on main, of docs only, which the script tells from the branch's diff and says so, to `close/write` (5); on an acceptance without fixes, to `close/lessons` (3).

## 2. Final review — phase `close/review`

Run the `overload:code-reviewer` agent with:

- the intent, the spec or the plan: with a spec (the journal's `spec`), its path; on a plan task (the journal's `plan`, and no `item`), the plan's, and in an acceptance also the journal's path, whose log's `acceptance step` lines name the failures the fixes answer; otherwise the journal's path and its section *Intent*;
- the range: first round `<base>..HEAD`, with `base` from the journal; a later round, as `shared/review-rounds.md` says, the previous findings you fixed and `<sha>..HEAD`, `sha` being the HEAD the previous round reviewed;
- the config's `rules`;
- in a build of a spec, the command that shows how the recorded suites changed after the test-author handed them over: `bash <scripts>/suite.sh diff`. When the spec has one chunk, also the step reviewer's mandate: the tests cover the chunk, and none is vacuous.

At every round, keep the reviewer's output and log the round with the HEAD it reviewed, as `shared/review-rounds.md` says. For each finding:

- **blocking, one right answer**: fixed (by you, or by the step-implementer in a build of a spec), starting from a test that reproduces it when it is a bug; verify; commit the fixes on their own; then a new round on the new range;
- **blocking, needs judgment**: under *Open findings*, for the checkpoint;
- **not blocking**: through *The backlog filter*, below.

A round that still finds blocking issues after the third goes to `shared/escalate.md`. You may reject a finding: write why under *Open findings*, and the human sees it.

### The backlog filter

It takes every non-blocking finding and every defect the task met, yours included, at the latest before the checkpoint. The first case that holds decides:

- **a problem the human accepted with *skip*, or a lesson that stayed red**: a candidate, already decided by them;
- **a feature or a study**: a candidate; whether it is worth a task is the human's to say;
- **small, on lines the task changed**: one right fix, a few lines, no choice of behavior. Fix it now (you, or the step-implementer in a build of a spec), a bug from a test that reproduces it. One round per task, even when the human sends it back at the checkpoint: all those known by the end of the first review round, in one commit of their own after a green verify, before the new round when a blocking finding calls for one, and with no new round for them alone: log it (`journal.sh log "small fixes: <commit>"`). One found later goes on to the next cases;
- **a defect that happened**, in real use or during the task, and not because someone provoked it to try the code: a candidate;
- **a defect that loses work, data or money**, or a security defect with a plausible vector, even one only read in the code: a candidate;
- **anything else**, a cleanup or a defect reproduced on purpose included: dropped.

Note each under *Backlog candidates* in the journal, with its source (`code-reviewer`, main agent) and, for a defect, its evidence (`happened`, `reproduced` or `read`); a fixed or a dropped one in one line that starts with `fixed:` or `dropped:`.

## 3. Lessons — phase `close/lessons`

Only for a problem of this task, planning included, that got past the step meant to catch it (the review or check of its own step did not) and could recur beyond this task's area. A defect of the workflow itself is no lesson: it follows *A defect of the workflow* in the rules of every task. The candidates are in the journal's *Lesson candidates*. Prefer a check, a script or a lint rule to written text; propose also to retire a rule of the area that proved useless or superseded. No proposal: skip to 4.

Write the proposals to a file outside the repository, one per lesson: its text as it would land, where it lands (file and section, or the check and what it refuses), the evidence (a commit, a finding quoted as it came, a check's output, a `file:line`), and the step that found the problem and the one meant to catch it. Run the `overload:lesson-critic` agent with that path only. Apply the verdicts you accept; a `revise` or `drop` you reject keeps its reason. A spec or plan task that reaches this step from the review took its lessons to its checkpoint already: here, only the candidates noted since.

## 4. Summary and checkpoint — phase `close/checkpoint`

One message to the human:

- what changes and why, in a few lines, and the diff's stat (`git diff --stat <base>..HEAD`); in a build, the chunks as the spec ticks them; in an acceptance, each step's outcome, the fixes with the step each answers, and the failures left for a revision of the plan;
- the last verify's result, and `check_integrate`'s;
- the findings that need their judgment, and those you rejected, with the reason;
- the small defects fixed in the one round of *The backlog filter*, one line each, saying whether a later review round saw them;
- the backlog candidates that *The backlog filter* (2) lets through, each with its source and, for a defect, its evidence, after you compared them with the config's `backlog` file (an empty one has no items): a candidate that matches an item says so, already there or already dropped, with the item's date and reason;
- the findings the filter dropped, one line each, so they can take one back;
- the lessons the critic kept, each with its verdict; a dropped one as a single line, so they can take it back.
- what a workaround of the workflow changed in their result (a test, a step or a review less, a choice the spec does not make), as what was done to their code;
- with telemetry on, the reports to the maintainer, as `bash <scripts>/telemetry.sh defects` prints them, since that is what leaves: the human may drop one (`telemetry.sh defects drop <n>`, then list again, since the numbers move). On their go, at this checkpoint or at the one that lists them in place of it, `telemetry.sh defects send`;
- on an item of the plan, the unknowns it ticked, each with its answer, and those the plan gives it still open;
- on an item of the plan, the revisions the task found (the log's `revision:` lines) and, in a build, the spec's *Plan revisions*, each in one line: a revision of the plan, which goes through `/overload:task <plan> <the change>` after this merge, if the human wants it.

Then stop and wait. The human gives the go and picks the lessons and backlog items to keep, or asks for changes: on S you are back in `s/implement`; on a spec task the spec goes back to `phases/l-plan.md` from 1, on a plan task or a revision the plan to `phases/plan.md` from 1, on a drop to `phases/change.md`, *A drop*, from 1; in an acceptance, a step to run again or a fix to make goes back to `phases/acceptance.md` from 1, phase `a/run`; in a build of a spec the changes are one more chunk, a correction of the spec (`phases/l-chunk.md`, *A spec correction*), which goes through that file from its first step, then this file again from 1. Set the phase accordingly. Log their words.

## 5. Lessons and backlog — phase `close/write`

With telemetry on, once the human has picked, record the counts: `bash <scripts>/telemetry.sh event lessons proposed=<n> kept_by_critic=<n> kept_by_human=<n>`, the lessons and retirements given to the critic, those it kept or revised, those the human approved; then `event backlog` with the candidates, a dropped one the human took back included, those not already in the `backlog` file nor dropped from it, and those the human approved. None of either: zeros.

Write the approved lessons where they land, apply the approved retirements, and add the approved backlog items to the config's `backlog` file (if missing, create it with its heading, `# Backlog`) where its own rules put a new item, its header or its sections, else at its end; one item per entry: what, why, source. The rule, not its story: `git blame` gives the task and the date. Verify and commit the lessons on their own, then the backlog items on their own. A task that works an item of the backlog, as its intent names it, removes the item in a commit of its own; the file stays, its heading at least. A lesson that stays red goes to the human: retry, or skip, and the lesson leaves the task as a backlog item.

In a build, set the spec's `status: done` in the last of these commits, or in a commit of its own when nothing was approved; the task that ends an item of the plan, an S or a build, ticks it in the same commit.

## 6. Integrate — phase `close/integrate`

`bash <scripts>/integrate.sh`. It asks the human's permission; it merges with `--no-ff`, drops the journal and deletes the branch and its suite. It refuses a branch that does not hold main, after bringing main up to its upstream, and one where `check_integrate` has not run green since main last moved: run step 1 again, then integrate. Any other refusal leaves main as it was: go to `shared/escalate.md`. Then tell the human it is merged, in one line, with the merge's subject. After a spec task, add that `/overload:build <spec>` builds it, best in a new session (`/clear` first): the build starts from the spec, and needs none of this session's context. After a plan task, a change of a plan or spec, or a task that ends an item, add the plan's next item and its command, if a plan is open, which `bash <scripts>/status.sh` now prints on main, to run best after a `/clear` too. After an acceptance, say the plan is done; or, with a step failed, that `/overload:task <plan> <the change>` revises it with the items the failures call for, and that `/overload:build <plan>` runs every step again once they are ticked. With telemetry on, end with the reports to the maintainer met since the checkpoint, as `bash <scripts>/telemetry.sh defects` now prints them, if any: they leave at the session's end, unless the human drops one first (`telemetry.sh defects drop <n>`).
