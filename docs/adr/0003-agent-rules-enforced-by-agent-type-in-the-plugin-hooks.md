# 0003: An agent's rule is enforced by a hook of the plugin that reads `agent_type`

- Status: accepted
- Date: 2026-12-22

## Context

Some rules bind one agent and not the others: `step-test-author` must never read the source its chunk changes, which the main agent and `step-implementer` read as their work. A rule written in the agent's text holds only as long as the model keeps it, and the probe of 2026-12-22 saw Sonnet break this one. The plugin's only hook guard, `guard.sh`, refused a command for every caller. Probed on Claude Code 2.1.332 (`docs/probes/2026-12-22-subagent-hook-input.md`): a subagent's PreToolUse input carries `agent_type`, namespaced by the plugin (`overload:<name>`), absent on the main agent's calls; a `hooks:` key in a plugin agent's frontmatter is ignored.

## Decision

A rule of one agent that a tool call can break is enforced by a PreToolUse hook in the plugin's `hooks/hooks.json`, which acts only when the input's `agent_type` names that agent, and only inside a task, as every hook of the plugin but the telemetry's. The hook denies with exit 0 and a reason that says what to do instead, so the agent goes on. Without `agent_type` in the input (an older Claude Code), the hook does not act, and the agent's text stays the rule.

## Alternatives

- **Hooks in the agent's frontmatter**: ignored for a plugin's agents.
- **Taking the tool away from the agent**: the test-author needs Read and Bash for the spec, the tests and running them.
- **Telling the agent by the journal's phase alone**: the main agent and the implementer run in the same phases.
- **Doing nothing**: the rule holds as well as the model keeps it.

## Consequences

The guard costs a bash start per routed call inside a task, for every caller, and a Python start only when the call is the guarded agent's, or a Bash call as before. A guard keyed on a field that Claude Code may rename fails open: its tests feed the field, and a probe on a new Claude Code is what catches a rename. A heuristic on Bash commands stops an inadvertent read, not a deliberate one.
