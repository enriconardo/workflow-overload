# shellcheck shell=bash
# Helpers of the tests: a throwaway project with a config whose check reads
# a file, so that a test decides whether verify is green or red.

setup_repo() {
  WORK="$(mktemp -d)"
  export HOME="$WORK/home"
  mkdir -p "$HOME"
  export CLAUDE_CONFIG_DIR="$HOME/.claude"
  git config --global user.email test@example.com
  git config --global user.name Test
  git config --global init.defaultBranch main
  # Keep the variables of a cloud session out of the tests.
  unset OVERLOAD_CHECK OVERLOAD_CHECK_WORKFLOW_FILES OVERLOAD_RUN_TESTS OVERLOAD_TELEMETRY CLAUDE_CODE_SESSION_ID
  REPO="$WORK/repo"
  mkdir -p "$REPO" && cd "$REPO" || exit 1
  git init -q
  mkdir -p .workflow
  cat >.workflow/config <<'EOF'
version = 1
check   = bash check.sh        # green unless the file red exists
main    = main
EOF
  cat >check.sh <<'EOF'
echo "checking"
if [[ -f red ]]; then echo "Failed: red exists"; exit 1; fi
echo "all good"
EOF
  echo "# demo" >README.md
  git add -A
  git commit -q -m "chore(repo): start"
}

intent() {
  printf 'Problem: the README is short.\nGoal: say what the project does.\n' >"$WORK/intent.md"
  printf '%s\n' "$WORK/intent.md"
}

open_task() {
  bash "$SCRIPTS/branch.sh" S "${1:-docs/readme/describe-project}" "$(intent)" >/dev/null
}

message() {
  printf '%s\n\n%s\n' "$1" "${2:-Why it changes.}" >"$WORK/message.txt"
  printf '%s\n' "$WORK/message.txt"
}

fail() {
  echo "assertion failed: $*" >&2
  exit 1
}

# expect_fail <text> <command...>: the command fails and prints the text.
expect_fail() {
  local text="$1" out
  shift
  if out="$("$@" 2>&1)"; then
    fail "expected a failure of '$*', it succeeded: $out"
  fi
  [[ "$out" == *"$text"* ]] || fail "expected '$text' in the output of '$*', got: $out"
}

expect_eq() {
  [[ "$1" == "$2" ]] || fail "expected '$2', got '$1'${3:+ ($3)}"
}

# set_config <key> <value>: replaces the key's line of the config.
set_config() {
  grep -v "^$1[[:space:]]*=" .workflow/config >"$WORK/config" || true
  printf '%s = %s\n' "$1" "$2" >>"$WORK/config"
  mv "$WORK/config" .workflow/config
}

# A runner that prints JUnit XML as vitest does, from the files' own lines:
# `case <name> <assert|notimpl|pass|skip|typeerror>`, or `load` for a file
# that fails to load.
fake_runner() {
  cat >"$REPO/runner.py" <<'PY'
import os, sys
from xml.sax.saxutils import quoteattr as q
# --base: suites named from the file's first folder, as Playwright names
# them from its testDir (e2e/admin/a.spec.ts is admin/a.spec.ts)
base = sys.argv[1:2] == ["--base"]
print("some log line the runner prints")
print('<?xml version="1.0" encoding="UTF-8" ?>\n<testsuites>')
for path in sys.argv[2 if base else 1:]:
    lines = open(path).read().split("\n")
    print('<testsuite name=%s>' % q(path.split("/", 1)[-1] if base else path))
    if "load" in lines:
        print('<testcase classname=%s name=%s><failure message="Cannot find module" type="Error"/></testcase>' % (q(path), q(path)))
    for line in lines:
        if line.startswith("case "):
            _, name, kind = line.split(" ")
            body = {"assert": '<failure message="expected 1 to be 2" type="AssertionError"/>',
                    "notimpl": '<failure message="" type="NotImplemented"/>',
                    "typeerror": '<failure message="x is not a function" type="TypeError"/>',
                    "skip": "<skipped/>", "pass": ""}[kind]
            print('<testcase classname=%s name=%s>%s</testcase>' % (q(path), q(name), body))
    print("</testsuite>")
print("</testsuites>")
PY
  set_config run_tests 'python3 runner.py {files}'
  git add -A && git commit -qm "chore(repo): fake runner"
}

