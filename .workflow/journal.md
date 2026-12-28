# Task journal

branch: docs/scripts/verify-skip-spec
tier: L
command: task
phase: close/check
base: 52b80e8
started: 2026-12-28T12:22:17Z
verify_red_streak: 0

spec: .workflow/specs/2026-12-28-verify-skip-check.md

## Intent

### Intent

#### Problem
`verify.sh` runs the config's whole `check` even when nothing that check tests has changed since the last green run: a commit of only workflow files, or a verify of a tree already checked.

The backlog item this task works, as the file writes it:

- **`verify.sh`: no `check` when only workflow files changed.** A commit that touches only the backlog, specs, plans or their inputs runs the whole `check` again. `verify.sh` could compare the working tree with the last green tree and, when only those files differ, record the new tree without running `check`. To settle: the last green tree must outlive a red, which today deletes `verified`; `.workflow/config` and the rules files stay out of the list; a project whose `check` reads those files (a Markdown linter) needs a way to refuse the skip. Source: the owner, opening `chore/repo/parallel-check`.

The owner's request: that entry, "compreso il caso in cui nessun file è cambiato" (including the case where no file changed).

#### Goal
When the working tree differs from the last tree `check` was green on only in workflow files (the backlog, specs, plans, their inputs), or not at all, `verify.sh` records the tree as verified without running `check`.

#### Decisions of the owner
Proposed in the brainstorm and confirmed ("confermo L e le tre proposte"):
1. A `true`/`false` key of `.workflow/config` lets a project refuse the skip; the skip is on by default. `/overload:setup` proposes turning it off where the project's `check` reads those files (a Markdown linter). Accepted risk: a project of that kind already configured skips checks it needs until it sets the key. When no file changed, the skip holds even with the key off.
2. The last green tree survives the merge of a task, so that the next task can use it. Accepted cost: a green of days before still counts when the environment changed in the meantime (a dependency, a file git ignores).
3. The skip holds at the task's close too, but for `check` only: `check_integrate` and the recorded tests of the chunks run as today.
4. Tier L.

#### Defaults stated to the owner, who raised no objection
- The comparison is with the last tree `check` really ran green on, and only when the command is the same. Without one, `check` runs.
- The last green survives a red, except when `check` itself fails on a tree it could have skipped: then it is deleted, so that a rerun does not turn the red into a green.
- An option of `verify.sh` forces `check` to run; `/overload:setup`, which has to try the command, uses it.
- `.workflow/config` and the rules files always make `check` run.
- The last line says `check` was skipped and why. For the telemetry it stays an ordinary green, with no change to the server.

#### Constraints
The project's rules (CLAUDE.md): scripts need only bash, git and python3; a script change starts with a failing test in `tests/scripts.test.sh`; a new config key goes in `CONFIG_KEYS`, `config_default`, `agents/setup-explorer.md` and the README's *Configuration*.

## Open findings

## Lesson candidates

## Backlog candidates

- **Telemetry: count the skips of `check`.** `verify.sh` will record a skip as an ordinary green, so `verify`'s counts and seconds mix skips and real runs: the gain cannot be measured, and the study of the chunk's verify loses its base. Needs a field in `server/schema.py`. Source: spec review of 2026-12-28-verify-skip-check, objection 6.

## Log

- 2026-12-28T12:22:17Z opened on 52b80e8 of main
- 2026-12-28T12:22:18Z map: .git/overload/kept/docs/scripts/verify-skip-spec/map.md
- 2026-12-28T12:23:31Z owner: 'confermo L e le tre proposte' (tier L; skip on by default with a key to refuse it; last green kept after the merge; skip of check at the close too)
- 2026-12-28T12:24:06Z size: 2 chunks, fits one L
- 2026-12-28T12:26:46Z spec-review-03a7b3b4bae9: .git/overload/kept/docs/scripts/verify-skip-spec/spec-review-03a7b3b4bae9.md
- 2026-12-28T12:26:46Z spec review round 1 on 03a7b3b4bae966318213646925624b22c6ec310f: 0 blocking
- 2026-12-28T12:26:46Z 6 minor objections and 5 gaps accepted and fixed; the default of the key (skip on, owner's ruling) goes back to the owner at the checkpoint, with the alternative of the setup turning it on
- 2026-12-28T13:00:14Z owner: 'approvo la spec e la voce di backlog, procedi col merge' (skip on by default confirmed; backlog item on the telemetry's skip count approved)
