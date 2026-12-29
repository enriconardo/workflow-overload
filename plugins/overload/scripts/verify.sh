#!/usr/bin/env bash
set -euo pipefail

# Runs the config's `check` and, when it is green, records the hash of the
# tree it checked: commit.sh and integrate.sh refuse any other tree. A check
# changes no file: a run that changed one git does not ignore is red,
# whatever its exit.
#
# On a task's branch with a merge under way, it refuses first while a
# submodule is not settled (lib.sh's unsettled_submodules): no red, no verify.
#
#   verify.sh [--force] [--integrate] [--lines <n>]
#
# .git/overload/last-check holds the last run of `check` that was green and
# changed no file: its tree, then its command. With that command, `check` is
# skipped on that tree, and, unless the config's `check_workflow_files` is
# other than false, on a tree that differs from it in workflow files alone:
# the backlog, specs, plans and their inputs, but none of the config's
# `rules`. The verify then goes on as after a green `check`. --force runs it
# whatever the record says, as after a change of the environment, which the
# tree does not show. A skip writes no record. A `check` that ran on a tree it
# could have skipped, and was red or left a file changed, deletes it: the same
# content gave two outcomes.
#
# On a task's branch with recorded suites, the recorded test files run too,
# after a green check, and must all pass: a chunk's tests that `check` leaves
# out (too slow, another folder) still run at every verify of the chunks
# that follow. Each runs through the command of its glob: `run_tests`, or
# `run_integrate_tests` for those of `integrate_tests_glob`; a file whose
# command is empty does not run, and the last line says so.
#
# --integrate runs the config's `check_integrate` too, after a green check:
# the slow but local tests, once per task before the final review and again
# after a sync with main. Green, it records the branch and main's commit for
# integrate.sh. A task of docs only that decides on main (lib.sh's
# docs_only) runs `check` alone: the slow tests have nothing of it to test.
# An acceptance runs check_integrate even without fixes: its steps ran on
# the code the items built, which main may have moved since.
#
# The full output goes to a file; the terminal gets its last lines on red
# (80 by default) and a single line on green, so that the caller needs no
# pipe. On a task's branch, a red run adds to the journal's red streak and
# the third one in a row says to stop and ask the human. With an empty
# `check` in the config, nothing runs and the tree is recorded as unchecked.
#
# On a task's branch, a green run moves the phase (lib.sh's phase_to): from
# l/chunk-<n>/implement or /verify, or /test on a chunk of tests only, to
# /review or /commit; with --integrate, from close/check to close/review
# when the tree is HEAD's and no merge is under way, or to close/write on a
# task of docs only that decides on main, whose lessons and backlog went to
# its checkpoint and which has no final review, or to close/lessons on an
# acceptance without fixes, which has no code to review (lib.sh's
# close_next).

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
in_project
require_config

lines=80
integrate=0
force=0
while (($#)); do
  case "$1" in
    --lines)
      [[ "${2:-}" =~ ^[0-9]+$ ]] || die "--lines takes a number."
      lines="$2"
      shift 2
      ;;
    --integrate)
      integrate=1
      shift
      ;;
    --force)
      force=1
      shift
      ;;
    *) die "usage: verify.sh [--force] [--integrate] [--lines <n>]" ;;
  esac
done

require_settled_submodules

command="$(cfg check)"
slow=""
((integrate)) && slow="$(cfg check_integrate)"
state="$(state_dir)"
output="$state/verify-output.txt"
branch="$(current_branch)"
tree="$(work_tree_hash)"