# verified_commit <line>: a line added to the README, verified and committed.
verified_commit() {
  echo "$1" >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "docs(readme): $1")" >/dev/null
}

# slow_check: a check_integrate, green unless the file slow-red exists.
slow_check() {
  cat >slow.sh <<'EOF'
echo "slow tests"
if [[ -f slow-red ]]; then echo "Failed: slow-red exists"; exit 1; fi
EOF
  set_config check_integrate 'bash slow.sh'
  git add -A && git commit -qm "chore(repo): slow tests"
}

open_l_task() {
  bash "$SCRIPTS/branch.sh" L "${1:-feature/greet/default-name}" "$(intent)" >/dev/null
}

# hidden_submodule: a submodule, `module`, whose moves the git config hides
# from a plain git diff.
hidden_submodule() {
  git init -q module
  git -C module commit -q --allow-empty -m "one"
  git -c advice.addEmbeddedRepo=false add -A && git commit -qm "chore(repo): a submodule"
  git config diff.ignoreSubmodules all
}

# refusing_hook <name> <max>: a hook in core.hooksPath that refuses a message
# whose subject is over <max> characters.
refusing_hook() {
  mkdir -p "$WORK/hooks"
  # shellcheck disable=SC2016 # the hook's own code, expanded when it runs
  printf '#!/usr/bin/env bash\n(( $(head -n 1 "$1" | wc -m) <= %d )) || { echo "subject over %d" >&2; exit 1; }\n' \
    "$(($2 + 1))" "$2" >"$WORK/hooks/$1"
  chmod +x "$WORK/hooks/$1"
  git config core.hooksPath "$WORK/hooks"
}

