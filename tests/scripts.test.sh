# shellcheck shell=bash
# The S path's scripts: config, branch, journal, verify, commit, integrate,
# and the hooks. Run by tests/run.sh, each test in a fresh repository.

source_lib() {
  # shellcheck source=../plugins/overload/scripts/lib.sh
  source "$SCRIPTS/lib.sh"
}

test_config_reads_values_comments_and_defaults() {
  source_lib
  expect_eq "$(cfg check)" "bash check.sh"
  expect_eq "$(cfg run_tests)" "" "default"
  expect_eq "$(cfg integrate)" "merge" "default"
  expect_eq "$(cfg red_types)" "AssertionError, NotImplemented" "default"
}

test_config_env_overrides_even_when_empty() {
  source_lib
  echo 'run_tests = ./dev.sh exec pytest {files}' >>.workflow/config
  expect_eq "$(cfg run_tests)" "./dev.sh exec pytest {files}"
  expect_eq "$(OVERLOAD_RUN_TESTS='' cfg run_tests)" ""
  expect_eq "$(OVERLOAD_CHECK='make check' cfg check)" "make check"
}

test_config_refuses_another_version() {
  set_config version 2
  expect_fail "has version '2', this plugin reads version 1" bash "$SCRIPTS/verify.sh"
  expect_fail "on main, or" bash "$SCRIPTS/verify.sh"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"config: refused"*"version '2'"*"on main, or"* ]] || fail "status: $(bash "$SCRIPTS/status.sh")"
}

test_config_refuses_a_key_it_does_not_know() {
  echo 'tests_glb = **/*.test.ts' >>.workflow/config
  expect_fail "'tests_glb' is not a key of version 1" bash "$SCRIPTS/verify.sh"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"config: refused"*"tests_glb"* ]] || fail "status: $(bash "$SCRIPTS/status.sh")"
}

test_config_missing_points_to_setup() {
  rm .workflow/config
  expect_fail "run /overload:setup first" bash "$SCRIPTS/verify.sh"
}

test_config_refuses_a_config_without_check() {
  grep -v '^check' .workflow/config >"$WORK/config" && mv "$WORK/config" .workflow/config
  expect_fail "no 'check'" bash "$SCRIPTS/verify.sh"
  echo 'check =' >>.workflow/config
  bash "$SCRIPTS/verify.sh" | grep -q "nothing checked" || fail "an empty check refused"
}

test_branch_opens_task_with_journal() {
  open_task
  expect_eq "$(git branch --show-current)" "docs/readme/describe-project"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" "S"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" "s/implement"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get command)" "task"
  # base is a short sha, which may be all digits
  expect_eq "$(sed -n '/^## /q; /^base:/d; /^[a-z_]*: [0-9]*$/p' .workflow/journal.md)" "verify_red_streak: 0" "the only counter"
  grep -q "Goal: say what the project does." .workflow/journal.md || fail "intent missing from the journal"
}

test_branch_refuses_bad_names_and_states() {
  expect_fail "not a valid branch name" bash "$SCRIPTS/branch.sh" S "docs/bad name" "$(intent)"
  expect_fail "is the main branch" bash "$SCRIPTS/branch.sh" S main "$(intent)"
  expect_fail "tier is S, L, P (a plan) or D (a drop)" bash "$SCRIPTS/branch.sh" M docs/readme "$(intent)"
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" S docs readme "$(intent)"
  echo change >>README.md
  expect_fail "uncommitted changes" bash "$SCRIPTS/branch.sh" S docs/readme "$(intent)"
  git checkout -q README.md
  git branch docs/readme
  expect_fail "exists already" bash "$SCRIPTS/branch.sh" S docs/readme "$(intent)"
  git switch -q -c other
  expect_fail "a task starts from main" bash "$SCRIPTS/branch.sh" S docs/other "$(intent)"
}

test_branch_takes_the_name_whole() {
  bash "$SCRIPTS/branch.sh" S "EN-209_Snapshot.diff" "$(intent)" >/dev/null
  expect_eq "$(git branch --show-current)" "EN-209_Snapshot.diff"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get branch)" "EN-209_Snapshot.diff"
}

test_branch_refuses_a_name_the_commit_msg_hook_refuses_at_the_merge() {
  refusing_hook commit-msg 72
  expect_fail "subject over 72" bash "$SCRIPTS/branch.sh" S \
    "docs/a-very-long-description-that-goes-on-and-on-and-on-forever" "$(intent)"
  expect_fail "Merge branch 'docs/a-very-long" bash "$SCRIPTS/branch.sh" S \
    "docs/a-very-long-description-that-goes-on-and-on-and-on-forever" "$(intent)"
  expect_eq "$(git branch --show-current)" "main" "no branch for a refused name"
  bash "$SCRIPTS/branch.sh" S docs/short "$(intent)" >/dev/null
  expect_eq "$(git branch --show-current)" "docs/short"
}

test_branch_says_when_git_is_too_old_to_run_the_hook() {
  refusing_hook commit-msg 10
  mkdir -p "$WORK/bin"
  # shellcheck disable=SC2016 # the wrapper's own code, expanded when it runs
  printf '#!/usr/bin/env bash\n[[ "$1" != version && "$1" != --version ]] || { echo "git version 2.35.1"; exit 0; }\nexec %q "$@"\n' \
    "$(command -v git)" >"$WORK/bin/git"
  chmod +x "$WORK/bin/git"
  out="$(PATH="$WORK/bin:$PATH" bash "$SCRIPTS/branch.sh" S docs/readme/describe-project "$(intent)")"
  [[ "$out" == *"git 2.35"*"not checked"* ]] || fail "$out"
  expect_eq "$(git branch --show-current)" "docs/readme/describe-project"
}

test_without_hooks_no_name_or_subject_is_too_long() {
  bash "$SCRIPTS/branch.sh" S \
    "docs/a-very-long-description-that-goes-on-and-on-and-on-forever" "$(intent)" >/dev/null
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "docs(readme): $(printf 'x%.0s' {1..90})")" >/dev/null
}

test_branch_copies_the_inputs_into_their_folder() {
  mkdir -p "$WORK/in" "$WORK/other"
  printf 'The brief.\n' >"$WORK/in/brief.md"
  printf '\x89PNG\x00\x01' >"$WORK/in/mock up.png"
  bash "$SCRIPTS/branch.sh" L feature/greet/default-name "$(intent)" \
    --inputs 2026-11-17-greet "$WORK/in/brief.md" "$WORK/in/mock up.png" >/dev/null
  cmp -s "$WORK/in/brief.md" .workflow/inputs/2026-11-17-greet/brief.md || fail "brief not copied"
  cmp -s "$WORK/in/mock up.png" ".workflow/inputs/2026-11-17-greet/mock up.png" || fail "mockup not copied"
  expect_eq "$(sed -n '/^## Inputs/,/^## Open/p' .workflow/journal.md | grep '^- ')" \
    "$(printf -- '- .workflow/inputs/2026-11-17-greet/brief.md\n- .workflow/inputs/2026-11-17-greet/mock up.png')"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  git cat-file -e "HEAD:.workflow/inputs/2026-11-17-greet/brief.md" || fail "inputs not committed"
}

test_branch_refuses_inputs_it_cannot_take() {
  mkdir -p "$WORK/in" "$WORK/other"
  echo a >"$WORK/in/brief.md"
  echo b >"$WORK/other/brief.md"
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" S docs/x "$(intent)" --inputs only-a-slug
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" S docs/x "$(intent)" --input slug "$WORK/in/brief.md"
  expect_fail "not a file" bash "$SCRIPTS/branch.sh" S docs/x "$(intent)" --inputs slug "$WORK/in/missing.md"
  expect_fail "not a file" bash "$SCRIPTS/branch.sh" S docs/x "$(intent)" --inputs slug "$WORK/in"
  expect_fail "two inputs named 'brief.md'" bash "$SCRIPTS/branch.sh" S docs/x "$(intent)" --inputs slug "$WORK/in/brief.md" "$WORK/other/brief.md"
  expect_fail "not a folder name" bash "$SCRIPTS/branch.sh" S docs/x "$(intent)" --inputs ../up "$WORK/in/brief.md"
  mkdir -p .workflow/inputs/taken && echo x >.workflow/inputs/taken/old.md
  git add -A && git commit -qm "chore(repo): an older input"
  expect_fail "exists already" bash "$SCRIPTS/branch.sh" S docs/x "$(intent)" --inputs taken "$WORK/in/brief.md"
  expect_eq "$(git branch --show-current)" "main" "no branch for refused inputs"
}

test_journal_set_inc_log() {
  open_task
  bash "$SCRIPTS/journal.sh" set phase s/review
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" "s/review"
  expect_eq "$(bash "$SCRIPTS/journal.sh" inc verify_red_streak)" "1"
  bash "$SCRIPTS/journal.sh" set lessons 2
  expect_eq "$(bash "$SCRIPTS/journal.sh" get lessons)" "2"
  bash "$SCRIPTS/journal.sh" log "review found nothing"
  tail -n 1 .workflow/journal.md | grep -q "review found nothing" || fail "log line missing"
  # a new key lands in the header, before the first section
  expect_eq "$(sed -n '/^## /q; /^lessons:/p' .workflow/journal.md)" "lessons: 2"
}

test_journal_tree_snapshots_the_work_tree_for_a_later_diff() {
  open_task
  echo "staged" >STAGED.md
  git add STAGED.md
  index_before="$(git ls-files --stage)"
  before="$(bash "$SCRIPTS/journal.sh" tree)"
  [[ "$before" =~ ^[0-9a-f]{40,64}$ ]] || fail "not a tree hash: $before"
  echo "# demo, longer" >README.md
  echo "new" >NEW.md
  bash "$SCRIPTS/journal.sh" log "spec review round 1 on $before: 1 blocking"
  after="$(bash "$SCRIPTS/journal.sh" tree)"
  expect_eq "$(git diff --name-only "$before" "$after")" "$(printf 'NEW.md\nREADME.md')" "a modified and an untracked file, not the journal"
  expect_eq "$(git ls-tree --name-only "$after" -- .workflow/journal.md)" "" "the journal out of the tree"
  expect_eq "$(git ls-files --stage)" "$index_before" "the real index unchanged"
  expect_eq "$(git status --porcelain -- NEW.md)" "?? NEW.md" "the untracked file left untracked"
}

test_journal_keeps_a_file_where_a_later_session_finds_it() {
  open_task
  printf 'map of the code\n' >"$WORK/map.md"
  out="$(bash "$SCRIPTS/journal.sh" keep map "$WORK/map.md")"
  kept="$(git rev-parse --git-path overload)/kept/docs/readme/describe-project/map.md"
  [[ "$out" == *"$kept"* ]] || fail "$out"
  rm "$WORK/map.md"
  expect_eq "$(cat "$kept")" "map of the code" "the copy outlives the file"
  grep -q "^- .* map: $kept$" .workflow/journal.md || fail "not logged: $(cat .workflow/journal.md)"
  expect_fail "not a name" bash "$SCRIPTS/journal.sh" keep "../x" "$kept"
  expect_fail "not a file" bash "$SCRIPTS/journal.sh" keep map "$WORK/none.md"
  verified_commit "More."
  # another task, opened while this one waits, keeps a file of the same name
  git switch -q main
  open_task docs/readme/other
  printf 'map of the other\n' >"$WORK/map.md"
  bash "$SCRIPTS/journal.sh" keep map "$WORK/map.md" >/dev/null
  expect_eq "$(cat "$kept")" "map of the code" "the first task's map"
  # another file, so that the first task's sync takes main in without a conflict
  echo "Other." >OTHER.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "docs(other): Other.")" >/dev/null
  bash "$SCRIPTS/integrate.sh" >/dev/null
  [[ -f "$kept" ]] || fail "the merge of the other task removed the first task's files"
  [[ ! -e "$(git rev-parse --git-path overload)/kept/docs/readme/other" ]] || fail "kept after the merge"
  git switch -q docs/readme/describe-project
  bash "$SCRIPTS/sync.sh" >/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main' into docs/readme/describe-project")" >/dev/null
  bash "$SCRIPTS/integrate.sh" >/dev/null
  [[ ! -e "$kept" ]] || fail "kept after the merge"
}

test_branch_keeps_the_explorer_s_map() {
  printf 'map of the code\n' >"$WORK/map.md"
  printf 'The brief.\n' >"$WORK/brief.md"
  expect_fail "not a file" bash "$SCRIPTS/branch.sh" L feature/greet/x "$(intent)" --map "$WORK/none.md"
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" L feature/greet/x "$(intent)" --map
  expect_eq "$(git branch --show-current)" "main" "no branch for a refused map"
  bash "$SCRIPTS/branch.sh" L feature/greet/x "$(intent)" --map "$WORK/map.md" --inputs greet "$WORK/brief.md" >/dev/null
  kept="$(git rev-parse --git-path overload)/kept/feature/greet/x/map.md"
  expect_eq "$(cat "$kept")" "map of the code"
  grep -q "^- .* map: $kept$" .workflow/journal.md || fail "not logged: $(cat .workflow/journal.md)"
  [[ -f .workflow/inputs/greet/brief.md ]] || fail "inputs lost"
}

test_branch_keeps_the_intent_inside_its_section() {
  printf '## Problem\nThe README is short.\n# Goal\nSay more.\n' >"$WORK/headed.md"
  bash "$SCRIPTS/branch.sh" S docs/readme/describe-project "$WORK/headed.md" >/dev/null
  expect_eq "$(grep -c '^## ' .workflow/journal.md)" "5" "only the journal's own sections"
  grep -qx '#### Problem' .workflow/journal.md || fail "heading not demoted"
}

test_verify_green_records_the_tree_and_red_does_not() {
  open_task
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" | grep -q "verify: green" || fail "verify not green"
  source_lib
  is_verified || fail "tree not recorded as verified"
  touch red
  expect_fail "verify: red" bash "$SCRIPTS/verify.sh"
  is_verified && fail "a red run left the tree verified"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" "1"
  [[ ! -e "$(git rev-parse --git-path overload)/runs.log" ]] || fail "run log written"
}

# The clock of a container or a virtual machine steps: a verify must not take
# its time from it.
test_verify_times_itself_whatever_the_clock_does() {
  local real
  real="$(command -v date)"
  mkdir -p "$WORK/bin"
  echo 1000000 >"$WORK/clock"
  # Each reading of the seconds is 100 before the last one.
  cat >"$WORK/bin/date" <<SH
#!/usr/bin/env bash
[[ "\$*" == +%s ]] || exec "$real" "\$@"
seconds=\$((\$(cat "$WORK/clock") - 100))
echo "\$seconds" | tee "$WORK/clock"
SH
  chmod +x "$WORK/bin/date"
  PATH="$WORK/bin:$PATH" verify_green
  [[ "$out" =~ verify:\ green\ in\ [0-9]+s\  ]] || fail "$out"
}

test_verify_without_a_command_records_the_tree_unchecked() {
  set_config check ''
  git add -A && git commit -qm "chore(repo): no check"
  open_task
  echo "More." >>README.md
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"no 'check' command"*"nothing checked"* ]] || fail "$out"
  source_lib
  is_verified || fail "tree not recorded"
  [[ ! -e "$(git rev-parse --git-path overload)/runs.log" ]] || fail "run log written"
  bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): say more')" >/dev/null
}

test_verify_red_is_red_through_a_pipe_in_the_command() {
  set_config check 'bash check.sh | cat' 
  git commit -qam "chore(repo): pipe"
  open_task
  touch red
  expect_fail "verify: red" bash "$SCRIPTS/verify.sh"
}

test_verify_is_red_when_the_check_changes_a_file_git_does_not_ignore() {
  echo "*.log" >.gitignore
  set_config check 'bash check.sh; date >run.log; [[ ! -f fix ]] || echo fixed >>README.md'
  git add -A && git commit -qm "chore(repo): a check that writes"
  open_task
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" | grep -q "verify: green" || fail "an ignored file made it red"
  touch fix
  if out="$(bash "$SCRIPTS/verify.sh" 2>&1)"; then fail "green: $out"; fi
  [[ "$out" == *"verify: red"*"changed files git does not ignore"*"README.md"* ]] || fail "$out"
  [[ "$out" != *"  fix"* ]] || fail "a file the check did not change is listed: $out"
  source_lib
  is_verified && fail "a check that changed the tree left it verified"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" "1"
}

test_verify_third_red_asks_the_human() {
  open_task
  touch red
  bash "$SCRIPTS/verify.sh" >/dev/null 2>&1 || true
  bash "$SCRIPTS/verify.sh" >/dev/null 2>&1 || true
  expect_fail "Stop and ask the human" bash "$SCRIPTS/verify.sh"
}

test_verify_sees_a_same_size_edit_made_in_the_same_second() {
  open_task
  echo "aaaa" >notes.txt
  git add notes.txt
  echo "bbbb" >notes.txt
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): add notes')" >/dev/null
  expect_eq "$(git show HEAD:notes.txt)" "bbbb" "the committed content"
  expect_eq "$(git status --porcelain)" "" "a clean tree after the commit"
}

test_journal_edits_do_not_invalidate_verify() {
  open_task
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/journal.sh" log "verified"
  source_lib
  is_verified || fail "a journal edit invalidated the verify"
  echo "Again." >>README.md
  is_verified && fail "a change to README kept the verify"
  true
}

test_commit_needs_a_verified_tree_and_a_subject() {
  open_task
  echo "More." >>README.md
  expect_fail "not the one the last green verify recorded" bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): say what it does')"
  bash "$SCRIPTS/verify.sh" >/dev/null
  printf '# a comment\n\n' >"$WORK/no-subject.txt"
  expect_fail "no subject line" bash "$SCRIPTS/commit.sh" "$WORK/no-subject.txt"
  # the subject's form is the project's rules', and its hooks': none here
  [[ "$(bash "$SCRIPTS/commit.sh" "$(message 'Update README')")" == "committed "* ]] || fail "no commit"
  git show --name-only --format= HEAD | grep -qx .workflow/journal.md || fail "journal not committed"
  echo "Again." >>README.md
  expect_fail "not the one the last green verify recorded" bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): again')"
}

test_commit_undoes_a_commit_whose_tree_a_pre_commit_hook_changed() {
  # as lint-staged does: the hook rewrites a staged file and stages it again
  mkdir -p "$WORK/hooks"
  printf '#!/usr/bin/env bash\ngrep -qx formatted README.md || { echo formatted >>README.md; git add README.md; }\n' >"$WORK/hooks/pre-commit"
  chmod +x "$WORK/hooks/pre-commit"
  git config core.hooksPath "$WORK/hooks"
  open_task
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  before="$(git rev-parse HEAD)"
  if out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): say more')" 2>&1)"; then
    fail "committed a tree verify did not check: $out"
  fi
  [[ "$out" == *"changed the commit's tree"*"README.md"* ]] || fail "$out"
  expect_eq "$(git rev-parse HEAD)" "$before" "the commit undone"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" s/implement "the phase of an undone commit"
  grep -qx formatted README.md || fail "the hook's change lost"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): say more')" >/dev/null
  expect_eq "$(git show HEAD:README.md | tail -n 1)" "formatted"
}

test_commit_names_the_submodule_a_hook_moved_whatever_git_s_config_ignores() {
  hidden_submodule
  mkdir -p "$WORK/hooks"
  # shellcheck disable=SC2016 # the hook's own code, expanded when it runs
  printf '#!/usr/bin/env bash\ngit update-index --cacheinfo "160000,$(git rev-parse HEAD),module"\n' >"$WORK/hooks/pre-commit"
  chmod +x "$WORK/hooks/pre-commit"
  git config core.hooksPath "$WORK/hooks"
  open_task
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  if out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): say more')" 2>&1)"; then
    fail "committed a tree verify did not check: $out"
  fi
  [[ "$out" == *"The files it changed:"$'\n'"module"* ]] || fail "$out"
}

# moved_submodule: the submodule of hidden_submodule on another commit.
moved_submodule() { git -C module commit -q --allow-empty -m "two"; }

test_commit_takes_a_moved_submodule_whatever_git_s_config_ignores() {
  hidden_submodule
  open_task
  moved_submodule
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'chore(repo): move the submodule')")"
  [[ "$out" == *"committed"*"phase: close/check"* ]] || fail "$out"
  expect_eq "$(git rev-parse HEAD:module)" "$(git -C module rev-parse HEAD)"
}

test_commit_takes_a_moved_submodule_that_gitmodules_ignores() {
  hidden_submodule
  git config --unset diff.ignoreSubmodules
  git config -f .gitmodules submodule.module.path module
  git config -f .gitmodules submodule.module.ignore all
  git add -A && git commit -qm "chore(repo): .gitmodules"
  open_task
  verified_commit "more"
  moved_submodule
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'chore(repo): move the submodule')" >/dev/null || fail "refused"
  expect_eq "$(git rev-parse HEAD:module)" "$(git -C module rev-parse HEAD)"
}

test_a_moved_submodule_is_uncommitted_work_whatever_git_s_config_ignores() {
  hidden_submodule
  open_task
  verified_commit "more"
  moved_submodule
  expect_fail "uncommitted changes" bash "$SCRIPTS/sync.sh"
  expect_fail "uncommitted changes" bash "$SCRIPTS/integrate.sh"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"uncommitted changes:"*" M module"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
  git switch -q main
  expect_fail "uncommitted changes" bash "$SCRIPTS/branch.sh" S docs/other "$(intent)"
}

test_changes_inside_a_submodule_are_not_the_project_s_uncommitted_work() {
  hidden_submodule
  git config --unset diff.ignoreSubmodules
  echo "changed" >module/inside.txt
  open_task || fail "branch.sh refused"
  verified_commit "more"
  bash "$SCRIPTS/sync.sh" >/dev/null || fail "sync.sh refused"
  [[ "$(bash "$SCRIPTS/status.sh")" != *"uncommitted changes:"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
  bash "$SCRIPTS/integrate.sh" >/dev/null || fail "integrate.sh refused"
  [[ -f module/inside.txt ]] || fail "the submodule's change is lost"
}

test_commit_reports_a_refusal_of_the_commit_msg_hook() {
  open_task
  refusing_hook commit-msg 20
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  before="$(git rev-parse HEAD)"
  expect_fail "subject over 20" bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): a subject over twenty')"
  expect_fail "git refused the commit" bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): a subject over twenty')"
  expect_eq "$(git rev-parse HEAD)" "$before" "nothing committed"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" s/implement "the phase of a refused commit"
  bash "$SCRIPTS/commit.sh" "$(message 'docs(x): short')" >/dev/null
}

test_commit_refuses_main_and_branches_without_journal() {
  echo "More." >>README.md
  expect_fail "runs on a task's branch" bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): x')"
}

test_integrate_merges_without_journal() {
  open_task
  verified_commit "more"
  bash "$SCRIPTS/journal.sh" log "checkpoint: go"
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated 'docs/readme/describe-project'"* ]] || fail "not integrated: $out"
  expect_eq "$(git branch --show-current)" "main"
  git show-ref --verify --quiet refs/heads/docs/readme/describe-project && fail "branch not deleted"
  expect_eq "$(git log -1 --format=%s)" "Merge branch 'docs/readme/describe-project'"
  expect_eq "$(git rev-list --count HEAD^1..HEAD^2)" "1"
  [[ -f .workflow/journal.md ]] && fail "journal on main"
  [[ ! -e .workflow/metrics.jsonl ]] || fail "measures written"
  [[ -z "$(git status --porcelain)" ]] || fail "dirty after integrate"
}

test_integrate_deletes_a_branch_whose_upstream_is_behind() {
  # Pushed once, then committed on: git branch -d measures against the
  # upstream and refuses, though the branch is all in main.
  git init -q --bare "$WORK/remote.git"
  git remote add origin "$WORK/remote.git"
  open_task
  git push -q -u origin docs/readme/describe-project
  verified_commit "more"
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated 'docs/readme/describe-project'"* ]] || fail "not integrated: $out"
  if git show-ref --verify --quiet refs/heads/docs/readme/describe-project; then fail "branch not deleted"; fi
}

test_integrate_keeps_the_merge_subject_short_on_a_long_main() {
  # A main of 25 characters: git's own subject would add " into <main>".
  git switch -q -c chore/repo/overload-trial-a
  set_config main chore/repo/overload-trial-a
  git add -A && git commit -qm "chore(repo): trial base"
  mkdir -p .githooks
  # shellcheck disable=SC2016 # the hook's own code, expanded when it runs
  printf '#!/usr/bin/env bash\n(( $(head -n1 "$1" | wc -m) <= 73 )) || { echo "subject too long" >&2; exit 1; }\n' >.githooks/commit-msg
  chmod +x .githooks/commit-msg
  git config core.hooksPath .githooks
  git add -A && git commit -qm "chore(repo): hook"
  bash "$SCRIPTS/branch.sh" S docs/readme/describe-the-project-in-detail "$(intent)" >/dev/null
  verified_commit "more"
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "not integrated: $out"
  expect_eq "$(git log -1 --format=%s)" "Merge branch 'docs/readme/describe-the-project-in-detail'"
}

test_integrate_refused_commit_leaves_main_intact() {
  open_task
  verified_commit "more"
  main_before="$(git rev-parse main)"
  mkdir -p "$WORK/hooks"
  printf '#!/usr/bin/env bash\necho "refused by a hook" >&2; exit 1\n' >"$WORK/hooks/commit-msg"
  chmod +x "$WORK/hooks/commit-msg"
  git config core.hooksPath "$WORK/hooks"
  expect_fail "the commit of the merge was refused" bash "$SCRIPTS/integrate.sh"
  expect_eq "$(git rev-parse main)" "$main_before" "main unchanged"
  expect_eq "$(git branch --show-current)" "docs/readme/describe-project"
  [[ -f .workflow/journal.md ]] || fail "journal lost"
  [[ -z "$(git status --porcelain)" ]] || fail "dirty: $(git status --porcelain)"
}

test_verify_integrate_runs_check_integrate_after_check() {
  slow_check
  open_task
  echo "More." >>README.md
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"* && "$out" != *"check_integrate"* ]] || fail "a plain verify: $out"
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"verify: green"*"check_integrate"* ]] || fail "$out"
  touch slow-red
  if out="$(bash "$SCRIPTS/verify.sh" --integrate 2>&1)"; then fail "green: $out"; fi
  [[ "$out" == *"slow-red exists"*"verify: red"*"check_integrate"* ]] || fail "$out"
  source_lib
  is_verified && fail "a red check_integrate left the tree verified"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" "1"
  touch red
  if out="$(bash "$SCRIPTS/verify.sh" --integrate 2>&1)"; then fail "green: $out"; fi
  [[ "$out" != *"slow tests"* ]] || fail "check_integrate ran after a red check: $out"
}

test_verify_integrate_without_check_integrate_runs_check_only() {
  open_task
  echo "More." >>README.md
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"verify: green"*"no 'check_integrate'"* ]] || fail "$out"
  expect_fail "usage" bash "$SCRIPTS/verify.sh" --integrated
}

# The skip of check: a tree check was green on is not checked again.
UNCHANGED="check skipped: nothing changed since its last green run"

# counted_check: a check, `bash check.sh`, and a check_integrate that leave a
# line outside the tree at each run. check is red when the README holds BROKEN
# or red.ignored exists, and changes the README when fix.ignored exists;
# check_integrate is red when slow.ignored exists, and changes the README when
# slowfix.ignored exists. Git ignores the four files.
counted_check() {
  echo "*.ignored" >.gitignore
  cat >check.sh <<SH
echo run >>"$WORK/check.runs"
if [[ -f red.ignored ]] || grep -q BROKEN README.md; then echo "Failed: check"; exit 1; fi
if [[ -f fix.ignored ]]; then echo fixed >>README.md; fi
SH
  cat >slow.sh <<SH
echo run >>"$WORK/check_integrate.runs"
if [[ -f slow.ignored ]]; then echo "Failed: slow"; exit 1; fi
if [[ -f slowfix.ignored ]]; then echo fixed >>README.md; fi
SH
  set_config check 'bash check.sh'
  set_config check_integrate 'bash slow.sh'
  git add -A && git commit -qm "chore(repo): checks that count their runs"
}

# expect_runs <check|check_integrate> <n> <when>: how often it ran so far.
expect_runs() {
  local n=0
  [[ ! -f "$WORK/$1.runs" ]] || n="$(wc -l <"$WORK/$1.runs" | tr -d ' ')"
  expect_eq "$n" "$2" "runs of $1, $3"
}

# verify_green, verify_red [<option>...]: a verify that must end so, its
# output in $out.
verify_green() {
  out="$(bash "$SCRIPTS/verify.sh" "$@" 2>&1)" || fail "'verify.sh $*' not green: $out"
  [[ "$out" == *"verify: green"* ]] || fail "'verify.sh $*' says no green: $out"
}

