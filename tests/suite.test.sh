# shellcheck shell=bash
# The L path's suite records and red check. Run by tests/run.sh.

write_test() {
  mkdir -p __tests__
  printf '%s\n' "${@:2}" >"__tests__/$1"
}

test_suite_records_only_test_files_and_keeps_the_branch() {
  open_l_task
  head="$(git rev-parse HEAD)"
  write_test greet.test.ts "case a assert"
  echo "stub" >greet.ts
  bash "$SCRIPTS/suite.sh" record | grep -q "__tests__/greet.test.ts" || fail "not recorded"
  expect_eq "$(git rev-parse HEAD)" "$head" "the branch did not move"
  expect_eq "$(bash "$SCRIPTS/suite.sh" files)" "__tests__/greet.test.ts"
  git show-ref | grep -q "refs/overload/suite/feature/greet/default-name/1" || fail "no ref"
  [[ -n "$(git status --porcelain -- __tests__)" ]] || fail "the working tree changed"
}

test_suite_record_refuses_nothing_and_a_reference_model() {
  open_l_task
  expect_fail "nothing to record" bash "$SCRIPTS/suite.sh" record
  write_test a.test.ts "case a assert"
  mkdir -p .workflow/reference && echo x >.workflow/reference/model.ts
  expect_fail "reference model" bash "$SCRIPTS/suite.sh" record
}

test_commit_refuses_a_changed_recorded_test() {
  open_l_task
  write_test greet.test.ts "case a assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  write_test greet.test.ts "case a pass"
  bash "$SCRIPTS/verify.sh" >/dev/null
  expect_fail "differ from the suite the test-author handed over" bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')"
  write_test greet.test.ts "case a assert"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')" >/dev/null
}

test_commit_refuses_an_unrecorded_test_file_during_a_test_first_chunk() {
  write_test old.test.ts "case old pass"
  git add -A && git commit -qm "test(greet): an existing test"
  open_l_task
  write_test a.test.ts "case a assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  write_test extra.test.ts "case mine pass"
  bash "$SCRIPTS/verify.sh" >/dev/null
  expect_fail "not in the suite the test-author recorded" bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')"
  rm __tests__/extra.test.ts
  write_test old.test.ts "case old skip"
  bash "$SCRIPTS/verify.sh" >/dev/null
  expect_fail "__tests__/old.test.ts" bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')"
  git checkout -q -- __tests__/old.test.ts
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')" >/dev/null
  # the next chunk is not test-first: no record on this HEAD, tests are free
  write_test wiring.test.ts "case w pass"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): wire it')" >/dev/null
}

test_a_renamed_test_file_stays_in_the_suite() {
  write_test old.test.ts "case a pass" "case b pass" "case c pass"
  git add -A && git commit -qm "test(greet): an existing test"
  open_l_task
  git mv __tests__/old.test.ts __tests__/new.test.ts
  printf '%s\n' "case d assert" >>__tests__/new.test.ts
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/suite.sh" files | grep -qx "__tests__/old.test.ts" || fail "the old path is not in the suite"
  bash "$SCRIPTS/suite.sh" check
}

test_a_new_record_supersedes_the_old_one() {
  open_l_task
  write_test greet.test.ts "case a assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  write_test greet.test.ts "case a notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/suite.sh" check
  bash "$SCRIPTS/suite.sh" diff | grep -q "as recorded (2)" || fail "not the second record"
}

test_a_new_record_covers_a_file_put_back_to_head() {
  write_test old.test.ts "case old pass"
  git add -A && git commit -qm "test(greet): an existing test"
  open_l_task
  write_test old.test.ts "case old assert"
  write_test a.test.ts "case a assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  # the test-author puts old.test.ts back as HEAD has it, and records again
  git checkout -q -- __tests__/old.test.ts
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/suite.sh" check
  bash "$SCRIPTS/suite.sh" diff | grep -q "old.test.ts: as recorded (2)" || fail "not covered by the second record"
  # and a change to it after that is still refused
  write_test old.test.ts "case old skip"
  expect_fail "__tests__/old.test.ts" bash "$SCRIPTS/suite.sh" check
}

# The tests `check` leaves out, end-to-end in e2e/, run by their own command.
integrate_tests() {
  set_config integrate_tests_glob 'e2e/**'
  git add -A && git commit -qm "chore(repo): tests outside check"
}

write_e2e() {
  mkdir -p e2e
  printf '%s\n' "${@:2}" >"e2e/$1"
}

