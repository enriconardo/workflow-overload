# Task journal

branch: docs/repo/green-tests-study
tier: S
command: task
phase: close/check
base: 6fb2348
started: 2026-12-22T08:27:09Z
verify_red_streak: 0

## Intent

##### Intent: study the tests step-test-author writes that pass before the code

Backlog item worked (.workflow/backlog.md):
- **Study: tests the step-test-author writes that pass before the code.** (the entry as the file writes it; it is removed from the backlog by this task)

Problem: at a valid red check, part of step-test-author's new tests already pass (`red_check.not_red`: 34 in a build of 6 valid red checks, 15, 4 and 2 in three others). The agent's rule allows them on purpose (plugins/overload/agents/step-test-author.md, *The valid red*), and step-reviewer runs a mutant for each one (plugins/overload/agents/step-reviewer.md). step-test-author is the costliest agent of the 2026-12-18 round ($42.48 of $287.09, Opus).

Goal: a study note that says what those tests are (behavior the repository already has, cases a stub happens to satisfy, duplicates of another chunk's, other), what they cost (their writing and the step review's mutants), what their mutants caught; whether the test-author's instructions should ask only for tests that fail against the stubs, or say why one may pass; whether these tests are worth having at all (the owner's question: "servono davvero tutti questi test? è un valore aggiunto importante o uno scrupolo eccessivo?"); then where the test-author's cost goes, as ground for the model question.

Decisions of the human (2026-12-22):
- Deliverable: the study only, docs/studies/2026-12-22-<name>.md, and the backlog entry removed ("si ok"). A change of the agent's instructions or model is a task of its own. Tier S, docs only.
- Sample: every build of the transcripts with new tests that pass at the red check, 0.6.x to 0.7.0, versions stated; the run records stay the source of the costs ("ok").
- The cheaper model: the owner's proposal, "potresti darmi un prompt apposito che faccio girare nell'altro repo, e poi ti passo l'output necessario": a prompt to run in the private project's repository, re-running the test-author on a cheaper model on chosen past chunks; its output, given back by the owner, goes into the study.
- Sources: the telemetry's run records, read-only, named by record_id; the local transcripts of the private project (allowed by the owner), read locally and not committed. Constraint (CLAUDE.md, public repo): the note never names that project, its paths, files or tests; a test may be described in generic terms ("an existing route answers 404 to an unknown id"), with categories and numbers ("ok").

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-22T08:27:09Z opened on 6fb2348 of main
- 2026-12-22T08:27:18Z human: 1) 'potresti darmi un prompt apposito che faccio girare nell'altro repo, e poi ti passo l'output necessario'; 2) 'si ok'; 3) 'ok'; 4) 'ok'; asked: 'servono davvero tutti questi test? è un valore aggiunto importante o uno scrupolo eccessivo?'