verify_red() {
  if out="$(bash "$SCRIPTS/verify.sh" "$@" 2>&1)"; then fail "'verify.sh $*' green: $out"; fi
  [[ "$out" == *"verify: red"* ]] || fail "'verify.sh $*' says no red: $out"
}

test_verify_skips_check_on_the_tree_of_its_last_green_run() {
  counted_check
  open_task
  echo "More." >>README.md
  verify_green
  [[ "$out" != *"skipped"* ]] || fail "the first run skipped: $out"
  expect_runs check 1 "first verify"
  verify_green
  expect_runs check 1 "same tree"
  [[ "$out" =~ verify:\ green\ in\ [0-9]+s\ \("$UNCHANGED"\)\;\ tree\ [0-9a-f]+\ recorded\ \(full\ output: ]] || fail "$out"
  source_lib
  is_verified || fail "a skip left the tree unverified"
}

test_verify_keeps_the_last_green_check_through_a_red_of_another_tree() {
  counted_check
  open_task
  verify_green
  echo BROKEN >>README.md
  verify_red
  expect_runs check 2 "the changed README"
  source_lib
  is_verified && fail "a red left the tree verified"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" 1 "after the red"
  echo "# demo" >README.md
  verify_green
  expect_runs check 2 "the change undone"
  [[ "$out" == *"($UNCHANGED)"* ]] || fail "$out"
  is_verified || fail "the skip did not verify the tree"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" 0 "after the skip"
}

test_verify_force_runs_check_on_an_unchanged_tree() {
  counted_check
  open_task
  verify_green
  verify_green --force
  expect_runs check 2 "--force"
  [[ "$out" != *"skipped"* ]] || fail "$out"
  expect_runs check_integrate 0 "without --integrate"
  verify_green --force --integrate
  expect_runs check 3 "--force --integrate"
  expect_runs check_integrate 1 "--force --integrate"
  verify_green --integrate --force
  expect_runs check 4 "--integrate --force"
  expect_runs check_integrate 2 "--integrate --force"
  verify_green --lines 3 --force --integrate
  expect_runs check 5 "--lines 3 --force --integrate"
  expect_runs check_integrate 3 "--lines 3 --force --integrate"
  verify_green --force --lines 3
  expect_runs check 6 "--force --lines 3"
}

test_verify_checks_again_after_a_forced_check_red_on_an_unchanged_tree() {
  counted_check
  open_task
  verify_green
  touch red.ignored
  verify_red --force
  expect_runs check 2 "--force"
  verify_red
  expect_runs check 3 "after the forced red"
}

test_verify_checks_again_after_a_forced_check_that_changed_a_file() {
  counted_check
  open_task
  verify_green
  touch fix.ignored
  verify_red --force
  [[ "$out" == *"changed files git does not ignore"*"README.md"* ]] || fail "$out"
  expect_runs check 2 "--force"
  echo "# demo" >README.md
  verify_red
  expect_runs check 3 "after the forced check that wrote"
  [[ "$out" == *"changed files git does not ignore"*"README.md"* ]] || fail "$out"
}

test_verify_checks_again_after_check_integrate_changed_a_file() {
  counted_check
  open_task
  touch slowfix.ignored
  verify_red --integrate
  [[ "$out" == *"changed files git does not ignore"*"README.md"* ]] || fail "$out"
  expect_runs check 1 "a tree never checked"
  expect_runs check_integrate 1 "a tree never checked"
  echo "# demo" >README.md
  verify_green
  expect_runs check 2 "after the check_integrate that wrote"
  [[ "$out" != *"skipped"* ]] || fail "$out"
}

test_verify_checks_again_after_a_forced_verify_whose_check_integrate_changed_a_file() {
  counted_check
  open_task
  verify_green
  touch slowfix.ignored
  verify_red --force --integrate
  [[ "$out" == *"changed files git does not ignore"*"README.md"* ]] || fail "$out"
  expect_runs check 2 "--force --integrate"
  expect_runs check_integrate 1 "--force --integrate"
  echo "# demo" >README.md
  verify_green
  expect_runs check 3 "after the forced verify whose check_integrate wrote"
  [[ "$out" != *"skipped"* ]] || fail "$out"
}

test_verify_skips_only_for_the_command_that_was_green() {
  counted_check
  open_task
  OVERLOAD_CHECK=true verify_green
  expect_runs check 0 "another command"
  verify_green
  expect_runs check 1 "the config's command, after another's green"
  [[ "$out" != *"skipped"* ]] || fail "$out"
  OVERLOAD_CHECK='bash check.sh' verify_green
  expect_runs check 1 "the same command from the environment"
  [[ "$out" == *"($UNCHANGED)"* ]] || fail "$out"
}

test_verify_with_an_empty_check_leaves_the_last_green_run_alone() {
  counted_check
  set_config check ''
  git commit -qam "chore(repo): no check"
  open_task
  local run
  for run in first second; do
    out="$(bash "$SCRIPTS/verify.sh")"
    [[ "$out" =~ ^"verify: the config has no 'check' command, nothing checked; tree "[0-9a-f]+" recorded."$ ]] || fail "$run run: $out"
  done
  OVERLOAD_CHECK='bash check.sh' verify_green
  expect_runs check 1 "a tree recorded unchecked"
  bash "$SCRIPTS/verify.sh" >/dev/null
  OVERLOAD_CHECK='bash check.sh' verify_green
  expect_runs check 1 "a green run, then an empty check"
  [[ "$out" == *"($UNCHANGED)"* ]] || fail "$out"
}

test_verify_integrate_skips_check_and_runs_check_integrate() {
  counted_check
  open_task
  verified_commit "More."
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" close/check
  verify_green --integrate
  expect_runs check 1 "--integrate on the committed tree"
  expect_runs check_integrate 1 "--integrate on the committed tree"
  [[ "$out" == *"($UNCHANGED, check_integrate)"*"phase: close/review"* ]] || fail "$out"
  bash "$SCRIPTS/journal.sh" set phase close/check
  touch slow.ignored
  verify_red --integrate
  [[ "$out" == *"verify: red"*"on check_integrate"* ]] || fail "$out"
  expect_runs check 1 "check_integrate red"
  expect_runs check_integrate 2 "check_integrate red"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" close/check "a red moved"
  source_lib
  is_verified && fail "a red check_integrate after a skip left the tree verified"
  verify_red --integrate
  expect_runs check 1 "after a red check_integrate"
  expect_runs check_integrate 3 "after a red check_integrate"
}

test_verify_records_a_green_check_before_a_red_check_integrate() {
  counted_check
  open_task
  echo "More." >>README.md
  touch slow.ignored
  verify_red --integrate
  expect_runs check 1 "a tree never checked"
  expect_runs check_integrate 1 "a tree never checked"
  rm slow.ignored
  verify_green --integrate
  expect_runs check 1 "the next --integrate"
  expect_runs check_integrate 2 "the next --integrate"
  [[ "$out" == *"($UNCHANGED, check_integrate)"* ]] || fail "$out"
}

test_telemetry_records_a_skipped_check_as_one_green_verify() {
  counted_check
  t_on
  open_task
  verify_green
  expect_eq "$(t_field verify result)" green
  verify_green
  expect_runs check 1 "same tree"
  expect_eq "$(t_field verify result)" $'green\ngreen'
}

test_verify_usage_names_force() {
  expect_fail "usage: verify.sh" bash "$SCRIPTS/verify.sh" --bogus
  expect_fail "--force" bash "$SCRIPTS/verify.sh" --bogus
}

# The skip of check on a tree that differs from the last green one only in
# workflow files.
WORKFLOW_ONLY="check skipped: only workflow files changed since its last green run, see check_workflow_files"

# expect_skip, expect_run <runs of check> <when>: a green verify that skipped
# check for the workflow files, or ran it, and how often check ran so far.
expect_skip() {
  verify_green
  expect_runs check "$1" "$2"
  [[ "$out" == *"($WORKFLOW_ONLY)"* ]] || fail "$2: $out"
}

expect_run() {
  verify_green
  expect_runs check "$1" "$2"
  [[ "$out" != *"skipped"* ]] || fail "$2: $out"
}

# add_line <file>...: a line at the end of each file, made with its folder.
add_line() {
  local file
  for file in "$@"; do
    mkdir -p "$(dirname "$file")"
    echo "- a line" >>"$file"
  done
}

test_verify_skips_check_when_only_workflow_files_changed() {
  counted_check
  add_line .workflow/backlog.md .workflow/specs/old.md
  git add -A && git commit -qm "docs(repo): a backlog and a spec"
  open_task
  verify_green
  expect_runs check 1 "first verify"
  local file record green
  record="$(git rev-parse --git-path overload)/last-check"
  green="$(cat "$record")"
  local -a files=(.workflow/backlog.md .workflow/specs/s.md ".workflow/specs/la città.md" .workflow/plans/p.md .workflow/inputs/x/brief.md)
  for file in "${files[@]}"; do
    add_line "$file"
    expect_skip 1 "$file alone"
    if [[ "$file" == .workflow/backlog.md ]]; then git checkout -q -- "$file"; else rm "$file"; fi
  done
  add_line "${files[@]}"
  expect_skip 1 "all together"
  expect_eq "$(cat "$record")" "$green" "last-check after a skip"
  [[ "$out" =~ verify:\ green\ in\ [0-9]+s\ \("$WORKFLOW_ONLY"\)\;\ tree\ [0-9a-f]+\ recorded\ \(full\ output: ]] || fail "$out"
  [[ "$(bash "$SCRIPTS/commit.sh" "$(message 'docs(repo): workflow files')")" == "committed "* ]] || fail "no commit"
  expect_eq "$(git status --porcelain)" "" "a clean tree after the commit"
  git cat-file -e HEAD:.workflow/inputs/x/brief.md || fail "the input is not committed"
  rm .workflow/specs/old.md
  expect_skip 1 "a committed spec deleted"
}

test_verify_checks_changed_workflow_files_after_another_command_s_green() {
  counted_check
  open_task
  OVERLOAD_CHECK=true verify_green
  expect_runs check 0 "another command"
  add_line .workflow/specs/s.md
  expect_run 1 "a spec, after another command's green"
}

test_verify_takes_the_backlog_s_path_from_the_config() {
  counted_check
  set_config backlog docs/todo.md
  add_line docs/todo.md .workflow/backlog.md
  git add -A && git commit -qm "docs(repo): a backlog elsewhere"
  open_task
  verify_green
  add_line docs/todo.md
  expect_skip 1 "the config's backlog"
  add_line .workflow/backlog.md
  expect_run 2 "the default path, no backlog here"
}

test_verify_runs_check_when_any_other_file_changed() {
  counted_check
  set_config rules 'CLAUDE.md, docs/adr/'
  add_line CLAUDE.md docs/adr/0001-a.md .workflow/backlog.md
  printf 'one\ntwo\nthree\nfour\n' >source.txt
  git add -A && git commit -qm "chore(repo): rules and a source"
  open_task
  verify_green
  # each run renews the record, so each change below is alone against it
  add_line README.md
  expect_run 2 "README.md"
  add_line README.md .workflow/specs/s.md
  expect_run 3 "a spec and README.md"
  set_config telemetry false
  expect_run 4 ".workflow/config"
  add_line CLAUDE.md
  expect_run 5 "CLAUDE.md"
  add_line docs/adr/0002-b.md
  expect_run 6 "docs/adr/"
  local n=6 file
  for file in .workflow/notes.md .workflow/specs.md .workflow/backlog.md.bak docs/.workflow/specs/s.md; do
    add_line "$file"
    n=$((n + 1))
    expect_run "$n" "$file"
  done
  mv source.txt .workflow/specs/source.txt
  expect_run $((n + 1)) "a source moved into .workflow/specs/"
}

test_verify_runs_check_when_a_submodule_moved_whatever_git_s_config_ignores() {
  counted_check
  hidden_submodule
  open_task
  verify_green
  expect_runs check 1 "first verify"
  git -C module commit -q --allow-empty -m "two"
  expect_run 2 "the submodule moved"
}

test_verify_is_red_when_check_moves_a_submodule_whatever_git_s_config_ignores() {
  set_config check 'git -C module commit -q --allow-empty -m two'
  hidden_submodule
  open_task
  verify_red
  [[ "$out" == *"the check changed files git does not ignore"*"  module"* ]] || fail "$out"
}

test_verify_runs_check_when_a_rules_file_among_the_workflow_files_changed() {
  counted_check
  set_config rules 'CLAUDE.md, .workflow/specs/, .workflow/inputs/x/style.md'
  git commit -qam "chore(repo): rules among the workflow files"
  open_task
  verify_green
  add_line .workflow/specs/s.md
  expect_run 2 "a file under a folder of the rules"
  add_line .workflow/inputs/x/style.md
  expect_run 3 "a file of the rules"
  add_line .workflow/inputs/x/brief.md
  expect_skip 3 "an input the rules do not name"
}

test_verify_runs_check_when_a_rules_file_written_with_a_leading_dot_changed() {
  counted_check
  set_config rules 'CLAUDE.md, ./.workflow/specs/, ./.workflow/inputs/x/style.md'
  git commit -qam "chore(repo): rules written with ./"
  open_task
  verify_green
  add_line .workflow/specs/s.md
  expect_run 2 "a file under a folder of the rules"
  add_line .workflow/inputs/x/style.md
  expect_run 3 "a file of the rules"
  add_line .workflow/inputs/x/brief.md
  expect_skip 3 "an input the rules do not name"
}

test_verify_runs_check_on_workflow_files_when_the_config_says_so() {
  counted_check
  set_config check_workflow_files true
  git commit -qam "chore(repo): check reads the workflow files"
  verify_green
  add_line .workflow/specs/s.md
  expect_run 2 "a spec"
  verify_green
  expect_runs check 2 "same tree"
  [[ "$out" == *"($UNCHANGED)"* ]] || fail "$out"
}

test_verify_takes_any_check_workflow_files_of_the_environment_but_false_as_true() {
  counted_check
  open_task
  verify_green
  add_line .workflow/specs/s.md
  OVERLOAD_CHECK_WORKFLOW_FILES=yes expect_run 2 "yes"
  add_line .workflow/specs/s.md
  OVERLOAD_CHECK_WORKFLOW_FILES='' expect_run 3 "empty"
  add_line .workflow/specs/s.md
  OVERLOAD_CHECK_WORKFLOW_FILES=false expect_skip 3 "false"
}

test_config_takes_check_workflow_files_true_or_false() {
  set_config check_workflow_files maybe
  expect_fail "'check_workflow_files' is true or false, not 'maybe'." bash "$SCRIPTS/verify.sh"
  set_config check_workflow_files ''
  expect_fail "'check_workflow_files' is true or false, not ''." bash "$SCRIPTS/verify.sh"
  set_config check_workflow_files false
  verify_green
}

# counted_suite: fake_runner, with a line outside the tree at each run.
counted_suite() {
  fake_runner
  set_config run_tests "echo run >>$WORK/suite.runs; python3 runner.py {files}"
  git commit -qam "chore(repo): a runner that counts its runs"
}

test_verify_runs_the_recorded_suite_after_a_skipped_check() {
  counted_check
  counted_suite
  open_l_task
  mkdir __tests__
  echo "case a pass" >__tests__/a.test.ts
  bash "$SCRIPTS/suite.sh" record >/dev/null
  verify_green
  expect_runs suite 1 "first verify"
  verify_green
  expect_runs check 1 "same tree"
  expect_runs suite 2 "same tree"
  [[ "$out" == *"($UNCHANGED, the recorded tests)"* ]] || fail "$out"
  OVERLOAD_RUN_TESTS='python3 runner.py {files}; exit 3' verify_red
  [[ "$out" == *"run_tests exited 3"* ]] || fail "$out"
  expect_runs check 1 "a red suite"
  verify_green
  expect_runs check 1 "after a red suite"
}

test_a_chunk_s_tick_skips_check_and_runs_the_suite() {
  counted_check
  counted_suite
  open_build_task "- [ ] 1. Greet (test-first): a.ts; cases: 1" "- [ ] 2. Wire (no test-first): b.ts"
  mkdir __tests__
  echo "case a pass" >__tests__/a.test.ts
  echo "code" >a.ts
  bash "$SCRIPTS/suite.sh" record >/dev/null
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/implement
  verify_green
  expect_runs check 1 "the chunk's verify"
  expect_runs suite 1 "the chunk's verify"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-1/commit
  tick 1
  verify_green
  expect_runs check 1 "the tick"
  expect_runs suite 2 "the tick"
  [[ "$out" == *"($WORKFLOW_ONLY, the recorded tests)"* ]] || fail "$out"
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): greet')")"
  [[ "$out" == *"phase: l/chunk-2/implement"* ]] || fail "$out"
}

test_the_last_green_check_outlives_the_merge() {
  counted_check
  open_task
  verified_commit "more"
  verify_green --integrate
  bash "$SCRIPTS/integrate.sh" >/dev/null
  open_l_task
  add_line .workflow/specs/s.md
  expect_skip 1 "a spec on the next task"
}

test_the_last_green_check_outlives_a_restart() {
  counted_check
  open_task
  verify_green
  add_line README.md
  bash "$SCRIPTS/restart.sh" "it is L" >/dev/null
  add_line .workflow/specs/s.md
  expect_skip 1 "a spec after the restart"
}

# lose_the_green_tree: the last green run's tree becomes one git has no
# object of, as after git gc.
lose_the_green_tree() {
  local record
  record="$(git rev-parse --git-path overload)/last-check"
  grep -qE '[0-9a-f]{40}' "$record" || fail "no tree in last-check: $(cat "$record")"
  sed -E 's/[0-9a-f]{40}/deadbeefdeadbeefdeadbeefdeadbeefdeadbeef/' "$record" >"$WORK/last-check"
  mv "$WORK/last-check" "$record"
}

test_verify_runs_check_when_git_lost_the_last_green_tree() {
  counted_check
  open_task
  verify_green
  local n=1 file
  for file in README.md .workflow/specs/s.md; do
    lose_the_green_tree
    add_line "$file"
    n=$((n + 1))
    expect_run "$n" "the tree lost, $file changed"
    [[ "$out" != *"fatal:"* && "$out" != *"error:"* && "$out" != *"deadbeef"* ]] || fail "git's error printed: $out"
  done
  add_line .workflow/specs/s.md
  expect_skip "$n" "the record renewed"
}

test_verify_checks_again_after_a_forced_check_red_on_changed_workflow_files() {
  counted_check
  open_task
  verify_green
  add_line .workflow/specs/s.md
  expect_skip 1 "a spec"
  touch red.ignored
  verify_red --force
  expect_runs check 2 "--force"
  verify_red
  expect_runs check 3 "after the forced red"
}

test_verify_checks_again_after_a_forced_check_that_changed_a_workflow_file() {
  counted_check
  echo 'if [[ -f fixspec.ignored ]]; then echo fixed >>.workflow/specs/s.md; fi' >>check.sh
  git commit -qam "chore(repo): a check that writes a spec"
  open_task
  verify_green
  add_line .workflow/specs/s.md
  expect_skip 1 "a spec"
  touch fixspec.ignored
  verify_red --force
  expect_runs check 2 "--force"
  [[ "$out" == *"changed files git does not ignore"*".workflow/specs/s.md"* ]] || fail "$out"
  verify_red
  expect_runs check 3 "after the forced check that wrote"
}

test_integrate_needs_check_integrate_green_since_main_last_moved() {
  slow_check
  open_task
  verified_commit "more"
  expect_fail "verify.sh --integrate" bash "$SCRIPTS/integrate.sh"
  bash "$SCRIPTS/verify.sh" --integrate >/dev/null
  # a fix after the run needs check, not the slow tests again
  verified_commit "again"
  move_main
  bash "$SCRIPTS/sync.sh" >/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main'")" >/dev/null
  expect_fail "since 'main' last moved" bash "$SCRIPTS/integrate.sh"
  bash "$SCRIPTS/verify.sh" --integrate >/dev/null
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "not integrated: $out"
}

test_integrate_refuses_an_unverified_head() {
  open_task
  verified_commit "more"
  echo "x" >>README.md
  expect_fail "uncommitted changes" bash "$SCRIPTS/integrate.sh"
  git checkout -q README.md
  rm -f "$(git rev-parse --git-path overload)/verified"
  expect_fail "not the tree the last green verify recorded" bash "$SCRIPTS/integrate.sh"
}

move_main() {
  git switch -q main
  echo "${2:-other}" >"${1:-other.txt}"
  git add -A && git commit -qm "chore(repo): move main"
  git switch -q docs/readme/describe-project
}

test_integrate_refuses_a_main_that_moved_and_leaves_it_intact() {
  open_task
  verified_commit "more"
  move_main
  before="$(git rev-parse main)"
  bash "$SCRIPTS/journal.sh" log "an edit to keep"
  expect_fail "sync.sh" bash "$SCRIPTS/integrate.sh"
  expect_eq "$(git rev-parse main)" "$before"
  expect_eq "$(git branch --show-current)" "docs/readme/describe-project"
  grep -q "an edit to keep" .workflow/journal.md || fail "the journal's edit lost"
}

test_sync_takes_in_a_moved_main_and_commit_records_the_merge() {
  open_task
  verified_commit "more"
  move_main
  head="$(git rev-parse HEAD)"
  out="$(bash "$SCRIPTS/sync.sh")"
  [[ "$out" == *"not committed"* ]] || fail "$out"
  expect_eq "$(git rev-parse HEAD)" "$head" "nothing committed"
  [[ -f other.txt ]] || fail "main not taken in"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get base)" "$(git rev-parse --short main)" "the base is main's commit"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main' into docs/readme/describe-project")" >/dev/null
  expect_eq "$(git rev-list --parents -n 1 HEAD | wc -w)" "3" "a merge commit"
  expect_eq "$(git diff --name-only "$(bash "$SCRIPTS/journal.sh" get base)" HEAD -- . ':(exclude).workflow')" "README.md" "the range from the base holds the branch's changes only"
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "not integrated: $out"
  [[ -f other.txt ]] || fail "main's change lost"
}

test_sync_with_main_already_in_does_nothing() {
  open_task
  verified_commit "more"
  out="$(bash "$SCRIPTS/sync.sh")"
  [[ "$out" == *"nothing to take in"* ]] || fail "$out"
  [[ ! -f "$(git rev-parse --git-path MERGE_HEAD)" ]] || fail "a merge started"
}

test_sync_commits_a_merge_that_changes_nothing() {
  open_task
  echo "same" >other.txt
  verified_commit "more"
  move_main other.txt same
  bash "$SCRIPTS/sync.sh" >/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main'")" >/dev/null
  git merge-base --is-ancestor main HEAD || fail "main not in the branch"
}

test_sync_conflict_waits_for_a_resolution_or_an_abort() {
  open_task
  verified_commit "branch line"
  base="$(bash "$SCRIPTS/journal.sh" get base)"
  git switch -q main
  echo "main line" >>README.md && git commit -qam "chore(repo): conflict"
  git switch -q docs/readme/describe-project
  head="$(git rev-parse HEAD)"
  out="$(bash "$SCRIPTS/sync.sh" 2>&1)" && fail "no conflict: $out"
  [[ "$out" == *"conflicts"*"README.md"*"sync.sh --abort"* ]] || fail "$out"
  [[ -f "$(git rev-parse --git-path MERGE_HEAD)" ]] || fail "the merge was not left to resolve"
  expect_fail "a merge is under way" bash "$SCRIPTS/sync.sh"
  bash "$SCRIPTS/sync.sh" --abort >/dev/null
  [[ ! -f "$(git rev-parse --git-path MERGE_HEAD)" ]] || fail "the merge is still there"
  expect_eq "$(git rev-parse HEAD)" "$head"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get base)" "$base" "the base put back"
  expect_eq "$(git status --porcelain -- README.md)" "" "README.md as it was"
  expect_fail "no sync under way" bash "$SCRIPTS/sync.sh" --abort
}

test_sync_and_integrate_bring_main_up_to_its_upstream() {
  git init -q --bare "$WORK/remote.git"
  git remote add origin "$WORK/remote.git"
  git push -q -u origin main
  open_task
  verified_commit "more"
  git clone -q "$WORK/remote.git" "$WORK/other"
  (cd "$WORK/other" && echo "upstream" >upstream.txt && git add -A && git commit -qm "chore(repo): upstream" && git push -q)
  expect_fail "sync.sh" bash "$SCRIPTS/integrate.sh"
  expect_eq "$(git rev-parse main)" "$(git rev-parse origin/main)" "main fast-forwarded"
  bash "$SCRIPTS/sync.sh" >/dev/null
  [[ -f upstream.txt ]] || fail "the upstream's change not taken in"
}

# Main's submodule moves. real_submodule: a submodule, `module`, added on main
# from the local repository $WORK/module-src and checked out; git's file
# transport is allowed through the environment, to the scripts too.
real_submodule() {
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  git init -q "$WORK/module-src"
  source_commit one >/dev/null
  git submodule --quiet add "$WORK/module-src" module
  git commit -qm "chore(repo): a submodule"
}

# source_commit <text>: a commit in the submodule's remote, its file.txt set
# to the text; prints the commit.
source_commit() {
  echo "$1" >"$WORK/module-src/file.txt"
  git -C "$WORK/module-src" add -A
  git -C "$WORK/module-src" commit -qm "$1"
  git -C "$WORK/module-src" rev-parse HEAD
}

# on_main <command...>: runs the command on main, commits the index it leaves,
# and goes back to the task's branch. Never `git add -A` there: it would take
# the checkout's commit.
on_main() {
  local branch
  branch="$(git branch --show-current)"
  git switch -q main
  "$@"
  git commit -qm "chore(repo): move main"
  git switch -q "$branch"
}

# main_points <commit> [<path>]
main_points() { git update-index --cacheinfo "160000,$1,${2:-module}"; }

main_writes() {
  echo "$2" >>"$1"
  git add -- "$1"
}

main_rewrites_and_points() {
  main_writes README.md "main line"
  main_points "$1"
}

# main_adds <commit>: a second submodule, `vendored`, never cloned here.
main_adds() {
  git config -f .gitmodules submodule.vendored.path vendored
  git config -f .gitmodules submodule.vendored.url "$WORK/module-src"
  git add .gitmodules
  git update-index --add --cacheinfo "160000,$1,vendored"
}

main_removes() {
  git rm -q --cached module
  git config -f .gitmodules --remove-section submodule.module
  git add .gitmodules
}

submodule_task() {
  real_submodule
  open_task
  verified_commit "more"
}

# ignore_submodule: `ignore = all` on `module` in .gitmodules, committed; before
# the task opens.
ignore_submodule() {
  git config -f .gitmodules submodule.module.ignore all
  git add .gitmodules && git commit -qm "chore(repo): ignore the submodule"
}

ignored_submodule_task() {
  real_submodule
  ignore_submodule
  open_task
  verified_commit "more"
}

# main_moves_it [unfetched]: main moves the submodule from $old to $new, a
# commit the submodule has unless `unfetched`.
main_moves_it() {
  old="$(git -C module rev-parse HEAD)"
  new="$(source_commit two)"
  [[ "${1:-}" == unfetched ]] || git -C module fetch -q
  on_main main_points "$new"
}

# moved_by_main [unfetched]: a task, then main_moves_it.
moved_by_main() {
  submodule_task
  main_moves_it "$@"
}

# never_initialized: the submodule's folder empty, its repository gone.
never_initialized() {
  git submodule --quiet deinit -f -- module
  rm -rf .git/modules/module
}

checkout_of() { git -C module rev-parse HEAD; }

merging() { [[ -f "$(git rev-parse --git-path MERGE_HEAD)" ]]; }

# sync_ok [--abort]: sync.sh succeeds; `out` is its output.
sync_ok() {
  out="$(bash "$SCRIPTS/sync.sh" "$@" 2>&1)" || fail "sync.sh $* failed: $out"
}

# sync_stops [--abort]: sync.sh fails; `out` is its output.
sync_stops() {
  if out="$(bash "$SCRIPTS/sync.sh" "$@" 2>&1)"; then fail "sync.sh $* did not stop: $out"; fi
}

commit_sync() {
  bash "$SCRIPTS/verify.sh" >/dev/null || fail "verify.sh refused the sync"
  bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main'")" >/dev/null || fail "commit.sh refused the sync"
}

# expect_unsettled <text>: commit.sh, then verify.sh, refuse with the text;
# nothing committed, no verify recorded, nothing added to the red streak,
# though the check would be red.
expect_unsettled() {
  local head verified
  head="$(git rev-parse HEAD)"
  verified="$(git rev-parse --git-path overload)/verified"
  expect_fail "$1" bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main'")"
  expect_eq "$(git rev-parse HEAD)" "$head" "nothing committed"
  rm -f "$verified"
  touch red
  expect_fail "$1" bash "$SCRIPTS/verify.sh"
  rm red
  [[ ! -e "$verified" ]] || fail "the refused verify recorded a tree"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" "0" "the red streak"
}

