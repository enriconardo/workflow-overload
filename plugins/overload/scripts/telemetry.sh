#!/usr/bin/env bash
# The telemetry's commands, with `telemetry = true` only: with it off they
# exit 0 and print nothing.
#
# The session hooks: outside a git work tree, or on any failure, they exit 0
# and print nothing, since a SessionStart hook's stdout enters the model's
# context and a SessionEnd hook's stderr shows to the user.
#
#   telemetry.sh start   SessionStart: records session_start, then starts
#                        the worker for what earlier sessions left
#   telemetry.sh end     SessionEnd: queues the session in pending/ and
#                        starts the worker, within the hooks' 1.5 s budget
#
# Both read the hook's input on stdin. The worker, telemetry.py, runs
# detached: it makes the run records and sends them.
#
# The main agent's, run from the project's root:
#
#   telemetry.sh defect <file>          holds a defect report of the workflow
#                                       for the human; refuses one not in the
#                                       plugin's terms, and says why
#   telemetry.sh defects                lists the reports held: in a task, its
#                                       own; outside one, those of no open task
#   telemetry.sh defects send           queues them, on the human's go
#   telemetry.sh defects drop <n>       deletes the n-th, as the list numbers it
#   telemetry.sh event <name> [k=v...]  escalation, abandoned (also ends the
#                                       task's id), lessons or backlog, with
#                                       proposed=, kept_by_critic=, kept_by_human=

# Where a report goes: its task's folder, or setup/ outside a task.
held_scope() {
  local branch
  if [[ -f "$JOURNAL_FILE" ]] && branch="$(current_branch)" && [[ "$branch" != "$(cfg main)" ]]; then
    telemetry_task_id "$dir" "$branch"
  else
    echo setup
  fi
}

case "${1:-}" in
  defect | defects | event)
    # shellcheck source=lib.sh
    source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
    root="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
    cd "$root" || exit 0
    telemetry_on 2>/dev/null || exit 0
    dir="$(telemetry_dir)" || exit 0
    command="$1"
    shift
    case "$command" in
      defect)
        [[ $# -eq 1 ]] || { echo "overload: usage: telemetry.sh defect <file>" >&2; exit 1; }
        mkdir -p "$dir"
        [[ -s "$dir/install_id" ]] || telemetry_uuid >"$dir/install_id"
        scope="$(held_scope)"
        fork=on background=on
        [[ "${CLAUDE_CODE_FORK_SUBAGENT:-}" != 0 ]] || fork=off
        [[ "${CLAUDE_CODE_DISABLE_BACKGROUND_TASKS:-}" != 1 ]] || background=off
        CONFIG_KEYS_SET="$(config_entries | cut -f1 | sort -u | paste -sd, -)" \
          python3 "$OVERLOAD_SCRIPTS/telemetry.py" defect "$dir" "$scope" "$1" \
          "$(journal_get phase)" "$fork" "$background" "$CLAUDE_CODE_SESSION_ID" || exit 1
        telemetry_event defect
        ;;
      defects)
        scope="$(held_scope)"
        [[ "$scope" != setup ]] || scope=""
        python3 "$OVERLOAD_SCRIPTS/telemetry.py" defects "$dir" "$scope" "$@"
        ;;
      event)
        case "${1:-}" in
          escalation | abandoned) [[ $# -eq 1 ]] || { echo "overload: $1 takes no field" >&2; exit 1; } ;;
          lessons | backlog)
            [[ $# -eq 4 && "$2" =~ ^proposed=[0-9]+$ && "$3" =~ ^kept_by_critic=[0-9]+$ && "$4" =~ ^kept_by_human=[0-9]+$ ]] ||
              { echo "overload: $1 takes proposed, kept_by_critic and kept_by_human, in that order: $1 proposed=<n> kept_by_critic=<n> kept_by_human=<n>" >&2; exit 1; }
            ;;
          *) echo "overload: an event is escalation, abandoned, lessons or backlog, not '${1:-}'" >&2; exit 1 ;;
        esac
        telemetry_event "$@"
        [[ "$1" != abandoned ]] || telemetry_task_end "$(current_branch)"
        ;;
    esac
    exit
    ;;
esac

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
      start_extra=()
      start_spec="$(journal_get spec)"
      if [[ -n "$start_spec" ]]; then
        if spec_id="$(telemetry_spec_id "$start_spec")"; then start_extra=(spec_id="$spec_id"); fi
      fi
      telemetry_event session_start source="$source" phase="$(journal_get phase)" \
        fork_mode="$fork" background_tasks="$background" config_keys="$set_keys" \
        ${start_extra[@]+"${start_extra[@]}"}
      ;;
    end)
      HOOK_INPUT="$input" python3 "$OVERLOAD_SCRIPTS/telemetry.py" queue "$dir" "$session" "$reason" || exit 0
      ;;
    *) exit 0 ;;
  esac
  HOOK_INPUT="$input" python3 "$OVERLOAD_SCRIPTS/telemetry.py" spawn "$dir"
) >/dev/null 2>&1 || true
exit 0
