#!/usr/bin/env bash
set -euo pipefail

# Runs every tests/*.test.sh. Each test is a function named test_*, run in a
# subshell inside a fresh temporary git repository, so that one test cannot
# leak into the next. `tests/run.sh [pattern]` runs the tests whose name
# matches the pattern. The tests run in parallel, TESTS_JOBS at a time (one
# per core by default); each one's result and output are printed in one block,
# in the files' order. Every temporary file of a run, the scripts' own
# included, goes in one folder removed when the run ends.

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SCRIPTS="$TESTS_DIR/../plugins/overload/scripts"
pattern="${1:-}"
root="$(mktemp -d)"
# Interrupted, no new test starts and the jobs are stopped; a test under way
# may outlive its job for the command it is running.
cleanup() {
  local pids
  pids="$(jobs -p)"
  # shellcheck disable=SC2086 # a pid per word
  [[ -z "$pids" ]] || kill $pids 2>/dev/null || true
  wait
  rm -rf "$root"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
export TMPDIR="$root"
max_jobs="${TESTS_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
[[ "$max_jobs" =~ ^[1-9][0-9]*$ ]] || { echo "run.sh: TESTS_JOBS takes a number from 1." >&2; exit 2; }
passed=0
failed=0
failures=()

# run_test <file> <name> <log>: runs the test in a subshell, its output in the
# log, and sets `status` to its exit status. Never call it in a condition (if,
# while, &&, ||, !): bash ignores set -e in everything a condition runs, so a
# failing step would no longer stop the test. The canary below checks it.
run_test() {
  set +e
  (
    set -euo pipefail
    # shellcheck source=helpers.sh
    source "$TESTS_DIR/helpers.sh"
    # shellcheck disable=SC1090
    source "$1"
    setup_repo
    "$2"
  ) >"$3" 2>&1
  status=$?
  set -e
}

# job <file> <name> <log>: run_test, its status left in <log>.status, for the
# parent to read. Started with &, which is no condition: set -e holds.
job() {
  run_test "$@"
  echo "$status" >"$3.status"
}

# The canary: a test whose failing step no assertion checks must fail, or a
# test that passes here proves nothing. It runs as the tests do, as a job.
canary="$root/canary"
printf 'test_canary() {\n  false\n  true\n}\n' >"$canary"
job "$canary" test_canary "$root/canary.log" &
wait
if [[ "$(cat "$root/canary.log.status")" == 0 ]]; then
  echo "run.sh: a test passed past a failing step; this harness ignores set -e, refusing to run." >&2
  exit 2
fi

files=()
tests=()
for file in "$TESTS_DIR"/*.test.sh; do
  mapfile -t names < <(bash -c "source '$TESTS_DIR/helpers.sh'; source '$file'; declare -F" | awk '$3 ~ /^test_/ { print $3 }')
  for name in ${names[@]+"${names[@]}"}; do
    [[ -z "$pattern" || "$name" == *"$pattern"* ]] || continue
    files+=("$file")
    tests+=("$name")
  done
done

# report: prints, in order, the tests that ended after the last one printed.
# With `all`, once every job ended, a test with no status counts as failed.
next=0
report() {
  local log label result
  while ((next < ${#tests[@]})); do
    log="$root/log.$next"
    if [[ -s "$log.status" ]]; then
      result="$(cat "$log.status")"
    elif [[ "${1:-}" == all ]]; then
      result="none, killed"
    else
      return 0
    fi
    label="$(basename "${files[next]}") ${tests[next]}"
    if [[ "$result" == 0 ]]; then
      passed=$((passed + 1))
      echo "ok   $label"
    else
      failed=$((failed + 1))
      failures+=("$label")
      echo "FAIL $label"
      sed 's/^/     | /' "$log"
    fi
    next=$((next + 1))
  done
}

running=0
for n in "${!tests[@]}"; do
  if ((running == max_jobs)); then
    wait -n || true
    running=$((running - 1))
    report
  fi
  job "${files[n]}" "${tests[n]}" "$root/log.$n" &
  running=$((running + 1))
done
wait
report all

echo
((failed == 0)) || printf 'FAIL %s\n' "${failures[@]}"
echo "$passed passed, $failed failed"
((failed == 0))