# takes_main_s_move, abort_gives_the_branch_s_back: after moved_by_main, with
# and without submodule.recurse.
takes_main_s_move() {
  sync_ok
  expect_eq "$(checkout_of)" "$new" "the checkout after the sync"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new" "the sync's commit"
  bash "$SCRIPTS/integrate.sh" >/dev/null || fail "integrate.sh refused"
  expect_eq "$(git rev-parse main:module)" "$new" "main after the integration"
}

abort_gives_the_branch_s_back() {
  local base head
  base="$(bash "$SCRIPTS/journal.sh" get base)"
  head="$(git rev-parse HEAD)"
  sync_ok
  expect_eq "$(checkout_of)" "$new" "the checkout after the sync"
  sync_ok --abort
  expect_eq "$(checkout_of)" "$old" "the checkout after the abort"
  merging && fail "the merge is still there"
  expect_eq "$(git rev-parse HEAD)" "$head"
  expect_eq "$(git status --porcelain --ignore-submodules=none -- . ':(exclude).workflow')" "" "a clean status"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get base)" "$base" "the base put back"
}

test_sync_brings_a_submodule_main_moved_to_main_s_commit() {
  moved_by_main
  takes_main_s_move
}

test_sync_fetches_the_submodule_commit_main_moved_to() {
  moved_by_main unfetched
  git -C module cat-file -e "$new^{commit}" 2>/dev/null && fail "the commit is there already"
  sync_ok
  expect_eq "$(checkout_of)" "$new" "the checkout after the sync"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_sync_stops_on_a_submodule_it_cannot_fetch_and_nothing_commits_it_stale() {
  local update="git submodule update --checkout --recursive -- module"
  real_submodule
  git init -q --bare "$WORK/remote.git"
  git remote add origin "$WORK/remote.git"
  git push -q -u origin main
  open_task
  verified_commit "more"
  new="$(source_commit two)"
  git clone -q "$WORK/remote.git" "$WORK/other"
  (cd "$WORK/other" && main_points "$new" && git commit -qm "chore(repo): upstream" && git push -q)
  mv "$WORK/module-src" "$WORK/module-gone"
  sync_stops
  [[ "$out" == *"$update"* ]] || fail "no command: $out"
  [[ "$out" == *"${new:0:7}"* ]] || fail "no commit: $out"
  expect_eq "$(git rev-parse main)" "$(git rev-parse origin/main)" "main brought up"
  merging || fail "no merge under way"
  expect_unsettled "$update"
  expect_fail "git add -- module" bash "$SCRIPTS/verify.sh"
  mv "$WORK/module-gone" "$WORK/module-src"
  git submodule --quiet update --checkout --recursive -- module
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_sync_keeps_a_local_change_in_the_way_of_a_submodule_s_update() {
  local error
  moved_by_main
  echo "local" >module/file.txt
  sync_stops
  [[ "$out" == *"git submodule update --checkout --recursive -- module"* ]] || fail "no command: $out"
  [[ "$out" == *"${new:0:7}"* ]] || fail "no commit: $out"
  error="$(git submodule update --checkout --recursive -- module 2>&1 | tail -n 1)" || true
  [[ -n "$error" && "$out" == *"$error"* ]] || fail "git's last line '$error' is not in: $out"
  expect_eq "$(cat module/file.txt)" "local" "the local change"
  expect_eq "$(checkout_of)" "$old"
  merging || fail "no merge under way"
  # keeping the checkout's commit settles it
  expect_unsettled "git add -- module"
  git add -- module
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$old"
}

test_sync_keeps_a_submodule_the_task_alone_moved() {
  real_submodule
  open_task
  new="$(source_commit two)"
  git -C module fetch -q
  git -C module checkout -q "$new"
  verified_commit "more"
  expect_eq "$(git rev-parse HEAD:module)" "$new"
  on_main main_writes other.txt other
  sync_ok
  expect_eq "$(checkout_of)" "$new" "the checkout after the sync"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_sync_updates_a_submodule_when_another_file_conflicts() {
  real_submodule
  open_task
  verified_commit "branch line"
  new="$(source_commit two)"
  git -C module fetch -q
  on_main main_rewrites_and_points "$new"
  sync_stops
  [[ "$out" == *"conflicts"*"README.md"*"sync.sh --abort"* ]] || fail "$out"
  expect_eq "$(checkout_of)" "$new" "the checkout after the sync"
  merging || fail "no merge under way"
  echo "resolved" >README.md
  git add README.md
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_sync_records_main_s_pointer_of_a_submodule_without_a_checkout() {
  real_submodule
  never_initialized
  open_task
  verified_commit "more"
  new="$(source_commit two)"
  on_main main_points "$new"
  sync_ok
  expect_eq "$(grep -cF 'git submodule update --init -- module' <<<"$out")" "1" "one line names it: $out"
  [[ ! -e module/.git && ! -e .git/modules/module && -z "$(ls -A module)" ]] || fail "something was cloned"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_sync_records_the_pointer_of_a_submodule_main_added() {
  submodule_task
  new="$(checkout_of)"
  on_main main_adds "$new"
  sync_ok
  expect_eq "$(grep -cF 'git submodule update --init -- vendored' <<<"$out")" "1" "one line names it: $out"
  [[ ! -e vendored/.git && ! -e .git/modules/vendored ]] || fail "something was cloned"
  commit_sync
  expect_eq "$(git rev-parse HEAD:vendored)" "$new"
}

test_sync_takes_the_removal_of_a_submodule_without_a_checkout() {
  real_submodule
  never_initialized
  open_task
  verified_commit "more"
  on_main main_removes
  sync_ok
  commit_sync
  expect_eq "$(git ls-tree HEAD module)" "" "the pointer is gone"
  [[ ! -e module ]] || fail "the folder is still there"
}

test_commit_takes_the_removal_of_a_submodule_without_a_checkout_whose_folder_stays() {
  real_submodule
  never_initialized
  open_task
  verified_commit "more"
  git rm -q --cached module
  [[ -d module ]] || fail "the folder is gone"
  bash "$SCRIPTS/verify.sh" >/dev/null || fail "verify.sh refused"
  bash "$SCRIPTS/commit.sh" "$(message 'chore(repo): drop the submodule')" >/dev/null || fail "commit.sh refused"
  expect_eq "$(git ls-tree HEAD module)" "" "the pointer is gone"
}

# nested_submodule: real_submodule's, with a submodule `nested` in it, checked
# out, from $WORK/nested-src.
nested_submodule() {
  real_submodule
  git init -q "$WORK/nested-src"
  git -C "$WORK/nested-src" commit -q --allow-empty -m "one"
  git -C "$WORK/module-src" submodule --quiet add "$WORK/nested-src" nested
  git -C "$WORK/module-src" commit -qm "a nested submodule"
  git -C module fetch -q
  git -C module checkout -q "$(git -C "$WORK/module-src" rev-parse HEAD)"
  git -C module submodule --quiet update --init
  git add module && git commit -qm "chore(repo): a nested submodule"
}

# nested_move_is_lost: $new, a commit of the submodule, moves `nested`; the
# submodule has $new, and the nested one's remote is gone before its own commit
# is fetched.
nested_move_is_lost() {
  local nested
  git -C "$WORK/nested-src" commit -q --allow-empty -m "two"
  nested="$(git -C "$WORK/nested-src" rev-parse HEAD)"
  git -C "$WORK/module-src" update-index --cacheinfo "160000,$nested,nested"
  git -C "$WORK/module-src" commit -qm "move the nested submodule"
  new="$(git -C "$WORK/module-src" rev-parse HEAD)"
  git -C module fetch -q --no-recurse-submodules
  mv "$WORK/nested-src" "$WORK/nested-gone"
}

# The update moves the submodule, then fails on the one nested in it, whose new
# commit cannot be fetched: the checkout is at the pointer, and it still failed.
test_sync_stops_when_a_submodule_nested_in_the_moved_one_cannot_be_updated() {
  local update="git submodule update --checkout --recursive -- module"
  local error
  nested_submodule
  open_task
  verified_commit "more"
  nested_move_is_lost
  on_main main_points "$new"
  sync_stops
  [[ "$out" == *"$update"* ]] || fail "no command: $out"
  [[ "$out" == *"${new:0:7}"* ]] || fail "no commit: $out"
  expect_eq "$(checkout_of)" "$new" "the submodule moved all the same"
  error="$(git submodule update --checkout --recursive -- module 2>&1 | tail -n 1)" || true
  [[ -n "$error" && "$out" == *"$error"* ]] || fail "git's last line '$error' is not in: $out"
  merging || fail "no merge under way"
}

# A submodule .gitmodules does not name: git's update exits 0 and does nothing.
test_sync_advises_a_checkout_for_a_submodule_git_s_config_does_not_register() {
  local old advised refused words
  hidden_submodule
  open_task
  verified_commit "more"
  old="$(checkout_of)"
  git -C module commit -q --allow-empty -m "two"
  new="$(checkout_of)"
  git -C module checkout -q "$old"
  on_main main_points "$new"
  sync_stops
  advised="$(grep -o 'git -C module checkout [0-9a-f]*' <<<"$out" | head -n 1)" || true
  [[ -n "$advised" ]] || fail "sync.sh advises no checkout: $out"
  expect_eq "$(git -C module rev-parse "${advised##* }")" "$new" "sync.sh's commit"
  merging || fail "no merge under way"
  out="$(bash "$SCRIPTS/verify.sh" 2>&1)" && fail "verify.sh passed: $out"
  refused="$(grep -o 'git -C module checkout [0-9a-f]*' <<<"$out" | head -n 1)" || true
  [[ -n "$refused" ]] || fail "verify.sh advises no checkout: $out"
  read -ra words <<<"$advised"
  "${words[@]}" 2>/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null || fail "verify.sh refused after sync.sh's command"
  git -C module checkout -q "$old"
  expect_fail "git -C module checkout" bash "$SCRIPTS/verify.sh"
  read -ra words <<<"$refused"
  "${words[@]}" 2>/dev/null
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_sync_abort_brings_a_submodule_back_to_the_branch_s_commit() {
  moved_by_main
  abort_gives_the_branch_s_back
}

# abort_leaves_a_third_commit: after moved_by_main, with and without
# submodule.recurse.
abort_leaves_a_third_commit() {
  local third head
  third="$(source_commit three)"
  git -C module fetch -q
  head="$(git rev-parse HEAD)"
  sync_ok
  git -C module checkout -q "$third"
  sync_ok --abort
  # the word: "submodule" alone names nothing
  grep -qw module <<<"$out" || fail "not named: $out"
  expect_eq "$(checkout_of)" "$third" "the checkout left there"
  merging && fail "the merge is still there"
  expect_eq "$(git rev-parse HEAD)" "$head"
}

test_sync_abort_leaves_a_submodule_at_a_third_commit_and_names_it() {
  moved_by_main
  abort_leaves_a_third_commit
}

test_sync_abort_leaves_a_third_commit_with_submodule_recurse() {
  moved_by_main
  git config submodule.recurse true
  abort_leaves_a_third_commit
}

test_sync_abort_names_the_folder_of_an_added_submodule_initialized_meanwhile() {
  local head
  submodule_task
  head="$(git rev-parse HEAD)"
  on_main main_adds "$(checkout_of)"
  sync_ok
  git submodule --quiet update --init -- vendored
  sync_ok --abort
  # by sync.sh itself: git's warning on the folder it leaves does not count
  [[ "$(grep -v 'unable to rmdir' <<<"$out")" == *"vendored"* ]] || fail "not named: $out"
  [[ -e vendored/.git ]] || fail "the folder was emptied"
  merging && fail "the merge is still there"
  expect_eq "$(git rev-parse HEAD)" "$head"
}

test_sync_abort_undoes_the_merge_when_a_submodule_cannot_go_back() {
  local base head
  moved_by_main
  base="$(bash "$SCRIPTS/journal.sh" get base)"
  head="$(git rev-parse HEAD)"
  sync_ok
  expect_eq "$(checkout_of)" "$new" "the checkout after the sync"
  echo "local" >module/file.txt
  sync_stops --abort
  [[ "$out" == *"git submodule update --checkout --recursive -- module"* ]] || fail "no command: $out"
  [[ "$out" == *"${old:0:7}"* ]] || fail "no commit: $out"
  merging && fail "the merge is still there"
  expect_eq "$(git rev-parse HEAD)" "$head"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get base)" "$base" "the base put back"
  expect_eq "$(cat module/file.txt)" "local" "the local change"
}

test_sync_takes_main_s_submodule_move_with_submodule_recurse() {
  moved_by_main
  git config submodule.recurse true
  takes_main_s_move
}

test_sync_abort_brings_a_submodule_back_with_submodule_recurse() {
  moved_by_main
  git config submodule.recurse true
  abort_gives_the_branch_s_back
}

test_commit_refuses_a_sync_that_dropped_a_submodule_still_checked_out() {
  submodule_task
  old="$(checkout_of)"
  on_main main_writes other.txt other
  sync_ok
  git rm -q --cached module
  expect_unsettled "git add -- module"
  git add -- module
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$old"
}

test_sync_reports_a_failed_update_with_the_conflicts_on_other_files() {
  real_submodule
  open_task
  verified_commit "branch line"
  old="$(checkout_of)"
  new="$(source_commit two)"
  git -C module fetch -q
  on_main main_rewrites_and_points "$new"
  echo "local" >module/file.txt
  sync_stops
  [[ "$out" == *"conflicts"*"README.md"*"sync.sh --abort"* ]] || fail "no conflict list: $out"
  [[ "$out" == *"git submodule update --checkout --recursive -- module"* ]] || fail "no command: $out"
  [[ "$out" == *"${new:0:7}"* ]] || fail "no commit: $out"
  expect_eq "$(checkout_of)" "$old"
  expect_eq "$(cat module/file.txt)" "local" "the local change"
  merging || fail "no merge under way"
}

test_sync_takes_main_s_move_of_a_submodule_gitmodules_ignores() {
  ignored_submodule_task
  main_moves_it
  takes_main_s_move
}

test_sync_abort_brings_back_a_submodule_gitmodules_ignores() {
  ignored_submodule_task
  main_moves_it
  abort_gives_the_branch_s_back
}

test_sync_refuses_a_stale_checkout_of_a_submodule_gitmodules_ignores() {
  ignored_submodule_task
  main_moves_it
  echo "local" >module/file.txt
  sync_stops
  merging || fail "no merge under way"
  expect_unsettled "git add -- module"
  git -C module checkout -q -- file.txt
  git submodule --quiet update --checkout --recursive -- module
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_sync_records_main_s_pointer_of_an_ignored_submodule_without_a_checkout() {
  real_submodule
  ignore_submodule
  never_initialized
  open_task
  verified_commit "more"
  new="$(source_commit two)"
  on_main main_points "$new"
  sync_ok
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$new"
}

test_commit_takes_a_submodule_staged_then_moved_again_with_no_sync() {
  submodule_task
  git -C module commit -q --allow-empty -m "two"
  git add module
  git -C module commit -q --allow-empty -m "three"
  bash "$SCRIPTS/verify.sh" >/dev/null || fail "verify.sh refused"
  bash "$SCRIPTS/commit.sh" "$(message 'chore(repo): move the submodule')" >/dev/null || fail "commit.sh refused"
  expect_eq "$(git rev-parse HEAD:module)" "$(checkout_of)"
}

test_sync_abort_brings_back_a_submodule_in_a_subfolder() {
  real_submodule
  mkdir libs
  git mv module libs/module
  git commit -qm "chore(repo): the submodule in a subfolder"
  open_task
  verified_commit "more"
  old="$(git -C libs/module rev-parse HEAD)"
  new="$(source_commit two)"
  git -C libs/module fetch -q
  on_main main_points "$new" libs/module
  sync_ok
  expect_eq "$(git -C libs/module rev-parse HEAD)" "$new" "the checkout after the sync"
  sync_ok --abort
  expect_eq "$(git -C libs/module rev-parse HEAD)" "$old" "the checkout after the abort"
  merging && fail "the merge is still there"
  expect_eq "$(git status --porcelain --ignore-submodules=none -- . ':(exclude).workflow')" "" "a clean status"
}

test_sync_takes_main_s_move_of_a_submodule_set_to_no_update() {
  moved_by_main
  git config submodule.module.update none
  takes_main_s_move
}

# Submodules that both sides moved or removed. $ours is the task's commit,
# $theirs main's.

# task_moves_it <commit>: the task commits the submodule at it.
task_moves_it() {
  git -C module fetch -q
  git -C module checkout -q "$1"
  verified_commit "more"
}

# moved_apart: the task and main moved the submodule to divergent commits.
moved_apart() {
  real_submodule
  open_task
  old="$(checkout_of)"
  ours="$(source_commit task)"
  git -C "$WORK/module-src" checkout -q -b main-side "$old"
  theirs="$(source_commit main)"
  task_moves_it "$ours"
  on_main main_points "$theirs"
}

# expect_out <text>...: each text is in `out`.
expect_out() {
  local text
  for text in "$@"; do
    [[ "$out" == *"$text"* ]] || fail "no '$text' in: $out"
  done
}

# expect_one_line <commit>: one line of `out` names the submodule with the
# commit, as the later one; git's note on the same merge does not count.
expect_one_line() {
  local lines
  lines="$(grep -v '^Note: Fast-forwarding submodule' <<<"$out" | grep -w module | grep "${1:0:7}")" || true
  expect_eq "$(grep -c later <<<"$lines")" "1" "one line takes module's later ${1:0:7}: $out"
  expect_eq "$(grep -c . <<<"$lines")" "1" "one line names module and ${1:0:7}: $out"
}

# expect_sides <main's> <task's>: sync.sh's `out` and verify.sh's refusal give
# each side its own, a commit or `removed`.
expect_sides() {
  local text
  for text in "$out" "$(bash "$SCRIPTS/verify.sh" 2>&1 || true)"; do
    grep -qE "main's[^,.;]*${1:0:7}" <<<"$text" || fail "main's is not ${1:0:7}: $text"
    grep -qE "task's[^,.;]*${2:0:7}" <<<"$text" || fail "the task's is not ${2:0:7}: $text"
  done
}

# expect_not_listed: `module` is not among the files in conflict, which are
# listed one a line.
expect_not_listed() {
  if grep -qxF module <<<"$out"; then fail "module listed with the files: $out"; fi
}

# no_git_in_module: `out` and verify.sh's refusal, left in `out`, advise no
# `git -C module`, which without a checkout would act on the project.
no_git_in_module() {
  [[ "$out" != *"git -C module"* ]] || fail "sync.sh advises git in the folder: $out"
  out="$(bash "$SCRIPTS/verify.sh" 2>&1)" && fail "verify.sh passed: $out"
  [[ "$out" != *"git -C module"* ]] || fail "verify.sh advises git in the folder: $out"
}

# choose <commit>: the choice of a conflict with a checkout.
choose() {
  git -C module checkout -q "$1"
  git add -- module
}

# stops_on_divergent: after moved_apart, sync.sh gives both commits and how to
# record one, and nothing commits or verifies the conflict.
stops_on_divergent() {
  sync_stops
  expect_out "git -C module checkout" "git add -- module"
  expect_sides "$theirs" "$ours"
  if grep -qi later <<<"$out"; then fail "a later commit taken in a conflict: $out"; fi
  [[ "$out" != *"left with their markers"* ]] || fail "a submodule has no markers: $out"
  expect_not_listed
  expect_eq "$(checkout_of)" "$ours" "the checkout left at the task's commit"
  merging || fail "no merge under way"
  expect_unsettled "git add -- module"
}

test_sync_stops_on_a_submodule_moved_apart_and_takes_main_s_once_chosen() {
  moved_apart
  stops_on_divergent
  choose "$theirs"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$theirs"
}

test_sync_stops_on_a_submodule_moved_apart_and_takes_the_task_s_once_chosen() {
  moved_apart
  stops_on_divergent
  choose "$ours"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$ours"
}

test_sync_lists_a_submodule_moved_apart_with_the_other_conflicts() {
  real_submodule
  open_task
  old="$(checkout_of)"
  ours="$(source_commit task)"
  git -C "$WORK/module-src" checkout -q -b main-side "$old"
  theirs="$(source_commit main)"
  git -C module fetch -q
  git -C module checkout -q "$ours"
  verified_commit "branch line"
  on_main main_rewrites_and_points "$theirs"
  sync_stops
  [[ "$out" == *"conflicts"*"README.md"*"sync.sh --abort"* ]] || fail "no conflict list: $out"
  grep -qxF README.md <<<"$out" || fail "README.md not listed: $out"
  expect_not_listed
  expect_out "git -C module checkout" "git add -- module"
  expect_sides "$theirs" "$ours"
}

test_sync_takes_main_s_later_commit_of_a_submodule_both_moved() {
  real_submodule
  open_task
  ours="$(source_commit two)"
  task_moves_it "$ours"
  theirs="$(source_commit three)"
  git -C module cat-file -e "$theirs^{commit}" 2>/dev/null && fail "the commit is there already"
  on_main main_points "$theirs"
  sync_ok
  expect_one_line "$theirs"
  expect_eq "$(checkout_of)" "$theirs" "the checkout after the sync"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$theirs"
}

test_sync_keeps_the_task_s_later_commit_of_a_submodule_both_moved() {
  real_submodule
  open_task
  theirs="$(source_commit two)"
  ours="$(source_commit three)"
  task_moves_it "$ours"
  on_main main_points "$theirs"
  sync_ok
  expect_one_line "$ours"
  expect_eq "$(checkout_of)" "$ours" "the checkout after the sync"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$ours"
}

test_sync_says_nothing_of_a_submodule_both_moved_to_the_same_commit() {
  real_submodule
  open_task
  ours="$(source_commit two)"
  task_moves_it "$ours"
  on_main main_points "$ours"
  on_main main_writes other.txt other
  sync_ok
  grep -qw module <<<"$out" && fail "a line on the submodule: $out"
  expect_eq "$(checkout_of)" "$ours" "the checkout after the sync"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$ours"
}

# Without the submodule's repository git cannot compare the two commits, though
# main's contains the task's: $ours the task's, $theirs main's.
never_initialized_both_moved() {
  real_submodule
  never_initialized
  open_task
  ours="$(source_commit two)"
  theirs="$(source_commit three)"
  git update-index --cacheinfo "160000,$ours,module"
  verified_commit "more"
  expect_eq "$(git rev-parse HEAD:module)" "$ours" "the task's move"
  on_main main_points "$theirs"
  sync_stops
  expect_out module "git update-index --cacheinfo 160000,"
  expect_sides "$theirs" "$ours"
  merging || fail "no merge under way"
  [[ ! -e module/.git && ! -e .git/modules/module ]] || fail "something was cloned"
  expect_unsettled "git update-index --cacheinfo 160000,"
  no_git_in_module
}

test_sync_stops_on_a_never_initialized_submodule_both_moved_and_takes_main_s() {
  never_initialized_both_moved
  git update-index --cacheinfo "160000,$theirs,module"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$theirs"
}

test_sync_stops_on_a_never_initialized_submodule_both_moved_and_takes_the_task_s() {
  never_initialized_both_moved
  git update-index --cacheinfo "160000,$ours,module"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$ours"
}

test_sync_takes_the_later_commit_of_a_deinitialized_submodule_both_moved() {
  real_submodule
  open_task
  ours="$(source_commit two)"
  theirs="$(source_commit three)"
  task_moves_it "$ours"
  git submodule --quiet deinit -- module
  on_main main_points "$theirs"
  sync_ok
  expect_one_line "$theirs"
  [[ ! -e module/.git ]] || fail "the submodule was initialized"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$theirs"
}

# expect_removal_refused: sync.sh refuses before the merge, with HEAD, the
# index, the journal and the checkout as they were.
expect_removal_refused() {
  local head index journal checkout
  head="$(git rev-parse HEAD)"
  index="$(git ls-files -s)"
  journal="$(cat .workflow/journal.md)"
  checkout="$(checkout_of)"
  sync_stops
  expect_out "git submodule deinit -- module"
  merging && fail "a merge is under way"
  expect_eq "$(git rev-parse HEAD)" "$head" "HEAD"
  expect_eq "$(git ls-files -s)" "$index" "the index"
  expect_eq "$(cat .workflow/journal.md)" "$journal" "the journal"
  expect_eq "$(checkout_of)" "$checkout" "the checkout"
}

test_sync_refuses_the_removal_of_a_submodule_with_a_checkout() {
  submodule_task
  on_main main_removes
  expect_removal_refused
  git submodule --quiet deinit -- module
  sync_ok
  commit_sync
  expect_eq "$(git ls-tree HEAD module)" "" "the pointer is gone"
  [[ ! -e module ]] || fail "the folder is still there"
}

# A worktree of its own: the checkout's folder is in the way of the file here.
test_sync_refuses_a_file_main_put_at_the_path_of_a_submodule_with_a_checkout() {
  submodule_task
  git worktree add -q "$WORK/main-tree" main
  (
    cd "$WORK/main-tree" || exit 1
    main_removes
    rmdir module
    echo "a file" >module
    git add module
    git commit -qm "chore(repo): a file for the submodule"
  )
  git worktree remove --force "$WORK/main-tree"
  expect_removal_refused
  git submodule --quiet deinit -- module
  sync_ok
  commit_sync
  expect_eq "$(git cat-file -t HEAD:module)" "blob" "the file is committed"
  expect_eq "$(cat module)" "a file"
}

test_sync_refuses_a_removal_main_takes_from_its_upstream() {
  local head
  real_submodule
  git init -q --bare "$WORK/remote.git"
  git remote add origin "$WORK/remote.git"
  git push -q -u origin main
  open_task
  verified_commit "more"
  git clone -q "$WORK/remote.git" "$WORK/other"
  (cd "$WORK/other" && main_removes && git commit -qm "chore(repo): upstream" && git push -q)
  head="$(git rev-parse HEAD)"
  sync_stops
  expect_out "git submodule deinit -- module"
  merging && fail "a merge is under way"
  expect_eq "$(git rev-parse HEAD)" "$head" "HEAD"
  expect_eq "$(git rev-parse main)" "$(git rev-parse origin/main)" "main brought up"
  [[ -e module/.git ]] || fail "the checkout is gone"
}

test_sync_stops_on_a_submodule_the_task_moved_and_main_removed() {
  real_submodule
  open_task
  ours="$(source_commit two)"
  task_moves_it "$ours"
  on_main main_removes
  git submodule --quiet deinit -- module
  sync_stops
  expect_out module "git rm -- module" "git update-index --cacheinfo 160000,$ours,module"
  expect_sides removed "$ours"
  merging || fail "no merge under way"
  expect_unsettled "git rm -- module"
  no_git_in_module
  git rm -q -- module
  commit_sync
  expect_eq "$(git ls-tree HEAD module)" "" "the pointer is gone"
}

# removed_by_task: the task removed the submodule, main moved it to $theirs;
# sync.sh stops.
removed_by_task() {
  real_submodule
  open_task
  git rm -q module
  verified_commit "more"
  expect_eq "$(git ls-tree HEAD module)" "" "the task's removal"
  theirs="$(source_commit two)"
  on_main main_points "$theirs"
  [[ ! -e module ]] || fail "the folder is there before the sync"
  sync_stops
  expect_out module "git rm -- module" "git update-index --cacheinfo 160000,$theirs,module" .gitmodules
  expect_sides "$theirs" removed
  merging || fail "no merge under way"
  [[ -d module && -z "$(ls -A module)" ]] || fail "no empty folder for the choice"
  expect_unsettled "git rm -- module"
  no_git_in_module
}

test_sync_stops_on_a_submodule_the_task_removed_and_leaves_it_removed_once_chosen() {
  removed_by_task
  git rm -q -- module
  commit_sync
  expect_eq "$(git ls-tree HEAD module)" "" "the pointer is gone"
}

test_sync_stops_on_a_submodule_the_task_removed_and_takes_main_s_once_chosen() {
  removed_by_task
  git update-index --cacheinfo "160000,$theirs,module"
  git config -f .gitmodules submodule.module.path module
  git config -f .gitmodules submodule.module.url "$WORK/module-src"
  git add .gitmodules
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$theirs"
}

# moved_back <task|main>: from a submodule at $two on main, the named side moves
# it back to the first commit and the other forward to a third.
moved_back() {
  local one two three
  real_submodule
  one="$(checkout_of)"
  two="$(source_commit two)"
  git -C module fetch -q
  git -C module checkout -q "$two"
  git add module && git commit -qm "chore(repo): move the submodule"
  open_task
  three="$(source_commit three)"
  if [[ "$1" == task ]]; then
    ours="$one" theirs="$three"
  else
    ours="$three" theirs="$one"
  fi
  task_moves_it "$ours"
  on_main main_points "$theirs"
}

test_sync_stops_on_a_submodule_the_task_moved_back() {
  moved_back task
  stops_on_divergent
}

test_sync_stops_on_a_submodule_main_moved_back() {
  moved_back main
  stops_on_divergent
}

test_sync_says_when_main_s_commit_could_not_be_fetched_to_compare() {
  real_submodule
  open_task
  ours="$(source_commit two)"
  task_moves_it "$ours"
  theirs="$(source_commit three)"
  on_main main_points "$theirs"
  mv "$WORK/module-src" "$WORK/module-gone"
  sync_stops
  expect_out "git -C module fetch" "sync.sh --abort"
  expect_sides "$theirs" "$ours"
  grep -qiE "(not|n't|failed)[^.]*fetch|fetch[^.]*(not|failed)" <<<"$out" || fail "no failed fetch said: $out"
  grep -qi "compar" <<<"$out" || fail "not said that they were not compared: $out"
  merging || fail "no merge under way"
  expect_eq "$(checkout_of)" "$ours" "the checkout left at the task's commit"
  sync_ok --abort
  mv "$WORK/module-gone" "$WORK/module-src"
  sync_ok
  expect_eq "$(checkout_of)" "$theirs" "the checkout after the new sync"
  commit_sync
  expect_eq "$(git rev-parse HEAD:module)" "$theirs"
}

test_sync_says_git_could_not_merge_a_main_that_shares_no_commit() {
  local base head root status=0
  open_task
  verified_commit "more"
  root="$(git commit-tree -m "chore(repo): a new root" "main^{tree}")"
  git update-ref refs/heads/main "$root"
  base="$(bash "$SCRIPTS/journal.sh" get base)"
  head="$(git rev-parse HEAD)"
  out="$(bash "$SCRIPTS/sync.sh" 2>&1)" || status=$?
  expect_eq "$status" "1" "sync.sh's status: $out"
  expect_out "git could not merge 'main' into 'docs/readme/describe-project'; nothing changed."
  if merging; then fail "a merge is under way"; fi
  expect_eq "$(git rev-parse HEAD)" "$head" "HEAD"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get base)" "$base" "the journal's base"
}

# Main's submodule moves in branch.sh's pull. upstream_repo: main tracks a bare
# repository, $WORK/remote.git.
upstream_repo() {
  git init -q --bare "$WORK/remote.git"
  git remote add origin "$WORK/remote.git"
  git push -q -u origin main
}

# on_upstream <command...>: runs the command in another clone, commits the
# index it leaves and pushes it.
on_upstream() {
  git clone -q "$WORK/remote.git" "$WORK/other"
  (cd "$WORK/other" && "$@" && git commit -qm "chore(repo): upstream" && git push -q)
}

# upstream_moves_it: the upstream moves the submodule from $old to $new, a
# commit the submodule lacks; main here is one commit behind.
upstream_moves_it() {
  real_submodule
  upstream_repo
  old="$(checkout_of)"
  new="$(source_commit two)"
  on_upstream main_points "$new"
}

expect_clean() {
  expect_eq "$(git status --porcelain --ignore-submodules=none -- . ':(exclude).workflow')" "" "a clean status"
}

# branch_stops: branch.sh refuses with status 1, no branch, no journal, and main
# brought up to the upstream; `out` is its output.
branch_stops() {
  local status=0
  out="$(bash "$SCRIPTS/branch.sh" S docs/readme/describe-project "$(intent)" 2>&1)" || status=$?
  expect_eq "$status" "1" "branch.sh's status: $out"
  expect_eq "$(git branch --show-current)" main "$out"
  if git rev-parse -q --verify refs/heads/docs/readme/describe-project >/dev/null; then fail "a branch: $out"; fi
  [[ ! -e .workflow/journal.md ]] || fail "a journal: $out"
  expect_eq "$(git rev-parse main)" "$(git -C "$WORK/remote.git" rev-parse main)" "main brought up"
}

test_branch_updates_a_submodule_the_upstream_moved() {
  upstream_moves_it
  git -C module cat-file -e "$new^{commit}" 2>/dev/null && fail "the commit is there already"
  open_task || fail "branch.sh refused"
  expect_eq "$(git branch --show-current)" docs/readme/describe-project
  expect_eq "$(checkout_of)" "$new" "the checkout in the task"
  expect_clean
  verified_commit "more"
  expect_eq "$(git rev-parse HEAD:module)" "$new" "the task's commit"
}

test_branch_updates_a_submodule_with_a_first_config_uncommitted() {
  real_submodule
  git rm -q --cached .workflow/config
  git commit -qm "chore(repo): no config yet"
  upstream_repo
  new="$(source_commit two)"
  on_upstream main_points "$new"
  open_task || fail "branch.sh refused"
  expect_eq "$(git branch --show-current)" docs/readme/describe-project
  expect_eq "$(checkout_of)" "$new" "the checkout in the task"
  [[ -f .workflow/config ]] || fail "the config is gone"
}

test_branch_stops_on_a_submodule_it_cannot_update_and_opens_once_updated() {
  local update="git submodule update --checkout --recursive -- module"
  upstream_moves_it
  mv "$WORK/module-src" "$WORK/module-gone"
  branch_stops
  expect_out module "${new:0:7}" "$update"
  expect_eq "$(checkout_of)" "$old"
  mv "$WORK/module-gone" "$WORK/module-src"
  git submodule --quiet update --checkout --recursive -- module
  open_task || fail "branch.sh refused after the update"
  expect_eq "$(git branch --show-current)" docs/readme/describe-project
  expect_eq "$(checkout_of)" "$new"
  expect_clean
}

# The update moves the submodule and leaves nothing uncommitted: its failure on
# the nested one is what refuses.
test_branch_refuses_a_failed_update_that_leaves_main_clean() {
  nested_submodule
  upstream_repo
  nested_move_is_lost
  on_upstream main_points "$new"
  branch_stops
  expect_out module "${new:0:7}" "git submodule update --checkout --recursive -- module"
  expect_eq "$(checkout_of)" "$new" "the submodule moved all the same"
  expect_eq "$(git status --porcelain --ignore-submodules=dirty -- . ':(exclude).workflow')" "" "main clean"
}

test_branch_refuses_the_folder_of_a_submodule_the_upstream_removed() {
  real_submodule
  upstream_repo
  on_upstream main_removes
  [[ -f module/.git ]] || fail "module/.git is not a file"
  branch_stops
  expect_out module
  grep -qiE '\bmov(e|ing)\b.*\bout\b' <<<"$(tr '\n' ' ' <<<"$out")" || fail "not said to move it out: $out"
  # deinit no longer knows it, and its repository is not in the folder
  [[ "$out" != *"git submodule deinit -- module"* ]] || fail "deinit advised: $out"
  if grep -qiE 'whole repository|\bcommits\b' <<<"$out"; then fail "a repository said to be in the folder: $out"; fi
  [[ -f module/file.txt && -f module/.git ]] || fail "the folder was touched"
  mv module "$WORK/module-kept"
  open_task || fail "branch.sh refused once the folder is out"
  expect_eq "$(git branch --show-current)" docs/readme/describe-project
}

test_branch_says_a_folder_left_by_a_removal_holds_the_whole_repository() {
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  git init -q "$WORK/module-src"
  source_commit one >/dev/null
  git clone -q "$WORK/module-src" module
  git submodule --quiet add "$WORK/module-src" module
  git commit -qm "chore(repo): a submodule"
  upstream_repo
  on_upstream main_removes
  [[ -d module/.git ]] || fail "module/.git is not a directory"
  branch_stops
  expect_out module
  grep -qiw repository <<<"$out" || fail "the repository not named: $out"
  grep -qiw commits <<<"$out" || fail "its commits not named: $out"
  [[ -d module/.git && -f module/file.txt ]] || fail "the folder was touched"
}

# Main replaces the submodule. replace_submodule <shape>: in a tree where
# `module` has no checkout, removes it and stages at its path what the shape
# says: a file, a symlink, or a folder that has a file of the same name.
replace_submodule() {
  main_removes
  rmdir module
  case "$1" in
    file) echo "main's" >module ;;
    symlink) ln -s README.md module ;;
    folder) mkdir module && echo "main's" >module/file.txt ;;
  esac
  git add module
}

# a file in place of the folder that holds the submodule `libs/module`
replace_parent() {
  git rm -q --cached libs/module
  rmdir libs/module libs
  echo "main's" >libs
  git add libs
}

# work_in <path>: a local change and an untracked file in the submodule, which
# expect_work_kept finds again with the checkout.
work_in() {
  echo "mine" >"$1/file.txt"
  echo "mine" >"$1/untracked.txt"
}

expect_work_kept() {
  [[ -e "$1/.git" ]] || fail "the checkout is gone: $out"
  expect_eq "$(cat "$1/file.txt")" "mine" "the local change"
  expect_eq "$(cat "$1/untracked.txt")" "mine" "the untracked file"
}

# expect_branch_keeps_it <path>: branch.sh refuses before it touches main, and
# opens once the folder is empty.
expect_branch_keeps_it() {
  local before status=0
  before="$(git rev-parse main)"
  work_in "$1"
  out="$(bash "$SCRIPTS/branch.sh" S docs/readme/describe-project "$(intent)" 2>&1)" || status=$?
  expect_eq "$status" "1" "branch.sh's status: $out"
  expect_out "git submodule deinit -- $1"
  expect_work_kept "$1"
  expect_eq "$(git branch --show-current)" main "$out"
  expect_eq "$(git rev-parse main)" "$before" "main left where it was"
  git submodule --quiet deinit --force -- "$1"
  open_task || fail "branch.sh refused once the folder is empty"
  expect_eq "$(git rev-parse main)" "$(git -C "$WORK/remote.git" rev-parse main)" "main brought up"
}

test_branch_keeps_a_submodule_the_upstream_replaced_with_a_file() {
  real_submodule
  upstream_repo
  on_upstream replace_submodule file
  expect_branch_keeps_it module
  expect_eq "$(cat module)" "main's"
}

test_branch_keeps_a_submodule_the_upstream_replaced_with_a_symlink() {
  real_submodule
  upstream_repo
  on_upstream replace_submodule symlink
  expect_branch_keeps_it module
  [[ -L module ]] || fail "the symlink is not there"
}

test_branch_keeps_a_submodule_the_upstream_replaced_with_a_folder() {
  real_submodule
  upstream_repo
  on_upstream replace_submodule folder
  expect_branch_keeps_it module
  expect_eq "$(cat module/file.txt)" "main's"
}

test_branch_keeps_a_submodule_whose_parent_folder_the_upstream_replaced_with_a_file() {
  real_submodule
  git submodule --quiet add "$WORK/module-src" libs/module
  git commit -qm "chore(repo): a submodule in a folder"
  upstream_repo
  on_upstream replace_parent
  expect_branch_keeps_it libs/module
  expect_eq "$(cat libs)" "main's"
}

# Its remote-tracking branch is still here, and stale.
test_branch_refuses_a_main_whose_upstream_branch_is_gone() {
  upstream_repo
  git -C "$WORK/remote.git" update-ref -d refs/heads/main
  if open_task 2>/dev/null; then fail "a task opened on a stale main"; fi
  expect_eq "$(git branch --show-current)" main
}

# Nothing is brought up, so nothing is replaced.
test_branch_opens_on_a_main_ahead_that_put_a_submodule_at_a_file_s_path() {
  echo "a file" >module
  git add module && git commit -qm "chore(repo): a file"
  upstream_repo
  git rm -q module
  real_submodule
  open_task || fail "branch.sh refused"
  [[ -e module/.git ]] || fail "the checkout is gone"
}

upstream_moves_and_adds() {
  main_points "$1"
  main_adds "$1"
}

test_branch_names_a_submodule_without_a_checkout_the_upstream_moved_or_added() {
  real_submodule
  never_initialized
  upstream_repo
  new="$(source_commit two)"
  on_upstream upstream_moves_and_adds "$new"
  out="$(bash "$SCRIPTS/branch.sh" S docs/readme/describe-project "$(intent)" 2>&1)" || fail "branch.sh refused: $out"
  expect_eq "$(git branch --show-current)" docs/readme/describe-project
  expect_eq "$(grep -cF 'git submodule update --init -- module' <<<"$out")" "1" "one line names module: $out"
  expect_eq "$(grep -cF 'git submodule update --init -- vendored' <<<"$out")" "1" "one line names vendored: $out"
  [[ ! -e module/.git && ! -e .git/modules/module && ! -e vendored/.git && ! -e .git/modules/vendored ]] ||
    fail "something was cloned"
  verified_commit "more"
  expect_eq "$(git rev-parse HEAD:module)" "$new"
  expect_eq "$(git rev-parse HEAD:vendored)" "$new"
}

# Main's submodule moves in restart.sh. restart_ok: restart.sh succeeds and the
# branch is main's again, tier L; `out` is its output.
restart_ok() {
  out="$(bash "$SCRIPTS/restart.sh" "why" 2>&1)" || fail "restart.sh failed: $out"
  expect_eq "$(git branch --show-current)" docs/readme/describe-project "$out"
  expect_eq "$(git rev-parse HEAD)" "$(git rev-parse main)" "the branch recreated: $out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" L "$out"
  if merging; then fail "a merge is under way: $out"; fi
}

expect_nothing_left() {
  [[ "$out" != *"still in the working tree"* ]] || fail "printed as left: $out"
}

# expect_left <path>
expect_left() {
  [[ "$out" == *"still in the working tree"*"$1"* ]] || fail "$1 not printed as left: $out"
}

journal_log() { sed -n '/^## Log$/,$p' .workflow/journal.md; }

expect_no_update_asked() {
  [[ "$(journal_log)" != *"before the next commit"* ]] || fail "an update asked: $(journal_log)"
}

# expect_update_asked <commit>: the failed update of `module` is printed with
# the commit, and logged as an instruction.
expect_update_asked() {
  local update="git submodule update --checkout --recursive -- module" line
  expect_out "$update" "${1:0:7}"
  line="$(journal_log | grep -F 'before the next commit, run')" || fail "no instruction logged: $(journal_log)"
  [[ "$line" == *"$update"* ]] || fail "no command logged: $line"
  [[ "$(journal_log)" == *"${1:0:7}"* ]] || fail "no commit ${1:0:7} logged: $(journal_log)"
}

test_restart_takes_main_s_move_of_a_submodule() {
  moved_by_main
  restart_ok
  expect_eq "$(checkout_of)" "$new" "the checkout after the restart"
  expect_nothing_left
  expect_clean
  expect_no_update_asked
}

test_restart_takes_main_s_move_of_a_submodule_after_aborting_a_sync() {
  moved_by_main
  sync_ok
  restart_ok
  expect_eq "$(checkout_of)" "$new" "the checkout after the restart"
  expect_nothing_left
  expect_clean
  expect_no_update_asked
}

test_restart_drops_a_submodule_move_the_attempt_committed() {
  real_submodule
  open_task
  old="$(checkout_of)"
  ours="$(source_commit two)"
  task_moves_it "$ours"
  restart_ok
  expect_eq "$(checkout_of)" "$old" "the checkout at main's commit"
  expect_nothing_left
  expect_clean
  expect_no_update_asked
}

test_restart_takes_main_s_commit_over_a_move_the_attempt_committed() {
  moved_apart
  restart_ok
  expect_eq "$(checkout_of)" "$theirs" "the checkout at main's commit"
  expect_nothing_left
  expect_clean
  expect_no_update_asked
}

test_restart_leaves_a_submodule_the_attempt_moved_without_committing() {
  local mine
  moved_by_main
  mine="$(source_commit mine)"
  git -C module fetch -q
  git -C module checkout -q "$mine"
  restart_ok
  expect_eq "$(checkout_of)" "$mine" "the checkout left there"
  expect_left module
  expect_no_update_asked
}

# submodule.recurse makes git's switch move a submodule's checkout by itself.
test_restart_leaves_an_uncommitted_submodule_move_with_submodule_recurse() {
  local mine
  moved_by_main
  mine="$(source_commit mine)"
  git -C module fetch -q
  git -C module checkout -q "$mine"
  git config submodule.recurse true
  restart_ok
  expect_eq "$(checkout_of)" "$mine" "the checkout left there"
  expect_left module
  expect_no_update_asked
}

test_restart_downloads_nothing_for_a_submodule_without_a_checkout() {
  real_submodule
  never_initialized
  open_task
  verified_commit "more"
  new="$(source_commit two)"
  on_main main_points "$new"
  restart_ok
  [[ ! -e module/.git && ! -e .git/modules/module && -z "$(ls -A module)" ]] || fail "something was cloned"
  expect_no_update_asked
}

test_restart_names_the_folder_of_a_submodule_main_removed() {
  submodule_task
  on_main main_removes
  restart_ok
  expect_left module
  [[ -f module/file.txt ]] || fail "the folder was emptied"
  expect_no_update_asked
}

# in_main_tree <command...>: runs the command on main in a worktree of its own,
# where `module` has no checkout, and commits the index it leaves.
in_main_tree() {
  git worktree add -q "$WORK/main-tree" main
  (cd "$WORK/main-tree" && "$@" && git commit -qm "chore(repo): move main")
  git worktree remove --force "$WORK/main-tree"
}

# expect_restart_keeps_it <path>: restart.sh refuses with the branch, the
# journal, the stash and the uncommitted work as they were, and restarts once
# the folder is empty.
expect_restart_keeps_it() {
  local head journal status=0
  work_in "$1"
  echo "uncommitted" >more-work.txt
  head="$(git rev-parse HEAD)"
  journal="$(cat .workflow/journal.md)"
  out="$(bash "$SCRIPTS/restart.sh" "why" 2>&1)" || status=$?
  expect_eq "$status" "1" "restart.sh's status: $out"
  expect_out "git submodule deinit -- $1"
  expect_work_kept "$1"
  expect_eq "$(git rev-parse HEAD)" "$head" "HEAD"
  expect_eq "$(cat .workflow/journal.md)" "$journal" "the journal"
  expect_eq "$(git stash list)" "" "no stash"
  [[ -f more-work.txt ]] || fail "the uncommitted work is gone"
  git submodule --quiet deinit --force -- "$1"
  restart_ok
}

test_restart_keeps_a_submodule_main_replaced_with_a_file() {
  submodule_task
  in_main_tree replace_submodule file
  expect_restart_keeps_it module
  expect_eq "$(cat module)" "main's"
}

test_restart_keeps_a_submodule_main_replaced_with_a_symlink() {
  submodule_task
  in_main_tree replace_submodule symlink
  expect_restart_keeps_it module
  [[ -L module ]] || fail "the symlink is not there"
}

test_restart_keeps_a_submodule_whose_parent_folder_main_replaced_with_a_file() {
  real_submodule
  git submodule --quiet add "$WORK/module-src" libs/module
  git commit -qm "chore(repo): a submodule in a folder"
  open_task
  verified_commit "more"
  in_main_tree replace_parent
  expect_restart_keeps_it libs/module
  expect_eq "$(cat libs)" "main's"
}

test_restart_keeps_a_submodule_main_replaced_with_a_folder() {
  submodule_task
  in_main_tree replace_submodule folder
  expect_restart_keeps_it module
  expect_eq "$(cat module/file.txt)" "main's"
}

test_restart_keeps_a_submodule_the_attempt_put_at_a_file_s_path() {
  real_submodule
  echo "main's" >vendored
  git add vendored && git commit -qm "chore(repo): a file"
  open_task
  git rm -q vendored
  git submodule --quiet add "$WORK/module-src" vendored
  verified_commit "vendored"
  expect_restart_keeps_it vendored
  expect_eq "$(cat vendored)" "main's"
}

# Staged, in no commit.
test_restart_keeps_a_submodule_the_attempt_only_staged_at_a_file_s_path() {
  local status=0
  real_submodule
  echo "main's" >vendored
  git add vendored && git commit -qm "chore(repo): a file"
  open_task
  git rm -q vendored
  git submodule --quiet add "$WORK/module-src" vendored
  work_in vendored
  out="$(bash "$SCRIPTS/restart.sh" "why" 2>&1)" || status=$?
  expect_eq "$status" "1" "restart.sh's status: $out"
  expect_out "git submodule deinit -- vendored"
  expect_work_kept vendored
}

# submodule_at <path>: a task that commits a submodule at the path, where main
# has something else; in two commits, since commit.sh refuses a submodule put
# at a folder's path in one.
submodule_at() {
  open_task
  git rm -rq "${1%%/*}"
  verified_commit "nothing at the path"
  git submodule --quiet add "$WORK/module-src" "$1"
  verified_commit "a submodule"
}

# expect_integrate_keeps_it <path>: integrate.sh refuses with main, the branch,
# the journal and the checkout, with any work in it, as they were, and integrates once the folder is
# empty.
expect_integrate_keeps_it() {
  local head before journal gitlink inside status=0
  echo "a note" >>.workflow/journal.md
  head="$(git rev-parse HEAD)"
  before="$(git rev-parse main)"
  journal="$(cat .workflow/journal.md)"
  gitlink="$(git rev-parse "HEAD:$1")"
  inside="$(git -C "$1" status --porcelain && cat "$1"/*.txt)"
  out="$(bash "$SCRIPTS/integrate.sh" 2>&1)" || status=$?
  expect_eq "$status" "1" "integrate.sh's status: $out"
  expect_out "git submodule deinit -- $1"
  [[ -e "$1/.git" ]] || fail "the checkout is gone: $out"
  expect_eq "$(git -C "$1" status --porcelain && cat "$1"/*.txt)" "$inside" "the work in it"
  expect_eq "$(git rev-parse HEAD)" "$head" "HEAD"
  expect_eq "$(git rev-parse main)" "$before" "main"
  expect_eq "$(cat .workflow/journal.md)" "$journal" "the journal"
  git submodule --quiet deinit --force -- "$1"
  bash "$SCRIPTS/integrate.sh" >/dev/null || fail "integrate.sh refused once the folder is empty"
  expect_eq "$(git branch --show-current)" main
  expect_eq "$(git rev-parse "HEAD:$1")" "$gitlink" "main has the submodule"
  git submodule --quiet update --init -- "$1"
  [[ -f "$1/file.txt" ]] || fail "the submodule did not come back"
}

test_integrate_keeps_a_submodule_the_task_put_at_a_file_s_path() {
  real_submodule
  echo "main's" >vendored
  git add vendored && git commit -qm "chore(repo): a file"
  submodule_at vendored
  work_in vendored
  expect_integrate_keeps_it vendored
}

test_integrate_keeps_a_submodule_the_task_put_at_a_symlink_s_path() {
  real_submodule
  ln -s README.md vendored
  git add vendored && git commit -qm "chore(repo): a symlink"
  submodule_at vendored
  work_in vendored
  expect_integrate_keeps_it vendored
}

test_integrate_keeps_a_submodule_without_local_work_too() {
  real_submodule
  echo "main's" >vendored
  git add vendored && git commit -qm "chore(repo): a file"
  submodule_at vendored
  expect_integrate_keeps_it vendored
}

test_integrate_keeps_a_submodule_the_task_put_at_a_folder_s_path() {
  real_submodule
  mkdir vendored && echo "main's" >vendored/file.txt
  git add vendored && git commit -qm "chore(repo): a folder"
  submodule_at vendored
  work_in vendored
  expect_integrate_keeps_it vendored
}

test_integrate_keeps_a_submodule_whose_parent_folder_is_a_file_on_main() {
  real_submodule
  echo "main's" >libs
  git add libs && git commit -qm "chore(repo): a file"
  submodule_at libs/module
  work_in libs/module
  expect_integrate_keeps_it libs/module
}

# Main has nothing at its path: the switch leaves the folder where it is.
test_integrate_takes_a_new_submodule_with_its_checkout() {
  real_submodule
  open_task
  git submodule --quiet add "$WORK/module-src" vendored
  verified_commit "a submodule"
  work_in vendored
  out="$(bash "$SCRIPTS/integrate.sh" 2>&1)" || fail "integrate.sh refused: $out"
  expect_work_kept vendored
}

# The sync took an earlier main; the refusal leaves it under way.
test_restart_keeps_a_replaced_submodule_and_the_sync_under_way() {
  local status=0
  submodule_task
  on_main main_writes main.txt "main line"
  sync_ok
  in_main_tree replace_submodule file
  work_in module
  out="$(bash "$SCRIPTS/restart.sh" "why" 2>&1)" || status=$?
  expect_eq "$status" "1" "restart.sh's status: $out"
  expect_work_kept module
  merging || fail "the sync was aborted: $out"
}

# main_put_a_submodule_at_a_file: the task's branch has the file `vendored`;
# main made it a submodule, and the sync that takes it in is under way, with
# the submodule initialized and worked in.
main_put_a_submodule_at_a_file() {
  real_submodule
  echo "ours" >vendored
  git add vendored && git commit -qm "chore(repo): a file"
  open_task
  verified_commit "more"
  in_main_tree main_makes_it_a_submodule "$(git -C module rev-parse HEAD)"
  sync_ok
  git submodule --quiet update --init -- vendored
  work_in vendored
}

main_makes_it_a_submodule() {
  git rm -q vendored
  main_adds "$1"
}

test_sync_abort_keeps_a_submodule_main_put_at_a_file_s_path() {
  local status=0
  main_put_a_submodule_at_a_file
  out="$(bash "$SCRIPTS/sync.sh" --abort 2>&1)" || status=$?
  expect_eq "$status" "1" "sync.sh --abort's status: $out"
  expect_out "git submodule deinit -- vendored" "--force"
  expect_work_kept vendored
  merging || fail "the sync was aborted: $out"
  git submodule --quiet deinit --force -- vendored
  bash "$SCRIPTS/sync.sh" --abort >/dev/null || fail "refused once the folder is empty"
  if merging; then fail "the sync is still under way"; fi
  expect_eq "$(cat vendored)" "ours"
}

test_restart_keeps_a_submodule_that_the_abort_of_a_sync_would_delete() {
  local status=0
  main_put_a_submodule_at_a_file
  out="$(bash "$SCRIPTS/restart.sh" "why" 2>&1)" || status=$?
  expect_eq "$status" "1" "restart.sh's status: $out"
  expect_out "git submodule deinit -- vendored"
  expect_work_kept vendored
  merging || fail "the sync was aborted: $out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" S
}

test_restart_names_the_folder_of_a_submodule_the_attempt_added() {
  submodule_task
  git submodule --quiet add "$WORK/module-src" vendored
  verified_commit "vendored"
  expect_eq "$(git ls-tree HEAD vendored | awk '{ print $2 }')" commit "the attempt's submodule"
  restart_ok
  expect_left vendored
  [[ -f vendored/file.txt ]] || fail "the folder was emptied"
  expect_no_update_asked
}

test_restart_ends_when_a_submodule_cannot_be_updated_and_logs_the_command() {
  moved_by_main unfetched
  mv "$WORK/module-src" "$WORK/module-gone"
  restart_ok
  expect_eq "$(checkout_of)" "$old"
  expect_update_asked "$new"
}

# In the C locale the path is quoted with its non-ASCII byte escaped and its
# spaces bare, so the command itself holds `run: `.
test_restart_logs_the_whole_command_for_a_path_that_holds_run() {
  local path='run: my módule' prefix='git submodule update --checkout --recursive -- ' line printed named
  real_submodule
  git mv module "$path"
  git commit -qm "chore(repo): rename the submodule's folder"
  open_task
  verified_commit "more"
  new="$(source_commit two)"
  on_main main_points "$new" "$path"
  mv "$WORK/module-src" "$WORK/module-gone"
  export LC_ALL=C
  restart_ok
  line="$(grep -F -m 1 -- "$prefix" <<<"$out")" || fail "no command: $out"
  printed="${line#*"$prefix"}"
  [[ "$printed" == *"run: "* ]] || fail "the command holds no bare 'run: ': $printed"
  eval "named=$printed"
  expect_eq "$named" "$path" "the path the printed command names"
  [[ "$(journal_log)" == *"before the next commit, run $prefix$printed"* ]] ||
    fail "the whole command is not logged: $(journal_log)"
}

# main_moves_again <commit>: main moves the submodule while a merge is under way
# here, from a worktree of its own.
main_moves_again() {
  git worktree add -q "$WORK/main-tree" main
  (cd "$WORK/main-tree" && main_points "$1" && git commit -qm "chore(repo): move main again")
  git worktree remove --force "$WORK/main-tree"
}

# The local change is in the way of the abort's update, back to the attempt's
# commit, and of the restart's, to main's.
test_restart_ends_when_the_abort_cannot_bring_a_submodule_back() {
  local third
  moved_by_main
  sync_ok
  third="$(source_commit three)"
  git -C module fetch -q
  main_moves_again "$third"
  echo "local" >module/file.txt
  restart_ok
  expect_eq "$(checkout_of)" "$new" "the checkout left there"
  expect_eq "$(cat module/file.txt)" "local" "the local change"
  expect_update_asked "$third"
  [[ "$out" != *"${old:0:7}"* ]] || fail "the attempt's commit printed: $out"
  [[ "$(journal_log)" != *"${old:0:7}"* ]] || fail "the attempt's commit logged: $(journal_log)"
}

test_restart_passes_on_no_command_of_an_abort_when_the_checkout_is_at_main_s() {
  moved_by_main
  sync_ok
  echo "local" >module/file.txt
  restart_ok
  expect_eq "$(checkout_of)" "$new" "the checkout at main's commit"
  expect_eq "$(cat module/file.txt)" "local" "the local change"
  [[ "$out" != *"${old:0:7}"* ]] || fail "the attempt's commit printed: $out"
  [[ "$(journal_log)" != *"${old:0:7}"* ]] || fail "the attempt's commit logged: $(journal_log)"
  expect_no_update_asked
}

# git refuses to undo a merge over an unstaged change to a file it brought.
test_restart_stops_on_a_sync_it_cannot_undo() {
  local head
  open_task
  verified_commit "more"
  move_main other.txt theirs
  bash "$SCRIPTS/sync.sh" >/dev/null
  echo "edited" >other.txt
  head="$(git rev-parse HEAD)"
  if out="$(bash "$SCRIPTS/restart.sh" "why" 2>&1)"; then fail "restart.sh went on: $out"; fi
  merging || fail "the merge is gone: $out"
  expect_eq "$(git rev-parse HEAD)" "$head" "HEAD"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" S "$out"
  expect_eq "$(cat other.txt)" edited
}

guard() {
  printf '{"tool_input":{"command":%s}}' "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1")" |
    CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/guard.sh"
}

test_guard_denies_commit_and_merge_only_inside_a_task() {
  expect_eq "$(guard 'git commit -m x')" "" "no journal: silent"
  open_task
  guard 'git commit -m x' | grep -q '"deny"' || fail "commit not denied"
  guard 'cd x && git merge --no-ff y' | grep -q '"deny"' || fail "merge not denied"
  expect_eq "$(guard 'git merge-base --is-ancestor a b')" "" "merge-base allowed"
  expect_eq "$(guard "bash $SCRIPTS/commit.sh msg")" "" "commit.sh allowed"
}

test_guard_denies_a_commit_or_merge_wherever_it_is_a_command() {
  open_task
  local command
  # shellcheck disable=SC2016
  for command in \
    'git  commit' '/usr/bin/git commit -m x' 'git "commit" -m x' \
    'git -C /x commit' 'git -c user.name=x commit -m x' 'git -C /x -c a=b --no-pager merge y' \
    'git --git-dir /x/.git commit' 'X=1 Y="a b" git commit' 'env X=1 git commit' 'command git commit' \
    'a;git commit' 'a && git commit' 'a || git merge y' 'a | git commit -F -' 'a & git commit' \
    '(git commit)' '{ git commit; }' 'if a; then git commit; fi' '! git merge y' \
    $'cd x\ngit commit -m x' $'git \\\n  commit' $'# don\'t\ngit commit' \
    'x=$(git commit)' 'echo "$(git commit)"' 'echo `git merge y`' 'echo $((1 << 2)); git commit' \
    'bash -c "git commit -m x"' "sh -ec 'cd x && git merge y'" 'eval "git commit"' \
    '2>/dev/null git commit' 'a >f 2>&1 && git commit' \
    "bash -euo pipefail -c 'git commit -m x'" "bash -o pipefail -c 'git commit'" "bash -ceuo pipefail 'git commit'" \
    "bash --rcfile x +O extglob -c 'git commit'" $'bash -euo pipefail <<\'EOF\'\ngit commit\nEOF' "bash <<<'git commit'" \
    'env -i git commit' 'env -u X git commit' 'time -p git commit' 'command -p git commit' \
    $'echo $\'it\\\'s\'; git commit' $'bash -c $\'cd x\\ngit commit\'' $'bash -c "git \\\n commit"' \
    $'bash <<EOF\ngit commit\nEOF' $'bash -s <<\'EOF\'\ncd x\ngit commit\nEOF' $'cat <<EOF | sh\ngit commit\nEOF' \
    $'cat >f <<EOF\ntext\nEOF\ngit commit' $'cat >f <<-\'E F\'\n\ttext\n\tE F\ngit commit' \
    $'cat <<A <<B && git commit\na\nA\nb\nB' $'cat <<<EOF\ngit commit' $'git commit -F - <<EOF\ntext\nEOF'; do
    guard "$command" | grep -q '"deny"' || fail "not denied: $command"
  done
}

test_guard_allows_a_command_that_only_mentions_a_commit_or_merge() {
  open_task
  local command
  for command in \
    "grep -n 'git commit' README.md" "echo 'use git merge'" 'echo "a; git commit"' 'echo git commit' \
    'git log --grep "git commit"' 'git log merge' 'git commit-tree x' 'git mergetool' 'git show commit' \
    $'echo $\'don\\\'t\' \'x; git commit\'' "bash -euo pipefail x.sh 'git commit'" "cat <<<'git commit'" \
    'ls # git commit' $'echo "a\ngit commit"' 'echo a\;git commit' \
    $'cat >f <<EOF\ngit commit -m x\nEOF' $'cat >f <<\'EOF\'\nit\'s\ngit merge y\nEOF\nls' \
    $'python3 - <<EOF\ngit commit\nEOF' $'bash x.sh <<EOF\ngit commit\nEOF' $'bash y.sh\ncat <<EOF\ngit commit\nEOF'; do
    expect_eq "$(guard "$command")" "" "allowed: $command"
  done
}

test_guard_denies_a_commit_in_an_input_past_one_variable_s_limit() {
  open_task
  python3 -c '
import json
command = "git commit -F - <<EOF\n" + "a" * 300000 + "\nEOF"
print(json.dumps({"tool_name": "Bash", "tool_input": {"command": command}}))' >"$WORK/large.json"
  CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/guard.sh" <"$WORK/large.json" | grep -q '"deny"' || fail "commit not denied"
}

# The read guard: step-test-author's reads of the source its chunk changes.
# rg_project [<chunk 2's line>]: an L task at phase l/chunk-2/test, its
# config's rules `CLAUDE.md, docs/adr/` and tests_glob the default, its
# spec's chunk 1 naming src/b.py and chunk 2 the line given, by default
# RG_CHUNK2; every file committed but src/new.py, which HEAD lacks.
# shellcheck disable=SC2016 # backticks of the spec's text
RG_CHUNK2='- [ ] 2. Read (test-first): `src/a.py:10-12`, `tests/test_a.py`, `tests/helpers.py`, `docs/adr/0009-x.md`, `README.md`, `src/new.py`; cases: 1, 2'

rg_project() {
  set_config rules 'CLAUDE.md, docs/adr/'
  git add -A && git commit -qm "chore(repo): rules"
  open_l_task
  mkdir -p src/pkg tests docs/adr
  printf 'def a():\n    return 1\n' >src/a.py
  printf 'def b():\n    return 2\n' >src/b.py
  printf 'def m():\n    return 3\n' >src/pkg/m.py
  printf 'from src.a import a\n\ndef test_a():\n    assert a() == 1\n' >tests/test_a.py
  printf 'def helper():\n    return 0\n' >tests/helpers.py
  printf '# 0009: x\n' >docs/adr/0009-x.md
  git add -A && git commit -qm "feat(greet): the source"
  # shellcheck disable=SC2016 # backticks of the spec's text
  write_spec approved '- [x] 1. B (test-first): `src/b.py`; cases: 4' "${1:-$RG_CHUNK2}"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-2/test
}

# read_input <file_path> [<agent_type>, `-` for none] [<more keys, JSON>]:
# a Read's hook input as Claude Code sends it, by the test-author by default.
read_input() {
  python3 -c '
import json, sys
d = {"session_id": "session-2", "transcript_path": "/x/session-2.jsonl", "hook_event_name": "PreToolUse",
     "tool_name": "Read", "tool_input": {"file_path": sys.argv[1]}, "tool_use_id": "toolu_1"}
if sys.argv[2] != "-":
    d["agent_id"] = "a36447fb226b337f5"
    d["agent_type"] = sys.argv[2]
d.update(json.loads(sys.argv[3]) if sys.argv[3] else {})
print(json.dumps(d, separators=(",", ":")))' "$1" "${2:-overload:step-test-author}" "${3:-}"
}

rg_guard() {
  CLAUDE_PROJECT_DIR="${RG_ROOT:-$REPO}" bash "$SCRIPTS/guard.sh"
}

# rg_deny_reason <hook output>: prints the reason of a PreToolUse deny, and
# fails on any other output.
rg_deny_reason() {
  python3 -c '
import json, sys
try:
    d = json.loads(sys.argv[1])["hookSpecificOutput"]
except Exception:
    sys.exit(1)
if d.get("hookEventName") != "PreToolUse" or d.get("permissionDecision") != "deny":
    sys.exit(1)
print(d.get("permissionDecisionReason", ""))' "$1"
}

# read_denied <read_input's arguments>: the guard denies the Read, exit 0;
# its reason in RG_REASON.
read_denied() {
  local input out
  input="$(read_input "$@")"
  out="$(rg_guard <<<"$input")" || fail "the guard failed on a Read of $1: $out"
  RG_REASON="$(rg_deny_reason "$out")" || fail "a Read of $1 not denied: '$out'"
}

# read_allowed <read_input's arguments> [<label>]: the guard prints nothing,
# exit 0.
read_allowed() {
  local input out
  input="$(read_input "$@")"
  out="$(rg_guard <<<"$input" 2>&1)" || fail "the guard failed on a Read of $1: $out"
  expect_eq "$out" "" "a Read of $1${4:+, $4}"
}

test_read_guard_denies_the_test_author_s_read_of_its_chunk_s_source() {
  rg_project
  read_denied "$REPO/src/a.py"
  [[ "$RG_REASON" == *"src/a.py"* ]] || fail "the reason names no path: $RG_REASON"
  [[ "$RG_REASON" == *"cat >>"* ]] || fail "the reason does not say to append: $RG_REASON"
  read_denied src/a.py
  read_denied ./src/a.py
  read_denied src/../src/a.py
  (cd "$WORK" && read_denied src/a.py)
}

test_read_guard_denies_under_a_root_inside_a_tests_folder() {
  rg_project
  mkdir -p "$WORK/tests"
  cp -a "$REPO" "$WORK/tests/proj"
  RG_ROOT="$WORK/tests/proj"
  read_denied src/a.py
  read_denied "$WORK/tests/proj/src/a.py"
  read_denied ./src/a.py
  read_allowed "$WORK/tests/proj/tests/test_a.py"
}

test_read_guard_allows_the_tests_helpers_rules_docs_and_other_chunks() {
  rg_project
  read_denied "$REPO/src/a.py"
  read_allowed "$REPO/tests/test_a.py"
  read_allowed "$REPO/tests/helpers.py"
  read_allowed "$REPO/docs/adr/0009-x.md"
  read_allowed "$REPO/README.md"
  read_allowed tests/test_a.py
  read_allowed "$REPO/src/b.py" "" "" "chunk 1 only"
}

test_read_guard_allows_every_other_caller() {
  rg_project
  read_denied "$REPO/src/a.py"
  read_allowed "$REPO/src/a.py" -
  read_allowed "$REPO/src/a.py" overload:step-implementer
  read_allowed "$REPO/src/a.py" - '{"transcript_path":"/x/overload:step-test-author.jsonl"}'
}

test_read_guard_acts_only_in_a_chunk_s_phases_inside_a_task() {
  rg_project
  read_denied "$REPO/src/a.py"
  bash "$SCRIPTS/journal.sh" set phase l/spec
  read_allowed "$REPO/src/a.py"
  bash "$SCRIPTS/journal.sh" set phase close/check
  read_allowed "$REPO/src/a.py"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-2/test
  read_denied "$REPO/src/a.py"
  rm .workflow/journal.md
  read_allowed "$REPO/src/a.py"
}

test_read_guard_protects_a_file_the_chunk_creates_from_the_implement_step() {
  rg_project
  printf 'def new():\n    raise NotImplementedError\n' >src/new.py
  bash "$SCRIPTS/journal.sh" set phase l/chunk-2/red
  read_allowed "$REPO/src/new.py"
  read_denied "$REPO/src/a.py"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-2/implement
  read_denied "$REPO/src/new.py"
  bash "$SCRIPTS/journal.sh" set phase l/chunk-2/review
  read_denied "$REPO/src/new.py"
}

test_read_guard_fails_open() {
  rg_project
  read_denied "$REPO/src/a.py"
  # shellcheck disable=SC2016 # backticks of the spec's text
  local one='- [x] 1. B (test-first): `src/b.py`; cases: 4'
  write_spec approved "$one"
  read_allowed "$REPO/src/a.py" "" "" "no chunk 2"
  # shellcheck disable=SC2016
  write_spec approved "$one" '- [ ] 2. Read (test-first): `src/a.py`; cases: 1' '- [ ] 2. Again (test-first): `src/a.py`; cases: 2'
  read_allowed "$REPO/src/a.py" "" "" "chunk 2 twice"
  # shellcheck disable=SC2016
  write_spec approved "$one" '- [ ] 2. Read: `src/a.py`; cases: 1'
  read_allowed "$REPO/src/a.py" "" "" "a chunk line without a type"
  write_spec approved "$one" '- [ ] 2. Read (test-first): the reader; cases: 1'
  read_allowed "$REPO/src/a.py" "" "" "a files part with no path"
  write_spec approved "$one" "$RG_CHUNK2"
  read_denied "$REPO/src/a.py"
  printf '{"session_id":"session-2","agent_type":"overload:step-test-author","tool_name":"Read","tool_input":{"file_path":"%s"' "$REPO/src/a.py" >"$WORK/bad.json"
  out="$(rg_guard <"$WORK/bad.json" 2>&1)" || fail "the guard failed on an input that is not JSON: $out"
  expect_eq "$out" "" "an input that is not JSON"
  rm .workflow/specs/s.md
  read_allowed "$REPO/src/a.py" "" "" "the spec missing"
  write_spec approved "$one" "$RG_CHUNK2"
  read_denied "$REPO/src/a.py"
  sed -i.bak '/^spec:/d' .workflow/journal.md && rm .workflow/journal.md.bak
  ! grep -q '^spec:' .workflow/journal.md || fail "the journal still names a spec"
  read_allowed "$REPO/src/a.py" "" "" "a journal without spec"
}

test_read_guard_telemetry_records_a_refused_read_as_a_guard_deny() {
  t_on
  rg_project
  read_allowed "$REPO/tests/test_a.py"
  read_denied "$REPO/src/a.py"
  expect_eq "$(t_field guard_deny task_id session-2 | wc -l | tr -d ' ')" 1 "guard_deny events"
  [[ "$(t_field guard_deny task_id session-2)" =~ ^[0-9a-f-]{36}$ ]] || fail "task_id: $(t_field guard_deny task_id session-2)"
}

test_read_guard_allows_a_path_outside_the_root() {
  rg_project
  mkdir -p "$WORK/x/src"
  cp src/a.py "$WORK/x/src/a.py"
  read_denied "$REPO/src/a.py"
  read_allowed /tmp/x/src/a.py
  read_allowed "$WORK/x/src/a.py"
}

test_read_guard_reads_a_chunk_s_bare_paths() {
  rg_project '- [ ] 2. Read (test-first): src/a.py, tests/test_a.py; cases: 1'
  read_denied "$REPO/src/a.py"
  read_allowed "$REPO/tests/test_a.py"
}

test_read_guard_protects_the_files_under_a_chunk_s_directory() {
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/pkg`; cases: 1'
  read_denied "$REPO/src/pkg/m.py"
  read_denied src/pkg/m.py
  read_allowed "$REPO/src/a.py"
  printf 'def new():\n    raise NotImplementedError\n' >src/pkg/new.py
  bash "$SCRIPTS/journal.sh" set phase l/chunk-2/red
  read_allowed "$REPO/src/pkg/new.py"
  read_denied "$REPO/src/pkg/m.py"
}

test_read_guard_allows_each_exclusion_alone() {
  set_config integrate_tests_glob 'e2e/**'
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/a.py`, `docs/adr/x.json`, `.workflow/notes.txt`, `src/a_test.py`, `e2e/flow.py`; cases: 22'
  mkdir -p e2e
  echo '{}' >docs/adr/x.json
  echo notes >.workflow/notes.txt
  printf 'def test_x():\n    assert True\n' >src/a_test.py
  printf 'def test_flow():\n    assert True\n' >e2e/flow.py
  git add -A && git commit -qm "test(greet): more files"
  read_denied "$REPO/src/a.py"
  read_allowed "$REPO/docs/adr/x.json" "" "" "under a rules entry"
  read_allowed "$REPO/.workflow/notes.txt" "" "" "under .workflow"
  read_allowed "$REPO/src/a_test.py" "" "" "tests_glob"
  read_allowed "$REPO/e2e/flow.py" "" "" "integrate_tests_glob"
}

# git quotes a path with a non-ASCII byte in a listing without -z.
test_read_guard_protects_a_committed_path_that_git_quotes() {
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/café.py`; cases: 1'
  printf 'def cafe():\n    return 4\n' >src/café.py
  git add -A && git commit -qm "feat(greet): a quoted path"
  read_denied "$REPO/src/café.py"
  read_denied src/café.py
}

test_read_guard_matches_a_bracket_class_of_tests_glob_as_git_does() {
  set_config tests_glob '**/check_[a-z]*.py'
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/check_a.py`, `src/check_m.py`, `src/check_9.py`; cases: 22'
  printf 'def test_a():\n    assert True\n' >src/check_a.py
  printf 'def test_m():\n    assert True\n' >src/check_m.py
  printf 'def check_9():\n    return 9\n' >src/check_9.py
  git add -A && git commit -qm "test(greet): bracketed names"
  read_allowed "$REPO/src/check_a.py" "" "" "matched by [a-z]"
  read_allowed "$REPO/src/check_m.py" "" "" "inside the range [a-z]"
  read_denied "$REPO/src/check_9.py"
}

# git's glob: a reversed range, `[z-a]`, stands for its first endpoint alone.
test_read_guard_reads_a_reversed_range_of_tests_glob_as_git_does() {
  set_config tests_glob '**/check_[z-a]*.py'
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/check_z.py`, `src/check_m.py`; cases: 22'
  printf 'def test_z():\n    assert True\n' >src/check_z.py
  printf 'def check_m():\n    return 1\n' >src/check_m.py
  git add -A && git commit -qm "test(greet): a reversed range"
  read_allowed "$REPO/src/check_z.py" "" "" "matched by [z-a], its first endpoint"
  read_denied "$REPO/src/check_m.py"
}

# git's glob: a bracket class, negated included, never matches a `/`.
test_read_guard_s_bracket_class_never_matches_a_slash() {
  set_config tests_glob 'src/check[!_]a.py'
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/check/a.py`; cases: 22'
  mkdir -p src/check
  printf 'def a():\n    return 1\n' >src/check/a.py
  git add -A && git commit -qm "feat(greet): a nested source"
  read_denied "$REPO/src/check/a.py"
}

test_read_guard_matches_a_named_class_of_tests_glob_as_git_does() {
  set_config tests_glob '**/check_[[:alpha:]]*.py'
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/check_a.py`, `src/check_b.py`, `src/check_9.py`; cases: 22'
  printf 'def test_a():\n    assert True\n' >src/check_a.py
  printf 'def test_b():\n    assert True\n' >src/check_b.py
  printf 'def check_9():\n    return 9\n' >src/check_9.py
  git add -A && git commit -qm "test(greet): named classes"
  read_allowed "$REPO/src/check_a.py" "" "" "matched by [[:alpha:]]"
  read_allowed "$REPO/src/check_b.py" "" "" "matched by [[:alpha:]], b not in the word alpha"
  read_denied "$REPO/src/check_9.py"
}

# git's glob: a backslash escapes a class's character, `]` included, and
# stands for that character alone; a class name git does not know, `word`
# included, makes its glob match nothing.
test_read_guard_matches_a_class_s_escapes_and_names_as_git_does() {
  set_config tests_glob '**/check_[\]]*.py, **/check_[\!]*.py, **/check_[[:foo:]]*.py, **/check_[[:word:]]*.py'
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/check_]a.py`, `src/check_!a.py`, `src/check_\a.py`, `src/check_:a.py`, `src/check_wa.py`; cases: 22'
  local f
  for f in ']' '!' "\\" ':' w; do
    printf 'def check():\n    return 1\n' >"src/check_${f}a.py"
  done
  git add -A && git commit -qm "test(greet): escaped and named classes"
  read_allowed "$REPO/src/check_]a.py" "" "" "matched by [\]]"
  read_allowed "$REPO/src/check_!a.py" "" "" "matched by [\!]"
  read_denied "$REPO/src/check_\a.py"
  read_denied "$REPO/src/check_:a.py"
  read_denied "$REPO/src/check_wa.py"
}

# A class that does not compile makes its own glob match nothing, and the
# guard still refuses.
test_read_guard_s_glob_with_a_bad_class_matches_nothing() {
  set_config tests_glob '**/check_[[:foo:]]*.py, **/test_*.py'
  rg_project
  read_denied "$REPO/src/a.py"
}

test_read_guard_starts_no_python_on_a_read_not_by_the_test_author() {
  rg_project
  mkdir -p "$WORK/fake"
  printf '#!/usr/bin/env bash\ntouch %q\n' "$WORK/python-started" >"$WORK/fake/python3"
  chmod +x "$WORK/fake/python3"
  local input out
  input="$(read_input "$REPO/src/a.py" -)"
  out="$(PATH="$WORK/fake:$PATH" rg_guard <<<"$input" 2>&1)" || fail "the guard failed: $out"
  expect_eq "$out" "" "the main agent's Read"
  [[ ! -e "$WORK/python-started" ]] || fail "a Python started on the main agent's Read"
  input="$(read_input "$REPO/src/a.py")"
  PATH="$WORK/fake:$PATH" rg_guard <<<"$input" >/dev/null 2>&1 || true
  [[ -e "$WORK/python-started" ]] || fail "no Python started on the test-author's Read: the fake is not on the PATH"
}

# call_input <tool_name> <tool_input, JSON> [<agent_type>, `-` for none]
# [<more keys, JSON>]: a tool call's hook input, by the test-author by default.
call_input() {
  python3 -c '
import json, sys
d = {"session_id": "session-2", "transcript_path": "/x/session-2.jsonl", "hook_event_name": "PreToolUse",
     "tool_name": sys.argv[1], "tool_input": json.loads(sys.argv[2]), "tool_use_id": "toolu_1"}
if sys.argv[3] != "-":
    d["agent_id"] = "a36447fb226b337f5"
    d["agent_type"] = sys.argv[3]
d.update(json.loads(sys.argv[4]) if sys.argv[4] else {})
print(json.dumps(d, separators=(",", ":")))' "$1" "$2" "${3:-overload:step-test-author}" "${4:-}"
}

# cmd_json <command>: a Bash call's tool_input.
cmd_json() {
  python3 -c 'import json, sys; print(json.dumps({"command": sys.argv[1]}))' "$1"
}

# call_denied <call_input's arguments>: the guard denies the call, exit 0;
# its reason in RG_REASON.
call_denied() {
  local input out
  input="$(call_input "$@")"
  out="$(rg_guard <<<"$input")" || fail "the guard failed on $1 $2: $out"
  RG_REASON="$(rg_deny_reason "$out")" || fail "$1 $2 not denied: '$out'"
}

# call_allowed <call_input's arguments>: the guard prints nothing, exit 0.
call_allowed() {
  local input out
  input="$(call_input "$@")"
  out="$(rg_guard <<<"$input" 2>&1)" || fail "the guard failed on $1 $2: $out"
  expect_eq "$out" "" "$1 $2${3:+ by $3}"
}

test_read_guard_denies_a_grep_of_a_protected_file_in_any_mode() {
  rg_project
  call_denied Grep '{"pattern":"def","path":"src/a.py","output_mode":"files_with_matches"}'
  call_denied Grep '{"pattern":"def","path":"src/a.py","output_mode":"count"}'
  call_denied Grep '{"pattern":"def","path":"src/a.py","output_mode":"content"}'
  call_allowed Grep '{"pattern":"def","path":"tests/test_a.py","output_mode":"content"}'
  call_allowed Grep '{"pattern":"def","path":"src/a.py","output_mode":"content"}' -
  call_allowed Grep '{"pattern":"def","path":"src/a.py","output_mode":"content"}' overload:step-implementer
}

test_read_guard_denies_a_content_grep_of_a_directory_holding_a_protected_file() {
  rg_project
  call_denied Grep '{"pattern":"def","path":"src","output_mode":"content"}'
  [[ "$RG_REASON" == *"path"* || "$RG_REASON" == *"glob"* ]] || fail "the reason names neither path nor glob: $RG_REASON"
  call_denied Grep "{\"pattern\":\"def\",\"path\":\"$REPO/src\",\"output_mode\":\"content\"}"
  call_allowed Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"*.md"}'
  call_denied Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"a.py"}'
  call_denied Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"*.{md,py}"}'
  call_allowed Grep '{"pattern":"def","path":"src","output_mode":"files_with_matches"}'
  call_allowed Grep '{"pattern":"def","path":"src","output_mode":"count"}'
}

