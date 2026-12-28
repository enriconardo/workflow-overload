# workflow-overload

The Claude Code plugin `overload` and its marketplace `workflow-overload`. Its commands are `/overload:task`, `/overload:build` and `/overload:setup`; agents are `overload:<name>`. Public: no reference to private projects, people or clients, in code, docs, tests or commits.

## Layout

```
.claude-plugin/marketplace.json   the marketplace: one plugin, ./plugins/overload
.devcontainer/                    the dev container, where development happens
plugins/overload/                 what an install copies
  .claude-plugin/plugin.json      name, version
  skills/task/SKILL.md            /overload:task, opens or resumes a task: an S, an L's spec, a plan or its items
  skills/task/phases/             the task skill's own phases, one file each
  skills/build/SKILL.md           /overload:build, builds a spec approved on main, or runs a plan's acceptance
  skills/build/phases/            the build skill's own phases
  skills/setup/SKILL.md           /overload:setup, writes .workflow/config
  shared/                         the rules and phases every task command shares
  agents/                         the agents, all internal to the skills
  hooks/hooks.json                hooks, silent without a journal, but the telemetry's, silent with it off
  scripts/                        bash for the steps, python3 for parsing
tests/                            tests of the scripts, outside the install
server/                           the telemetry API, outside the install: schema, store, HTTP, deploy, admin client
  tests/                          its tests
  seeds/                          the seed reports and runs of the /defects and /runs acceptance
.claude/skills/                   the project's own skills, typed only: /defects, /runs
.claude/agents/                   their agents
docs/                             design and probes
docs/adr/                         decision records, one per lasting decision
docs/analyses/                    the notes of /runs, one per round
docs/studies/                     the studies of the backlog, one per study
```

`/defects` triages the telemetry's defect reports: claims them, judges each file's group with `defect-analyst`, moves them on the server and writes the backlog entries on a `docs/repo/defects-<date>` branch.

`/runs` analyses the runs received since the last round into a note in `docs/analyses/` and backlog entries, on a `docs/repo/runs-<date>` branch.

## Environment

Development happens in the dev container of `.devcontainer/` (the README's *Development environment*): the repository lives only in its Docker volume, never on the host. A tool the work needs goes in its `Dockerfile`, not in the container by hand.

## Rules of the plugin

- **The workflow starts only with `/overload:task` or `/overload:build`.** Every skill has `disable-model-invocation: true` (without it the model could load one on its own); only `task` opens a task from a request, `build` only from a spec approved on main or a plan whose items are all ticked, and `setup` opens none; never an agent whose description invites delegation, never a hook that acts on a branch without `.workflow/journal.md`, but the telemetry's, which act only with `telemetry` on, and only on the plugin's telemetry folder.
- **A script finds its files from `BASH_SOURCE`**: the model's Bash has no `CLAUDE_PLUGIN_ROOT`. Only the skill's text gets `${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_SKILL_DIR}` substituted.
- **Scripts need only bash, git and python3** (3.8+, standard library): no `jq`, no Node, no package to install. A script's output is short enough that the model never pipes it.
- **The server needs only python3** (standard library: `http.server`, `sqlite3`), in a `python:3-slim` image; `server/schema.py` validates every record the plugin sends, and accepts for good every release's records in `server/fixtures/<version>/`.
- **Project specifics live in `.workflow/config`**, read by `lib.sh`'s `config_get` without evaluation; each key has a default there or a refusal. A new key goes in `lib.sh`'s `CONFIG_KEYS` (its default in `config_default`), the key list of `agents/setup-explorer.md` with what makes a good value, and the README's *Configuration*; a test refuses a phase or an agent that names a key `lib.sh` does not know.
- **Phases and agents are instructions to a model**: imperative, short, one place per rule. A rule both a skill and an agent need lives in the agent, and the skill passes the inputs the agent's *Input* lists.

## Checks

```
shellcheck -x plugins/overload/scripts/*.sh tests/*.sh server/*.sh
tests/run.sh
python3 -m unittest discover -s tests
python3 -m unittest discover -s server
claude plugin validate .
```

CI runs them on every push. A change to a script starts with a test in `tests/scripts.test.sh` that fails without it; a change to `server/`, with one in `server/tests/`.

The checks run directly in the dev container, with no wrapper. The config's `check`, `tests/check.sh`, runs the CI's steps at the same time: the first four commands above and the JSON check of `marketplace.json`, `plugin.json` and `hooks.json`. A step added to the CI goes in it too.

## Branches and commits

- Branch: `<type>/<scope>/<description>`, types `feature, fix, refactor, test, docs, chore`, scope `scripts`, `skill`, `agents`, `hooks`, `server` or `repo`.
- Commit: `[<scope>] <type>: <summary>`, the scope as for branches, the type one of `feat, fix, refactor, perf, test, docs, build, ci, chore`; summary imperative, lowercase, no trailing period, at most 72 characters in all; a body when the why is not obvious.
- Integration by local merge to `main` (`git merge --no-ff`), a personal project with no pull requests. When the work is done, stop for a checkpoint with the owner before merging; on their go-ahead, merge and delete the feature branch, without pushing; without it, the work is discussed again. A release bumps `version` in `plugin.json` and adds its section to `CHANGELOG.md`.
- A merge commit's subject is `[<scope>] <type>: merge <branch>`, with the branch's scope and type (`fix: merge fix/…`, `chore: merge chore/…`).
- A probe's results are recorded in `docs/probes/<date>-<name>.md`, committed as soon as its task merges.
