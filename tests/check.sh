#!/usr/bin/env bash
set -euo pipefail

# The config's `check`: every check of the CI, run at the same time. The parts
# share nothing: shellcheck, the shell tests (tests/run.sh, parallel in turn),
# the Python tests of tests/, those of server/, a process per file, and the
# JSON files. A red part fails the whole, after every part has ended; the
# output of the red ones is printed last, the shortest last of all, since
# verify.sh shows the end.

cd "$(dirname "${BASH_SOURCE[0]}")/.."
logs="$(mktemp -d)"
names=()
pids=()

# shellcheck disable=SC2317 # run by the trap
cleanup() {
  local pids
  pids="$(jobs -p)"
  # shellcheck disable=SC2086 # a pid per word
  [[ -z "$pids" ]] || kill $pids 2>/dev/null || true
  wait
  rm -rf "$logs"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# part <name> <command...>: starts the command, its output in the part's log.
part() {
  names+=("$1")
  "${@:2}" >"$logs/$((${#names[@]} - 1))" 2>&1 &
  pids+=($!)
}

# shellcheck disable=SC2317 # run by part
json_files() {
  local file red=0
  for file in .claude-plugin/marketplace.json plugins/overload/.claude-plugin/plugin.json plugins/overload/hooks/hooks.json; do
    python3 -m json.tool "$file" >/dev/null || { echo "$file: not JSON"; red=1; }
  done
  return "$red"
}

part shellcheck shellcheck -x plugins/overload/scripts/*.sh tests/*.sh server/*.sh
part "shell tests" bash tests/run.sh
part "python tests" python3 -m unittest discover -s tests
while IFS= read -r file; do
  part "server $file" python3 -m unittest discover -s server -p "$file"
done < <(find server -name 'test_*.py' -exec basename {} \; | sort -u)
part json json_files

red=()
for n in "${!names[@]}"; do
  if wait "${pids[n]}"; then
    # With the count of a suite's tests, when the part prints one.
    count="$(grep -E '^Ran |passed,' "$logs/$n" | tail -n 1 || true)"
    echo "ok   ${names[n]}${count:+: $count}"
  else
    red+=("$n")
  fi
done
((${#red[@]})) || exit 0

while read -r _ n; do
  echo
  echo "== RED: ${names[n]}"
  cat "$logs/$n"
done < <(for n in "${red[@]}"; do echo "$(wc -l <"$logs/$n") $n"; done | sort -rn)
echo
for n in "${red[@]}"; do echo "RED  ${names[n]}"; done
exit 1