test_read_guard_takes_the_root_for_a_grep_without_a_path() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content"}'
  call_allowed Grep '{"pattern":"def","path":"tests","output_mode":"content"}'
  call_allowed Grep '{"pattern":"def","output_mode":"files_with_matches"}'
}

test_read_guard_denies_a_content_grep_of_a_folder_above_the_root() {
  rg_project
  local parent
  parent="$(dirname "$REPO")"
  mkdir -p "$parent/elsewhere"
  call_denied Grep '{"pattern":"def","path":"..","output_mode":"content"}'
  call_denied Grep "{\"pattern\":\"def\",\"path\":\"$parent\",\"output_mode\":\"content\"}"
  call_denied Grep '{"pattern":"def","path":"/","output_mode":"content"}'
  call_denied Grep '{"pattern":"def","path":"..","output_mode":"content","glob":"*.py"}'
  call_allowed Grep '{"pattern":"def","path":"..","output_mode":"content","glob":"*.md"}'
  call_allowed Grep '{"pattern":"def","path":"..","output_mode":"files_with_matches"}'
  call_allowed Grep '{"pattern":"def","path":"..","output_mode":"count"}'
  call_allowed Grep '{"pattern":"def","path":"../elsewhere","output_mode":"content"}'
}

test_read_guard_matches_a_grep_glob_on_a_protected_path_s_name_or_path_below() {
  rg_project
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"*.md"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"a.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"src/*.py"}'
}

test_read_guard_reads_a_negated_grep_glob_as_ripgrep_does() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!*.md"}'
  call_denied Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"!*.md"}'
  call_allowed Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"!*.py"}'
}

test_read_guard_expands_every_brace_group_of_a_grep_glob() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"{src,lib}/*.{py,md}"}'
}

# Claude Code's Grep splits `glob` on whitespace and on the commas outside
# braces, each part a --glob of ripgrep, the last that matches deciding
# (docs/probes/2026-12-30-grep-glob.md).
test_read_guard_splits_a_grep_glob_of_several_patterns() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"*.py,*.md"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"*.md *.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"*.{py,md},*.txt"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!*.md,!*.txt"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"*.md,*.txt"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"*.md,!*.txt"}'
}

test_read_guard_lets_the_last_matching_pattern_of_a_grep_glob_decide() {
  rg_project
  call_denied Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"!a.py *.py"}'
  call_denied Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"*.md !a.py *.py"}'
  call_allowed Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"*.py !a.py"}'
}

test_read_guard_matches_a_grep_glob_with_a_slash_on_the_path_only() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!/a.py"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"/a.py"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"!src/a.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"**/a.py"}'
}

