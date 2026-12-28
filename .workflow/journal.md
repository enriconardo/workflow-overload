# Task journal

branch: chore/repo/parallel-check
tier: S
command: task
phase: close/review
base: 6a42e89
started: 2026-12-28T10:15:40Z
verify_red_streak: 0

## Intent

Problem: the config's `check` runs its suites one after the other and takes 319 to 330 s, at least once per commit.
Goal: about a minute, with every test and check still run, and a red in any part failing the whole with readable output.
Constraints: server/server.py and what the plugin installs do not change; bash, git and python3 only; `tests/run.sh [pattern]` keeps its filter, its canary and each test's output in one block.

Decisions (the human confirmed tier S and this plan):
- The tests' servers use a short `poll_interval` in `serve_forever` (server/tests/test_server.py, test_admin.py, test_deploy.py, tests/test_defects_packet.py): measured, it takes about 40 s off the server suite, 85 to 46 s.
- `tests/run.sh` runs its tests in parallel, one per core.
- A new `tests/check.sh` runs shellcheck, the shell tests, the Python suites (the server's one process per module) and the JSON check at the same time; the failed parts' output goes last, since verify.sh shows the last 80 lines.
- The config's `check` becomes `bash tests/check.sh`; CLAUDE.md and the README follow.
- The CI keeps its separate steps ("CI com'è").
- In a separate commit, the backlog loses the item this task works and gains, in the wording the human approved:
  **`verify.sh`: no `check` when only workflow files changed.** A commit that touches only the backlog, specs, plans or their inputs runs the whole `check` again. `verify.sh` could compare the working tree with the last green tree and, when only those files differ, record the new tree without running `check`. To settle: the last green tree must outlive a red, which today deletes `verified`; `.workflow/config` and the rules files stay out of the list; a project whose `check` reads those files (a Markdown linter) needs a way to refuse the skip.

The backlog item worked:
- **The config's `check` runs its suites one after the other.** A verify takes 319 to 330 s, at least one per commit, of which `unittest discover -s server` is about 84 s, `unittest discover -s tests` about 19 s, and `tests/run.sh` most of the rest. The suites are independent: run them at the same time, and split `tests/run.sh`, whose tests each have a repository of their own, into parallel parts, with a red in any part failing the whole and its output kept readable. Source: `fix/server/admin-robustness` (main agent).

## Open findings

## Lesson candidates

## Backlog candidates

- `verify.sh`: no `check` on a tree already green. The close's `verify.sh --integrate` runs `check` again on the tree the commit's verify just checked (52 s, then 49 s in this task): with the tree equal to the last green one, only `check_integrate` is left to run. Source: the owner, on this task ("partono decisamente troppe volte").

## Log

- 2026-12-28T10:15:40Z opened on 6a42e89 of main
- 2026-12-28T10:46:00Z close-review-fc4abcaa281b: .git/overload/kept/chore/repo/parallel-check/close-review-fc4abcaa281b.md
- 2026-12-28T10:46:00Z final review round 1 on fc4abcaa281b9315f8e0c698104e7fa0a2cdb57b: 1 blocking
- 2026-12-28T10:48:55Z the human, on the backlog: "aggiungi al backlog anche il profilo dei test lenti, non voglio che venga eseguito alcun test sul commit dell'aggiunta al backlog"; its commit goes through verify.sh with OVERLOAD_CHECK empty
