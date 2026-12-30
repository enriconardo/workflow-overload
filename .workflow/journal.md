# Task journal

branch: refactor/agents/build-review-time
tier: S
command: task
phase: close/write
base: e9b6ab0
started: 2026-12-30T08:30:18Z
verify_red_streak: 0

## Intent

Problem: in a measured build, the agents spent about 16 minutes on mutants run in series, on whole-suite runs that verify repeats at once, and on mutants in the final review that the step reviews had already run. Also, step-test-author.md invites a read its hook refuses.

Goal: change the agents' instructions so that this time is not spent, and the contradiction is gone. Four backlog items, worked together (quoted below).

Constraints: instructions only (step-reviewer.md, step-test-author.md, step-implementer.md, code-reviewer.md; close.md only if it needs it); no script. Imperative, short, one place per rule.

Decisions, proposed by the main agent and confirmed by the owner ("ok"):
- Tier S; the four items together. "No red check after a finding whose mutant showed the red" stays out: a task of its own.
- Mutants run at the same time, each in a copy of its own, only when their runs share nothing (a port, a database, a container); otherwise one at a time. A survivor is judged on the tests concerned, not the whole suite.
- In the final review of a build of more than one chunk, no mutants, but on the tests of fixes made after the step reviews, which no step review saw. The check that a bug fix's test fails without the fix always stays.
- Accepted losses: a vacuous test that only the whole change shows may slip; a red in another area shows at verify, a round later.

Backlog items, as the file writes them:

- **`step-test-author.md`: the declarations it may read.** The line before the hook's sentence still invites reading the published type declarations of the code the chunk changes, which the hook refuses when the chunk names them; it could say those the chunk does not name. Source: final review of `feature/hooks/test-author-read-guard` (code-reviewer).
- **The step review's mutants: in parallel copies, on the tests concerned.** `step-reviewer.md` asks for one mutant at a time and for a finding whose mutant leaves "every test" green, so a reviewer may run them in series and each survivor on the whole suite. In a build, chunk 1's first review took 19.6 minutes, 3.2 of them the model's: 33 mutants in series took 5, then 8 survivors on the whole shell suite about 9, and all 8 stayed green. The main agent then asked, on its own, for independent mutants at the same time, each in a copy of its own; the reviewers after it also kept to the tests of the scripts concerned, and the first reviews of chunks 2 and 3 took 3.9 and 4.7 minutes. The rule should say both. Lost: the certainty that no other test catches a survivor, at worst a redundant test. Expected: 9 to 10 minutes on that build. Source: the owner, on the time analysis of the build of `fix/scripts/submodule-moved-by-main`.
- **No whole suite at the end of an agent's work, right before verify.** Four times in a build an agent of a chunk ran the whole shell suite as its last check and `verify.sh` ran it again on the same tree: 4.2 minutes. `step-test-author.md` already asks for the chunk's tests only, yet three of the four runs were its own; `step-implementer.md` asks for "the project's other tests the change can touch". Both could say that verify runs the whole suite next, as the main agent wrote in some of its later prompts. Lost: a red in another area shows one step later, and costs a round back to the agent. Expected: about 4 minutes on that build. Source: the owner, on the time analysis of the build of `fix/scripts/submodule-moved-by-main`.
- **No mutants in the final review of a build of more than one chunk.** The step reviews already ran them chunk by chunk, and `close.md` gives the final review their mandate only when the spec has one chunk; `code-reviewer.md` does not say so. In a build of three chunks its 18 mutants took 3.3 of its 8 minutes: 5 survived, one already known, and the backlog filter dropped the other 4. Its scenarios stay: they confirmed a loss of work in `restart.sh`. Lost: test gaps like those 4, and a vacuous test that only the whole change shows. Expected: about 3 minutes on that build. Source: the owner, on the time analysis of the build of `fix/scripts/submodule-moved-by-main`.

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-30T08:30:18Z opened on e9b6ab0 of main
- 2026-12-30T08:33:44Z close-review-8b415bc9d1c1: .git/overload/kept/refactor/agents/build-review-time/close-review-8b415bc9d1c1.md
- 2026-12-30T08:33:45Z final review round 1 on 8b415bc9d1c118ac3c60c94c3a0623440a080991: 0 blocking
- 2026-12-30T08:35:27Z small fixes: c66159e
- 2026-12-30T08:35:50Z checkpoint: the owner gives the go: "ok, procedi con il merge"
