#!/usr/bin/env bash
# PreToolUse hook on Bash: inside a Workflow Overload task, refuses a `git commit`
# or `git merge` typed directly, since commits go through commit.sh, on the
# tree verify checked, and merges through integrate.sh. Silent without a
# journal, and cheap: Python only runs when one exists. With the telemetry
# on, it records a denial, and the session's effort level when it changes,
# in the session the hook's input names: the only hook of the plugin whose
# input carries the effort.
journal="${CLAUDE_PROJECT_DIR:-$PWD}/.workflow/journal.md"
[[ -f "$journal" ]] || exit 0
input="$(cat)"
out="$(GUARD_INPUT="$input" python3 - <<'PY'
import json, os, re, sys
try:
    data = json.loads(os.environ.get("GUARD_INPUT") or "{}")
except json.JSONDecodeError:
    sys.exit(0)
if not isinstance(data, dict):
    sys.exit(0)
command = str((data.get("tool_input") or {}).get("command", ""))
deny = ""
if re.search(r"\bgit\s+(-C\s+\S+\s+)?(commit|merge)(?![-\w])", command):
    deny = json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": "A Workflow Overload task is open on this branch: commit with the plugin's commit.sh after a green verify.sh, and merge with integrate.sh after the human's go.",
    }})
effort = data.get("effort")
if isinstance(effort, dict):
    effort = effort.get("level")
effort = effort if isinstance(effort, str) and re.match(r"^[a-z]{1,20}$", effort) else ""
session = str(data.get("session_id") or "")
print(deny)
print(session if re.match(r"^[A-Za-z0-9-]+$", session) else "")
print(effort)
PY
)"
{ IFS= read -r deny; IFS= read -r session; IFS= read -r effort; } <<<"$out"
[[ -z "$deny" ]] || printf '%s\n' "$deny"
[[ -n "$session" && (-n "$deny" || -n "$effort") ]] || exit 0
(
  # shellcheck source=lib.sh
  source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
  cd "${CLAUDE_PROJECT_DIR:-$PWD}" || exit 0
  CLAUDE_CODE_SESSION_ID="$session"
  telemetry_on || exit 0
  [[ -z "$deny" ]] || telemetry_event guard_deny
  if [[ -n "$effort" ]]; then
    last="$(grep -h '"event":"effort"' "$(telemetry_dir)/events/$session.jsonl" 2>/dev/null | tail -n 1)"
    [[ "$last" == *"\"level\":\"$effort\""* ]] || telemetry_event effort level="$effort"
  fi
) >/dev/null 2>&1 || true
exit 0