test_suite_records_and_guards_the_tests_outside_check() {
  integrate_tests
  write_e2e old.e2e.ts "case old pass"
  git add -A && git commit -qm "test(greet): an existing end-to-end test"
  open_l_task
  write_e2e a.e2e.ts "case a assert"
  write_test b.test.ts "case b assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  expect_eq "$(bash "$SCRIPTS/suite.sh" files)" $'__tests__/b.test.ts\ne2e/a.e2e.ts'
  write_e2e a.e2e.ts "case a pass"
  expect_fail "e2e/a.e2e.ts" bash "$SCRIPTS/suite.sh" check
  write_e2e a.e2e.ts "case a assert"
  write_e2e old.e2e.ts "case old skip"
  expect_fail "not in the suite the test-author recorded" bash "$SCRIPTS/suite.sh" check
}

# A second runner for the tests outside check, which says it ran.
e2e_runner() {
  fake_runner
  integrate_tests
  set_config run_integrate_tests 'echo "e2e runner"; python3 runner.py {files}'
  git add -A && git commit -qm "chore(repo): an end-to-end runner"
}

test_red_check_runs_each_test_file_through_its_own_command() {
  e2e_runner
  write_e2e old.e2e.ts "case old pass"
  git add -A && git commit -qm "test(greet): an existing end-to-end test"
  open_l_task
  write_test a.test.ts "case green pass"
  write_e2e old.e2e.ts "case old pass" "case new notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$(red_report)" == *"e2e/old.e2e.ts > old: passes, already in HEAD"* ]] || fail "existing: $(red_report)"
  [[ "$(red_report)" == *"e2e/old.e2e.ts > new: red, NotImplemented"* ]] || fail "red: $(red_report)"
  [[ "$out" == *"valid red"*"1 new test passes already"* ]] || fail "across both runs: $out"
  state="$(git rev-parse --git-path overload)"
  grep -q "e2e runner" "$state/red-check-integrate-output.txt" || fail "not through run_integrate_tests"
  ! grep -q "e2e/" "$state/red-check-output.txt" || fail "an end-to-end test ran through run_tests"
  expect_eq "$(cat e2e/old.e2e.ts)" $'case old pass\ncase new notimpl' "the working file restored"
}

test_red_check_names_only_the_output_its_runs_wrote() {
  e2e_runner
  open_l_task
  write_e2e a.e2e.ts "case a typeerror"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  set +e
  out="$(bash "$SCRIPTS/red-check.sh" 2>&1)"
  set -e
  [[ "$out" == *"red-check-integrate-output.txt"* && "$out" != *"red-check-output.txt"* ]] || fail "$out"
}

test_red_check_without_run_integrate_tests_skips_only_those_files() {
  fake_runner
  integrate_tests
  open_l_task
  write_test a.test.ts "case a assert"
  write_e2e b.e2e.ts "case b assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"e2e/b.e2e.ts"*"no 'run_integrate_tests'"* && "$out" == *"valid red"* ]] || fail "$out"
  # the chunk's test in check withdrawn: only the skipped file is left
  rm -r __tests__
  write_e2e b.e2e.ts "case b notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"red check skipped"* ]] || fail "only skipped files: $out"
}

test_red_check_names_the_command_that_printed_no_xml() {
  fake_runner
  integrate_tests
  set_config run_integrate_tests 'echo nothing {files}'
  git add -A && git commit -qm "chore(repo): an end-to-end runner without xml"
  open_l_task
  write_test a.test.ts "case a assert"
  write_e2e b.e2e.ts "case b assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  expect_fail "check the config's run_integrate_tests" bash "$SCRIPTS/red-check.sh"
}

# the red check's line per testcase, which it leaves in the state folder
red_report() {
  cat "$(git rev-parse --git-path overload)/red-check-report.txt"
}

test_red_check_prints_a_summary_and_leaves_each_test_in_its_report() {
  fake_runner
  open_l_task
  write_test a.test.ts "case one assert" "case two assert" "case three notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"valid red"* && "$out" == *"reds: AssertionError 2 new; NotImplemented 1 new"* ]] || fail "$out"
  [[ "$out" == *"2 × AssertionError: expected 1 to be 2"* ]] || fail "shared message: $out"
  [[ "$out" != *"a.test.ts > one"* ]] || fail "a line per testcase: $out"
  [[ "$out" == *"the report, a line per test: $(git rev-parse --git-path overload)/red-check-report.txt"* ]] || fail "$out"
  [[ "$(red_report)" == *"__tests__/a.test.ts > one: red, AssertionError"* ]] || fail "$(red_report)"
  # a run with no XML leaves no report of an earlier run behind
  set_config run_tests 'echo nothing {files}'
  expect_fail "printed no JUnit XML" bash "$SCRIPTS/red-check.sh"
  [[ ! -e "$(git rev-parse --git-path overload)/red-check-report.txt" ]] || fail "a stale report"
}

