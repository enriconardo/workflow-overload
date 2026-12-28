# shellcheck shell=bash
# Tests of the harness itself, run.sh and check.sh, on a copy in a small
# project of its own.

# harness_project: a project where every part of check.sh is green.
harness_project() {
  mkdir -p tests server/tests .claude-plugin plugins/overload/{scripts,.claude-plugin,hooks} bin
  cp "$TESTS_DIR"/{run,check,helpers}.sh tests/
  touch plugins/overload/scripts/a.sh server/a.sh server/tests/__init__.py
  printf '#!/bin/sh\n' >bin/shellcheck
  chmod +x bin/shellcheck
  export PATH="$REPO/bin:$PATH"
  local file
  for file in .claude-plugin/marketplace.json plugins/overload/.claude-plugin/plugin.json plugins/overload/hooks/hooks.json; do
    echo '{}' >"$file"
  done
  printf 'test_one() { sleep 0.2; }\ntest_two() { echo two; }\n' >tests/a.test.sh
  python_test tests/test_a.py True
  python_test server/tests/test_b.py True
}

# python_test <file> <condition>: a test file with one test, which asserts it.
python_test() {
  printf 'import unittest\n\n\nclass T(unittest.TestCase):\n    def test_it(self):\n        self.assertTrue(%s)\n' "$2" >"$1"
}

test_run_prints_every_test_in_order_and_fails_on_one() {
  harness_project
  expect_eq "$(TESTS_JOBS=2 bash tests/run.sh)" $'ok   a.test.sh test_one\nok   a.test.sh test_two\n\n2 passed, 0 failed'
  printf 'test_bad() {\n  echo said\n  false\n  echo never\n}\n' >tests/b.test.sh
  expect_fail $'FAIL b.test.sh test_bad\n     | said\n\nFAIL b.test.sh test_bad\n2 passed, 1 failed' bash tests/run.sh
  expect_eq "$(bash tests/run.sh two)" $'ok   a.test.sh test_two\n\n1 passed, 0 failed'
}

test_run_counts_a_killed_test_as_failed() {
  harness_project
  # The test's parent is the job that would write its status.
  # shellcheck disable=SC2016 # the test's own code
  printf 'test_killed() { local me=$BASHPID; kill -9 "$(ps -o ppid= -p "$me" | tr -d " ")"; }\n' >tests/b.test.sh
  expect_fail "FAIL b.test.sh test_killed" bash tests/run.sh
}

test_check_is_green_only_when_every_part_is() {
  harness_project
  local out
  out="$(bash tests/check.sh)" || fail "red: $out"
  [[ "$out" == *"ok   shell tests: 2 passed, 0 failed"*"ok   server test_b.py: Ran 1 test"*"ok   json"* ]] || fail "$out"
  python_test server/tests/test_b.py False
  expect_fail "RED  server test_b.py" bash tests/check.sh
  python_test server/tests/test_b.py True
  python_test tests/test_a.py False
  expect_fail "RED  python tests" bash tests/check.sh
  python_test tests/test_a.py True
  printf 'test_bad() { false; }\n' >tests/b.test.sh
  expect_fail "RED  shell tests" bash tests/check.sh
  rm tests/b.test.sh
  echo '{' >plugins/overload/hooks/hooks.json
  expect_fail "hooks.json: not JSON" bash tests/check.sh
  echo '{}' >plugins/overload/hooks/hooks.json
  printf '#!/bin/sh\necho SC1000; exit 1\n' >bin/shellcheck
  expect_fail $'SC1000\n\nRED  shellcheck' bash tests/check.sh
}
