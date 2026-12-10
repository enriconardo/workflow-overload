# Probe: project agents' tools and permission deny rules

- Date: 2026-12-09
- Claude Code: 2.1.332, headless (`claude -p`), in a throwaway git repository
- For: item 2 of `.workflow/plans/2026-12-09-telemetry-triage.md`, the `/defects` skill and its `defect-analyst` agent

## Questions and results

1. **Does a project agent's `tools` list hold it to those tools?** Yes. An agent in `.claude/agents/` with `tools: Read, Grep, Glob`, run by the main agent under `--permission-mode bypassPermissions`, listed only those three tools, had no Bash, Write or Edit, and could not write a file.
2. **Does `Read(~/<path>/**)` in the project's `permissions.deny` refuse Read?** Yes, from the project's `.claude/settings.json`, for the main agent and for a project subagent: "File is in a directory that is denied by your permission settings." `~` is the running process's `HOME`. A single-slash `Read(/abs/...)` is relative to the project and denied nothing; `Read(//abs/...)` is the absolute form and denied.
3. **Does `Bash(python3 server/admin.py purge:*)` refuse the command?** Yes, `python3 server/admin.py purge --yes` was denied with `--allowedTools Bash` and under `bypassPermissions`. `python3 ./server/admin.py purge` ran: a deny rule matches the command's start only, as ADR 0001 says. `--allowedTools` is variadic: the prompt goes before it.
4. **Does `disable-model-invocation: true` hide a project skill?** Yes. Asked in words to load it with the Skill tool, the model did not see it; `claude -p "/<name>"` ran it.
5. **Can the main agent and a project subagent read a folder under `.git/` without a prompt?** Yes, in default permission mode: the main agent's Read, and a `tools: Read, Grep, Glob` subagent's Read, Glob (`*.txt`, the folder as path) and Grep (a marker, the folder as path) all reached `<repo>/.git/defects/<round>/<group>/`; neither Glob nor Grep skipped it for being under `.git` or hidden.
6. **And a folder under the system's temporary folder, outside the project?** No: every Read, Glob and Grep, of the main agent and of the subagent, was refused ("Claude requested permissions to read from …, but you haven't granted it yet").
7. **Does `Bash(python3 server/admin.py reject:*)` in `permissions.allow` approve `python3 server/admin.py reject 3 --reason 'a $(echo x) reason'`?** Yes, with no prompt; the literal `$(echo x)` reached the script's argv. The throwaway workspace was untrusted, so its project `permissions.allow` was ignored (its `permissions.deny` held, in results 2 and 3): the rule was loaded with `--settings <file>`, and without it the command asked for approval. A skill's `allowed-tools` was not tried.
