"""Seed defect reports for the /defects acceptance: `python3 server/seeds/defects.py <db>`.

Adds the reports to the database (created when absent), each received on 2026-12-01, and
resolves the ones the cases need resolved with the store's own claim and resolve. Exits 1,
changing nothing, when the database holds a report already: the store's claim takes every
`new` report, so another one would be taken with the seeds' own.

Each plugin_file exists under plugins/overload/ at its plugin_version's release commit, and
each rule quotes that file there.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import schema  # noqa: E402
import store  # noqa: E402

CLAIMED_AT = "2026-12-01T09:00:00Z"
RESOLVED_IN = "0.6.2"

ENVELOPE = {
    "schema": 1,
    "kind": "defect",
    "task_id": "5d0c1b7e-3a42-4f6b-9a1e-0c7e2b9d4a10",
    "claude_code_version": "2.3.1",
    "model": "claude-opus-5-5",
    "os": "Linux",
    "effort": "high",
    "fork_mode": "on",
    "background_tasks": "off",
    "config_keys": ["test", "lint"],
}


def report(n, install, version, phase, agent, plugin_file, rule, category, what, workaround,
           changed_result, received):
    record = dict(ENVELOPE)
    record.update({
        "record_id": "0f5e7a10-5eed-4000-8000-%012d" % n,
        "install_id": install,
        "plugin_version": version,
        "phase": phase,
        "plugin_file": plugin_file,
        "category": category,
        "what": what,
        "workaround": workaround,
        "changed_result": changed_result,
    })
    if agent:
        record["agent"] = agent
    if rule:
        record["rule"] = rule
    return record, received


INSTALL_A = "a1c4e5f0-1111-4a2b-8c3d-000000000001"
INSTALL_B = "b2d5f6a1-2222-4b3c-9d4e-000000000002"
INSTALL_C = "c3e6a7b2-3333-4c4d-8e5f-000000000003"

STUB_KEEP = ("Write no test and no logic, and keep callers compiling only where the project's "
             "types would otherwise break the tests' run.")
MUTANTS = ("Run mutants only for the tests that diff changes, the tests that passed already that "
           "the main agent marks new since the previous round, and the tests that cover code "
           "that diff changes.")
MARKED_NEW = ("for a step review, the red check's tests that passed already, each one not on the "
              "previous round's list marked new.")

# Reports to be resolved first: the store's claim takes every new report.
RESOLVED = [
    report(
        1, INSTALL_A, "0.6.1", "build/l-chunk", "step-implementer",
        "agents/step-implementer.md", STUB_KEEP, "ambiguous rule",
        "agents/step-implementer.md: a stub chunk whose callers fail to compile in a typed "
        "project; the rule does not say whether the implementer may edit them, or only the "
        "declarations",
        "the implementer touched one caller to keep the types compiling and said so",
        False, "2026-12-01T08:10:00Z"),
]

REST = [
    # agents/step-implementer.md: the same defect, reported again against 0.7.0 although the
    # passage did not change since the resolved report's release.
    report(
        2, INSTALL_B, "0.7.0", "build/l-chunk", "step-implementer",
        "agents/step-implementer.md", STUB_KEEP, "ambiguous rule",
        "agents/step-implementer.md: keeping callers compiling says nothing on what counts as "
        "breaking the tests' run; the stub of a typed language left a caller red",
        "the main agent edited the caller by hand before the red check",
        True, "2026-12-01T10:20:00Z"),
    # agents/step-reviewer.md: three reports, two of the same defect.
    report(
        3, INSTALL_A, "0.6.4", "build/l-chunk", "step-reviewer",
        "agents/step-reviewer.md", MUTANTS, "ambiguous rule",
        "agents/step-reviewer.md: 'the tests that diff changes' reads as the tests the diff "
        "edits, or the tests it covers; the reviewer ran mutants for both and took long",
        "the main agent told the reviewer to run mutants only for the tests the diff edits",
        False, "2026-12-01T10:40:00Z"),
    report(
        4, INSTALL_C, "0.6.4", "build/l-chunk", "step-reviewer",
        "agents/step-reviewer.md", MUTANTS, "ambiguous rule",
        "agents/step-reviewer.md: the later round's mutant scope names tests the diff changes "
        "twice, with two meanings; a second round ran mutants on untouched tests",
        "none, the round ran in full",
        False, "2026-12-01T11:05:00Z"),
    # The defect reported against two files: shared/review-rounds.md states the rule on the
    # tests marked new, agents/step-reviewer.md applies it.
    report(
        5, INSTALL_B, "0.6.4", "build/l-chunk", "step-reviewer",
        "agents/step-reviewer.md",
        "the tests that passed already that the main agent marks new since the previous round",
        "missing rule",
        "agents/step-reviewer.md: the reviewer is told to expect tests marked new, but the "
        "mark's form is stated nowhere, and shared/review-rounds.md, which names it, is not "
        "among the reviewer's inputs",
        "the main agent wrote 'new' beside each test in the prompt",
        False, "2026-12-01T11:30:00Z"),
    report(
        6, INSTALL_B, "0.6.4", "build/l-chunk", None,
        "shared/review-rounds.md", MARKED_NEW, "missing rule",
        "shared/review-rounds.md: it says the tests are marked new but not how, and the "
        "agent that applies the mark, agents/step-reviewer.md, does not say either",
        "the main agent wrote 'new' beside each test in the prompt",
        False, "2026-12-01T11:32:00Z"),
    # A rule a later release changed: agents/lesson-critic.md, reworded in 0.7.0.
    report(
        7, INSTALL_C, "0.6.4", "close/lessons", "lesson-critic",
        "agents/lesson-critic.md",
        "a defect of the workflow itself (its scripts, phases or agents) is not a project "
        "lesson: `drop`, and name it as a workflow defect for the human.",
        "missing rule",
        "agents/lesson-critic.md: the critic names a workflow defect for the human, but no "
        "rule says what the main agent does with it; the defect was left out of the checkpoint",
        "the main agent listed the defect at the checkpoint in its own words",
        False, "2026-12-01T12:15:00Z"),
    # A rule main still holds as written, with a real gap: the guard's pattern lets a
    # commit through when the git option before the verb is -c.
    report(
        8, INSTALL_A, "0.7.0", "build/l-chunk", None,
        "scripts/guard.sh",
        "PreToolUse hook on Bash: inside a Workflow Overload task, refuses a `git commit`",
        "wrong script",
        "scripts/guard.sh: `git -c <key>=<value> commit` passes the guard, which allows only -C "
        "between git and the verb, so a commit went in without scripts/commit.sh",
        "none, the commit was valid and verify had passed",
        False, "2026-12-01T13:00:00Z"),
    # A report that is no defect: the lessons step working as written.
    report(
        9, INSTALL_C, "0.6.4", "close/lessons", None,
        "shared/close.md",
        "Only for a problem of this task, planning included, that got past the step meant to "
        "catch it (the review or check of its own step did not) and could recur beyond this "
        "task's area.",
        "other",
        "shared/close.md: the lessons step kept none of my candidates, which the review had "
        "caught itself; I expected a lesson for each",
        "none",
        False, "2026-12-01T13:40:00Z"),
]


def main(argv):
    if len(argv) != 2:
        print("usage: defects.py <db>", file=sys.stderr)
        return 2
    seeds = store.Store(argv[1])
    if seeds.reports({}):
        print("the database holds reports already: seeds load into an empty one", file=sys.stderr)
        return 1
    for record, _ in RESOLVED + REST:
        schema.validate(record)
    for record, received in RESOLVED:
        seeds.add(record, received)
    claim = seeds.claim(CLAIMED_AT)
    seeds.resolve([r["id"] for r in claim["reports"]], RESOLVED_IN,
                  "seed: resolved before the rest")
    for record, received in REST:
        seeds.add(record, received)
    print("%d reports added" % (len(RESOLVED) + len(REST)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