# approved_spec_on_main [<chunk line>...]: an approved spec, .workflow/specs/s.md,
# committed on main, as a spec task leaves it for /overload:build.
approved_spec_on_main() {
  mkdir -p .workflow/specs
  {
    printf -- '---\nstatus: approved\n---\n\n# Greet\n\n## Chunks\n'
    if (($#)); then printf '%s\n' "$@"; else echo "- [ ] 1. Greet (test-first): a.ts"; fi
  } >.workflow/specs/s.md
  git add -A && git commit -qm "docs(greet): spec"
}

open_build_task() {
  approved_spec_on_main "$@"
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
}

# write_spec <status> <chunk line>...: the journal's spec.
write_spec() {
  mkdir -p .workflow/specs
  {
    printf -- '---\nstatus: %s\n---\n\n# Greet\n\n## Chunks\n' "$1"
    printf '%s\n' "${@:2}"
  } >.workflow/specs/s.md
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
}

tick() {
  local n
  for n in "$@"; do
    sed -i.bak "s/^- \[ \] $n\./- [x] $n./" .workflow/specs/s.md
  done
  rm -f .workflow/specs/s.md.bak
}

# Telemetry: t_on commits `telemetry = true` on main and names the session;
# t_dir is the clone's telemetry folder; t_field <event> <key> [<session>]
# prints the key's value in each event of that name, a line each (`null`
# when the event lacks it), and fails on a line that is not JSON.
t_on() {
  set_config telemetry true
  git add -A && git commit -qm "chore(repo): telemetry on"
  export CLAUDE_CODE_SESSION_ID=session-1
}

t_dir() {
  printf '%s/overload/telemetry\n' "$(cd "$(git rev-parse --git-common-dir)" && pwd)"
}

t_field() {
  python3 - "$(t_dir)/events/${3:-session-1}.jsonl" "$1" "$2" <<'PY'
import json, sys
path, event, key = sys.argv[1:]
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    lines = []
for line in lines:
    record = json.loads(line)
    if record["event"] == event:
        value = record.get(key)
        print(value if isinstance(value, str) else json.dumps(value))
PY
}

# t_server <status>...: a fake server answering each record with the next
# status (the last one repeated), at OVERLOAD_TELEMETRY_URL; the bodies it
# got are in $WORK/posted, a line each. Stopped when the test ends.
t_server() {
  rm -f "$WORK/port" "$WORK/posted"
  touch "$WORK/posted"
  python3 "$TESTS_DIR/fake_server.py" "$WORK/port" "$WORK/posted" "$@" &
  T_SERVER=$!
  trap 'kill "$T_SERVER" 2>/dev/null' EXIT
  local n=0
  until [[ -s "$WORK/port" ]]; do
    ((n++ < 100)) || fail "the fake server did not start"
    python3 -c 'import time; time.sleep(0.05)'
  done
  OVERLOAD_TELEMETRY_URL="http://127.0.0.1:$(cat "$WORK/port")/v1/records"
  export OVERLOAD_TELEMETRY_URL
}

# t_hook <start|end> <session> [<source or reason>] [<transcript>]: runs the
# telemetry's hook as Claude Code does, from the project's folder, its
# output on stdout and stderr.
t_hook() {
  local field=source
  [[ "$1" == end ]] && field=reason
  printf '{"session_id":"%s","%s":"%s","transcript_path":"%s"}' "$2" "$field" "${3:-startup}" "${4:-$WORK/transcripts/$2.jsonl}" |
    CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/telemetry.sh" "$1"
}

# t_clock [<step>]: from here on, `date -u`, the clock of the events and of
# t_call, starts an hour ago and advances <step> seconds, 1 by default, at
# each reading; a negative one goes back. The real one steps in a container,
# which can move a call to another phase.
t_clock() {
  local real step="${1:-1}"
  real="$(command -v date)"
  mkdir -p "$WORK/bin"
  echo "$(($(date +%s) - 3600))" >"$WORK/clock"
  cat >"$WORK/bin/date" <<SH
#!/usr/bin/env bash
[[ "\$1" == -u ]] || exec "$real" "\$@"
seconds=\$((\$(cat "$WORK/clock") + $step))
echo "\$seconds" >"$WORK/clock"
python3 -c 'import sys, time; print(time.strftime(sys.argv[2][1:], time.gmtime(int(sys.argv[1]))))' "\$seconds" "\$2"
SH
  chmod +x "$WORK/bin/date"
  export PATH="$WORK/bin:$PATH"
}

# t_call <transcript> <message id> [<agent's tool use id>]: appends an API
# call of 1,000 tokens at the time `date` gives, launching an agent if given.
t_call() {
  mkdir -p "$(dirname "$1")"
  python3 - "$(date -u +%Y-%m-%dT%H:%M:%S.000Z)" "$@" >>"$1" <<'PY'
import json, sys
now = sys.argv.pop(1)
uses = [{"type": "tool_use", "id": sys.argv[3], "name": "Agent", "input": {}}] if len(sys.argv) > 3 else []
print(json.dumps({"type": "assistant", "timestamp": now, "version": "2.1.334", "message": {
    "id": sys.argv[2], "model": "claude-opus-5-5", "content": uses,
    "usage": {"input_tokens": 1, "output_tokens": 10, "cache_read_input_tokens": 980,
              "cache_creation_input_tokens": 9}}}))
PY
}

# t_posted <python expression over r, a record>: the expression for each
# record the fake server got, a line each.
t_posted() {
  python3 - "$WORK/posted" "$1" <<'PY'
import json, sys
for line in open(sys.argv[1], encoding="utf-8"):
    r = json.loads(line)
    value = eval(sys.argv[2])
    print(value if isinstance(value, str) else json.dumps(value))
PY
}

# t_count <folder>: the files in the telemetry folder's <folder>.
t_count() {
  find "$(t_dir)/$1" -type f 2>/dev/null | wc -l | tr -d ' '
}