test_read_guard_skips_what_is_under_a_folder_a_grep_glob_excludes() {
  rg_project
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"*.py !src/"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"!src,*.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!src/ src/ *.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"*.py !a.py/"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!tests/"}'
}

test_read_guard_takes_a_grep_glob_starting_with_a_hash_as_a_comment() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"#a.py"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"#a.py *.md"}'
}

# A chunk naming src/pkg/m.py, a source one folder further down.
# shellcheck disable=SC2016 # backticks of the spec's text
RG_DEEP='- [ ] 2. Read (test-first): `src/pkg/m.py`; cases: 1'

test_read_guard_reads_a_backslash_of_a_grep_glob_as_an_escape() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"*\\.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"src/a\\.py"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"!\\a.py"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"*\\.md"}'
}

# ripgrep: two stars that are not a whole part of the path stop at a slash.
test_read_guard_s_double_star_in_a_name_of_a_grep_glob_stops_at_a_slash() {
  rg_project "$RG_DEEP"
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!src/**.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!s**/m.py"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"src/**.py"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"!src/**"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"src/**/m.py"}'
  # Within braces, the end of an alternative ends the part too, its start does not.
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"{src/**,lib/**}.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!{**,x}/m.py"}'
}

test_read_guard_drops_an_empty_alternative_of_a_grep_glob() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!{b,}*.py"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"{,}a.py"}'
}

