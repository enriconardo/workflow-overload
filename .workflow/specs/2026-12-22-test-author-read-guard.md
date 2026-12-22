---
status: approved
branch: feature/hooks/test-author-read-guard
inputs: none
depends_on: plugins/overload/scripts/spec.py, plugins/overload/scripts/guard.sh, plugins/overload/scripts/lib.sh, plugins/overload/hooks/hooks.json, plugins/overload/agents/step-test-author.md, plugins/overload/agents/spec-splitter.md, plugins/overload/skills/build/phases/l-chunk.md, plugins/overload/scripts/telemetry.py, README.md, tests/scripts.test.sh, tests/test_spec.py
---

# A hook refuses step-test-author's reads of the source its chunk changes, then the agent runs on Sonnet

## Why

`agents/step-test-author.md` says "**Never the source the chunk changes.**", and nothing mechanical enforces it. In the probe of `docs/probes/2026-12-22-test-author-sonnet.md`, one of Sonnet's four runs (chunk C) read six source files of its chunk with `cat`, to write stubs; none of Opus's four did. `docs/studies/2026-12-22-tests-passing-before-the-code.md`, recommendation 4, keeps the agent on Opus until a guard refuses those reads, since Sonnet's tests were as good for a third of the cost ($0.96 against $2.95 over the four chunks) and the other breach it showed, an invalid red, is already caught by `red-check.sh`. At stake: about two thirds of the test-author's cost, about $2.70 a session.

Today `scripts/guard.sh` is a PreToolUse hook on Bash only; it refuses a commit or a merge typed directly, for every caller, and cannot tell the main agent from a subagent.

## What

### The guard

`hooks/hooks.json` routes PreToolUse of `Bash`, `Read` and `Grep` to `scripts/guard.sh`, one entry with matcher `Bash|Read|Grep`. Glob is not routed: it returns names, never content.

The guard's root is the project's, as today: `CLAUDE_PROJECT_DIR`, or the working directory without it; the journal and every path are taken against it, and the input's `cwd` is not used.

On top of what it refuses today, unchanged, the guard refuses a call when all of these hold, checked in this order:

- `.workflow/journal.md` exists (without it the guard stays silent, as today);
- the hook input's `agent_type` is `overload:step-test-author` (absent, as on the main agent's calls, or any other value: no refusal of a read). Bash checks the raw input first: an input whose `"tool_name"` is `Read` or `Grep` (matched as `"tool_name"`, optional whitespace, `:`, optional whitespace, `"Read"` or `"Grep"`) and that does not hold the string `overload:step-test-author` ends there, with no Python start, so that inside a task the main agent's and the other agents' reads cost a bash start and no more; any other input, one without `tool_name` included, goes on as today, and Python treats an input without `tool_name` as a Bash call, as today. Only on a match does it source `lib.sh` and pass the one Python, through the environment, the config's `tests_glob`, `integrate_tests_glob` and `rules` as `lib.sh` reads them (defaults and `OVERLOAD_<KEY>` overrides included), and the journal's `phase` and `spec`; a Bash call starts Python as today;
- the journal's `phase` is `l/chunk-<n>/<step>` and its `spec` names a file that exists;
- the call reads a protected path of chunk `n` (below).

**The chunk's paths**: those of the *files* part of the spec's chunk line `n`, after `(<type>): ` and up to the first `; ` that opens `cases:`, `signatures:`, `dependencies:` or `inputs:`. When that part holds paths in backticks, they are the backticked ones, and bare words beside them are not read; otherwise its comma-separated items, each the first whitespace-free word of the item, kept when it holds a `/` or a `.`. Each drops any `:<lines>` suffix. `spec.py` reads them with a function, `sources(text, n)`, which `guard.sh`'s Python imports from the script's own folder (found from `BASH_SOURCE`), and a command, `spec.py sources <spec> <n>`, which prints them one a line.

**Protected paths**: the chunk's paths that are source, kept as their phase allows. A path is not source when, judged on the path relative to the root (a project whose root lies under a folder named `tests` is protected as any other):

- the config's `tests_glob` or `integrate_tests_glob` matches it, with git's glob semantics (`**/` any directories, `*` within one), matched in Python, for a path that does not exist yet as for one that does;
- one of its directories is named `test`, `tests`, `__tests__`, `spec`, `specs`, `fixtures`, `testdata` or `__mocks__`: a test's helper or fixture, which the agent reads and writes;
- it is, or lies under, an entry of the config's `rules`, or lies under `.workflow/`;
- it ends in `.md` or `.rst`.

