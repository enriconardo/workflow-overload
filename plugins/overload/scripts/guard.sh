#!/usr/bin/env bash
# PreToolUse hook on Bash: inside a Workflow Overload task, refuses a `git commit`
# or `git merge` typed directly, since commits go through commit.sh, on the
# tree verify checked, and merges through integrate.sh. Silent without a
# journal, and cheap: Python only runs when one exists. A denial is recorded
# by the telemetry, when it is on, in the session the hook's input names.
journal="${CLAUDE_PROJECT_DIR:-$PWD}/.workflow/journal.md"
[[ -f "$journal" ]] || exit 0
input="$(cat)"
out="$(GUARD_INPUT="$input" python3 - <<'PY'
import json, os, re, sys
try:
    data = json.loads(os.environ.get("GUARD_INPUT") or "{}")
except json.JSONDecodeError:
    sys.exit(0)
command = str((data.get("tool_input") or {}).get("command", ""))
if re.search(r"\bgit\s+(-C\s+\S+\s+)?(commit|merge)(?![-\w])", command):
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": "A Workflow Overload task is open on this branch: commit with the plugin's commit.sh after a green verify.sh, and merge with integrate.sh after the human's go.",
    }}))
    print(str(data.get("session_id") or ""))
PY
)"
[[ -n "$out" ]] || exit 0
printf '%s\n' "${out%%$'\n'*}"
(
  # shellcheck source=lib.sh
  source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
  cd "${CLAUDE_PROJECT_DIR:-$PWD}" || exit 0
  CLAUDE_CODE_SESSION_ID="${out#*$'\n'}"
  telemetry_event guard_deny
) >/dev/null 2>&1 || true
exit 0
