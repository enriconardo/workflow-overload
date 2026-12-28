---
status: approved
branch: docs/scripts/verify-skip-spec
inputs: none
depends_on: plugins/overload/scripts/verify.sh, plugins/overload/scripts/lib.sh, plugins/overload/scripts/commit.sh, plugins/overload/scripts/integrate.sh, plugins/overload/scripts/restart.sh, plugins/overload/scripts/status.sh, plugins/overload/agents/setup-explorer.md, plugins/overload/skills/setup/SKILL.md, plugins/overload/shared/close.md, README.md, tests/helpers.sh, tests/scripts.test.sh, tests/suite.test.sh, tests/plan.test.sh, .workflow/backlog.md
---

# `verify.sh` skips `check` when nothing it tests changed since its last green run

## Why

`verify.sh` runs the config's whole `check` at every call. Two kinds of call in every task gain nothing from it, and a third kind comes back at each chunk of a build:

- **Only workflow files changed.** The owner saw it opening `chore/repo/parallel-check`: a commit of the backlog alone runs the whole `check` again. So does each commit of a spec, a plan or their inputs, which is all that the spec task of an L and a plan task commit.
- **Nothing changed.** `shared/close.md` step 2 runs `verify.sh --integrate` on a committed tree that is often the one the last verify found green.
- **A chunk's tick.** `skills/build/phases/l-chunk.md` step 6 ticks the chunk in the spec, then verifies and commits, right after the green verify of its step 4: when the step review asks for no change, only the spec differs. That is up to one useless `check` per chunk.

This repository's `check` takes about a minute (README, *Checks*); the study entry of `.workflow/backlog.md` counts 32 runs of `check` in a build of 10 chunks. How many of those had nothing to test was not measured.

## What

### The last green run of `check`

`verify.sh` keeps, in `.git/overload/last-check`, the last run of `check` that was green and changed no file: the tree it ran on and the command it ran. It is a record of its own, beside `verified`, whose format and readers do not change: `verified` still names the tree that may be committed, which a skip can now record too.

- **Written** when `check` really ran, exited 0, and the whole verify left the tree as it was, even when the recorded tests or `check_integrate` are red after it. A skip does not write it: the record always names a tree `check` ran on.
- **Kept** by a red verify, by `integrate.sh` after the merge, and by `restart.sh`, which go on deleting what they delete today.
- **Deleted** when `check` ran on a tree it could have skipped (below) and it was red, or the verify changed a file: the same content gave two outcomes, so the green no longer counts.
- With an empty `check`, it is neither read, written nor deleted.

The command is the value in force, `OVERLOAD_CHECK` included.

### When `check` is skipped

`verify.sh` skips `check` when `check` is not empty, `--force` is not given, the record exists, its command is the one in force, and one of these holds:

1. the working tree is the record's tree;
2. `check_workflow_files` is `false`, and every path that differs between the record's tree and the working tree is a **workflow file**: the config's `backlog`, or a path under `.workflow/specs/`, `.workflow/plans/` or `.workflow/inputs/`, and not one of the config's `rules` (an entry, or a path under an entry that is a folder). Added, changed and deleted paths all count, a rename as both its paths.

