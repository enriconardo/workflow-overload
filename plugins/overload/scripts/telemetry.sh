#!/usr/bin/env bash
# The telemetry's session hooks, with `telemetry = true` only: elsewhere,
# outside a git work tree, or on any failure, they exit 0 and print
# nothing, since a SessionStart hook's stdout enters the model's context and
# a SessionEnd hook's stderr shows to the user.
#
#   telemetry.sh start   SessionStart: records session_start, then starts
#                        the worker for what earlier sessions left
#   telemetry.sh end     SessionEnd: queues the session in pending/ and
#                        starts the worker, within the hooks' 1.5 s budget
#
# Both read the hook's input on stdin. The worker, telemetry.py, runs
# detached: it makes the run records and sends them.

input="$(cat 2>/dev/null)"
(
  # shellcheck source=lib.sh
  source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
  cd "${CLAUDE_PROJECT_DIR:-$PWD}" || exit 0
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
  cd "$root" || exit 0
  fields="$(HOOK_INPUT="$input" python3 -c '
import json, os, re
try:
    data = json.loads(os.environ.get("HOOK_INPUT") or "{}")
except ValueError:
    data = {}
data = data if isinstance(data, dict) else {}
def word(key):
    value = str(data.get(key) or "")
    return value if re.match(r"^[A-Za-z0-9_-]+$", value) else ""
print("\t".join([word("session_id"), word("source"), word("reason")]))
')" || exit 0
  IFS=$'\t' read -r session source reason <<<"$fields"
  [[ -n "$session" ]] || exit 0
  CLAUDE_CODE_SESSION_ID="$session"
  telemetry_on || exit 0
  dir="$(telemetry_dir)" || exit 0
  case "${1:-}" in
    start)
      set_keys="$(config_entries | cut -f1 | sort -u | paste -sd, -)"
      fork=on background=on
      [[ "${CLAUDE_CODE_FORK_SUBAGENT:-}" != 0 ]] || fork=off
      [[ "${CLAUDE_CODE_DISABLE_BACKGROUND_TASKS:-}" != 1 ]] || background=off
      telemetry_event session_start source="$source" phase="$(journal_get phase)" \
        fork_mode="$fork" background_tasks="$background" config_keys="$set_keys"
      ;;
    end)
      HOOK_INPUT="$input" python3 "$OVERLOAD_SCRIPTS/telemetry.py" queue "$dir" "$session" "$reason" || exit 0
      ;;
    *) exit 0 ;;
  esac
  HOOK_INPUT="$input" python3 "$OVERLOAD_SCRIPTS/telemetry.py" spawn "$dir"
) >/dev/null 2>&1 || true
exit 0