test_red_check_accepts_assertions_and_not_implemented() {
  fake_runner
  open_l_task
  write_test a.test.ts "case one assert" "case two notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"valid red, every new test fails"* ]] || fail "$out"
}

test_red_check_reads_a_report_the_runner_writes_to_dev_stdout() {
  fake_runner
  # as pytest --junitxml=/dev/stdout: the report opens /dev/stdout anew, around the runner's own lines
  cat >"$REPO/stdout-runner.py" <<'PY'
import subprocess, sys
report = subprocess.run([sys.executable, "runner.py"] + sys.argv[1:], capture_output=True, text=True).stdout
print("collected 2 items", flush=True)
with open("/dev/stdout", "w") as handle:
    handle.write(report[report.index("<?xml"):])
print("2 failed in 0.01s", flush=True)
PY
  set_config run_tests 'python3 stdout-runner.py {files}'
  git add -A && git commit -qm "chore(repo): a runner that writes its report to /dev/stdout"
  open_l_task
  write_test a.test.ts "case one assert" "case two notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"valid red, every new test fails"* ]] || fail "$out"
}

test_red_check_refuses_load_errors_passes_skips_and_type_errors() {
  fake_runner
  open_l_task
  write_test a.test.ts "load"
  write_test b.test.ts "case green pass" "case red assert"
  write_test c.test.ts "case s skip"
  write_test d.test.ts "case t typeerror"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  set +e
  out="$(bash "$SCRIPTS/red-check.sh" 2>&1)"
  status=$?
  set -e
  expect_eq "$status" 1
  report="$(red_report)"
  [[ "$report" == *"a.test.ts"*"LOAD ERROR"* ]] || fail "load: $report"
  [[ "$report" == *"b.test.ts > green: passes already"* ]] || fail "pass: $report"
  [[ "$report" == *"c.test.ts > s: skipped"* ]] || fail "skip: $report"
  [[ "$report" == *"d.test.ts > t: red for the wrong reason, TypeError"* ]] || fail "type: $report"
  [[ "$report" == *"b.test.ts > red: red, AssertionError"* ]] || fail "red ok: $report"
  [[ "$out" == *"1 × red for the wrong reason, TypeError"*"(e.g. __tests__/d.test.ts > t)"* ]] || fail "summary: $out"
}

test_red_check_judges_only_the_tests_new_to_a_file() {
  fake_runner
  write_test a.test.ts "case old pass"
  git add -A && git commit -qm "test(greet): an existing test"
  open_l_task
  write_test a.test.ts "case old pass" "case new assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$(red_report)" == *"a.test.ts > old: passes, already in HEAD"* && "$out" == *"valid red"* ]] || fail "$out"
  expect_eq "$(git show HEAD:__tests__/a.test.ts)" "case old pass" "HEAD untouched"
  expect_eq "$(cat __tests__/a.test.ts)" $'case old pass\ncase new assert' "the working file restored"

  write_test a.test.ts "case old typeerror" "case new pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  set +e
  out="$(bash "$SCRIPTS/red-check.sh" 2>&1)"
  status=$?
  set -e
  expect_eq "$status" 1
  [[ "$(red_report)" == *"a.test.ts > new: passes already"* ]] || fail "new pass: $(red_report)"
  [[ "$(red_report)" == *"a.test.ts > old: red for the wrong reason, TypeError"* ]] || fail "old type: $(red_report)"
}

# A runner that adds the files of each run, on a line, to runs.log in the
# state folder.
logged_runner() {
  fake_runner
  # shellcheck disable=SC2016 # the runner's shell expands it
  set_config run_tests 'echo {files} >>"$(git rev-parse --git-path overload)/runs.log"; python3 runner.py {files}'
  git add -A && git commit -qm "chore(repo): runner logs its files"
}

# The red check's runs since the last call.
runs() {
  local log
  log="$(git rev-parse --git-path overload)/runs.log"
  [[ ! -f "$log" ]] || cat "$log"
  rm -f "$log"
}

test_red_check_runs_only_the_chunk_s_files() {
  logged_runner
  open_l_task
  write_test one.test.ts "case one pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): one')" >/dev/null
  runs >/dev/null
  expect_fail "no suite recorded on this HEAD" bash "$SCRIPTS/red-check.sh"
  write_test two.test.ts "case two assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"valid red"* ]] || fail "$out"
  expect_eq "$(runs)" "__tests__/two.test.ts"
  expect_eq "$(bash "$SCRIPTS/suite.sh" files)" $'__tests__/one.test.ts\n__tests__/two.test.ts' "suite.sh files lists every chunk's"
}