In any other case `check` runs, as today: `.workflow/config` or a rules file changed, any other file changed, or git cannot compare the trees (the record's tree was pruned by `git gc`). The comparison reads `git diff`'s exit status: an error is never taken for "no difference".

### What a skip does

Everything after `check` goes on as after a green `check`: the recorded tests run, `--integrate` runs `check_integrate` where it does today, and a green verify writes `verified` (and `verified-integrate`), resets the red streak, records the telemetry event `verify` with `result=green` and moves the phase. A red of the recorded tests or of `check_integrate` after a skip is a red like any other, and does not delete `last-check`.

The last line says what was skipped, in the list of what ran:

- `verify: green in 0s (check skipped: nothing changed since its last green run); tree … recorded (full output: …).`
- `verify: green in 0s (check skipped: only workflow files changed since its last green run, see check_workflow_files); tree … recorded (full output: …).`
- with more run after it: `(check skipped: …, the recorded tests, check_integrate)`.

### `--force`

`verify.sh --force` runs `check` whatever the record says; it combines with `--integrate` and `--lines` in any order. The usage line names it. `/overload:setup` step 3 uses it, since it has to try the command on main.

### The config key

`check_workflow_files`, `true` or `false`, default `false`: whether `check` runs when only workflow files changed. `true` is for a project whose `check` reads them, such as a Markdown linter. It has no effect on a tree in which nothing changed. Another value in the config is refused, as `telemetry`'s is: `'check_workflow_files' is true or false, not '<value>'.` From `OVERLOAD_CHECK_WORKFLOW_FILES`, which no script validates, any value but `false` counts as `true`: `check` runs.

### Out of scope

- Skipping the recorded tests or `check_integrate`.
- A list of files a project can extend, and running `check` on part of the tree.
- The telemetry's schema and the server: a skip counts as a green with its seconds, so the counts of `verify` mix skips and real runs, and neither the gain of this change nor the runs the study entry of the backlog counts can be read from them. Accepted: a count of the skips needs a new field on the server.
- The version bump of `plugin.json`, which is the release's.

## Decisions

- **The owner: a `true`/`false` key lets a project refuse the skip, and the skip is on by default** ("confermo L e le tre proposte"). Accepted risk: a project already configured whose `check` reads workflow files skips checks it needs until it sets the key; a formatter over the whole tree (`prettier --check .`, in the README's own example) may be such a `check`. The loss shows late, as a red of a later task or of the CI, so the skip's line names the key. Against: off by default, safer, but few would turn it on; off by default with `/overload:setup` writing the key that allows the skip, which keeps existing configs safe and gives new ones the gain, but leaves every existing project without it until someone adds a line, and makes a plugin before 0.8.0 refuse every new config; no key, which leaves such a project without a remedy.
- **The owner: the last green tree survives the merge**, so that the next task can use it. Accepted cost: a green of days before still counts when the environment changed since (a dependency, a file git ignores). Against: deleting it with `verified`, which costs each task a full `check` even when it writes only a spec.
- **The owner: the skip holds at the close too, for `check` only**; `check_integrate` and the recorded tests run as today. Against: always running `check` at the close, which keeps the most common useless run.
- **The key is a switch, not a list of paths.** A list would also let a project skip `check` for its docs, which nobody asked for, and a wrong glob would pass unchecked code.
- **A record of its own, not `verified` kept after a red.** `commit.sh`, `integrate.sh` and `status.sh` read `verified` as "this tree may be committed", which a red must revoke; and `verified` also records trees that were never checked (an empty `check`).
- **The record names the tree `check` ran on, not the last one recorded.** Both give the same skips; only the first can be read as evidence of a run.
- **The command is part of the record.** A change of `check` in the config already changes the tree, but `OVERLOAD_CHECK` does not: without the command, a green of a session's reduced command would stand for the project's.
- **A red on a tree that could be skipped deletes the record.** Otherwise a red under `--force` would turn green by running `verify.sh` again without it.
- **The rules files make `check` run**, as `.workflow/config` does, though `docs_only` counts them as documents: a `CLAUDE.md` or a folder of records can be anywhere, and a project's checks may read them. The two lists stay apart for this reason.
- **Inputs are in the list**, as the backlog entry has them. A project whose tests read a file under `.workflow/inputs/` sets the key to `true`; the README says so.
- **A pruned tree makes `check` run**, with no ref to keep it alive: git keeps an unreferenced object about two weeks by default, and the cost is one run.
- **Doing nothing** costs a full `check` for each document commit and each close.
- Decision record: `docs/adr/0004-a-green-check-stands-for-trees-that-differ-only-in-workflow-files.md`.

## Test cases

In `tests/scripts.test.sh`, with a `check` that leaves a trace of each run outside the tree. *Runs* and *skips* are about `check`; every verify is green unless said.

1. A green verify, then another on the same tree: skips, prints `verify: green` and `check skipped: nothing changed since its last green run`; the tree is verified (`is_verified`).
2. After a green verify, a change to the backlog, a new file under `.workflow/specs/`, one under `.workflow/plans/` and one under `.workflow/inputs/x/`, each alone and then all together: skips, prints `check skipped: only workflow files changed since its last green run, see check_workflow_files`, and `commit.sh` commits that tree. The deletion of a committed spec: skips.
3. A backlog at another path (`backlog = docs/todo.md`): a change to it skips; a change to `.workflow/backlog.md` then runs.
4. After a green verify, each alone runs: a change to `README.md`; a workflow file and `README.md` together; `.workflow/config`; `CLAUDE.md`, in `rules`; a file under `docs/adr/`, with `rules = docs/adr/`; another file under `.workflow/`; a source file moved into `.workflow/specs/`.
5. With `rules = CLAUDE.md, .workflow/specs/`, a change to a spec: runs.
6. A green verify, a red on a changed `README.md`, then the change undone: skips, and the tree is verified again. During the red the tree is not verified and the streak is 1; after the skip it is 0.
7. `--force` on an unchanged tree: runs; with `--force --integrate` and `--integrate --force`, `check` and `check_integrate` both run.
8. `check` red under `--force` on an unchanged tree (its outcome set by a file git ignores): red; the next verify without `--force`, with the cause still there, runs and is red. The same when the forced `check` changes `README.md` instead of failing, put back before the next verify.
9. The commands differ: a green with `OVERLOAD_CHECK` set to another command, then a verify without it on the same tree: runs.
10. An empty `check`: a verify, then `OVERLOAD_CHECK` set to a command on the same tree: runs. The last line of a verify with an empty `check` is today's, on a second run too.
11. `check_workflow_files = true`: a change to a spec runs; an unchanged tree skips. `OVERLOAD_CHECK_WORKFLOW_FILES=yes` on a change to a spec: runs.
12. `check_workflow_files = maybe` in the config: `verify.sh` refuses it with the message above.
13. With `check_integrate` set and an unchanged tree, `verify.sh --integrate`: skips `check`, runs `check_integrate`, and moves `close/check` to `close/review`; with `check_integrate` red: red, `red … on check_integrate`, and the next `--integrate` skips `check` and runs `check_integrate` again.
14. `check` green and `check_integrate` red on a tree never checked before: the next `--integrate` on it skips `check`.
15. A recorded suite and an unchanged tree: skips `check`, runs the suite; a suite that is red makes the verify red. On a build's chunk: a green verify, the chunk ticked in the spec, then a verify that skips `check` and runs the suite, and `commit.sh` moves the phase to the next chunk.
16. After `integrate.sh`, a new task that adds only a spec: its first verify skips. After `restart.sh` on a tree that differs from the last green one only in workflow files: skips.
17. The record's tree is unknown to git (its hash replaced by one of no object), and `README.md` or only a spec changed: a verify runs and is green, with no error printed by git.
18. With the telemetry on, a skip records one `verify` event with `result=green`.
19. An unknown option prints the usage, which names `--force`.
20. Case 8 with only workflow files differing from the record's tree: `check` red under `--force`, then a verify without it runs; the same when the forced `check` changes a workflow file instead of failing.

The existing test of the config's keys (`test_the_phases_and_agents_name_only_the_config_s_keys`) covers the key in `setup-explorer.md` and the README. An existing test that needs `check` to run twice on one tree uses `--force`; none changes what it asserts otherwise.

## Docs

- `plugins/overload/scripts/verify.sh`: its header says when `check` is skipped, what `--force` does and what `last-check` holds.
- `plugins/overload/scripts/lib.sh`: the comments on `verified_file`, `is_verified` and the state folder, which say "the tree the last green verify checked".
- `tests/helpers.sh`: unsets `OVERLOAD_CHECK_WORKFLOW_FILES` with the session's other variables.
- `plugins/overload/skills/setup/SKILL.md`, step 3: `verify.sh --force`, and why; the line of `check_workflow_files` is written only when it is `true`, the one exception to a line for each key, since a plugin before 0.8.0 refuses the key.
- `plugins/overload/agents/setup-explorer.md`, *The keys*: `check_workflow_files`, after `check`: `true` when `check` reads the backlog, specs, plans or inputs (a Markdown linter or a formatter over the whole tree, a test that reads an input), with the file that shows it; `false` otherwise, with what shows that `check` does not read them. The row is always there; the setup writes the line only when it is `true`.
- `plugins/overload/shared/close.md`, step 2: `check` is skipped when nothing it tests changed; `check_integrate` still runs.
- `README.md`: the example config and the table (*Configuration*) with the key and the version that knows it, 0.8.0; *`check`*, that `verify.sh` runs it before every commit unless only workflow files changed since its last green run, when to set the key (a Markdown linter, a formatter over the whole tree such as `prettier --check .`, a test that reads an input), and `--force` after a change of the environment, which the tree does not show; the row of `.git/overload/` in the list of files; *Merge* (step 7 of the L's spec path) and the opening paragraph and step 1 of *Close*, which say that `check` runs.
- `.workflow/backlog.md`: the entry leaves with the build.
- `docs/adr/0004-a-green-check-stands-for-trees-that-differ-only-in-workflow-files.md`: new, committed with this spec, not by its chunks.

## Chunks

- [x] 1. Record the last green `check`, skip it on an unchanged tree, add `--force` (test-first): `plugins/overload/scripts/verify.sh`, `plugins/overload/scripts/lib.sh`, `plugins/overload/skills/setup/SKILL.md` (`verify.sh --force` and why), `plugins/overload/shared/close.md`, `README.md` (`--force` after a change of the environment, the `.git/overload/` row, *Merge* and *Close*), `tests/scripts.test.sh`; cases: 1, 6, 7, 8, 9, 10, 13, 14, 18, 19
- [ ] 2. Skip `check` when only workflow files changed, behind `check_workflow_files` (test-first): `plugins/overload/scripts/verify.sh`, `plugins/overload/scripts/lib.sh`, `plugins/overload/agents/setup-explorer.md`, `plugins/overload/skills/setup/SKILL.md` (the key's line only when `true`), `README.md` (example, table, *`check`*), `tests/helpers.sh`, `tests/scripts.test.sh`, `.workflow/backlog.md`; cases: 2, 3, 4, 5, 11, 12, 15, 16, 17, 20