# Claude Code 2.1.332 leaves a word with braces whole, 2.1.358 splits it: a
# glob that prints the source with either is refused.
test_read_guard_refuses_a_grep_glob_that_either_split_of_braces_lets_in() {
  rg_project
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"!*.{py,md},*.txt"}'
  call_denied Grep '{"pattern":"def","output_mode":"content","glob":"*.{py,md},*.txt"}'
  call_allowed Grep '{"pattern":"def","output_mode":"content","glob":"*.{txt,md},*.rst"}'
}

# git's glob: `**` in a name stops at a slash, at the glob's end apart; a
# backslash escapes.
test_read_guard_reads_a_double_star_and_a_backslash_of_tests_glob_as_git_does() {
  set_config tests_glob 'src/**.py, lib/a\.py, e2e**'
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/a.py`, `src/pkg/m.py`, `lib/a.py`, `e2e/unit/t.py`; cases: 22'
  mkdir -p lib e2e/unit
  printf 'def t():\n    return 1\n' >e2e/unit/t.py
  printf 'def a():\n    return 1\n' >lib/a.py
  git add -A && git commit -qm "test(greet): lib"
  read_allowed "$REPO/src/a.py" "" "" "matched by src/**.py"
  read_allowed "$REPO/lib/a.py" "" "" 'matched by lib/a\.py'
  read_allowed "$REPO/e2e/unit/t.py" "" "" "matched by e2e**"
  read_denied "$REPO/src/pkg/m.py"
}

# ripgrep runs from the folder searched, so a glob with a slash starts there.
test_read_guard_anchors_a_grep_glob_to_the_folder_searched() {
  rg_project
  call_allowed Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"src/*.py"}'
  call_denied Grep '{"pattern":"def","path":"src","output_mode":"content","glob":"/a.py"}'
  call_allowed Grep '{"pattern":"def","path":"..","output_mode":"content","glob":"src/*.py"}'
  call_denied Grep "{\"pattern\":\"def\",\"path\":\"..\",\"output_mode\":\"content\",\"glob\":\"$(basename "$REPO")/src/*.py\"}"
}

test_read_guard_denies_a_bash_command_naming_a_protected_path() {
  rg_project
  local cmd
  for cmd in 'cat src/a.py' 'sed -n 1,5p ./src/a.py' "grep -n def $REPO/src/a.py" 'cat "src/a.py"' 'cat src/a.py | head'; do
    call_denied Bash "$(cmd_json "$cmd")"
  done
  [[ "$RG_REASON" == *"src/a.py"* ]] || fail "the reason names no path: $RG_REASON"
  [[ "$RG_REASON" == *"cat >>"* ]] || fail "the reason does not say to append: $RG_REASON"
  call_allowed Bash "$(cmd_json 'cat src/a.py')" -
  call_allowed Bash "$(cmd_json 'cat src/a.py')" overload:step-implementer
  call_allowed Bash "$(cmd_json 'cat tests/test_a.py')"
}

test_read_guard_denies_a_bash_command_naming_a_protected_path_between_its_delimiters() {
  rg_project
  local cmd
  for cmd in 'python3 - <src/a.py' 'x --file=src/a.py' 'cat src/a.py;' './src/a.py' \
    '(cat src/a.py)' 'cat src/a.py&& ls' 'cat src/a.py|head'; do
    call_denied Bash "$(cmd_json "$cmd")"
  done
}

test_read_guard_denies_a_bash_command_naming_a_file_under_a_chunk_s_directory() {
  # shellcheck disable=SC2016 # backticks of the spec's text
  rg_project '- [ ] 2. Read (test-first): `src/pkg`; cases: 12'
  call_denied Bash "$(cmd_json 'cat src/pkg/m.py')"
  call_allowed Bash "$(cmd_json 'cat src/a.py')"
}

test_read_guard_allows_an_append_to_a_protected_path() {
  rg_project
  local body=$'def new():\n    raise NotImplementedError\nEOF'
  call_denied Bash "$(cmd_json 'cat src/a.py')"
  call_allowed Bash "$(cmd_json "cat >> src/a.py <<'EOF'"$'\n'"$body")"
  call_allowed Bash "$(cmd_json "cat <<'EOF' >>src/a.py"$'\n'"$body")"
  call_allowed Bash "$(cmd_json 'cat >> "src/a.py"')"
  call_denied Bash "$(cmd_json 'cat src/a.py >> out.txt')"
}

test_read_guard_allows_a_bash_command_naming_no_protected_path() {
  rg_project
  mkdir -p "$WORK/x/src"
  cp src/a.py "$WORK/x/src/a.py"
  call_denied Bash "$(cmd_json 'cat src/a.py')"
  call_allowed Bash "$(cmd_json 'python3 -m pytest tests/test_a.py')"
  call_allowed Bash "$(cmd_json 'cat /tmp/x/src/a.py')"
  call_allowed Bash "$(cmd_json "cat $WORK/x/src/a.py")"
  call_allowed Bash "$(cmd_json 'cat src/a.pyc')"
}

test_read_guard_keeps_refusing_a_commit_typed_directly() {
  rg_project
  local reason
  call_denied Bash "$(cmd_json 'git commit -m x')" -
  reason="$RG_REASON"
  [[ -n "$reason" ]] || fail "the commit's refusal has no reason"
  call_denied Bash "$(cmd_json 'git commit -m x')"
  expect_eq "$RG_REASON" "$reason" "the test-author's commit refused with the existing reason"
  call_denied Bash "$(cmd_json 'git commit -m x')" overload:step-implementer
  expect_eq "$RG_REASON" "$reason" "the implementer's commit refused with the existing reason"
}

test_read_guard_records_the_effort_only_from_the_main_agent_s_bash_calls() {
  t_on
  rg_project
  call_allowed Bash "$(cmd_json ls)" - '{"effort":"high"}'
  expect_eq "$(t_field effort level session-2)" high "the session's effort"
  call_allowed Bash "$(cmd_json ls)" overload:step-test-author '{"effort":"max"}'
  call_allowed Bash "$(cmd_json ls)" overload:step-implementer '{"effort":{"level":"medium"}}'
  read_allowed "$REPO/tests/test_a.py" overload:step-test-author '{"effort":"max"}'
  read_denied "$REPO/src/a.py" overload:step-test-author '{"effort":"max"}'
  expect_eq "$(t_field effort level session-2)" high "no effort from a subagent's call or a Read"
  call_allowed Bash "$(cmd_json ls)" - '{"effort":"max"}'
  expect_eq "$(t_field effort level session-2)" $'high\nmax' "the main agent's effort"
}

# Which tools the plugin's PreToolUse entries route to guard.sh: a matcher is
# matched whole, as a regex, by Claude Code; empty or `*` matches every tool.
test_hooks_route_bash_read_and_grep_to_the_guard_and_not_glob() {
  local routed
  routed="$(python3 - "$SCRIPTS/../hooks/hooks.json" <<'EOF'
import json, re, sys
entries = json.load(open(sys.argv[1]))["hooks"].get("PreToolUse", [])
matchers = [e.get("matcher", "") for e in entries
            if any("guard.sh" in h.get("command", "") for h in e.get("hooks", []))]
for tool in ("Bash", "Read", "Grep", "Glob", "Edit", "Write"):
    if any(m in ("", "*") or re.fullmatch(m, tool) for m in matchers):
        print(tool)
EOF
)"
  expect_eq "$routed" $'Bash\nRead\nGrep' "the tools routed to guard.sh"
}

test_step_test_author_runs_on_sonnet_at_effort_high() {
  local front
  front="$(sed -n '2,/^---$/p' "$SCRIPTS/../agents/step-test-author.md")"
  grep -qx 'model: sonnet' <<<"$front" || fail "no 'model: sonnet' in the frontmatter"
  grep -qx 'effort: high' <<<"$front" || fail "no 'effort: high' in the frontmatter"
  expect_eq "$(grep -c '^model:' <<<"$front")" 1 "one model"
}

session_start() {
  printf '{"source":"%s"}' "$1" | CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/session-start.sh"
}

test_session_start_speaks_only_inside_a_task() {
  expect_eq "$(session_start startup)" ""
  open_task
  [[ "$(session_start startup)" == *"continues only when the user types /overload:task"* ]] || fail "startup"
  [[ "$(session_start clear)" == *"phase s/implement"* ]] || fail "clear"
  [[ "$(session_start compact)" == *"reread .workflow/journal.md"* ]] || fail "compact"
  expect_eq "$(session_start resume)" "" "a resumed session holds the task"
}

test_session_start_names_the_command_a_build_waits_for() {
  open_build_task
  [[ "$(session_start startup)" == *"continues only when the user types /overload:build"* ]] || fail "$(session_start startup)"
}

test_status_reports_config_journal_and_verify() {
  out="$(OVERLOAD_RUN_TESTS="pytest {files}" bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"journal: none"* ]] || fail "$out"
  [[ "$out" == *"run_tests = pytest {files}"*"run_tests comes from \$OVERLOAD_RUN_TESTS"* ]] || fail "the override not reported: $out"
  open_task
  echo "More." >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"tier: S"* && "$out" == *"working tree: verified"* ]] || fail "$out"
  rm .workflow/config
  [[ "$(bash "$SCRIPTS/status.sh")" == *"config: none"* ]] || fail "no config not reported"
}

test_status_lists_the_spec_s_chunks_with_their_first_step() {
  open_l_task
  mkdir -p .workflow/specs
  printf -- '---\nstatus: approved\n---\n\n## Chunks\n- [x] 1. A (test-first): a\n- [ ] 2. B (test-first): b; signatures: f(x)\n- [ ] 3. C (tests only): c\n' >.workflow/specs/s.md
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- spec: .workflow/specs/s.md, status approved"*"  - chunk 1: done"*"  - chunk 2: open, test-first, first step stub"*"  - chunk 3: open, tests-only, first step test"* ]] || fail "$out"
  printf -- '## Chunks\n- [ ] 1. A: a\n' >.workflow/specs/s.md
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"chunk 1 has no type"* ]] || fail "$out"
}

empty_repo() {
  mkdir -p "$WORK/empty" && cd "$WORK/empty" && git init -q
  mkdir -p .workflow
  printf 'version = 1\ncheck =\nrun_tests =\n' >.workflow/config
}

test_status_reports_a_repository_without_commit_and_an_empty_check() {
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" != *"no commit yet"* && "$out" != *"unchecked"* ]] || fail "$out"
  empty_repo
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"repository: no commit yet"* ]] || fail "$out"
  [[ "$out" == *"check is empty: every commit passes unchecked"* ]] || fail "$out"
}

test_verify_runs_before_the_first_commit() {
  empty_repo
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"nothing checked"* ]] || fail "$out"
  printf 'version = 1\ncheck = test -f .workflow/config\n' >.workflow/config
  out="$(bash "$SCRIPTS/verify.sh")"
  [[ "$out" == *"verify: green"* ]] || fail "$out"
}

test_branch_refuses_a_main_without_commit() {
  empty_repo
  expect_fail "no commit yet" bash "$SCRIPTS/branch.sh" S docs/readme "$(intent)"
}

test_branch_carries_the_first_config_of_init() {
  git rm -q --cached .workflow/config
  git commit -qm "chore(repo): no config yet"
  echo "# Backlog" >.workflow/backlog.md
  open_task
  expect_eq "$(git branch --show-current)" "docs/readme/describe-project"
  echo "More." >>README.md
  expect_fail "uncommitted changes" bash -c "git switch -q main && bash '$SCRIPTS/branch.sh' S docs/other/thing '$(intent)'"
}

test_every_skill_runs_only_when_the_user_types_it() {
  local skill
  local -a open=()
  for skill in "$SCRIPTS"/../skills/*/SKILL.md; do
    sed -n '2,/^---$/p' "$skill" | grep -qx 'disable-model-invocation: true' || open+=("$skill")
  done
  ((${#open[@]} == 0)) || fail "the model could load: ${open[*]}"
}

test_rules_prints_the_shared_rules_from_any_folder() {
  local out
  out="$(cd / && bash "$SCRIPTS/rules.sh")"
  expect_eq "$out" "$(cat "$SCRIPTS/../shared/rules.md")"
  [[ "$out" == "## Rules of every task"* ]] || fail "$out"
}

test_every_phase_a_skill_or_a_phase_names_exists() {
  local plugin="$SCRIPTS/.." file dir name
  local -a missing=()
  # `phases/<name>.md` is the running skill's folder, `shared/<name>.md` the
  # plugin's; a shared file runs under any skill, so its `phases/` names
  # must exist in one of them.
  for file in "$plugin"/skills/*/SKILL.md "$plugin"/skills/*/phases/*.md "$plugin"/shared/*.md; do
    dir="${file%/*}"
    [[ "$dir" == */phases ]] && dir="${dir%/phases}"
    while read -r name; do
      if [[ "$name" == shared/* ]]; then
        [[ -f "$plugin/$name" ]] || missing+=("${file#"$plugin"/}: $name")
      elif [[ "$dir" == */shared ]]; then
        compgen -G "$plugin/skills/*/$name" >/dev/null || missing+=("${file#"$plugin"/}: $name")
      else
        [[ -f "$dir/$name" ]] || missing+=("${file#"$plugin"/}: $name")
      fi
    done < <(grep -oE '(phases|shared)/[a-z-]+\.md' "$file" | sort -u)
  done
  ((${#missing[@]} == 0)) || fail "named, but no such file: ${missing[*]}"
}

test_the_phases_and_agents_name_only_the_config_s_keys() {
  source_lib
  local plugin="$SCRIPTS/.." readme="$SCRIPTS/../../../README.md" key explorer_keys
  local -a named=() unknown=() missing=()
  # The setup explorer's key list: the `- \`key\`` lines of its section.
  # shellcheck disable=SC2016 # backticks to match, not to expand
  explorer_keys="$(sed -n '/^## The keys/,/^## /p' "$plugin/agents/setup-explorer.md" | grep -oE '^- `[a-z_]+`' | sed 's/^- `//; s/`$//')"
  # "the config's `a`, `b` and `c`", the explorer's key list, and the
  # `key = value` lines of the README's
  # shellcheck disable=SC2016 # backticks to match, not to expand
  mapfile -t named < <({
    grep -ohE "config's (\`[a-z_]+\`(, | and |, and )?)+" "$plugin"/skills/*/SKILL.md \
      "$plugin"/skills/*/phases/*.md "$plugin"/shared/*.md "$plugin"/agents/*.md | grep -oE '`[a-z_]+`' | tr -d '`'
    printf '%s\n' "$explorer_keys"
    grep -ohE '^[a-z_]+ +=' "$readme" | tr -d ' ='
  } | sort -u)
  ((${#named[@]} >= 5)) || fail "too few keys found, the patterns are stale: ${named[*]}"
  for key in "${named[@]}"; do
    [[ " $CONFIG_KEYS " == *" $key "* ]] || unknown+=("$key")
  done
  ((${#unknown[@]} == 0)) || fail "named, but not keys of lib.sh: ${unknown[*]}"
  for key in $CONFIG_KEYS; do
    grep -qx "$key" <<<"$explorer_keys" || missing+=("setup-explorer.md: $key")
    grep -qE "^$key +=" "$readme" || missing+=("README.md: $key")
  done
  ((${#missing[@]} == 0)) || fail "keys missing from a key list: ${missing[*]}"
}

test_commit_moves_an_s_task_to_the_close_unless_it_holds_only_the_config() {
  open_task
  set_config check_integrate ''
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'chore(repo): config')")"
  [[ "$out" == *"phase stays s/implement: the commit changes only the config"* ]] || fail "$out"
  out="$(verified_commit_out "More.")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" close/check
}

verified_commit_out() {
  echo "$1" >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "docs(readme): $1")"
}

test_verify_integrate_moves_the_close_to_review_on_a_committed_tree() {
  slow_check
  open_task
  verified_commit "More."
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" close/check
  echo "Fix." >>README.md
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"verify: green"* && "$out" != *"phase"* ]] || fail "an uncommitted tree moved: $out"
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(readme): fix')")"
  [[ "$out" == *"phase: close/review"* ]] || fail "$out"
  bash "$SCRIPTS/journal.sh" set phase close/check
  out="$(verified_commit_out "Plain.")"
  [[ "$out" == *"phase stays close/check: verify.sh --integrate did not check this tree"* ]] || fail "$out"
  touch slow-red
  if bash "$SCRIPTS/verify.sh" --integrate >/dev/null 2>&1; then fail "green"; fi
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" close/check "a red moved"
  rm slow-red
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"phase: close/review"* ]] || fail "$out"
}

test_verify_integrate_leaves_a_merge_under_way_in_the_check() {
  open_task
  echo "same" >other.txt
  verified_commit "more"
  move_main other.txt same
  bash "$SCRIPTS/sync.sh" >/dev/null
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"verify: green"* && "$out" != *"phase"* ]] || fail "a merge under way moved: $out"
  out="$(bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main'")")"
  [[ "$out" == *"phase: close/review"* ]] || fail "$out"
}

test_branch_opens_a_build_from_an_approved_spec_on_main() {
  approved_spec_on_main "- [x] 1. Greet (test-first): a.ts" "- [ ] 2. Wire (no test-first): b.ts"
  out="$(bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md)"
  [[ "$out" == *"On 'feature/greet/build'"* ]] || fail "$out"
  expect_eq "$(git branch --show-current)" feature/greet/build
  expect_eq "$(bash "$SCRIPTS/journal.sh" get command)" build
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" L
  expect_eq "$(bash "$SCRIPTS/journal.sh" get spec)" .workflow/specs/s.md
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/chunk-2/implement
  expect_eq "$(bash "$SCRIPTS/journal.sh" get base)" "$(git rev-parse --short main)"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get approved)" "$(git rev-parse --short main)"
  [[ "$out" != *"main moved"* && "$out" != *"expiry"* ]] || fail "$out"
  grep -q "^Build the approved spec .workflow/specs/s.md" .workflow/journal.md || fail "no intent: $(cat .workflow/journal.md)"
}

# spec_merged <depends_on>: an approved spec whose frontmatter names
# <depends_on> (none when empty), merged into main as its task leaves it.
spec_merged() {
  echo "a" >a.ts
  git add -A && git commit -qm "feat(greet): a"
  git switch -q -c docs/greet/spec
  mkdir -p .workflow/specs
  {
    printf -- '---\nstatus: approved\n'
    [[ -z "$1" ]] || printf 'depends_on: %s\n' "$1"
    printf -- '---\n\n# Greet\n\n## Chunks\n- [ ] 1. Greet (test-first): a.ts\n'
  } >.workflow/specs/s.md
  git add -A && git commit -qm "docs(greet): spec"
  git switch -q main
  git merge -q --no-ff -m "Merge branch 'docs/greet/spec'" docs/greet/spec
  git branch -q -D docs/greet/spec
}

# main_changes <file>...: a commit on main that changes each file.
main_changes() {
  local file
  for file in "$@"; do echo "changed" >>"$file"; done
  git add -A && git commit -qm "chore(repo): main moves"
}

build_spec() {
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md
}

test_branch_goes_on_with_a_build_whose_files_main_left_alone() {
  spec_merged a.ts
  approval="$(git rev-parse --short HEAD)"
  main_changes other.txt
  out="$(build_spec)"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get approved)" "$approval"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/chunk-1/test
  [[ "$out" == *"main moved since the spec's approval: 1 commit (git log --first-parent --oneline $approval..$(git rev-parse --short main)), none on its files"* ]] || fail "$out"
  [[ "$out" != *"expiry"* ]] || fail "$out"
  grep -q "main moved since the spec's approval" .workflow/journal.md || fail "not logged: $(cat .workflow/journal.md)"
}

test_branch_sends_a_build_whose_files_main_changed_to_its_expiry() {
  spec_merged a.ts
  approval="$(git rev-parse --short HEAD)"
  set_config check_integrate 'bash slow.sh'
  main_changes a.ts CLAUDE.md other.txt
  head="$(git rev-parse --short HEAD)"
  out="$(build_spec)"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/expiry
  [[ "$out" == *"main changed the spec's files since its approval: .workflow/config, CLAUDE.md, a.ts"* ]] || fail "$out"
  [[ "$out" == *"git diff $approval $head -- a.ts CLAUDE.md .workflow/config"* ]] || fail "$out"
  [[ "$out" != *"other.txt"* ]] || fail "$out"
  grep -q "expiry: main changed the spec's files" .workflow/journal.md || fail "not logged: $(cat .workflow/journal.md)"
}

test_branch_sends_a_build_whose_submodule_main_moved_to_its_expiry() {
  hidden_submodule
  spec_merged module
  moved_submodule
  git add -A && git commit -qm "chore(repo): move the submodule"
  out="$(build_spec)"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/expiry
  [[ "$out" == *"main changed the spec's files since its approval: module"* ]] || fail "$out"
}

test_branch_checks_the_rules_and_the_config_of_a_spec_without_depends_on() {
  spec_merged ""
  main_changes a.ts
  out="$(build_spec)"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/chunk-1/test
  [[ "$out" == *"the spec names no depends_on: only the rules and the config were checked"* ]] || fail "$out"
  rm .workflow/journal.md
  git switch -q main
  git branch -q -D feature/greet/build
  main_changes CLAUDE.md
  out="$(build_spec)"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/expiry
}

test_branch_refuses_a_build_of_a_spec_not_ready() {
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" --build feature/greet/build
  expect_fail "not a file on main" bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md
  approved_spec_on_main "- [x] 1. Greet (test-first): a.ts"
  expect_fail "no chunk left to build" bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md
  sed -i.bak 's/^- \[x\] 1/- [ ] 1/; s/^status: approved/status: draft/' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  git commit -qam "docs(greet): draft again"
  expect_fail "is not 'status: approved'" bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md
  sed -i.bak 's/^status: draft/status: approved/; s/ (test-first)//' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  git commit -qam "docs(greet): no type"
  expect_fail "chunk 1 has no type" bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md
  expect_eq "$(git branch --show-current)" main
}

# A spec task of docs only: the spec, its inputs, a decision record it adds
# to a folder of `rules`, the backlog; a rules file in any change.
docs_spec_task() {
  slow_check
  mkdir -p docs/adr
  echo "# 0000 template" >docs/adr/0000-template.md
  set_config rules 'CLAUDE.md, docs/adr/'
  git add -A && git commit -qm "chore(repo): decision records"
  open_l_task
  write_spec draft "- [ ] 1. Greet (test-first): a.ts"
  echo "# 0001 greet" >docs/adr/0001-greet.md
  echo "- an item" >>.workflow/backlog.md
  bash "$SCRIPTS/journal.sh" set phase l/checkpoint
  sed -i.bak 's/^status: draft/status: approved/' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  bash "$SCRIPTS/verify.sh" >/dev/null
}

test_commit_closes_a_spec_task_once_its_spec_is_approved() {
  docs_spec_task
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
}

test_verify_integrate_closes_a_spec_task_of_docs_only_without_check_integrate() {
  docs_spec_task
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  # ignored, so that it is no change of the task
  echo slow-red >>.git/info/exclude
  touch slow-red
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"verify: green"*"docs only"*"phase: close/write"* && "$out" != *"slow tests"* ]] || fail "$out"
  bash "$SCRIPTS/journal.sh" set phase close/integrate
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "$out"
}

test_a_spec_task_that_changes_more_than_docs_has_the_whole_close() {
  docs_spec_task
  echo "export const greet = 1" >a.ts
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"slow tests"* || "$out" == *"check_integrate"* ]] || fail "check_integrate skipped: $out"
  [[ "$out" == *"phase: close/review"* && "$out" != *"docs only"* ]] || fail "$out"
  # an S task changes the backlog alone, and keeps its whole close
  bash "$SCRIPTS/journal.sh" set phase close/check
  git switch -q main
  git branch -q -D feature/greet/default-name
  open_task
  echo "- other" >>.workflow/backlog.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(backlog): more')" >/dev/null
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"phase: close/review"* ]] || fail "$out"
}

test_a_spec_task_that_moves_a_submodule_has_the_whole_close_whatever_git_s_config_ignores() {
  hidden_submodule
  docs_spec_task
  git -C module commit -q --allow-empty -m "two"
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"check_integrate"* && "$out" != *"docs only"* ]] || fail "$out"
}

test_a_rules_file_changed_or_removed_is_a_doc_of_the_spec_task() {
  docs_spec_task
  echo "superseded" >>docs/adr/0000-template.md
  echo "# a rule" >>CLAUDE.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"docs only"*"phase: close/write"* ]] || fail "$out"
}

test_commit_of_a_sync_moves_a_spec_task_of_docs_only_to_the_write() {
  docs_spec_task
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  git switch -q main
  echo other >other.txt
  git add -A && git commit -qm "chore(repo): move main"
  git switch -q feature/greet/default-name
  bash "$SCRIPTS/sync.sh" >/dev/null
  bash "$SCRIPTS/verify.sh" --integrate >/dev/null
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" close/check "a merge under way moved"
  out="$(bash "$SCRIPTS/commit.sh" "$(message "Merge branch 'main'")")"
  [[ "$out" == *"phase: close/write"* ]] || fail "$out"
}

test_every_skill_allows_the_scripts_its_phases_run() {
  local plugin="$SCRIPTS/.." skill dir name allowed
  local -a missing=() files=()
  for skill in "$plugin"/skills/*/SKILL.md; do
    dir="${skill%/SKILL.md}"
    allowed="$(sed -n '2,/^---$/p' "$skill" | grep '^allowed-tools:' || true)"
    files=("$skill")
    compgen -G "$dir/phases/*.md" >/dev/null && files+=("$dir"/phases/*.md)
    # A skill that runs the shared phases runs their scripts too; one that
    # only cites a shared rule does not.
    # shellcheck disable=SC2016 # the backticks are the skill's text
    grep -q 'written `shared/`' "$skill" && files+=("$plugin"/shared/*.md)
    while read -r name; do
      # integrate.sh asks the human each time, on purpose; close.md runs
      # suite.sh in a build only.
      [[ "$name" == integrate.sh || "${dir##*/}/$name" == task/suite.sh ]] && continue
      [[ "$allowed" == *"scripts/$name"* ]] || missing+=("${dir##*/}: $name")
    done < <(cat "${files[@]}" | grep -oE '(<scripts>|scripts)/[a-z-]+\.sh' | sed 's|.*/||' | sort -u)
  done
  ((${#missing[@]} == 0)) || fail "run, but not allowed: ${missing[*]}"
}

# An S task with a commit, uncommitted work, an input, the explorer's map,
# an open finding and a lesson candidate, on a main that moved since.
s_attempt() {
  printf 'the brief\n' >"$WORK/brief.md"
  bash "$SCRIPTS/branch.sh" S docs/readme/describe-project "$(intent)" --inputs readme "$WORK/brief.md" >/dev/null
  printf 'the map\n' >"$WORK/map.md"
  bash "$SCRIPTS/journal.sh" keep map "$WORK/map.md" >/dev/null
  verified_commit "Attempt."
  move_main
  echo "More attempt." >>README.md
  echo "draft" >draft.txt
  awk '{ print } /^## Open findings$/ { print ""; print "- a finding on the attempt" }
    /^## Lesson candidates$/ { print ""; print "- a lesson candidate" }' .workflow/journal.md >"$WORK/journal" &&
    mv "$WORK/journal" .workflow/journal.md
}

test_restart_reopens_an_s_task_as_l_from_an_up_to_date_main() {
  s_attempt
  tip="$(git rev-parse HEAD)"
  out="$(bash "$SCRIPTS/restart.sh" "the default name is public behavior")"
  expect_eq "$(git branch --show-current)" docs/readme/describe-project
  expect_eq "$(git rev-parse HEAD)" "$(git rev-parse main)"
  if git merge-base --is-ancestor "$tip" HEAD; then fail "the attempt is still on the branch"; fi
  expect_eq "$(git status --porcelain | sort | tr '\n' ' ')" "?? .workflow/inputs/ ?? .workflow/journal.md "
  expect_eq "$(cat .workflow/inputs/readme/brief.md)" "the brief"
  [[ ! -e draft.txt ]] || fail "the attempt's new file stayed"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" L
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/spec
  expect_eq "$(bash "$SCRIPTS/journal.sh" get command)" task
  expect_eq "$(bash "$SCRIPTS/journal.sh" get base)" "$(git rev-parse --short main)"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get verify_red_streak)" 0
  journal="$(cat .workflow/journal.md)"
  [[ "$journal" != *"a finding on the attempt"* ]] || fail "open findings kept: $journal"
  [[ "$journal" == *"- a lesson candidate"*"## Backlog candidates"* ]] || fail "lesson candidates lost: $journal"
  [[ "$journal" == *"tier L: the default name is public behavior"* ]] || fail "reason not logged: $journal"
  [[ "$journal" == *"## Inputs"*"- .workflow/inputs/readme/brief.md"* ]] || fail "inputs lost: $journal"
  [[ "$journal" != *"${tip:0:7}"* ]] || fail "the attempt's tip in the journal: $journal"
  [[ -f "$(sed -n 's/^- .* map: //p' .workflow/journal.md)" ]] || fail "the map is gone"
  [[ ! -e .git/overload/verified ]] || fail "the attempt's verified tree is kept"
  [[ "$out" == *"1 commit"*"${tip:0:7}"*"git reflog docs/readme/describe-project"* ]] || fail "$out"
  [[ "$out" == *"stash@{0}"* ]] || fail "$out"
  git stash show --include-untracked --name-only 'stash@{0}' | grep -qx draft.txt || fail "the uncommitted work is not in the stash"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"tier: L"* ]] || fail "status"
}

test_restart_names_a_moved_submodule_that_no_stash_holds() {
  hidden_submodule
  echo "older" >>README.md
  git stash push -q -m "the human's own stash"
  open_task
  verified_commit "Attempt."
  moved_submodule
  out="$(bash "$SCRIPTS/restart.sh" "why")"
  expect_eq "$(git stash list | wc -l | tr -d ' ')" 1
  [[ "$out" != *"stash@{"* ]] || fail "another stash named: $out"
  [[ "$out" == *"still in the working tree"*"module"* ]] || fail "$out"
  expect_eq "$(git -C module log -1 --format=%s)" two
}

test_restart_takes_only_an_s_task() {
  expect_fail "task's branch" bash "$SCRIPTS/restart.sh" "why"
  open_l_task
  expect_fail "tier L already" bash "$SCRIPTS/restart.sh" "why"
  git switch -q main
  rm .workflow/journal.md
  open_task
  expect_fail "Usage" bash "$SCRIPTS/restart.sh"
}

test_restart_aborts_a_sync_under_way() {
  open_task
  echo "mine" >other.txt
  verified_commit "more"
  move_main other.txt theirs
  bash "$SCRIPTS/sync.sh" >/dev/null 2>&1 || true
  [[ -f .git/MERGE_HEAD ]] || fail "no merge under way"
  out="$(bash "$SCRIPTS/restart.sh" "why")"
  [[ ! -f .git/MERGE_HEAD ]] || fail "the merge is still under way"
  expect_eq "$(git rev-parse HEAD)" "$(git rev-parse main)"
  [[ "$out" == *"aborted"* ]] || fail "$out"
}

test_restart_keeps_the_first_config_that_main_lacks() {
  git rm -q --cached .workflow/config
  git commit -qm "chore(repo): no config yet"
  open_task
  verified_commit "Attempt."
  bash "$SCRIPTS/restart.sh" "why" >/dev/null || fail "refused"
  expect_eq "$(git rev-parse HEAD)" "$(git rev-parse main)"
  [[ -f .workflow/config ]] || fail "the config is gone"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"check = bash check.sh"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
}

test_status_lists_on_main_the_specs_approved_and_not_built() {
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- specs to build: none"* ]] || fail "$out"
  mkdir -p .workflow/specs
  printf -- '---\nstatus: approved\n---\n\n## Chunks\n- [x] 1. A (test-first): a\n- [ ] 2. B (test-first): b\n' >.workflow/specs/a.md
  printf -- '---\nstatus: approved\n---\n\n## Chunks\n- [x] 1. A (test-first): a\n' >.workflow/specs/b.md
  printf -- '---\nstatus: dropped\n---\n\n## Chunks\n- [ ] 1. A (test-first): a\n' >.workflow/specs/c.md
  printf -- '---\nstatus: done\n---\n\n## Chunks\n- [x] 1. A (test-first): a\n' >.workflow/specs/d.md
  git add -A && git commit -qm "docs(repo): specs"
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- specs to build:"$'\n'"  - .workflow/specs/a.md: 1 of 2 chunks open"* ]] || fail "$out"
  [[ "$out" != *"b.md"* && "$out" != *"c.md"* && "$out" != *"d.md"* ]] || fail "$out"
  open_task
  [[ "$(bash "$SCRIPTS/status.sh")" != *"specs to build"* ]] || fail "listed on a task's branch"
}

# Telemetry: events in git's common dir, only with `telemetry = true` and a
# session; never a change to a script's result.

test_telemetry_takes_true_or_false() {
  set_config telemetry yes
  expect_fail "'telemetry' is true or false, not 'yes'" bash "$SCRIPTS/verify.sh"
  set_config telemetry ''
  expect_fail "'telemetry' is true or false, not ''" bash "$SCRIPTS/verify.sh"
  set_config telemetry false
  bash "$SCRIPTS/verify.sh" >/dev/null
}

test_no_config_key_is_reserved_for_the_telemetry() {
  source_lib
  local key
  for key in $CONFIG_KEYS; do
    [[ "$key" != telemetry_* ]] || fail "OVERLOAD_TELEMETRY_* belongs to the telemetry, not to config_get: $key"
  done
}

test_telemetry_off_records_nothing() {
  export CLAUDE_CODE_SESSION_ID=session-1
  bash "$SCRIPTS/status.sh" task >/dev/null
  open_task
  bash "$SCRIPTS/journal.sh" log "spec review round 1 on 0123456789ab: 0 blocking"
  verified_commit "more"
  expect_fail "a task starts from main" bash "$SCRIPTS/branch.sh" S docs/other "$(intent)"
  bash "$SCRIPTS/integrate.sh" >/dev/null
  [[ ! -e "$(git rev-parse --git-common-dir)/overload/telemetry" ]] || fail "recorded with telemetry off: $(ls -R "$(t_dir)")"
  set_config telemetry true
  OVERLOAD_TELEMETRY=false bash "$SCRIPTS/status.sh" task >/dev/null
  [[ ! -e "$(git rev-parse --git-common-dir)/overload/telemetry" ]] || fail "OVERLOAD_TELEMETRY=false did not turn it off"
  unset CLAUDE_CODE_SESSION_ID
  bash "$SCRIPTS/status.sh" task >/dev/null
  [[ ! -e "$(git rev-parse --git-common-dir)/overload/telemetry" ]] || fail "recorded with no session"
}

test_telemetry_records_a_task_s_events_under_its_task_id() {
  t_on
  bash "$SCRIPTS/status.sh" task >/dev/null
  bash "$SCRIPTS/status.sh" >/dev/null
  bash "$SCRIPTS/status.sh" other >/dev/null
  open_task
  bash "$SCRIPTS/plan.sh" check .workflow/plans/none.md >/dev/null 2>&1 || true
  verified_commit "more"
  bash "$SCRIPTS/integrate.sh" >/dev/null
  expect_eq "$(t_field command name)" task "the command's run alone opens a window"
  expect_eq "$(t_field command task_id)" "" "on main, before the task"
  expect_eq "$(t_field task_open tier)" S
  expect_eq "$(t_field task_open phase)" s/implement
  expect_eq "$(t_field task_open command)" task
  expect_eq "$(t_field plan action)" check
  expect_eq "$(t_field phase name)" close/check "the commit moved it"
  expect_eq "$(t_field verify result)" green
  expect_eq "$(t_field verify integrate)" false
  [[ "$(t_field verify seconds)" =~ ^[0-9]+$ ]] || fail "seconds: $(t_field verify seconds)"
  expect_eq "$(t_field commit phase)" s/implement
  expect_eq "$(t_field merged chunks)" 0
  expect_eq "$(t_field merged files)" 1 "the journal left out"
  expect_eq "$(t_field merged added)" 1
  expect_eq "$(t_field merged removed)" 0
  id="$(t_field task_open task_id)"
  [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || fail "task_id: $id"
  for event in plan phase verify commit merged; do
    expect_eq "$(t_field "$event" task_id)" "$id" "$event"
  done
  [[ "$(cat "$(t_dir)/install_id")" =~ ^[0-9a-f-]{36}$ ]] || fail "install_id: $(cat "$(t_dir)/install_id")"
  [[ ! -e "$(t_dir)/tasks/docs/readme/describe-project" ]] || fail "the task's id outlives its merge"
}

test_telemetry_records_a_red_verify_and_its_integrate_run() {
  t_on
  open_task
  touch red
  bash "$SCRIPTS/verify.sh" >/dev/null || true
  rm red
  bash "$SCRIPTS/verify.sh" --integrate >/dev/null
  expect_eq "$(t_field verify result)" $'red\ngreen'
  expect_eq "$(t_field verify integrate)" $'false\ntrue'
}

test_telemetry_keeps_a_task_s_id_through_a_restart() {
  t_on
  open_task
  id="$(head -n 1 "$(t_dir)/tasks/docs/readme/describe-project")"
  bash "$SCRIPTS/restart.sh" "the default name is public behavior" >/dev/null
  expect_eq "$(head -n 1 "$(t_dir)/tasks/docs/readme/describe-project")" "$id"
  expect_eq "$(t_field task_open tier)" $'S\nL'
  expect_eq "$(t_field task_open phase)" $'s/implement\nl/spec'
  expect_eq "$(t_field task_open from)" $'null\nrestart'
  expect_eq "$(t_field task_open task_id)" "$id"$'\n'"$id"
}

test_telemetry_reads_every_review_log_form() {
  t_on
  open_task
  local form line n=0
  # The *Logged as* column of shared/review-rounds.md's table.
  # shellcheck disable=SC2016 # backticks to match, not to expand
  while IFS= read -r form; do
    line="${form//<n>/2}"
    line="${line//<tree>/0123456789abcdef}"
    line="${line//<sha>/0123456789abcdef}"
    line="${line//<k>/3}"
    line="${line//<c>/4}"
    bash "$SCRIPTS/journal.sh" log "$line"
    n=$((n + 1))
  done < <(grep -E '^\| [a-z]' "$SCRIPTS/../shared/review-rounds.md" | awk -F'|' '{ print $4 }' | grep -oE '`[^`]+`' | tr -d '`')
  ((n >= 5)) || fail "too few forms found, the pattern is stale: $n"
  bash "$SCRIPTS/journal.sh" log "checkpoint: go"
  expect_eq "$(t_field review review)" $'spec\nplan\ncorrection\nstep\nfinal'
  expect_eq "$(t_field review round | sort -u)" 2
  expect_eq "$(t_field review count | sort -u)" 3
  expect_eq "$(t_field review chunk)" $'null\nnull\nnull\n4\nnull'
}

test_telemetry_records_the_size_step_s_count() {
  t_on
  open_l_task
  bash "$SCRIPTS/journal.sh" log "size: 3 chunks, fits one L"
  bash "$SCRIPTS/journal.sh" log "size: 1 chunk, fits one L"
  bash "$SCRIPTS/journal.sh" log "size: 12 chunksmith"
  bash "$SCRIPTS/journal.sh" log "size: cannot count: the map"
  bash "$SCRIPTS/journal.sh" log "size: 5 chunks"
  expect_eq "$(t_field size_count chunks)" $'3\n1\n5'
  expect_eq "$(t_field size_count task_id | sort -u)" "$(head -n 1 "$(t_dir)/tasks/feature/greet/default-name")" "the task's id on each"
  # The form the size step logs, as phases/l-plan.md writes it.
  local form
  form="$(grep -oE 'journal\.sh log "size: <k> chunks?, <verdict>"' "$SCRIPTS/../skills/task/phases/l-plan.md" | head -n 1)"
  [[ -n "$form" ]] || fail "the size step's log line is gone from l-plan.md"
  form="${form#journal.sh log \"}"
  form="${form%\"}"
  form="${form//<k>/7}"
  bash "$SCRIPTS/journal.sh" log "${form//<verdict>/split in two}"
  expect_eq "$(t_field size_count chunks | tail -n 1)" 7 "the phase's form"
}

# spec_hmac <key file> <path>: the spec id the spec defines, under the key
# file's content as it is and trimmed, a line each.
spec_hmac() {
  python3 - "$1" "$2" <<'PY'
import hashlib, hmac, sys, uuid
raw = open(sys.argv[1], encoding="utf-8").read()
for key in dict.fromkeys([raw, raw.strip()]):
    digest = hmac.new(key.encode(), sys.argv[2].encode(), hashlib.sha256).digest()
    print(uuid.UUID(bytes=digest[:16], version=4))
PY
}

test_telemetry_records_the_spec_s_id() {
  t_on
  open_l_task
  mkdir -p .workflow/specs
  echo "# A" >.workflow/specs/a.md
  echo "# B" >.workflow/specs/b.md
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/a.md
  bash "$SCRIPTS/journal.sh" set spec ./.workflow/specs/a.md
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/b.md
  mapfile -t ids < <(t_field spec spec_id)
  expect_eq "${#ids[@]}" 3 "a spec event per set: ${ids[*]}"
  local uuid='^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  [[ "${ids[0]}" =~ $uuid ]] || fail "spec_id: ${ids[0]}"
  expect_eq "${ids[1]}" "${ids[0]}" "a leading ./ is the same path"
  [[ "${ids[2]}" =~ $uuid && "${ids[2]}" != "${ids[0]}" ]] || fail "another path, the same id or no id: ${ids[2]}"
  [[ "$(cat "$(t_dir)/spec_key")" =~ ^[0-9a-f-]{36}$ ]] || fail "spec_key: $(cat "$(t_dir)/spec_key")"
  [[ $'\n'"$(spec_hmac "$(t_dir)/spec_key" .workflow/specs/a.md)"$'\n' == *$'\n'"${ids[0]}"$'\n'* ]] ||
    fail "not the HMAC of the path under spec_key: ${ids[0]}"
  expect_eq "$(t_field spec task_id | sort -u)" "$(head -n 1 "$(t_dir)/tasks/feature/greet/default-name")" "the task's id on each"
  # A second clone: another telemetry folder, another key, another id.
  cp -R "$REPO" "$WORK/clone"
  cd "$WORK/clone" || fail "no clone"
  rm -rf "$(t_dir)"
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/a.md
  other="$(t_field spec spec_id)"
  [[ "$other" =~ $uuid && "$other" != "${ids[0]}" ]] || fail "the second clone's id: $other"
  [[ "$(cat "$(t_dir)/spec_key")" != "$(cat "$REPO/.git/overload/telemetry/spec_key")" ]] || fail "one key for two clones"
}

test_telemetry_spec_id_prints_the_id_or_fails() {
  t_on
  source_lib
  [[ ! -e "$(t_dir)/spec_key" ]] || fail "a key before any call"
  id="$(telemetry_spec_id .workflow/specs/a.md)"
  [[ -s "$(t_dir)/spec_key" ]] || fail "no key written"
  [[ $'\n'"$(spec_hmac "$(t_dir)/spec_key" .workflow/specs/a.md)"$'\n' == *$'\n'"$id"$'\n'* ]] ||
    fail "not the HMAC of the path under spec_key: $id"
  expect_eq "$(telemetry_spec_id ./.workflow/specs/a.md)" "$id" "a leading ./"
  key="$(cat "$(t_dir)/spec_key")"
  expect_eq "$(telemetry_spec_id .workflow/specs/a.md)" "$id" "the key kept"
  expect_eq "$(cat "$(t_dir)/spec_key")" "$key" "the key rewritten"
  rm -rf "$(t_dir)"
  touch "$(t_dir)"
  if out="$(telemetry_spec_id .workflow/specs/a.md 2>/dev/null)"; then
    fail "succeeded with no telemetry folder: $out"
  fi
  expect_eq "$out" "" "printed with no telemetry folder"
}

# set_spec_quietly <label>: `journal.sh set spec .workflow/specs/a.md`, which
# exits 0 and prints nothing on stderr; its stdout in $WORK/<label>.out.
set_spec_quietly() {
  local status=0
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/a.md >"$WORK/$1.out" 2>"$WORK/$1.err" || status=$?
  expect_eq "$status" 0 "$1: the exit status"
  expect_eq "$(cat "$WORK/$1.err")" "" "$1: stderr"
}

test_telemetry_spec_id_s_failure_leaves_journal_set_spec_as_it_is() {
  t_on
  open_l_task
  mkdir -p .workflow/specs
  echo "# A" >.workflow/specs/a.md
  # A spec_key that is not valid UTF-8.
  printf '\xff\xfe\x80key\n' >"$(t_dir)/spec_key"
  set_spec_quietly bad-key
  expect_eq "$(t_field spec spec_id)" "" "a spec event under a key that is not UTF-8"
  # A telemetry folder that exists but takes no new file: root writes in it
  # all the same, so the case needs another user.
  rm -f "$(t_dir)/spec_key"
  if ((EUID != 0)); then
    chmod a-w "$(t_dir)"
    local status=0
    bash "$SCRIPTS/journal.sh" set spec .workflow/specs/a.md >"$WORK/read-only.out" 2>"$WORK/read-only.err" || status=$?
    chmod u+w "$(t_dir)"
    expect_eq "$status" 0 "read-only: the exit status"
    expect_eq "$(cat "$WORK/read-only.err")" "" "read-only: stderr"
    [[ ! -e "$(t_dir)/spec_key" ]] || fail "a key written in a read-only folder"
    expect_eq "$(t_field spec spec_id)" "" "a spec event with no key to be had"
  fi
  # Telemetry left the output as it was: the same as a set that emits.
  set_spec_quietly sound
  [[ "$(t_field spec spec_id)" =~ ^[0-9a-f-]{36}$ ]] || fail "no spec event once the key can be had: $(t_field spec spec_id)"
  expect_eq "$(cat "$WORK/bad-key.out")" "$(cat "$WORK/sound.out")" "the output under a bad key"
  if ((EUID != 0)); then
    expect_eq "$(cat "$WORK/read-only.out")" "$(cat "$WORK/sound.out")" "the output in a read-only folder"
  fi
}

# The form of a spec_id: a lowercase version-4 UUID.
SPEC_ID_FORM='^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'

# t_spec_ids: session-1's events that carry a spec_id, a line each:
# `<event> <spec_id>`.
t_spec_ids() {
  python3 - "$(t_dir)/events/session-1.jsonl" <<'PY'
import json, sys
try:
    lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
except FileNotFoundError:
    lines = []
for line in lines:
    record = json.loads(line)
    if "spec_id" in record:
        print(record["event"], record["spec_id"])
PY
}

# spec_task_merged: in session-1, telemetry on, a spec task whose approved
# spec of three unticked chunks is integrated into main.
spec_task_merged() {
  t_on
  open_l_task
  write_spec approved "- [ ] 1. Greet (no test-first): a.ts" "- [ ] 2. Wire (no test-first): b.ts" "- [ ] 3. Name (no test-first): c.ts"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')" >/dev/null
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "the spec task: $out"
}

test_telemetry_a_spec_task_s_merge_counts_its_spec_s_chunks_and_names_it() {
  spec_task_merged
  id="$(t_field spec spec_id)"
  [[ "$id" =~ $SPEC_ID_FORM ]] || fail "the spec event's spec_id: $id"
  expect_eq "$(t_field merged chunks)" 3 "the split's count, done or not"
  expect_eq "$(t_field merged spec_id)" "$id" "the merge's spec_id"
}

test_telemetry_a_build_carries_its_spec_s_id_from_its_opening_to_its_merge() {
  spec_task_merged
  id="$(t_field spec spec_id)"
  [[ "$id" =~ $SPEC_ID_FORM ]] || fail "the spec event's spec_id: $id"
  export CLAUDE_CODE_SESSION_ID=session-2
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
  expect_eq "$(t_field task_open command session-2)" build
  expect_eq "$(t_field task_open spec_id session-2)" "$id" "the build's task_open, the spec task's id"
  bash "$SCRIPTS/status.sh" build >/dev/null
  expect_eq "$(t_field command spec_id session-2)" "$id" "the build's command"
  tick 1 2 3
  sed -i.bak 's/^status: approved/status: done/' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): build')" >/dev/null
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "the build: $out"
  expect_eq "$(t_field merged chunks session-2)" 3 "the build's done chunks"
  expect_eq "$(t_field merged spec_id session-2)" "$id" "the build's merge"
}

test_telemetry_start_carries_the_spec_s_id_of_the_journal() {
  t_on
  open_l_task
  write_spec draft "- [ ] 1. Greet (no test-first): a.ts"
  id="$(t_field spec spec_id)"
  [[ "$id" =~ $SPEC_ID_FORM ]] || fail "the spec event's spec_id: $id"
  t_hook start session-2 resume >/dev/null
  expect_eq "$(t_field session_start spec_id session-2)" "$id" "a resumed session"
  t_hook start session-3 fork >/dev/null
  expect_eq "$(t_field session_start spec_id session-3)" "$id" "a forked session"
}

test_telemetry_a_command_carries_the_spec_s_id_of_the_journal() {
  t_on
  open_l_task
  write_spec draft "- [ ] 1. Greet (no test-first): a.ts"
  id="$(t_field spec spec_id)"
  [[ "$id" =~ $SPEC_ID_FORM ]] || fail "the spec event's spec_id: $id"
  bash "$SCRIPTS/status.sh" task >/dev/null
  expect_eq "$(t_field command name)" task
  expect_eq "$(t_field command spec_id)" "$id" "the command on the spec task's branch"
}

test_telemetry_off_writes_no_folder_for_a_spec() {
  export CLAUDE_CODE_SESSION_ID=session-1
  approved_spec_on_main "- [ ] 1. Greet (no test-first): a.ts"
  bash "$SCRIPTS/status.sh" build >/dev/null
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
  expect_eq "$(bash "$SCRIPTS/journal.sh" get spec)" .workflow/specs/s.md
  bash "$SCRIPTS/journal.sh" log "size: 3 chunks, fits one L"
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
  bash "$SCRIPTS/status.sh" task >/dev/null
  bash "$SCRIPTS/status.sh" build >/dev/null
  t_hook start session-1 resume >/dev/null
  tick 1
  sed -i.bak 's/^status: approved/status: done/' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'feat(greet): build')" >/dev/null
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "the build: $out"
  [[ ! -e "$(git rev-parse --git-common-dir)/overload/telemetry" ]] || fail "written with telemetry off: $(ls -R "$(t_dir)")"
}

test_telemetry_an_s_task_s_events_carry_no_spec_id() {
  t_on
  bash "$SCRIPTS/status.sh" task >/dev/null
  open_task
  t_hook start session-1 resume >/dev/null
  bash "$SCRIPTS/status.sh" task >/dev/null
  verified_commit "more"
  bash "$SCRIPTS/integrate.sh" >/dev/null
  expect_eq "$(t_field session_start source)" resume
  expect_eq "$(t_field merged chunks)" 0 "an S task's chunks"
  expect_eq "$(t_spec_ids)" "" "an S task's events"
}

test_telemetry_an_acceptance_s_events_carry_no_spec_id() {
  t_on
  local plan=.workflow/plans/p.md
  mkdir -p .workflow/plans
  cat >"$plan" <<'EOF'
---
status: approved
inputs: none
---

# Greet by name

## Requirements

### Greet
- GREET-01. Greet by name. — verify: test; acceptance

## Items
- [x] 1. Name (S estimated): greet by name; covers GREET-01; depends on —

## Acceptance
- [ ] GREET-01: a fresh clone; run greet with a name; it says hello, Ada.
EOF
  git add -A && git commit -qm "docs(greet): plan built"
  bash "$SCRIPTS/status.sh" build >/dev/null
  bash "$SCRIPTS/branch.sh" --build test/greet/acceptance "$plan" >/dev/null
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" A
  bash "$SCRIPTS/status.sh" build >/dev/null
  t_hook start session-1 resume >/dev/null
  sed -i.bak 's/^- \[ \] GREET-01:/- [x] GREET-01:/; s/^status: approved/status: done/' "$plan" && rm "$plan.bak"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): accepted')" >/dev/null
  bash "$SCRIPTS/verify.sh" --integrate >/dev/null
  bash "$SCRIPTS/journal.sh" set phase close/integrate
  out="$(bash "$SCRIPTS/integrate.sh")"
  [[ "$out" == *"integrated"* ]] || fail "the acceptance: $out"
  expect_eq "$(t_field task_open command)" build
  expect_eq "$(t_field merged chunks)" 0 "an acceptance's chunks"
  expect_eq "$(t_spec_ids)" "" "an acceptance's events"
}