test_red_check_keeps_the_old_names_from_a_valid_red() {
  logged_runner
  write_test a.test.ts "case old pass"
  write_test b.test.ts "case older pass"
  git add -A && git commit -qm "test(greet): existing tests"
  open_l_task
  a=__tests__/a.test.ts b=__tests__/b.test.ts
  write_test a.test.ts "case old pass" "case new typeerror"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  if bash "$SCRIPTS/red-check.sh" >/dev/null 2>&1; then fail "a wrong red passed"; fi
  expect_eq "$(runs)" "$a"$'\n'"$a" "a first check"
  write_test a.test.ts "case old pass" "case new assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(runs)" "$a"$'\n'"$a" "nothing kept from a red that is not valid"
  bash "$SCRIPTS/red-check.sh" --without-code >/dev/null
  expect_eq "$(runs)" "$a" "the names kept"
  [[ "$(red_report)" == *"a.test.ts > old: passes, already in HEAD"* ]] || fail "$(red_report)"
  # a file the chunk changes only now gets its first run, alone
  write_test b.test.ts "case older pass" "case newer assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(runs)" "$b"$'\n'"$a $b" "a file with no names kept"
  [[ "$(red_report)" == *"a.test.ts > old: passes, already in HEAD"*"b.test.ts > older: passes, already in HEAD"* ]] || fail "$(red_report)"
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(runs)" "$a $b" "both kept"
  # another HEAD has names of its own
  git commit -q --allow-empty --no-verify -m "chore(repo): another HEAD"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(runs)" "$a $b"$'\n'"$a $b" "another HEAD"
  bash "$SCRIPTS/suite.sh" clear
  [[ ! -e "$(git rev-parse --git-path overload)/red-check-names/$(git branch --show-current)" ]] || fail "suite.sh clear left the names"
}

test_red_check_keeps_no_names_of_a_file_that_does_not_load_in_head() {
  logged_runner
  write_test a.test.ts "load"
  write_test b.test.ts ""
  write_test c.test.ts "case old pass"
  git add -A && git commit -qm "test(greet): tests that do not load"
  open_l_task
  a=__tests__/a.test.ts b=__tests__/b.test.ts c=__tests__/c.test.ts
  write_test a.test.ts "case x assert"
  write_test b.test.ts "case y assert"
  write_test c.test.ts "case old pass" "case z assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(runs)" "$a $b $c"$'\n'"$a $b $c"
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(runs)" "$a $b"$'\n'"$a $b $c"
}

test_red_check_hands_new_green_tests_to_the_step_reviewer() {
  fake_runner
  open_l_task
  write_test a.test.ts "case red assert" "case green pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"valid red"*"1 new test passes already"*"mutation check"* ]] || fail "$out"
  green="$(green_list)"
  [[ "$out" == *"$green"* ]] || fail "the list's path not named: $out"
  expect_eq "$(cat "$green")" "__tests__/a.test.ts > green"
}

# The green list of the branch and HEAD.
green_list() {
  printf '%s/red-check-green/%s/%s.txt\n' "$(git rev-parse --git-path overload)" "$(git branch --show-current)" "$(git rev-parse HEAD)"
}

test_the_green_list_is_bound_to_the_branch_and_its_head() {
  fake_runner
  open_l_task
  write_test a.test.ts "case red assert" "case green pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  [[ -s "$(green_list)" ]] || fail "no list"
  write_test a.test.ts "case red pass" "case green pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')" >/dev/null
  [[ ! -e "$(green_list)" ]] || fail "a list on the new HEAD"
  # a red check skipped leaves no list of an earlier run
  write_test b.test.ts "case red assert" "case green pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  [[ -s "$(green_list)" ]] || fail "no list"
  OVERLOAD_RUN_TESTS='' bash "$SCRIPTS/red-check.sh" | grep -q skipped || fail "not skipped"
  [[ ! -e "$(green_list)" ]] || fail "a skipped red check left the earlier list"
  bash "$SCRIPTS/red-check.sh" >/dev/null
  bash "$SCRIPTS/suite.sh" clear
  [[ ! -e "$(green_list)" ]] || fail "suite.sh clear left the list"
}

test_integrate_clears_the_green_list() {
  fake_runner
  open_l_task
  write_test a.test.ts "case red assert" "case green pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  folder="$(dirname "$(green_list)")"
  [[ -d "$folder" ]] || fail "no folder"
  write_test a.test.ts "case red pass" "case green pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')" >/dev/null
  bash "$SCRIPTS/integrate.sh" >/dev/null
  [[ ! -e "$folder" ]] || fail "integrate left the branch's lists"
}

