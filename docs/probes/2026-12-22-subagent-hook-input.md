# Probe: what a plugin's PreToolUse hook sees of a subagent's call

- Date: 2026-12-22
- Claude Code: 2.1.332
- For: `.workflow/specs/2026-12-22-test-author-read-guard.md`, ADR 0003

A throwaway plugin `probe`, with an agent `reader` and a PreToolUse hook (matcher `Read|Grep|Glob`) that logged its stdin, loaded with `--plugin-dir` in a throwaway project, run with `claude -p --model haiku`.

| question | answer |
|---|---|
| Does a subagent's call carry who made it? | Yes: `"agent_id":"a36447fb226b337f5","agent_type":"probe:reader"`, the agent's name namespaced by the plugin. Absent on the main agent's own calls, whose keys are `session_id, transcript_path, cwd, scratchpad_dir, prompt_id, permission_mode, effort, hook_event_name, tool_name, tool_input, tool_use_id`. |
| Does a `Read\|Grep\|Glob` matcher of the plugin's `hooks.json` fire on a subagent's calls? | Yes, for all three. `tool_input`: Read `{"file_path": ...}`; Grep `{"pattern","path","glob","output_mode"}`; Glob `{"pattern","path"}`. The paths were absolute, as the model wrote them; whether a relative one reaches the hook as written was not settled. |
| Is a `hooks:` key in a plugin agent's frontmatter honored? | No: a PreToolUse hook declared there never fired, while the `hooks.json` one fired on the same calls. |
| Does a deny reach the subagent, and does it go on? | Yes: with `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"..."}}` and exit 0, the subagent saw `PreToolUse:Read hook error: <reason>` as the tool's result, made its next call and returned its report. |
| Where does the hook run? | The input's `cwd` and the hook's working directory were the project's root, the subagent's calls included. A launch from a subdirectory was not tried. |
