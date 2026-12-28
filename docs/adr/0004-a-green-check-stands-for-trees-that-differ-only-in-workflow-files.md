# 0004: A green check stands for the trees that differ from its own only in workflow files

- Status: accepted
- Date: 2026-12-28

## Context

`commit.sh` commits only a tree `verify.sh` recorded as verified, and until now that meant the config's `check` had run on that very tree. A commit of the backlog, a spec, a plan or its inputs, which most projects' `check` does not read, paid for a full `check`, and so did a second verify of an unchanged tree. Some projects do check those files, with a Markdown linter or a formatter over the whole tree, or read an input in a test, and no script can tell from the command.

## Decision

A tree is verified when `check` ran green on it, or on a tree that differs from it only in workflow files: the backlog, `.workflow/specs/`, `.workflow/plans/` and `.workflow/inputs/`. The config, the rules files and everything else make `check` run. The last green run of `check` is recorded with its command and outlives a red and a merge; a red of `check` on a tree it could have skipped drops it. A project whose `check` reads workflow files sets `check_workflow_files = true`, and then only an unchanged tree skips. Only `check` is skipped, never the recorded tests or `check_integrate`.

## Alternatives

- **The skip off by default**: no project loses a check it needs, but few would turn it on. With `/overload:setup` turning it on for new projects, the existing ones still go without until someone adds a line.
- **A list of paths each project extends**: a wrong glob would let unchecked code through.
- **Dropping the record at the merge**: a green never outlives its task, but each task pays a full `check`, even one that writes only a spec.
- **Doing nothing**: a full `check` for each document commit.

## Consequences

Tasks that change only workflow files commit and close without running `check`, once it has been green; one that adds a decision record or a rule runs it. A project whose `check` reads workflow files must say so in its config. A green can be older than a change of the environment that the tree does not show (a dependency, an ignored file): `verify.sh --force` runs `check` again. A new kind of workflow file joins the list only if no project's `check` is expected to read it.