test_red_check_leaves_out_the_test_files_the_suite_deletes() {
  fake_runner
  write_test gone.test.ts "case old pass"
  git add -A && git commit -qm "test(greet): a test to retire"
  open_l_task
  git rm -q __tests__/gone.test.ts
  write_test a.test.ts "case new assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"valid red"* ]] || fail "$out"
  [[ "$out" != *"gone.test.ts"*"not in the runner"* ]] || fail "deleted file judged: $out"
}

test_red_check_without_code_runs_the_suite_against_the_stubs() {
  fake_runner
  set_config run_tests 'cat greet.ts; python3 runner.py {files}'
  git add -A && git commit -qm "chore(repo): runner shows the source"
  open_l_task
  write_test a.test.ts "case a assert"
  echo "stub" >greet.ts
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  # the implementer has written the code, a test is fixed and recorded again
  echo "real code" >greet.ts
  echo "more code" >other.ts
  write_test a.test.ts "case a notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh" --without-code)"
  [[ "$out" == *"valid red"* ]] || fail "not valid: $out"
  grep -qx "stub" "$(git rev-parse --git-path overload)/red-check-output.txt" || fail "the run did not see the stubs"
  ! grep -qx "real code" "$(git rev-parse --git-path overload)/red-check-output.txt" || fail "the run saw the code"
  expect_eq "$(cat greet.ts)" "real code" "the code is back"
  expect_eq "$(cat other.ts)" "more code" "the new file is back"
}

test_branch_clears_what_a_deleted_branch_of_its_name_left() {
  fake_runner
  write_test old.test.ts "case old pass"
  git add -A && git commit -qm "test(greet): an existing test"
  open_l_task
  write_test greet.test.ts "case a notimpl"
  write_test old.test.ts "case old pass" "case b notimpl"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  [[ -d .git/overload/red-check-names/feature/greet/default-name ]] || fail "no names kept"
  git checkout -q HEAD -- __tests__/old.test.ts
  printf 'the map\n' >"$WORK/map.md"
  bash "$SCRIPTS/journal.sh" keep map "$WORK/map.md" >/dev/null
  # what must stay: the records of a branch whose name only starts the same
  git update-ref refs/overload/suite/feature/greet/default-name-2/1 HEAD
  rm -r __tests__/greet.test.ts .workflow/journal.md
  git switch -q main
  git branch -q -D feature/greet/default-name
  out="$(bash "$SCRIPTS/branch.sh" L feature/greet/default-name "$(intent)")"
  [[ "$out" == *"Cleared what a deleted branch of this name left"* ]] || fail "$out"
  expect_eq "$(git for-each-ref --format='%(refname)' refs/overload)" refs/overload/suite/feature/greet/default-name-2/1
  [[ ! -e .git/overload/kept/feature/greet/default-name ]] || fail "the kept map stayed"
  [[ ! -e .git/overload/red-check-green/feature/greet/default-name ]] || fail "the green lists stayed"
  [[ ! -e .git/overload/red-check-names/feature/greet/default-name ]] || fail "the old tests' names stayed"
  write_test greet.test.ts "case a notimpl"
  [[ "$(bash "$SCRIPTS/suite.sh" record)" == *"Recorded suite 1 "* ]] || fail "the old suite's number goes on"
}

test_branch_says_nothing_of_a_name_that_left_nothing() {
  out="$(bash "$SCRIPTS/branch.sh" L feature/greet/default-name "$(intent)")"
  [[ "$out" != *"Cleared"* ]] || fail "$out"
}

test_red_check_without_code_and_no_valid_red_before_runs_against_head() {
  fake_runner
  set_config run_tests 'ls; python3 runner.py {files}'
  git add -A && git commit -qm "chore(repo): runner lists the tree"
  open_l_task
  write_test a.test.ts "case a assert"
  echo "code" >greet.ts
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" --without-code >/dev/null
  ! grep -qx "greet.ts" "$(git rev-parse --git-path overload)/red-check-output.txt" || fail "the code was in place"
  expect_eq "$(cat greet.ts)" "code" "the code is back"
}

test_red_check_refuses_a_suite_where_nothing_fails() {
  fake_runner
  write_test a.test.ts "case old pass"
  git add -A && git commit -qm "test(greet): an existing test"
  open_l_task
  write_test a.test.ts "case old pass" ""
  bash "$SCRIPTS/suite.sh" record >/dev/null
  expect_fail "no recorded test fails" bash "$SCRIPTS/red-check.sh"
}

test_red_check_without_run_tests_is_skipped() {
  set_config run_tests ''
  git add -A && git commit -qm "chore(repo): no run_tests"
  open_l_task
  # as before the tests outside check: skipped before the suite is looked at
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"red check skipped"* ]] || fail "no suite: $out"
  write_test a.test.ts "case one assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"red check skipped"* ]] || fail "$out"
  [[ ! -e "$(git rev-parse --git-path overload)/runs.log" ]] || fail "run log written"
}