test_telemetry_records_a_refusal_without_its_message() {
  t_on
  expect_fail "the tier is" bash "$SCRIPTS/branch.sh" M docs/other "$(intent)"
  expect_eq "$(t_field refusal script)" branch.sh
  [[ "$(t_field refusal at)" =~ ^branch\.sh:[0-9]+$ ]] || fail "at: $(t_field refusal at)"
  ! grep -q tier "$(t_dir)/events/session-1.jsonl" || fail "the message recorded: $(cat "$(t_dir)/events/session-1.jsonl")"
}

test_telemetry_records_a_guard_deny_in_the_hook_s_session() {
  t_on
  open_task
  out="$(printf '{"session_id":"session-2","tool_input":{"command":"git commit -m x"}}' |
    CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/guard.sh")"
  [[ "$out" == *'"deny"'* && "$out" != *$'\n'* ]] || fail "the hook's output: $out"
  expect_eq "$(t_field guard_deny task_id session-2)" "$(head -n 1 "$(t_dir)/tasks/docs/readme/describe-project")"
}

test_telemetry_shares_one_install_id_across_worktrees() {
  t_on
  bash "$SCRIPTS/status.sh" task >/dev/null
  id="$(cat "$(t_dir)/install_id")"
  git worktree add -q --detach "$WORK/wt" main
  (cd "$WORK/wt" && bash "$SCRIPTS/status.sh" build >/dev/null)
  expect_eq "$(cat "$(t_dir)/install_id")" "$id"
  expect_eq "$(t_field command name)" $'task\nbuild'
  [[ ! -e "$(cd "$WORK/wt" && git rev-parse --absolute-git-dir)/overload/telemetry" ]] || fail "a folder per worktree"
}