A test helper outside such a directory, which `tests_glob` does not match (a `conftest.py` at the root, `src/setupTests.ts`), is source when the chunk names it: the agent cannot read it, and reaches it only by an append (`cat >>`), since `Edit` needs a read first. An accepted cost: a chunk that changes such a helper is rare, and a mark on the chunk line would be a new format.

A package manifest or a declaration file the chunk names (`package.json`, a `.pyi`, a `.d.ts`) is source and is protected: the dependencies come from the chunk's `dependencies:` and the stub step, and a declaration the chunk changes has its new signature in the spec, or the spec lacks it. So is a configuration file the chunk names (`pyproject.toml`, `tsconfig.json`, `jest.config.js`), at a cost: the agent then takes the testing conventions from the rule files and the existing tests, not from that file. A chunk path that holds a shell glob (`scripts/*.sh`) protects nothing.

Of the source paths, the guard protects:

- those that exist in `HEAD`: the source as it was before the chunk;
- from the phase `l/chunk-<n>/implement` on (`implement`, `verify`, `review`, `commit`), also those that exist in the working tree: by then a file the chunk creates holds the implementer's code, the agent relaunched for missing cases included. Before it (`stub`, `test`, `red`), a file the chunk creates is the test-author's own stub, and it may read it back.

A chunk path that is a directory stands for the files under it, each judged as a path of its own: source or not, in `HEAD` or in the working tree, by the rules above. A stub the test-author creates under it before the implement step is not protected, and in Bash each of those files is named as itself (`cat src/pkg/m.py`). Paths compare after `os.path.realpath`, each joined to the root when relative: `src/a.py`, `./src/a.py`, `src/../src/a.py` and the absolute path inside the root are one path. A path outside the root (the *After the code* copy in a `mktemp -d` folder) is not protected.

**A read** is:

- `Read`: `tool_input.file_path` is a protected path;
- `Grep`: `tool_input.path` is a protected path, in any `output_mode`; or it is a directory holding a protected path, `output_mode` is `content`, and no `glob` is given or the `glob` matches a protected path's name or its path below that directory. A `glob` with braces (`*.{py,ts}`) is expanded first, one level, as ripgrep reads it. `type` narrows nothing for the guard. With no `path`, the directory is the root. The modes `files_with_matches` and `count` return no content and are not refused for a directory;
- `Bash`: `tool_input.command` names a protected path as a word: written relative to the root, with `./`, or absolute, possibly in single or double quotes, preceded by the command's start, whitespace, a quote, `=`, `<` or `>`, and followed by its end, whitespace, a quote, `;`, `|`, `&` or `)`. `/tmp/x/src/a.py` does not name `src/a.py`. A name that is the target of an append is not a read: `>>` then optional whitespace, then the path, quoted or not (`cat >> src/a.py <<'EOF'`, `cat <<'EOF' >>src/a.py`, `>> "src/a.py"`), the agent's way of adding a stub without reading the file. A command that names it elsewhere too (`cat src/a.py >> out.txt`) is refused. A heuristic against an inadvertent read, not against evasion: `cd src && cat a.py` passes. Running a protected script by its path (`bash src/x.sh`) is refused too, an accepted cost: the agent runs the code through its tests.

**The refusal** is a PreToolUse deny with exit 0. Its reason names the path and says what to do: on a Read or a Bash command, take signatures from the spec and the declarations it does not change, append a stub at the file's end with `cat >> <path>` without reading it, and report a signature found only in that source as a gap of the spec, and stop; on a Grep of a directory, narrow it with `path` or `glob` to the tests, helpers and declarations. The subagent sees it as the tool's result and goes on (the probe saw it on Read, prefixed by Claude Code with `PreToolUse:Read hook error:`). With the telemetry on, a refused read is recorded as the `guard_deny` event a refused commit records today, and counted in the run record's `guard_denies`.

**The effort**: the guard records the session's effort as today, from Bash calls only, and only those without `agent_type`: a subagent's effort is the agent's, not the session's, and a Read or a Grep records none.