test_junit_types_found_prints_what_the_runner_reported() {
  fake_runner
  write_test probe-assert.test.ts "case a assert"
  write_test probe-stub.test.ts "case s notimpl"
  write_test probe-load.test.ts "load"
  files=(__tests__/probe-assert.test.ts __tests__/probe-stub.test.ts __tests__/probe-load.test.ts)
  python3 runner.py "${files[@]}" >"$WORK/out.txt"
  out="$(python3 "$SCRIPTS/junit.py" --types-found "$WORK/out.txt" "${files[@]}" __tests__/missing.test.ts)"
  expect_eq "$out" "__tests__/probe-assert.test.ts > a: AssertionError
__tests__/probe-stub.test.ts > s: NotImplemented
__tests__/probe-load.test.ts > __tests__/probe-load.test.ts: LOAD ERROR
__tests__/missing.test.ts: not in the runner's report"
  echo nothing >"$WORK/empty.txt"
  expect_fail "printed no JUnit XML" python3 "$SCRIPTS/junit.py" --types-found "$WORK/empty.txt" "${files[@]}"
}

test_red_check_without_xml_says_so() {
  set_config run_tests 'echo nothing {files}'
  git add -A && git commit -qm "chore(repo): no xml"
  open_l_task
  write_test a.test.ts "case one assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  expect_fail "printed no JUnit XML" bash "$SCRIPTS/red-check.sh"
}

test_verify_runs_every_recorded_suite_of_the_branch() {
  fake_runner
  open_l_task
  write_test first.test.ts "case a pass" "case s skip"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"*"the recorded tests"* ]] || fail "$out"
  grep -q "1 passed, 1 skipped, in 1 file" "$(git rev-parse --git-path overload)/verify-output.txt" || fail "no count"
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): first')" >/dev/null
  # the next chunk: its suite and the first one run together
  write_test second.test.ts "case b assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  if out="$(bash "$SCRIPTS/verify.sh" 2>&1)"; then fail "green: $out"; fi
  [[ "$out" == *"second.test.ts > b: fails, AssertionError"*"verify: red"*"the recorded tests"* ]] || fail "$out"
  # shellcheck source=../plugins/overload/scripts/lib.sh
  source "$SCRIPTS/lib.sh"
  is_verified && fail "a red suite left the tree verified"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" "1"
}

test_verify_runs_the_recorded_tests_outside_check_through_their_command() {
  e2e_runner
  open_l_task
  write_test a.test.ts "case a pass"
  write_e2e b.e2e.ts "case b pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"*"the recorded tests"* ]] || fail "$out"
  state="$(git rev-parse --git-path overload)"
  grep -q "e2e runner" "$state/verify-integrate-suite-output.txt" || fail "not through run_integrate_tests"
  grep -q "2 passed, 0 skipped, in 2 files" "$state/verify-output.txt" || fail "not judged as one run"
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): first')" >/dev/null
  write_e2e c.e2e.ts "case c assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  if out="$(bash "$SCRIPTS/verify.sh" 2>&1)"; then fail "green: $out"; fi
  [[ "$out" == *"e2e/c.e2e.ts > c: fails, AssertionError"* ]] || fail "$out"
  set_config run_integrate_tests 'echo "e2e runner"; python3 runner.py {files}; exit 4'
  write_e2e c.e2e.ts "case c pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  expect_fail "run_integrate_tests exited 4" bash "$SCRIPTS/verify.sh"
}

test_verify_and_red_check_match_each_run_to_its_own_files() {
  fake_runner
  set_config integrate_tests_glob 'e2e/**/*.spec.ts'
  set_config run_integrate_tests 'python3 runner.py --base {files}'
  git add -A && git commit -qm "chore(repo): an end-to-end runner naming suites by file name"
  open_l_task
  mkdir -p src
  printf 'case u pass\n' >src/login.spec.ts
  write_e2e login.spec.ts "case e pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"* ]] || fail "verify: $out"
  printf 'case e pass\ncase f assert\n' >e2e/login.spec.ts
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"valid red"* && "$(red_report)" == *"e2e/login.spec.ts > f: red, AssertionError"* ]] || fail "red check: $out"
  # within one run: the suite login.spec.ts ends e2e/admin/login.spec.ts too
  bash "$SCRIPTS/suite.sh" clear
  mkdir -p e2e/admin
  printf 'case a pass\n' >e2e/admin/login.spec.ts
  write_e2e login.spec.ts "case e pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"* ]] || fail "verify, same name in two folders: $out"
}