test_status_says_whether_telemetry_is_on() {
  [[ "$(bash "$SCRIPTS/status.sh")" == *"- telemetry: off"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
  t_on
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- telemetry: on"* && "$out" != *"refused"* ]] || fail "$out"
  mkdir -p "$(t_dir)/rejected"
  touch "$(t_dir)/rejected/a.json" "$(t_dir)/rejected/b.json"
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- telemetry: on, 2 records the server refused in $(t_dir)/rejected/"* ]] || fail "$out"
}

# scripts_run: the output and exit of scripts that change nothing, each run
# with its stderr, the lines that report the telemetry left out.
scripts_run() {
  local -a runs=(
    "bash $SCRIPTS/status.sh task"
    "bash $SCRIPTS/journal.sh log x"
    "bash $SCRIPTS/branch.sh M docs/other $(intent)"
    "bash $SCRIPTS/plan.sh check .workflow/plans/none.md"
    "bash $SCRIPTS/verify.sh --force"
  )
  local run
  for run in "${runs[@]}"; do
    echo "== $run"
    $run 2>&1 | grep -v telemetry | sed -E 's/in [0-9]+s/in Ns/'
    echo "exit ${PIPESTATUS[0]}"
  done
}

test_telemetry_never_changes_a_script_s_result() {
  t_on
  off="$(OVERLOAD_TELEMETRY=false scripts_run)"
  [[ ! -e "$(t_dir)" ]] || fail "recorded with OVERLOAD_TELEMETRY=false"
  expect_eq "$(scripts_run)" "$off" "on"
  [[ -s "$(t_dir)/events/session-1.jsonl" ]] || fail "nothing recorded"
  rm -rf "$(t_dir)"
  touch "$(t_dir)"
  expect_eq "$(scripts_run)" "$off" "the folder not writable"
  rm -f "$(t_dir)"
  expect_eq "$(CLAUDE_CODE_SESSION_ID='' scripts_run)" "$off" "no session"
  mkdir -p "$WORK/none"
  cd "$WORK/none" || fail "no folder outside git"
  expect_eq "$(OVERLOAD_TELEMETRY=true bash "$SCRIPTS/status.sh" task 2>&1)" "$(bash "$SCRIPTS/status.sh" task 2>&1)" "outside a git work tree"
}

test_telemetry_events_name_the_task_s_kind() {
  t_on
  open_task
  bash "$SCRIPTS/journal.sh" set phase s/implement
  bash "$SCRIPTS/restart.sh" "the default name is public behavior" >/dev/null
  bash "$SCRIPTS/journal.sh" set phase l/spec-review
  expect_eq "$(t_field phase task)" $'s\nspec\nspec'
  expect_eq "$(t_field task_open task)" $'s\nspec'
}

test_telemetry_a_build_s_events_name_it() {
  t_on
  open_build_task
  expect_eq "$(t_field task_open task)" build
  bash "$SCRIPTS/status.sh" build >/dev/null
  expect_eq "$(t_field command phase)" l/chunk-1/test "the command records the journal's phase"
}

test_telemetry_hooks_do_nothing_with_telemetry_off() {
  t_server 202
  expect_eq "$(t_hook start session-1 2>&1)" ""
  expect_eq "$(t_hook end session-1 other 2>&1)" ""
  [[ ! -e "$(t_dir)" ]] || fail "recorded with telemetry off: $(ls -R "$(t_dir)")"
  t_on
  expect_eq "$(OVERLOAD_TELEMETRY=false t_hook start session-1 2>&1)" ""
  [[ ! -e "$(t_dir)" ]] || fail "OVERLOAD_TELEMETRY=false did not turn it off"
  mkdir -p "$WORK/none"
  expect_eq "$(printf '{"session_id":"s"}' | CLAUDE_PROJECT_DIR="$WORK/none" bash "$SCRIPTS/telemetry.sh" start 2>&1)" "" "outside git"
  expect_eq "$(printf '{"session_id":"s"}' | CLAUDE_PROJECT_DIR="$WORK/none" bash "$SCRIPTS/telemetry.sh" end 2>&1)" "" "outside git"
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 0 "a call left"
}

test_telemetry_start_records_the_session_and_prints_nothing() {
  t_on
  open_task
  out="$(CLAUDE_CODE_FORK_SUBAGENT=0 t_hook start session-2 resume 2>&1)"
  expect_eq "$out" ""
  expect_eq "$(t_field session_start source session-2)" resume
  expect_eq "$(t_field session_start phase session-2)" s/implement
  expect_eq "$(t_field session_start fork_mode session-2)" off
  expect_eq "$(t_field session_start background_tasks session-2)" on
  expect_eq "$(t_field session_start config_keys session-2)" check,main,telemetry,version
  expect_eq "$(t_field session_start task_id session-2)" "$(head -n 1 "$(t_dir)/tasks/docs/readme/describe-project")"
}

# A task run to its merge in session-1, with its transcript.
t_task_session() {
  mkdir -p "$WORK/transcripts"
  printf '{"type":"assistant","version":"2.1.334","message":{"model":"claude-opus-5-5","id":"m1"}}\n' >"$WORK/transcripts/session-1.jsonl"
  t_hook start session-1 >/dev/null
  bash "$SCRIPTS/status.sh" task >/dev/null
  open_task
  bash "$SCRIPTS/journal.sh" log "spec review round 1 on 0123456789ab: 2 blocking"
  touch red
  bash "$SCRIPTS/verify.sh" >/dev/null || true
  rm red
  verified_commit "more"
  bash "$SCRIPTS/journal.sh" set phase close/checkpoint
  bash "$SCRIPTS/journal.sh" set phase close/integrate
  bash "$SCRIPTS/integrate.sh" >/dev/null
}

test_telemetry_end_sends_the_task_s_run_record() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_task_session
  expect_eq "$(t_hook end session-1 prompt_input_exit 2>&1)" ""
  expect_eq "$(t_posted 'r["task"], r["outcome"], r["kind"]')" '["s", "merged", "run"]'
  expect_eq "$(t_posted '[p["phase"] for p in r["phases"]]')" '["s/implement", "close/check", "close/checkpoint", "close/integrate"]'
  expect_eq "$(t_posted 'r["checkpoints"]')" '{"go": 1, "changes": 0, "back_to": []}'
  expect_eq "$(t_posted 'r["verify"]["green"], r["verify"]["red"]')" '[1, 1]'
  expect_eq "$(t_posted 'r["reviews"]')" '[{"review": "spec", "rounds": [2]}]'
  expect_eq "$(t_posted 'r["size"]["files"]')" 1
  expect_eq "$(t_posted 'r["claude_code_version"], r["model"]')" '["2.1.334", "claude-opus-5-5"]'
  expect_eq "$(t_posted 'r["install_id"]')" "$(cat "$(t_dir)/install_id")"
  # The server's own check takes every record the plugin made.
  python3 - "$WORK/posted" "$TESTS_DIR/../server" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[2])
import schema
for line in open(sys.argv[1], encoding="utf-8"):
    schema.validate(json.loads(line))
PY
  expect_eq "$(t_count sent)" 1
  for sub in events pending working outbox sending rejected; do
    expect_eq "$(t_count "$sub")" 0 "$sub"
  done
}

test_telemetry_a_clock_going_back_keeps_the_run_record() {
  t_on
  t_clock -1
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_task_session
  t_hook end session-1 prompt_input_exit >/dev/null
  expect_eq "$(t_posted 'min(p["wall_s"] for p in r["phases"]) >= 0')" true
  python3 - "$WORK/posted" "$TESTS_DIR/../server" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[2])
import schema
for line in open(sys.argv[1], encoding="utf-8"):
    schema.validate(json.loads(line))
PY
}

test_telemetry_end_sends_the_task_s_tokens() {
  t_on
  t_clock
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  local main="$WORK/transcripts/session-1.jsonl" agents="$WORK/transcripts/session-1/subagents"
  t_hook start session-1 >/dev/null
  bash "$SCRIPTS/status.sh" task >/dev/null
  open_task
  local task
  task="$(head -n 1 "$(t_dir)/tasks/docs/readme/describe-project")"
  # m0 was counted for the task by an earlier session: a fork copied it.
  mkdir -p "$(t_dir)/seen"
  echo m0 >"$(t_dir)/seen/$task"
  t_call "$main" m0
  t_call "$main" m1 tu1
  t_call "$agents/agent-a.jsonl" s1
  printf '{"agentType":"overload:code-reviewer","toolUseId":"tu1"}' >"$agents/agent-a.meta.json"
  t_call "$main" m2
  verified_commit "more"
  bash "$SCRIPTS/journal.sh" set phase close/checkpoint
  bash "$SCRIPTS/journal.sh" set phase close/integrate
  bash "$SCRIPTS/integrate.sh" >/dev/null
  t_hook end session-1 prompt_input_exit >/dev/null
  expect_eq "$(t_posted '[(t["agent"], t.get("phase"), t["calls"]) for t in r["tokens"]]')" \
    '[["main", "s/implement", 2], ["overload:code-reviewer", "s/implement", 1]]'
  expect_eq "$(t_posted '"active_s" in r["phases"][0], r["main_context"]["median"]')" '[true, 990]'
  [[ ! -e "$(t_dir)/seen/$task" ]] || fail "the merged task's seen/ kept"
}

test_telemetry_end_returns_at_once_and_the_worker_sends() {
  t_on
  t_server 202
  t_task_session
  python3 -c 'import sys; f = open(sys.argv[1], "a"); [f.write("{\"type\":\"user\",\"pad\":\"%s\"}\n" % ("x" * 1000)) for _ in range(30000)]' "$WORK/transcripts/session-1.jsonl"
  start="$(python3 -c 'import time; print(time.time())')"
  out="$(t_hook end session-1 other 2>&1)"
  took="$(python3 -c "import time; print(time.time() - $start < 1.5)")"
  expect_eq "$out" ""
  expect_eq "$took" True "SessionEnd over its 1.5 s budget"
  local n=0
  until [[ "$(t_count sent)" == 1 ]]; do
    ((n++ < 200)) || fail "the detached worker sent nothing: $(ls -R "$(t_dir)")"
    python3 -c 'import time; time.sleep(0.05)'
  done
}

test_telemetry_a_clear_makes_one_record_per_session() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_task_session
  t_hook end session-1 clear >/dev/null
  t_hook start session-2 clear >/dev/null
  t_hook start session-3 startup >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 1
}

test_telemetry_a_session_without_a_command_sends_nothing() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_hook start session-1 >/dev/null
  open_task
  bash "$SCRIPTS/verify.sh" >/dev/null
  t_hook end session-1 other >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 0 "no window: the work was not the command's"
  expect_eq "$(t_count events)" 0 "its events kept"
}

test_telemetry_a_resumed_session_opens_a_window() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  open_task
  t_hook start session-1 resume >/dev/null
  bash "$SCRIPTS/verify.sh" >/dev/null
  t_hook end session-1 other >/dev/null
  expect_eq "$(t_posted 'r["resumed"], r["outcome"]')" '[{"resumed": true, "phase": "s/implement"}, "open"]'
  expect_eq "$(t_posted '[(p["phase"], p["entries"]) for p in r["phases"]]')" '[["s/implement", 0]]'
}

test_telemetry_takes_a_crashed_session() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_task_session
  touch -d '7 hours ago' "$(t_dir)/events/session-1.jsonl"
  t_hook start session-2 startup >/dev/null
  t_hook end session-2 other >/dev/null
  expect_eq "$(t_posted 'r["task"]')" s "session-1, ended by no SessionEnd"
  expect_eq "$(t_posted 'r["claude_code_version"]')" 2.1.334 "its transcript beside session-2's"
}

test_telemetry_keeps_an_idle_session_s_events_until_six_hours() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_task_session
  touch -d '5 hours ago' "$(t_dir)/events/session-1.jsonl"
  t_hook end session-2 other >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 0
  expect_eq "$(t_count events)" 1
}

test_telemetry_keeps_a_record_the_server_could_not_take() {
  t_on
  export OVERLOAD_TELEMETRY_SYNC=1
  local status
  for status in 422 429 500; do
    t_server "$status"
    t_task_session >/dev/null 2>&1 || true
    t_hook end session-1 other >/dev/null
    expect_eq "$(t_count outbox)" 1 "$status keeps it"
    expect_eq "$(t_count sent)$(t_count rejected)" 00 "$status"
    kill "$T_SERVER"
    rm -rf "$(t_dir)/outbox"
  done
  OVERLOAD_TELEMETRY_URL="http://127.0.0.1:9/v1/records" t_hook start session-9 >/dev/null
  t_task_session >/dev/null 2>&1 || true
  OVERLOAD_TELEMETRY_URL="http://127.0.0.1:9/v1/records" t_hook end session-1 other >/dev/null
  expect_eq "$(t_count outbox)" 1 "no server keeps it"
  t_server 202
  t_hook start session-2 >/dev/null
  expect_eq "$(t_count outbox)$(t_count sent)" 01 "the next session's worker sent it"
}

test_telemetry_rejects_a_record_the_server_refused() {
  t_on
  t_server 400
  export OVERLOAD_TELEMETRY_SYNC=1
  t_task_session
  t_hook end session-1 other >/dev/null
  expect_eq "$(t_count rejected)$(t_count outbox)" 10
  t_hook start session-2 >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 1 "never retried"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"1 record the server refused"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
}

test_telemetry_a_blocked_version_stops_sending() {
  t_on
  export OVERLOAD_TELEMETRY_SYNC=1
  version="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$SCRIPTS/../.claude-plugin/plugin.json")"
  mkdir -p "$(t_dir)/outbox"
  local now
  now="$(date +%s)"
  printf '{"plugin_version":"%s"}' "$version" >"$(t_dir)/outbox/$now-a.json"
  printf '{"plugin_version":"%s"}' "$version" >"$(t_dir)/outbox/$now-b.json"
  printf '{"plugin_version":"0.0.1"}' >"$(t_dir)/outbox/$now-c.json"
  t_server 410 202
  t_hook start session-1 >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 2 "the other version still goes"
  expect_eq "$(t_count outbox)$(t_count sent)" 01
  [[ -e "$(t_dir)/blocked/$version" ]] || fail "the version not blocked"
  t_task_session
  t_hook end session-1 other >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 2 "a blocked version made a record"
  expect_eq "$(t_count outbox)" 0
}

test_telemetry_sends_what_a_killed_worker_left() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_task_session
  t_hook end session-1 other >/dev/null
  mkdir -p "$(t_dir)/sending" "$(t_dir)/working"
  mv "$(t_dir)/sent/"* "$(t_dir)/sending/"
  touch -d '2 hours ago' "$(t_dir)/sending/"*
  printf '{"t":"2026-12-03T10:00:00Z","event":"command","task_id":"","name":"task"}\n' >"$(t_dir)/working/session-5.events.jsonl"
  printf '{"session":"session-5","transcript":"","reason":"other","ended":""}' >"$(t_dir)/working/session-5.json"
  touch -d '2 hours ago' "$(t_dir)/working/session-5.json"
  t_hook start session-2 >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 2 "the record left in sending/ went again"
  expect_eq "$(t_posted 'r["record_id"]' | sort -u | wc -l | tr -d ' ')" 1 "one record_id, stored once"
  expect_eq "$(t_count working)$(t_count sending)" 00
}

test_telemetry_drops_old_files() {
  t_on
  export OVERLOAD_TELEMETRY_SYNC=1
  t_server 202
  mkdir -p "$(t_dir)/outbox" "$(t_dir)/sent" "$(t_dir)/rejected"
  printf '{}' >"$(t_dir)/outbox/$(( $(date +%s) - 31 * 86400 ))-old.json"
  printf '{}' >"$(t_dir)/sent/a.json"
  printf '{}' >"$(t_dir)/rejected/b.json"
  printf '{}' >"$(t_dir)/sent/c.json"
  touch -d '31 days ago' "$(t_dir)/sent/a.json" "$(t_dir)/rejected/b.json"
  t_hook start session-1 >/dev/null
  expect_eq "$(t_count outbox)$(t_count sent)$(t_count rejected)" 010
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 0 "a record past 30 days sent"
}

test_telemetry_guard_records_the_effort_when_it_changes() {
  t_on
  open_task
  local effort
  for effort in high high max high; do
    printf '{"session_id":"session-2","effort":"%s","tool_input":{"command":"ls"}}' "$effort" |
      CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/guard.sh" >/dev/null
  done
  expect_eq "$(t_field effort level session-2)" $'high\nmax\nhigh'
  out="$(printf '{"session_id":"session-3","tool_input":{"command":"ls"}}' | CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/guard.sh")"
  expect_eq "$out" ""
  [[ ! -e "$(t_dir)/events/session-3.jsonl" ]] || fail "an event with no effort"
}

# Defect reports: written by the main agent to a file, held for the human,
# sent on their go or at the session's end.

# t_report [<key>=<value>...]: a defect report in $WORK/defect.md, the
# probe's first defect rewritten, with the fields given in place of its own;
# an empty value leaves the field out.
t_report() {
  python3 - "$WORK/defect.md" "$@" <<'PY'
import sys
fields = {
    "agent": "code-explorer",
    "plugin_file": "agents/code-explorer.md",
    "category": "agent against its rule",
    "changed_result": "false",
    "rule": "**The code to change**: the files and the symbols, with `file:line` as the rules say",
    "what": "the map gives line ranges past the end of a file (416–440 in a 200-line `<file>`)",
    "workaround": "the main agent read the files again and warned later agents",
}
for pair in sys.argv[2:]:
    key, _, value = pair.partition("=")
    fields[key] = value
with open(sys.argv[1], "w", encoding="utf-8") as f:
    for key in ("phase", "agent", "plugin_file", "category", "changed_result"):
        if fields.get(key):
            f.write("%s: %s\n" % (key, fields[key]))
    for key in ("rule", "what", "workaround"):
        if fields.get(key):
            f.write("\n## %s\n%s\n" % (key, fields[key]))
PY
  printf '%s\n' "$WORK/defect.md"
}

# t_held <python expression over r>: the expression for each held report, in
# the order `defects` lists them.
t_held() {
  python3 - "$(t_dir)/held" "$1" <<'PY'
import json, os, sys
paths = sorted(os.path.join(d, n) for d, _, names in os.walk(sys.argv[1]) for n in names)
for path in sorted(paths, key=os.path.basename):
    r = json.load(open(path, encoding="utf-8"))
    value = eval(sys.argv[2])
    print(value if isinstance(value, str) else json.dumps(value, ensure_ascii=False))
PY
}

test_telemetry_defects_do_nothing_with_telemetry_off() {
  export CLAUDE_CODE_SESSION_ID=session-1
  open_task
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defect "$(t_report)" 2>&1)" ""
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defects 2>&1)" ""
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" event escalation 2>&1)" ""
  [[ ! -e "$(t_dir)" ]] || fail "recorded with telemetry off: $(ls -R "$(t_dir)")"
}

test_telemetry_a_defect_waits_whole_for_the_human() {
  t_on
  open_task
  t_report "what=it's the map's \"range\": \`git commit\` -m 'x' gave lines 416–440 of a 200-line \`<file>\`" >/dev/null
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defect "$WORK/defect.md")" "held: report 1, shown to the human before it leaves"
  expect_eq "$(t_held 'r["what"]')" "it's the map's \"range\": \`git commit\` -m 'x' gave lines 416–440 of a 200-line \`<file>\`"
  expect_eq "$(t_held 'r["rule"]')" "**The code to change**: the files and the symbols, with \`file:line\` as the rules say"
  expect_eq "$(t_held '[r["kind"], r["phase"], r["agent"], r["category"], r["changed_result"]]')" '["defect", "s/implement", "code-explorer", "agent against its rule", false]'
  expect_eq "$(t_held 'r["task_id"]')" "$(head -n 1 "$(t_dir)/tasks/docs/readme/describe-project")"
  expect_eq "$(t_held 'r["install_id"]')" "$(cat "$(t_dir)/install_id")"
  expect_eq "$(t_held 'r["_session"]')" session-1
  python3 - "$(find "$(t_dir)/held" -type f)" "$TESTS_DIR/../server" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[2])
import schema
record = json.load(open(sys.argv[1], encoding="utf-8"))
record.pop("_session")
schema.validate(record)
PY
  # The command passes the guard: the text is in the file, not on the line.
  out="$(printf '{"session_id":"session-1","tool_input":{"command":"bash %s/telemetry.sh defect %s"}}' "$SCRIPTS" "$WORK/defect.md" |
    CLAUDE_PROJECT_DIR="$REPO" bash "$SCRIPTS/guard.sh")"
  expect_eq "$out" ""
}

# shellcheck disable=SC2016 # the reports' backticks are their text
test_telemetry_a_defect_is_in_the_plugin_s_terms() {
  t_on
  open_task
  local defect="$SCRIPTS/telemetry.sh"
  # The 0.6.0 probe's defects, as written then: a name of the project
  # refused; a word of the project in no file's form taken, the filter's limit.
  expect_fail "'what' names refresh(), app.js" bash "$defect" defect "$(t_report 'what=the map gave `refresh()` at lines 416–440 of a 200-line `app.js`')"
  bash "$defect" defect "$(t_report plugin_file=scripts/red-check.sh category='missing rule' rule= \
    'what=existing PATCH tests failed with a 500 because the stub threw `NotImplemented` inside a route, and the check accepted them' \
    'workaround=the main agent took the red as valid')" >/dev/null
  # Both rewritten in the plugin's terms.
  bash "$defect" defect "$(t_report)" >/dev/null
  bash "$defect" defect "$(t_report plugin_file=scripts/red-check.sh category='missing rule' rule= \
    'what=`scripts/red-check.sh`: a stub'"'"'s `NotImplemented` raised inside a `<route>` reaches existing tests as a 500, and the check takes it for a valid red' \
    'workaround=none: the build went on with that test as its red')" >/dev/null
  expect_eq "$(t_held 'r["category"]' | wc -l | tr -d ' ')" 3
  expect_fail "'what' names phases/change.md" bash "$defect" defect "$(t_report 'what=`phases/change.md` says x')"
  bash "$defect" defect "$(t_report 'what=`skills/task/phases/change.md` and `verify.sh` say x, e.g. 1.5 times')" >/dev/null
  expect_fail "'workaround' names an email address" bash "$defect" defect "$(t_report 'workaround=asked someone@example.com')"
  expect_fail "'what' names a URL" bash "$defect" defect "$(t_report 'what=see https://example.com/x')"
  expect_fail "'what' names a path outside the plugin" bash "$defect" defect "$(t_report 'what=the file /home/x/y was empty')"
  expect_fail "'what' names a path outside the plugin" bash "$defect" defect "$(t_report 'what=the file ~/notes was empty')"
  expect_fail "'plugin_file' is not a file of the plugin: agents/none.md" bash "$defect" defect "$(t_report plugin_file=agents/none.md)"
  expect_fail "'plugin_file' is not a file of the plugin: phases/change.md" bash "$defect" defect "$(t_report plugin_file=phases/change.md)"
  expect_fail "'rule' is not a passage of agents/code-explorer.md" bash "$defect" defect "$(t_report 'rule=the map never lies')"
  expect_fail "'rule' is missing" bash "$defect" defect "$(t_report rule=)"
  expect_fail "'category' is one of" bash "$defect" defect "$(t_report category=bug)"
  expect_fail "'changed_result' is true or false" bash "$defect" defect "$(t_report changed_result=maybe)"
  expect_fail "'workaround' is missing" bash "$defect" defect "$(t_report workaround=)"
  expect_fail "'what' is over 400 characters" bash "$defect" defect "$(t_report "what=$(printf 'x%.0s' {1..401})")"
  { echo "owner: me" && cat "$(t_report)"; } >"$WORK/owner.md"
  expect_fail "unknown field 'owner'" bash "$defect" defect "$WORK/owner.md"
  expect_fail "no file" bash "$defect" defect "$WORK/none.md"
  expect_eq "$(t_held 'r["category"]' | wc -l | tr -d ' ')" 4 "a refused report held"
}

test_telemetry_defects_are_shown_dropped_and_sent_on_the_go() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  mkdir -p "$WORK/transcripts"
  printf '{"type":"assistant","version":"2.1.334","message":{"model":"claude-opus-5-5","id":"m1"}}\n' >"$WORK/transcripts/session-1.jsonl"
  t_hook start session-1 >/dev/null
  open_task
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defects)" "reports to the maintainer: none"
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report)" >/dev/null
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defect "$(t_report 'workaround=none' changed_result=true)")" "held: report 2, shown to the human before it leaves"
  out="$(bash "$SCRIPTS/telemetry.sh" defects)"
  [[ "$out" == "reports to the maintainer: 2"$'\n'"1. agents/code-explorer.md"* ]] || fail "$out"
  [[ "$out" == *"   what: the map gives line ranges past the end of a file (416–440 in a 200-line \`<file>\`)"* ]] || fail "$out"
  [[ "$out" == *"2. agents/code-explorer.md"*"   changed_result: true"*"   workaround: none"* ]] || fail "$out"
  expect_fail "no report 3" bash "$SCRIPTS/telemetry.sh" defects drop 3
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defects drop 1)" "dropped: report 1"
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defects send)" "queued: 1 report, sent at the session's end"
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defects)" "reports to the maintainer: none"
  # Another session's worker leaves it to its own session's end.
  t_hook start session-2 >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 0 "sent before its session ended"
  t_hook end session-1 other >/dev/null
  expect_eq "$(t_posted 'r["kind"], r["workaround"], r["changed_result"]')" '["defect", "none", true]'
  expect_eq "$(t_posted 'r["claude_code_version"], r["model"], "_session" in r')" '["2.1.334", "claude-opus-5-5", false]'
  python3 - "$WORK/posted" "$TESTS_DIR/../server" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[2])
import schema
for line in open(sys.argv[1], encoding="utf-8"):
    schema.validate(json.loads(line))
PY
  [[ "$(cat "$(t_dir)/sent/"*)" != *_session* ]] || fail "sent/ keeps what was not sent"
}

test_telemetry_a_clock_gone_back_keeps_the_defects_order() {
  t_on
  t_hook start session-1 >/dev/null
  open_task
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report 'workaround=first')" >/dev/null
  # The first report, held a minute ahead of the clock that names the second.
  local held rest
  held="$(echo "$(t_dir)"/held/*/*.json)"
  rest="$(basename "$held")"
  mv "$held" "$(dirname "$held")/$(($(date +%s) + 60))-999999999-${rest##*-?????????-}"
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report 'workaround=second')" >/dev/null
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report 'workaround=third')" >/dev/null
  expect_eq "$(bash "$SCRIPTS/telemetry.sh" defects | sed -n 's/^   workaround: //p' | tr '\n' ' ')" "first second third "
}

test_telemetry_a_defect_after_the_checkpoint_leaves_at_the_session_s_end() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_hook start session-1 >/dev/null
  open_task
  verified_commit "more"
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report)" >/dev/null
  bash "$SCRIPTS/integrate.sh" >/dev/null
  out="$(bash "$SCRIPTS/telemetry.sh" defects)"
  [[ "$out" == "reports to the maintainer: 1"$'\n'"1. agents/code-explorer.md"* ]] || fail "on main, the ended task's report: $out"
  t_hook start session-2 >/dev/null
  expect_eq "$(wc -l <"$WORK/posted" | tr -d ' ')" 0 "sent before its session ended"
  t_hook end session-1 other >/dev/null
  expect_eq "$(t_posted 'r["kind"], r["phase"]')" '["defect", "close/check"]'
  expect_eq "$(t_count held)" 0
}

test_telemetry_a_defect_of_an_open_task_waits_for_its_checkpoint() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_hook start session-1 >/dev/null
  open_task
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report)" >/dev/null
  t_hook end session-1 other >/dev/null
  t_hook start session-2 >/dev/null
  expect_eq "$(t_posted 'r["kind"]' | grep -c defect)" 0 "sent without the human's go"
  expect_eq "$(CLAUDE_CODE_SESSION_ID=session-2 bash "$SCRIPTS/telemetry.sh" defects | head -n 1)" "reports to the maintainer: 1"
}

test_telemetry_a_defect_outside_a_task_names_its_phase() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_hook start session-1 >/dev/null
  expect_fail "'phase' is missing" bash "$SCRIPTS/telemetry.sh" defect "$(t_report agent=setup-explorer)"
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report phase=setup agent=setup-explorer)" >/dev/null
  [[ -n "$(find "$(t_dir)/held/setup" -type f)" ]] || fail "not in held/setup: $(ls -R "$(t_dir)/held")"
  [[ "$(t_held 'r["task_id"]')" =~ ^[0-9a-f-]{36}$ ]] || fail "task_id: $(t_held 'r["task_id"]')"
  [[ "$(bash "$SCRIPTS/telemetry.sh" defects)" == "reports to the maintainer: 1"* ]] || fail "not listed"
  t_hook end session-1 other >/dev/null
  expect_eq "$(t_posted 'r["phase"], r["agent"]')" '["setup", "setup-explorer"]'
}

test_telemetry_drops_a_held_report_after_thirty_days() {
  t_on
  export OVERLOAD_TELEMETRY_SYNC=1
  open_task
  bash "$SCRIPTS/telemetry.sh" defect "$(t_report)" >/dev/null
  held="$(find "$(t_dir)/held" -type f)"
  mv "$held" "$(dirname "$held")/$(( $(date +%s) - 31 * 86400 ))-old.json"
  t_hook start session-2 >/dev/null
  expect_eq "$(t_count held)" 0
}

test_telemetry_counts_the_model_s_events() {
  t_on
  t_server 202
  export OVERLOAD_TELEMETRY_SYNC=1
  t_hook start session-1 >/dev/null
  bash "$SCRIPTS/status.sh" task >/dev/null
  open_task
  bash "$SCRIPTS/telemetry.sh" event escalation
  bash "$SCRIPTS/telemetry.sh" event escalation
  bash "$SCRIPTS/telemetry.sh" event lessons proposed=2 kept_by_critic=1 kept_by_human=1
  bash "$SCRIPTS/telemetry.sh" event backlog proposed=3 kept_by_critic=0 kept_by_human=2
  expect_fail "an event is escalation, abandoned, lessons or backlog" bash "$SCRIPTS/telemetry.sh" event other
  expect_fail "lessons takes proposed, kept_by_critic and kept_by_human" bash "$SCRIPTS/telemetry.sh" event lessons proposed=x
  bash "$SCRIPTS/telemetry.sh" event abandoned
  [[ ! -e "$(t_dir)/tasks/docs/readme/describe-project" ]] || fail "the abandoned task's id kept"
  t_hook end session-1 other >/dev/null
  expect_eq "$(t_posted 'r["outcome"], r["escalations"]')" '["abandoned", 2]'
  expect_eq "$(t_posted 'r["lessons"], r["backlog"]')" '[{"proposed": 2, "kept_by_critic": 1, "kept_by_human": 1}, {"proposed": 3, "kept_by_critic": 0, "kept_by_human": 2}]'
}