# only_workflow_files <from> <to>: succeeds when every path that differs
# between the two trees is a workflow file and none is of the rules. A tree
# git cannot compare, as one gc pruned, is not "no difference". Without
# --ignore-submodules=none, a diff.ignoreSubmodules in git's config would
# hide a submodule that moved.
only_workflow_files() {
  local paths="$state/changed-since-check" backlog entry file
  local -a rules=()
  git diff --name-only -z --no-renames --ignore-submodules=none "$1" "$2" -- >"$paths" 2>/dev/null || return 1
  backlog="$(cfg backlog)"
  mapfile -t rules < <(rules_entries)
  while IFS= read -r -d '' file; do
    case "$file" in
      "$backlog" | .workflow/specs/* | .workflow/plans/* | .workflow/inputs/*) ;;
      *) return 1 ;;
    esac
    for entry in ${rules[@]+"${rules[@]}"}; do
      while [[ "$entry" == ./* ]]; do entry="${entry#./}"; done
      entry="${entry%/}"
      [[ "$file" != "$entry" && "$file" != "$entry"/* ]] || return 1
    done
  done <"$paths"
  return 0
}

# Why check may be skipped, empty when it may not: it was green, with the
# command in force, on this very tree or on one that differs in workflow
# files alone.
record="$state/last-check"
skip=""
if [[ -n "$command" && -f "$record" ]]; then
  green_tree="" green_command=""
  { read -r green_tree && IFS= read -r green_command; } <"$record" || true
  if [[ "$green_command" == "$command" ]]; then
    if [[ "$green_tree" == "$tree" ]]; then
      skip="nothing changed since its last green run"
    elif [[ "$(cfg check_workflow_files)" == false ]] && only_workflow_files "$green_tree" "$tree"; then
      skip="only workflow files changed since its last green run, see check_workflow_files"
    fi
  fi
fi

task=0
if [[ -f "$JOURNAL_FILE" && -n "$branch" && "$branch" != "$(cfg main)" ]]; then
  task=1
fi

# What ran, for the last line, and what did not, said once.
ran=()
notes=""
docs=0
((integrate && task)) && docs_only "$tree" && docs=1
[[ -n "$command" ]] || notes+="; the config has no 'check' command, nothing checked"
if ((docs)); then
  notes+="; docs only (specs, plans, their inputs, rules files, the backlog): no check_integrate, no final review"
  slow=""
elif ((integrate)) && [[ -z "$slow" ]]; then
  notes+="; the config has no 'check_integrate', nothing more to run"
fi
((integrate && task)) && acceptance_without_fixes "$tree" && notes+="; an acceptance with no fixes: no final review"

# The phase after a green run: an L chunk's implementation (or its tests,
# on a chunk of tests only) goes to the step review when the spec has more
# than one chunk, the chunk is of tests only, or the red check found new
# tests passing already; otherwise to the commit. The close's check, run
# with --integrate on a committed tree with no merge under way, goes to the
# final review.
green_phase() {
  local phase n step chunks type count
  phase="$(journal_get phase)"
  if [[ "$phase" == close/check ]]; then
    if ((integrate)) && [[ "$tree" == "$(commit_tree_hash HEAD)" && ! -f "$(git rev-parse --git-path MERGE_HEAD)" ]]; then
      phase_to "$(close_next "$tree")"
    fi
    return 0
  fi
  [[ "$phase" =~ ^l/chunk-([0-9]+)/(test|implement|verify)$ ]] || return 0
  n="${BASH_REMATCH[1]}" step="${BASH_REMATCH[2]}"
  if ! chunks="$(spec_chunks 2>&1)"; then
    phase_stays "$chunks"
    return 0
  fi
  type="$(awk -F'\t' -v n="$n" '$1 == n { print $3 }' <<<"$chunks")"
  if [[ -z "$type" ]]; then
    phase_stays "the spec has no chunk $n."
    return 0
  fi
  [[ "$step" != test || "$type" == tests-only ]] || return 0
  count="$(grep -c . <<<"$chunks")"
  if ((count > 1)) || [[ "$type" == tests-only || -s "$(green_list)" ]]; then
    phase_to "l/chunk-$n/review"
  else
    phase_to "l/chunk-$n/commit"
  fi
}

# The seconds of a clock that never steps, unlike date's: a container's or a
# virtual machine's goes back and forth by seconds.
monotonic() {
  python3 -c 'import time; print(int(time.monotonic()))'
}

started="$(monotonic)"
status=0
failed=""
# check's own exit, empty when it did not run.
checked=""
: >"$output"
set +e
if [[ -n "$command" ]]; then
  if [[ -n "$skip" ]] && ((!force)); then
    ran+=("check skipped: $skip")
  else
    ran+=(check)
    run_project "$command" >>"$output" 2>&1
    status=$?
    checked=$status
    ((status == 0)) || failed=check
  fi
fi
suite=()
if ((status == 0 && task)); then
  while IFS= read -r file; do
    [[ -n "$file" && -f "$file" ]] && suite+=("$file")
  done < <(bash "$OVERLOAD_SCRIPTS/suite.sh" files)
fi
if ((${#suite[@]})); then
  declare -A is_outside=()
  while IFS= read -r file; do
    is_outside["$file"]=1
  done < <(outside_check "${suite[@]}")
  junit_runs=() judged=() exits=()
  for key in run_tests run_integrate_tests; do
    group=()
    for file in "${suite[@]}"; do
      if [[ -n "${is_outside[$file]:-}" ]]; then
        [[ "$key" == run_integrate_tests ]] && group+=("$file")
      else
        [[ "$key" == run_tests ]] && group+=("$file")
      fi
    done
    ((${#group[@]})) || continue
    runner_command="$(cfg "$key")"
    if [[ -z "$runner_command" ]]; then
      # An empty run_tests is the project's choice, said by the status; an
      # empty run_integrate_tests with its files recorded is a gap.
      [[ "$key" == run_tests ]] || notes+="; the config has no 'run_integrate_tests', not run: ${group[*]}"
      continue
    fi
    into="$state/verify-suite-output.txt"
    [[ "$key" == run_tests ]] || into="$state/verify-integrate-suite-output.txt"
    echo "== the recorded tests through $key: ${group[*]}" >>"$output"
    # Through a pipe, as red-check.sh: a report written to /dev/stdout would
    # truncate the file and write over the runner's other lines.
    run_project "$(with_files "$runner_command" "${group[@]}")" 2>&1 | cat >"$into"
    exits+=("$key ${PIPESTATUS[0]} $into")
    if ((${#junit_runs[@]})); then
      junit_runs=(--also "$key=$into" "${junit_runs[@]}")
      for file in "${group[@]}"; do junit_runs=(--also-file "$file" "${junit_runs[@]}"); done
    else
      junit_runs=(--key "$key" "$into")
    fi
    judged+=("${group[@]}")
  done
  if ((${#judged[@]})); then
    ran+=("the recorded tests")
    python3 "$OVERLOAD_SCRIPTS/junit.py" --passes "${junit_runs[@]}" "${judged[@]}" >>"$output"
    status=$?
    for exit_line in "${exits[@]}"; do
      read -r key runner into <<<"$exit_line"
      if ((status == 0 && runner != 0)); then
        echo "$key exited $runner though every test passed (output: $into)" >>"$output"
        status=$runner
      fi
    done
    ((status == 0)) || failed="the recorded tests"
  fi
fi
if ((status == 0)) && [[ -n "$slow" ]]; then
  ran+=(check_integrate)
  echo "== check_integrate" >>"$output"
  run_project "$slow" >>"$output" 2>&1
  status=$?
  ((status == 0)) || failed=check_integrate
fi
set -e
seconds=$(($(monotonic) - started))

# A --fix, a snapshot written, a report git does not ignore: the tree the
# check looked at is no longer the one in place.
changed=""
after="$(work_tree_hash)"
[[ "$after" == "$tree" ]] || changed="$(git diff --name-only --no-renames --ignore-submodules=none "$tree" "$after")"

# Before the verdict: the recorded tests or check_integrate red after a green
# check leave its green standing.
if [[ -n "$checked" ]]; then
  if ((checked == 0)) && [[ -z "$changed" ]]; then
    printf '%s\n%s\n' "$tree" "$command" >"$record"
  elif [[ -n "$skip" ]]; then
    rm -f "$record"
  fi
fi

if ((status == 0)) && [[ -z "$changed" ]]; then
  printf '%s %s %s\n' "$tree" "${branch:-HEAD}" "$(now)" >"$(verified_file)"
  if ((integrate)); then
    printf '%s %s %s %s\n' "$tree" "${branch:-HEAD}" "$(now)" \
      "$(git rev-parse -q --verify "refs/heads/$(cfg main)" || echo none)" >"$(integrated_file)"
  fi
  ((task)) && bash "$OVERLOAD_SCRIPTS/journal.sh" set verify_red_streak 0
  telemetry_event verify result=green integrate="$( ((integrate)) && echo true || echo false)" seconds="$seconds"
  if ((${#ran[@]})); then
    printf -v what '%s, ' "${ran[@]}"
    echo "verify: green in ${seconds}s (${what%, })${notes}; tree ${tree:0:12} recorded (full output: $output)."
  else
    echo "verify: ${notes#; }; tree ${tree:0:12} recorded."
  fi
  ((task)) && green_phase
  exit 0
fi

rm -f "$(verified_file)"
telemetry_event verify result=red integrate="$( ((integrate)) && echo true || echo false)" seconds="$seconds"
if ((status != 0)); then
  tail -n "$lines" "$output"
  echo
fi
if [[ -n "$changed" ]]; then
  echo "verify: red (exit $status) in ${seconds}s: the check changed files git does not ignore, which a check never does (a --fix, a snapshot written, a report not ignored). They stay as it left them:"
  printf '%s\n' "$changed" | sed 's/^/  /'
  echo "Full output: $output."
else
  echo "verify: red (exit $status) in ${seconds}s on ${failed}; full output: $output."
fi
if ((task)); then
  streak="$(bash "$OVERLOAD_SCRIPTS/journal.sh" inc verify_red_streak)"
  if ((streak >= 3)); then
    echo "verify: red $streak times in a row. Stop and ask the human: retry with their guidance, or stop the task (skip is not available on a red verify)."
  fi
fi
exit 1