test_verify_without_run_integrate_tests_says_their_files_did_not_run() {
  fake_runner
  integrate_tests
  open_l_task
  write_test a.test.ts "case a pass"
  write_e2e b.e2e.ts "case b assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"*"no 'run_integrate_tests'"*"e2e/b.e2e.ts"* ]] || fail "$out"
}

test_verify_is_red_on_a_runner_that_fails_or_prints_no_xml() {
  fake_runner
  set_config run_tests 'echo no xml here {files}'
  git add -A && git commit -qm "chore(repo): a runner without xml"
  open_l_task
  write_test a.test.ts "case a pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  expect_fail "printed no JUnit XML" bash "$SCRIPTS/verify.sh"
  set_config run_tests 'python3 runner.py {files}; exit 3'
  expect_fail "exited 3" bash "$SCRIPTS/verify.sh"
}

test_verify_without_run_tests_or_a_suite_runs_check_only() {
  open_l_task
  write_test a.test.ts "case a assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"* && "$out" != *"recorded tests"* ]] || fail "$out"
}

test_verify_leaves_out_the_test_files_a_suite_deletes() {
  fake_runner
  write_test gone.test.ts "case g pass"
  git add -A && git commit -qm "test(greet): gone"
  open_l_task
  git rm -q __tests__/gone.test.ts
  write_test kept.test.ts "case k pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"*"the recorded tests"* ]] || fail "$out"
}

test_integrate_clears_the_suite() {
  open_l_task
  write_test greet.test.ts "case a assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  git update-ref refs/overload/base/feature/greet/default-name HEAD
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): x')" >/dev/null
  bash "$SCRIPTS/integrate.sh" >/dev/null
  [[ -z "$(git for-each-ref refs/overload/suite refs/overload/base)" ]] || fail "suite refs left"
}

test_integrate_wants_a_built_spec_done_and_ticked() {
  open_build_task "- [x] 1. First (no test-first): a" "- [ ] 2. Second (no test-first): b"
  echo b >b
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): b')" >/dev/null
  expect_fail "chunks not ticked" bash "$SCRIPTS/integrate.sh"
  tick 2
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): tick')" >/dev/null
  expect_fail "is not 'status: done'" bash "$SCRIPTS/integrate.sh"
  sed -i.bak 's/^status: approved/status: done/' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): done')" >/dev/null
  bash "$SCRIPTS/integrate.sh" >/dev/null
}

test_integrate_wants_a_spec_task_s_spec_approved_with_chunks_to_build() {
  open_l_task
  write_spec draft "- [ ] 1. First (no test-first): a"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): draft')" >/dev/null
  expect_fail "is not 'status: approved'" bash "$SCRIPTS/integrate.sh"
  sed -i.bak 's/^status: draft/status: approved/' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  tick 1
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): ticked')" >/dev/null
  expect_fail "no chunk left to build" bash "$SCRIPTS/integrate.sh"
  sed -i.bak 's/^- \[x\] 1/- [ ] 1/' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "$out"
}

phase() {
  bash "$SCRIPTS/journal.sh" get phase
}

test_commit_moves_a_spec_task_to_the_close_only_with_its_spec_approved() {
  open_l_task
  write_spec draft "- [ ] 1. Greet (test-first): a.ts"
  bash "$SCRIPTS/journal.sh" set phase l/checkpoint
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): draft spec')")"
  [[ "$out" == *"phase stays l/checkpoint: the commit holds no spec with 'status: approved'"* ]] || fail "a draft spec moved: $out"
  write_spec approved "- [x] 1. Greet (test-first): a.ts"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): ticked spec')")"
  [[ "$out" == *"phase stays l/checkpoint: the spec has no chunk left to build"* ]] || fail "$out"
  write_spec approved "- [ ] 1. Greet (test-first): a.ts"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
}

test_the_scripts_move_a_build_through_its_chunks() {
  fake_runner
  open_build_task "- [ ] 1. Greet (test-first): a.ts; cases: 1" "- [ ] 2. Wire (no test-first): b.ts"
  expect_eq "$(phase)" l/chunk-1/test
  write_test a.test.ts "case a typeerror"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  if bash "$SCRIPTS/red-check.sh" >/dev/null 2>&1; then fail "a wrong red passed"; fi
  expect_eq "$(phase)" l/chunk-1/test "an invalid red moved"
  write_test a.test.ts "case a assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"phase: l/chunk-1/implement"* ]] || fail "$out"
  touch red
  if bash "$SCRIPTS/verify.sh" >/dev/null 2>&1; then fail "green"; fi
  expect_eq "$(phase)" l/chunk-1/implement "a red verify moved"
  rm red
  # the test passing stands in for the chunk's code
  write_test a.test.ts "case a pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"phase: l/chunk-1/review"* ]] || fail "two chunks, no review: $out"
  bash "$SCRIPTS/verify.sh" >/dev/null
  expect_eq "$(phase)" l/chunk-1/review "a verify in review moved"
  tick 1
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): greet')")"
  [[ "$out" == *"phase: l/chunk-2/implement"* ]] || fail "$out"
  echo code >b.ts
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"phase: l/chunk-2/review"* ]] || fail "$out"
  tick 2
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): wire')")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
}