**Failing open**: a journal without `spec`, a spec file missing, a chunk `n` the spec does not hold, a files part with no path, a spec that `spec.py` refuses to read (a chunk number given twice, a chunk line without a type: the guard catches the error `spec.py` raises), an input that does not parse: no refusal of a read, no output, exit 0, as the guard does today on a bad input.

### The model

`agents/step-test-author.md` moves from `model: opus` to `model: sonnet`; `effort: high` stays. Its *What you may read* says that a hook refuses its reads of the source the chunk changes, the declarations the chunk names among them, so that a refusal does not surprise it, and that a declaration the chunk changes has its signature in the spec.

### Out of scope

- A refusal of `Edit` and `Write`: the agent writes stubs, and `Edit` of a file it has not read fails in Claude Code anyway.
- Reads by any other agent or by the main agent.
- Reads through the *After the code* copy, outside the root; reads that name no protected path as a word (`cd` first, a glob in the shell, a variable); the source shown by a test run's output (a traceback).
- The release that ships it, and its watch: `/runs` reads the red-check rounds, the step reviews' test findings and `guard_denies` of the builds run on it.
- A new field in the run record or the server's schema.

## Decisions

- **Guard and model in one spec, the model on Sonnet at effort `high`, watched through one release** — the owner's: "L, guardia e Sonnet (effort high) insieme". The alternative of the backlog item, a second probe with the stub step in place and Opus at effort `medium` as a third arm, is not run: the guard removes the breach that the probe could not afford, and the invalid red is caught by `red-check.sh`.
- **The protected paths are the current chunk's source; a refused Bash command is one that names such a path, an append to it excepted; a refusal is a deny with its reason, and the agent goes on** — proposed by the main agent and accepted by the owner: "vanno bene le tue proposte". Alternatives weighed: every chunk's source (the agent may need an unchanged neighbour's signatures, and the rule speaks of the chunk); an allow-list of what the agent may read (spec, rules, tests, declarations: a declaration file is not recognizable by a glob in every language); stopping the agent on a refusal (one read that a deny already prevented does not warrant losing the round).
- **Source is what the chunk names minus tests, their helpers and fixtures, the rule files, `.workflow/` and documents** — the main agent's, after the spec review: the agent's rule speaks of "the source the chunk changes", and it reads and writes the rest. Helpers are told by a directory name, since `tests_glob` matches test files only (`server/tests/records.py`, `tests/helpers.sh` are not matched): alternatives were a mark on the chunk line (a new format for the splitter, and past specs lack it) and any file beside a test file (a project with tests beside its code, `src/a.test.ts`, would protect nothing).
- **The chunk's paths are read from backticks, or from the bare items when there are none** — the main agent's: the chunk line's format does not require backticks (`agents/spec-splitter.md`), and past specs list bare paths (`.workflow/specs/2026-12-09-defects-skill.md`). Requiring them would leave every spec approved before this one unguarded.
- **A file the chunk creates is protected only from the implement step on** — the main agent's, refining the accepted proposal ("files the chunk creates do not exist yet"): the test-author writes stubs in new files and may read them back on a red-check round, while after the implementer they hold code under change.
- **The agent is told by `agent_type` in the hook's input, in the plugin's `hooks.json`.** Probed on Claude Code 2.1.332 (`docs/probes/2026-12-22-subagent-hook-input.md`): a subagent's PreToolUse input carries `agent_type` with the plugin's namespace (`probe:reader`) and `agent_id`, both absent on the main agent's calls; a `Read|Grep|Glob` matcher of the plugin's `hooks.json` fires on a subagent's calls; a `hooks:` key in a plugin agent's frontmatter is ignored; a deny with exit 0 reaches the subagent as the tool's result and it goes on. A second run settled the rest: a subagent's Bash call carries `agent_type` too; its `effort` is the agent's own (`{"level": ...}`), not the session's, which is why the guard records the effort only from calls without `agent_type`; its `session_id` is the main agent's, so a refused read's `guard_deny` lands in the session's events; Read's `file_path` reaches the hook absolute, Grep's `path` as the model wrote it, relative included, which the normalization covers. A Claude Code without `agent_type` leaves the guard silent on reads: the agent's rule is all there is, as before. The decision outlives the task: `docs/adr/0003-agent-rules-enforced-by-agent-type-in-the-plugin-hooks.md`.
- **One script, `guard.sh`, at most one Python start**: one PreToolUse entry with matcher `Bash|Read|Grep`. Inside a task every Read and Grep now starts bash, for every caller; bash ends there unless the raw input names the test-author, and only then reads the config through `lib.sh`, whose defaults and overrides a Python parser would duplicate. Its Python imports `spec.py`'s `sources` rather than running it. Alternative: a second hook script, with the journal check that keeps it silent outside a task in two places.
- **Refused reads count as `guard_deny`**, with no new field — the main agent's, approved by the owner at this spec's checkpoint ("guard_deny va bene"): a new field needs the server's schema and a deploy before the release, and a build's main agent almost never types a commit by hand, so a build's `guard_denies` are its refused reads. Alternative: a `read_denies` field, if the watch needs them apart.
- **Doing nothing**: the agent stays on Opus at its cost, or moves to Sonnet with a breach that undoes what the agent is for, which no script would see.

## Test cases

In `tests/scripts.test.sh`, the guard fed a hook input on stdin, inside a project whose config has `rules = CLAUDE.md, docs/adr/` and the default `tests_glob`, whose journal has `phase: l/chunk-2/test` and `spec` naming a spec whose chunk 1 names `` `src/b.py` `` and chunk 2 names `` `src/a.py:10-12` ``, `` `tests/test_a.py` ``, `` `tests/helpers.py` ``, `` `docs/adr/0009-x.md` ``, `` `README.md` `` and `` `src/new.py` `` (not in HEAD), every file but `src/new.py` committed; the agent is `overload:step-test-author` unless the case says otherwise:

1. Read of `<root>/src/a.py`: deny, the reason naming `src/a.py` and `cat >>`.
2. Read of `src/a.py`, of `./src/a.py` and of `src/../src/a.py`: deny; the same with the project's root at `<tmp>/tests/proj`: deny.
3. Read of `tests/test_a.py`, of `tests/helpers.py`, of `docs/adr/0009-x.md` and of `README.md`: allowed (no output, exit 0).
4. Read of `src/b.py`, named by chunk 1 only: allowed.
5. Read of `src/a.py` with no `agent_type`, with `agent_type` `overload:step-implementer`, and with no `agent_type` but the string `overload:step-test-author` elsewhere in the raw input (`"transcript_path":"/x/overload:step-test-author.jsonl"`), so that Python's check of `agent_type` decides: allowed.
6. Read of `src/a.py` with the journal's phase `l/spec`, then `close/check`: allowed.
7. No journal: Read of `src/a.py`: allowed, nothing printed.
8. Read of `src/new.py` once created in the working tree: allowed in phase `l/chunk-2/red`; denied in phases `l/chunk-2/implement` and `l/chunk-2/review`.
9. Grep with `path` `src/a.py`, `output_mode` `files_with_matches`: deny.
10. Grep with `path` `src`, `output_mode` `content`: no glob, deny, the reason naming `path` or `glob`; `glob` `*.md`, allowed; `glob` `a.py`, deny; `glob` `*.{md,py}`, deny; `output_mode` `files_with_matches`, allowed.
11. Grep with no `path`, `output_mode` `content`, no glob: deny; with `path` `tests`, `output_mode` `content`: allowed.
12. Bash `cat src/a.py`, `sed -n 1,5p ./src/a.py`, `grep -n def <root>/src/a.py`, `cat "src/a.py"`, `cat src/a.py | head`: deny; with case 20's chunk naming `` `src/pkg` ``, Bash `cat src/pkg/m.py`: deny; Bash `cat src/a.py` with no `agent_type`, and with `agent_type` `overload:step-implementer`: allowed.
13. Bash `cat >> src/a.py <<'EOF'` with a stub body, `cat <<'EOF' >>src/a.py`, `cat >> "src/a.py"`: allowed; `cat src/a.py >> out.txt`: deny.
14. Bash `python3 -m pytest tests/test_a.py`, `cat /tmp/x/src/a.py`, `cat src/a.pyc`: allowed.
15. Bash with a commit typed directly, with `agent_type` `overload:step-test-author` and with none: deny, the existing reason (the existing case still passes).
16. A journal without `spec`, a spec without chunk 2, a spec with a chunk number given twice, an input that is not JSON: allowed, nothing printed.
17. With the telemetry on, a refused read records one `guard_deny` event.
18. Read of `/tmp/x/src/a.py`, outside the root: allowed.
19. A spec whose chunk 2 lists bare paths (`src/a.py, tests/test_a.py; cases: 1`): Read of `src/a.py` denied, of `tests/test_a.py` allowed.
20. A chunk 2 naming the directory `` `src/pkg` ``, holding `src/pkg/m.py` in HEAD: Read of `src/pkg/m.py` denied (its Bash half is case 12's); a stub `src/pkg/new.py` created in the working tree, read in phase `l/chunk-2/red`: allowed.
21. With the telemetry on, a Bash call whose input has `agent_type` and an `effort` other than the session's records no `effort` event; the same input without `agent_type` records one; a Read with `agent_type` `overload:step-test-author` and an `effort` records none.
22. Each exclusion alone, chunk 2 also naming `` `docs/adr/x.json` `` (under a `rules` entry), `` `.workflow/notes.txt` ``, `` `src/a_test.py` `` (matched by `tests_glob` only, beside the source) and, with `integrate_tests_glob = e2e/**`, `` `e2e/flow.py` ``, each committed: Read of each allowed.
23. Read of `src/a.py` with no `agent_type` and the telemetry off: allowed, and no Python started: the guard run under a `PATH` whose `python3` touches a marker file and exits 0 leaves no marker, and the same Read with `agent_type` `overload:step-test-author` leaves one (the fake is on the `PATH`).
24. `hooks/hooks.json`'s PreToolUse routes `Bash`, `Read` and `Grep` to `guard.sh`, and not `Glob`.
25. `agents/step-test-author.md` has `model: sonnet` and `effort: high`.

In `tests/test_spec.py`:

26. `sources(text, n)` and `spec.py sources <spec> <n>` give the backticked paths of chunk `n`'s files part, one a line, `:lines` dropped, in order, without those of its `cases:`, `signatures:`, `dependencies:` or `inputs:` parts; on a files part without backticks, its items that hold a `/` or a `.`, without the words that follow a path in an item.
27. `spec.py sources` on a chunk that does not exist, or a missing file: exit non-zero with a message, nothing on stdout; `sources(text, n)` gives an empty list for a chunk that does not exist, and raises `SpecError` on a spec with a chunk number given twice or a chunk line without a type.

## Docs

- `agents/step-test-author.md`: *What you may read* says that a hook refuses its reads of the source the chunk changes, declarations it names included, and how a refusal reads.
- `skills/build/phases/l-chunk.md`, step 1: "It never reads the source the chunk changes" says that a hook refuses it.
- `scripts/spec.py`: its docstring lists `sources`.
- `README.md`: the hooks' paragraph (*a hook refuses a `git commit` or `git merge` typed directly*) adds the test-author's reads; the run record's "the hook's denials" names both kinds; the agents table gives `step-test-author` on `sonnet`; the build's step 2 (*never reading the code under change*) says a hook refuses it.
- `CLAUDE.md`: none (the rule on hooks already allows one that acts only with a journal).
- `docs/adr/0003-agent-rules-enforced-by-agent-type-in-the-plugin-hooks.md` and `docs/probes/2026-12-22-subagent-hook-input.md`: new, committed with this spec, not by its chunks.

## Chunks

- [x] 1. The spec's chunk paths: `sources(text, n)` and `spec.py sources` (test-first): `plugins/overload/scripts/spec.py` (with its docstring), `tests/test_spec.py`; cases: 26, 27
- [x] 2. The guard refuses the test-author's Read of the chunk's source (test-first): `plugins/overload/scripts/guard.sh` (its header comment too), `tests/scripts.test.sh`; cases: 1, 2, 3, 4, 5, 6, 7, 8, 16, 17, 18, 19, 20, 22, 23
- [ ] 3. The guard refuses Grep and Bash reads, and records the effort only from the main agent's Bash calls (test-first): `plugins/overload/scripts/guard.sh` (its header comment too), `tests/scripts.test.sh`; cases: 9, 10, 11, 12, 13, 14, 15, 21
- [ ] 4. Route Read and Grep to the guard, move step-test-author to Sonnet, and the docs (no test-first): `plugins/overload/hooks/hooks.json`, `plugins/overload/agents/step-test-author.md`, `plugins/overload/skills/build/phases/l-chunk.md`, `README.md`, `tests/scripts.test.sh`; cases: 24, 25