test_commit_moves_a_chunk_on_only_when_it_ticks_that_chunk_alone() {
  open_l_task
  write_spec approved "- [ ] 1. A (no test-first): a" "- [ ] 2. B (tests only): b" "- [ ] 3. C (no test-first): c"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')")"
  [[ "$out" != *"phase"* ]] || fail "l/spec is no phase of commit.sh: $out"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/commit
  echo a >a
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): a, not ticked')")"
  [[ "$out" == *"phase stays l/chunk-1/commit: the commit does not tick chunk 1 alone"* ]] || fail "$out"
  tick 1 2
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): two ticks')")"
  [[ "$out" == *"phase stays l/chunk-1/commit"* ]] || fail "$out"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-3/implement
  tick 3
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): c')")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
}

test_commit_moves_to_the_next_open_chunk_and_its_first_step() {
  open_l_task
  write_spec approved "- [ ] 1. A (no test-first): a" "- [x] 2. B (tests only): b" "- [ ] 3. C (test-first): c; dependencies: left-pad"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/commit
  tick 1
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): a')")"
  [[ "$out" == *"phase: l/chunk-3/stub"* ]] || fail "$out"
}

test_verify_skips_the_step_review_of_a_lone_chunk_with_no_test_passing_already() {
  open_l_task
  write_spec approved "- [ ] 1. Greet (test-first): a.ts"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/implement
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"phase: l/chunk-1/commit"* ]] || fail "$out"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/verify
  mkdir -p "$(dirname "$(green_list)")"
  : >"$(green_list)"
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"phase: l/chunk-1/commit"* ]] || fail "an empty list: $out"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/verify
  echo "__tests__/a.test.ts > green" >"$(green_list)"
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"phase: l/chunk-1/review"* ]] || fail "a test passing already: $out"
}

test_verify_sends_a_chunk_of_tests_only_to_the_step_review() {
  fake_runner
  open_l_task
  write_spec approved "- [ ] 1. More cases (tests only): a.test.ts"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/test
  write_test a.test.ts "case a pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"phase: l/chunk-1/review"* ]] || fail "$out"
}

test_verify_leaves_the_phase_on_a_spec_it_cannot_read() {
  open_l_task
  write_spec approved "- [ ] 1. Greet: a.ts"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/implement
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"*"phase stays l/chunk-1/implement"*"chunk 1 has no type"* ]] || fail "$out"
  expect_eq "$(phase)" l/chunk-1/implement
}

test_a_skipped_red_check_moves_to_the_implementation() {
  open_l_task
  write_spec approved "- [ ] 1. Greet (test-first): a.ts"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/red
  out="$(bash "$SCRIPTS/red-check.sh")"
  [[ "$out" == *"skipped"*"phase: l/chunk-1/implement"* ]] || fail "$out"
}

test_telemetry_records_the_red_check_s_outcome() {
  t_on
  fake_runner
  open_l_task
  write_test a.test.ts "case one assert" "case two pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  write_test b.test.ts load
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null || true
  rm __tests__/b.test.ts
  write_test a.test.ts "case one assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  set_config run_tests ''
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(t_field red_check result)" $'valid\ninvalid\nvalid\nskipped'
  expect_eq "$(t_field red_check green)" $'1\nnull\n0\nnull'
}

test_telemetry_records_the_red_check_s_chunk_and_whether_it_had_a_valid_one() {
  t_on
  fake_runner
  open_l_task
  write_spec approved "- [ ] 1. Greet (test-first): a.ts" "- [ ] 2. Part (test-first): b.ts"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/red
  write_test a.test.ts load
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null || true
  write_test a.test.ts "case one assert" "case two pass"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  bash "$SCRIPTS/red-check.sh" --without-code >/dev/null
  # the next chunk starts from a new HEAD
  git add -A && git commit -qm "feat(greet): chunk 1"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-2/red
  write_test b.test.ts "case three assert"
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/red-check.sh" >/dev/null
  expect_eq "$(t_field red_check result)" $'invalid\nvalid\nvalid\nvalid'
  expect_eq "$(t_field red_check chunk)" $'1\n1\n1\n2'
  expect_eq "$(t_field red_check again)" $'null\nnull\ntrue\nnull'
}
