# shellcheck shell=bash
# Tests of the plan: the task that writes it, the items that build it.

PLAN=.workflow/plans/p.md

# write_plan <status>: a plan of two items, the second depending on the first.
write_plan() {
  mkdir -p .workflow/plans
  cat >"$PLAN" <<EOF
---
status: $1
inputs: none
---

# Greet by name, with a default

## Requirements

### Greet
- GREET-01. Greet by name. — verify: test
- GREET-02. Greet with a default name. — verify: test; acceptance

## Items
- [ ] 1. Name (S estimated): greet by name; covers GREET-01; depends on —
- [ ] 2. Default (L estimated): the default name; covers GREET-02; depends on 1

## Acceptance
- [ ] GREET-02: a fresh clone; run greet without a name; it says hello, world.
EOF
}

plan_on_main() {
  write_plan "${1:-approved}"
  git add -A && git commit -qm "docs(greet): plan"
}

tick_item() {
  sed -i.bak "s/^- \[ \] $1\./- [x] $1./" "$PLAN" && rm -f "$PLAN.bak"
}

# plan_task: a plan task at its checkpoint, its plan approved and verified.
plan_task() {
  bash "$SCRIPTS/branch.sh" P docs/greet/plan "$(intent)" >/dev/null
  write_plan approved
  bash "$SCRIPTS/journal.sh" set plan "$PLAN"
  bash "$SCRIPTS/journal.sh" set phase p/checkpoint
  bash "$SCRIPTS/verify.sh" >/dev/null
}

# leave_task: back on main, the task's branch deleted with its journal.
leave_task() {
  local branch
  branch="$(git branch --show-current)"
  rm -f .workflow/journal.md
  git switch -q -f main
  git branch -q -D "$branch"
}

open_item() {
  bash "$SCRIPTS/branch.sh" "$1" "$2" "$(intent)" --item "$PLAN" "$3"
}

# item_spec <status> <item> [<chunk mark>]: the journal's spec, of an item.
item_spec() {
  mkdir -p .workflow/specs
  printf -- '---\nstatus: %s\nplan: %s\nitem: %s\n---\n\n# Default\n\n## Chunks\n- [%s] 1. Default (test-first): a.ts\n' \
    "$1" "$PLAN" "$2" "${3:- }" >.workflow/specs/s.md
}

integrate_now() {
  bash "$SCRIPTS/journal.sh" set phase close/integrate
  bash "$SCRIPTS/integrate.sh"
}

verified_change() {
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message "$1")" >/dev/null
}

test_branch_opens_a_plan_task_unless_a_plan_is_open() {
  out="$(bash "$SCRIPTS/branch.sh" P docs/greet/plan "$(intent)")"
  [[ "$out" == *"tier P"* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" P
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" p/plan
  expect_eq "$(bash "$SCRIPTS/journal.sh" get command)" task
  leave_task
  plan_on_main
  expect_fail "a plan is open already, $PLAN: one plan at a time" bash "$SCRIPTS/branch.sh" P docs/greet/other "$(intent)"
  expect_fail "the tier is S, L, P (a plan) or D (a drop)" bash "$SCRIPTS/branch.sh" X docs/greet/other "$(intent)"
  sed -i.bak 's/^status: approved/status: done/' "$PLAN" && rm "$PLAN.bak"
  git commit -qam "docs(greet): plan done"
  bash "$SCRIPTS/branch.sh" P docs/greet/other "$(intent)" >/dev/null || fail "a done plan blocks a new one"
}

test_plan_check_prints_the_counts_or_each_problem() {
  write_plan draft
  expect_eq "$(bash "$SCRIPTS/plan.sh" check "$PLAN")" "2 requirements, 2 items (0 ticked), 1 acceptance steps (0 passed)"
  sed -i.bak 's/covers GREET-02/covers GREET-03/' "$PLAN" && rm "$PLAN.bak"
  expect_fail "spec.py: $PLAN: item 2 names GREET-03, no requirement of the plan" bash "$SCRIPTS/plan.sh" check "$PLAN"
  expect_fail "GREET-02 is covered by no item" bash "$SCRIPTS/plan.sh" check "$PLAN"
  expect_fail "Usage" bash "$SCRIPTS/plan.sh"
  expect_fail "No such file" bash "$SCRIPTS/plan.sh" check .workflow/plans/none.md
}

test_commit_closes_a_plan_task_once_its_plan_is_approved() {
  plan_task
  sed -i.bak 's/^status: approved/status: draft/' "$PLAN" && rm "$PLAN.bak"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): draft')")"
  [[ "$out" == *"phase stays p/checkpoint: the commit holds no plan with 'status: approved'"* ]] || fail "$out"
  sed -i.bak 's/^status: draft/status: approved/' "$PLAN" && rm "$PLAN.bak"
  tick_item 1
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): ticked')")"
  [[ "$out" == *"phase stays p/checkpoint: item 1 is ticked: a plan reaches main with no item ticked"* ]] || fail "$out"
  sed -i.bak 's/^- \[x\] 1\./- [ ] 1./; s/covers GREET-02/covers GREET-03/' "$PLAN" && rm "$PLAN.bak"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): broken')")"
  [[ "$out" == *"phase stays p/checkpoint"*"item 2 names GREET-03"* ]] || fail "$out"
  sed -i.bak 's/covers GREET-03/covers GREET-02/' "$PLAN" && rm "$PLAN.bak"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): plan')")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
}

test_a_plan_task_closes_as_docs_only_and_integrates() {
  slow_check
  mkdir -p docs/adr
  echo "# 0000 template" >docs/adr/0000-template.md
  set_config rules 'CLAUDE.md, docs/adr/'
  git add -A && git commit -qm "chore(repo): decision records"
  plan_task
  echo "# 0001 greet" >docs/adr/0001-greet.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): plan')" >/dev/null
  echo slow-red >>.git/info/exclude
  touch slow-red
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"verify: green"*"docs only"*"phase: close/write"* ]] || fail "$out"
  out="$(integrate_now)"
  [[ "$out" == *"integrated 'docs/greet/plan'"* ]] || fail "$out"
  expect_eq "$(git show "main:$PLAN" | sed -n 2p)" "status: approved"
}

test_integrate_refuses_a_plan_not_approved_ticked_or_beside_another() {
  plan_task
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): plan')" >/dev/null
  sed -i.bak 's/^status: approved/status: draft/' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): draft'
  expect_fail "$PLAN is not 'status: approved'" integrate_now
  sed -i.bak 's/^status: draft/status: approved/' "$PLAN" && rm "$PLAN.bak"
  tick_item 1
  verified_change 'docs(greet): ticked'
  expect_fail "item 1 of $PLAN is ticked: a plan reaches main with no item ticked" integrate_now
  sed -i.bak 's/^- \[x\] 1\./- [ ] 1./' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): unticked'
  git switch -q main
  mkdir -p .workflow/plans
  git show "docs/greet/plan:$PLAN" >.workflow/plans/other.md
  git add -A && git commit -qm "docs(other): plan"
  git switch -q docs/greet/plan
  bash "$SCRIPTS/sync.sh" >/dev/null
  verified_change "Merge branch 'main'"
  expect_fail "a plan is open on main already, .workflow/plans/other.md: one plan at a time" integrate_now
}

test_branch_opens_an_item_of_the_open_plan() {
  plan_on_main
  out="$(open_item S feature/greet/name 1)"
  [[ "$out" == *"item 1 of $PLAN"* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get plan)" "$PLAN"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get item)" 1
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" S
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" s/implement
  expect_eq "$(cat .git/overload/items/feature/greet/name)" "$PLAN	1	task"
}

test_branch_refuses_an_item_that_cannot_open() {
  expect_fail "$PLAN is not a file on main" open_item S feature/greet/name 1
  plan_on_main draft
  expect_fail "$PLAN is not 'status: approved' but 'draft'" open_item S feature/greet/name 1
  sed -i.bak 's/^status: draft/status: approved/' "$PLAN" && rm "$PLAN.bak"
  git commit -qam "docs(greet): approve"
  expect_fail "item 2 depends on item 1, not ticked yet" open_item L feature/greet/default 2
  expect_fail "item 9 is not in the plan" open_item S feature/greet/name 9
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" S feature/greet/name "$(intent)" --item "$PLAN"
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" P docs/greet/plan "$(intent)" --item "$PLAN" 1
  open_item S feature/greet/name 1 >/dev/null
  rm .workflow/journal.md
  git switch -q main
  expect_fail "item 1 of $PLAN is open on branch feature/greet/name: one item at a time" open_item S feature/greet/again 1
  expect_eq "$(git branch --show-current)" main
  git branch -q -D feature/greet/name
  open_item S feature/greet/again 1 >/dev/null || fail "the record of a deleted branch still counts"
}

test_a_deleted_branch_s_item_does_not_pass_to_a_task_of_the_same_name() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  rm .workflow/journal.md
  git switch -q main
  git branch -q -D feature/greet/name
  open_task feature/greet/name
  [[ ! -e .git/overload/items/feature/greet/name ]] || fail "a task of no item works item 1"
}

test_plan_item_says_whether_a_task_can_open_an_item() {
  plan_on_main
  expect_eq "$(bash "$SCRIPTS/plan.sh" item "$PLAN" 1)" "item 1 (S estimated), Name: a task can open it"
  expect_fail "item 2 depends on item 1, not ticked yet" bash "$SCRIPTS/plan.sh" item "$PLAN" 2
  open_item S feature/greet/name 1 >/dev/null
  rm .workflow/journal.md
  git switch -q main
  expect_fail "item 1 of $PLAN is open on branch feature/greet/name" bash "$SCRIPTS/plan.sh" item "$PLAN" 1
}

test_status_shows_the_open_plan_and_the_command_of_its_next_item() {
  [[ "$(bash "$SCRIPTS/status.sh")" == *"- open plan: none"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
  plan_on_main
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- open plan: $PLAN, 2 requirements, 2 items (0 ticked), 1 acceptance steps (0 passed)"* ]] || fail "$out"
  [[ "$out" == *"  - next: item 1 (S estimated), Name → /overload:task $PLAN 1"* ]] || fail "$out"
  open_item S feature/greet/name 1 >/dev/null
  rm .workflow/journal.md
  git switch -q main
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"  - next: item 1 (S estimated), Name: open on branch feature/greet/name, where /overload:task resumes it"* ]] || fail "$out"
  git branch -q -D feature/greet/name
  tick_item 1
  item_spec approved 2
  git add -A && git commit -qm "docs(greet): item 2's spec"
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"  - next: item 2 (L estimated), Default: its spec .workflow/specs/s.md is approved → /overload:build .workflow/specs/s.md"* ]] || fail "$out"
  tick_item 2
  git commit -qam "docs(greet): item 2 built"
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"  - every item ticked → its acceptance: /overload:build $PLAN"* ]] || fail "$out"
  sed -i.bak 's/covers GREET-02/covers GREET-03/' "$PLAN" && rm "$PLAN.bak"
  git commit -qam "docs(greet): broken"
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- open plan: $PLAN, refused:"*"item 2 names GREET-03"* ]] || fail "$out"
}

test_integrate_an_s_item_needs_its_tick_and_ticks_no_other_item() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  expect_fail "item 1 of $PLAN is not ticked: the task's last commit ticks it" integrate_now
  tick_item 1
  tick_item 2
  verified_change 'docs(greet): tick'
  expect_refusal "the task ticks item 2 of $PLAN, which is not its own: the task that ends an item ticks it."
  sed -i.bak 's/^- \[x\] 2\./- [ ] 2./' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): untick 2'
  out="$(integrate_now)"
  [[ "$out" == *"integrated"* ]] || fail "$out"
  [[ ! -e .git/overload/items/feature/greet/name ]] || fail "the item's record outlives its branch"
}

test_integrate_an_item_s_spec_task_leaves_the_item_open() {
  plan_on_main
  open_item L feature/greet/name 1 >/dev/null
  item_spec approved 2
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
  bash "$SCRIPTS/journal.sh" set phase l/checkpoint
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): spec')")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
  expect_fail ".workflow/specs/s.md names item 2 of $PLAN, not the task's: plan: $PLAN and item: 1" integrate_now
  item_spec approved 1
  tick_item 1
  verified_change 'docs(greet): spec of item 1'
  expect_fail "item 1 of $PLAN is ticked: the build of its spec ticks it" integrate_now
  sed -i.bak 's/^- \[x\] 1\. Name (S estimated)/- [ ] 1. Name (L estimated)/' "$PLAN" && rm "$PLAN.bak"
  bash "$SCRIPTS/verify.sh" --integrate >/dev/null
  [[ "$(bash "$SCRIPTS/verify.sh" --integrate)" == *"docs only"* ]] || fail "the tier's correction is a doc of the spec's task"
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): item 1 is L')" >/dev/null
  out="$(integrate_now)"
  [[ "$out" == *"integrated"* ]] || fail "$out"
}

# item_spec_on_main: the plan, and the approved spec of its item 1, on main.
item_spec_on_main() {
  plan_on_main
  item_spec approved 1
  git add -A && git commit -qm "docs(greet): item 1's spec"
}

test_branch_builds_an_item_s_spec_and_watches_its_plan() {
  item_spec_on_main
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
  expect_eq "$(bash "$SCRIPTS/journal.sh" get plan)" "$PLAN"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get item)" 1
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/chunk-1/test
  expect_eq "$(cat .git/overload/items/feature/greet/build)" "$PLAN	1	build"
  leave_task
  sed -i.bak 's/the default name;/the default name, from the config;/' "$PLAN" && rm "$PLAN.bak"
  git commit -qam "docs(greet): revise item 2"
  out="$(bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md)"
  [[ "$out" == *"main changed the spec's files since its approval: $PLAN"* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/expiry
  leave_task
  open_item S feature/greet/other 1 >/dev/null 2>&1 && fail "an item with its spec approved opened as a task"
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
  rm .workflow/journal.md
  git switch -q main
  expect_fail "item 1 of $PLAN is open on branch feature/greet/build: one item at a time" \
    bash "$SCRIPTS/branch.sh" --build feature/greet/again .workflow/specs/s.md
}

test_integrate_a_build_of_an_item_needs_its_tick() {
  item_spec_on_main
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
  item_spec "done" 1 x
  verified_change 'feat(greet): default'
  expect_fail "item 1 of $PLAN is not ticked: the task's last commit ticks it" integrate_now
  tick_item 1
  verified_change 'docs(greet): tick item 1'
  out="$(integrate_now)"
  [[ "$out" == *"integrated"* ]] || fail "$out"
}

# The revision of the plan that the task ending an item writes: an S on an
# item, or the build of an item's spec.

# add_item <line>: an item added after item 2.
add_item() {
  printf '%s\n' "$1" >"$WORK/item"
  sed -i.bak "/^- \[.\] 2\./r $WORK/item" "$PLAN" && rm "$PLAN.bak"
}

change_item_2() {
  sed -i.bak 's/the default name;/the default name, from the config;/' "$PLAN" && rm "$PLAN.bak"
}

remove_item_2() {
  sed -i.bak '/^- \[ \] 2\./d' "$PLAN" && rm "$PLAN.bak"
}

# plan_of_three_on_main: the plan with a third item that closes GREET-02, so
# that item 2 can go.
plan_of_three_on_main() {
  write_plan approved
  add_item "- [ ] 3. Docs (S estimated): the README; covers GREET-02; closes GREET-02; depends on 1"
  bash "$SCRIPTS/plan.sh" check "$PLAN" >/dev/null || fail "the plan of three items is refused"
  git add -A && git commit -qm "docs(greet): plan"
}

# expect_refusal <text>: integrate refuses with the text, main left as it was.
expect_refusal() {
  local before
  before="$(git rev-parse main)"
  expect_fail "$1" integrate_now
  expect_eq "$(git rev-parse main)" "$before" "main moved on a refusal"
}

# expect_integrated: integrate takes the branch, and main holds its plan.
expect_integrated() {
  local out want
  want="$(cat "$PLAN")"
  out="$(integrate_now 2>&1)" || fail "$out"
  [[ "$out" == *"integrated"* ]] || fail "$out"
  expect_eq "$(git show "main:$PLAN")" "$want"
}

# revise_and_add: item 2's text changed and item 3 added, item 1 ticked.
revise_and_add() {
  change_item_2
  add_item "- [ ] 3. Polish (S estimated): polish; depends on —"
  tick_item 1
  bash "$SCRIPTS/plan.sh" check "$PLAN" >/dev/null || fail "the revised plan is refused"
  verified_change 'docs(greet): revise the plan'
}

# expect_three_items_on_main: what revise_and_add wrote, on main.
expect_three_items_on_main() {
  local plan
  plan="$(git show "main:$PLAN")"
  [[ "$plan" == *"- [x] 1. Name"* ]] || fail "$plan"
  [[ "$plan" == *"- [ ] 2. Default (L estimated): the default name, from the config;"* ]] || fail "$plan"
  [[ "$plan" == *"- [ ] 3. Polish (S estimated): polish;"* ]] || fail "$plan"
}

test_integrate_an_ending_s_item_takes_its_plan_revision() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  revise_and_add
  expect_integrated
  expect_three_items_on_main
}

test_integrate_an_ending_build_takes_its_plan_revision() {
  item_spec_on_main
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
  item_spec "done" 1 x
  verified_change 'feat(greet): name'
  revise_and_add
  expect_integrated
  expect_three_items_on_main
}

test_integrate_an_ending_build_ticks_no_other_item() {
  item_spec_on_main
  bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md >/dev/null
  item_spec "done" 1 x
  verified_change 'feat(greet): name'
  tick_item 1
  tick_item 2
  verified_change 'docs(greet): tick items 1 and 2'
  expect_refusal "the task ticks item 2 of $PLAN, which is not its own: the task that ends an item ticks it."
}

test_integrate_an_ending_task_removes_an_item_nobody_started() {
  plan_of_three_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  remove_item_2
  tick_item 1
  verified_change 'docs(greet): remove item 2'
  expect_integrated
  [[ "$(git show "main:$PLAN")" != *"2. Default"* ]] || fail "item 2 is still on main"
}

test_integrate_an_ending_task_ticks_no_item_it_adds() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  add_item "- [x] 3. Polish (S estimated): polish; depends on —"
  tick_item 1
  verified_change 'docs(greet): add item 3 ticked'
  expect_refusal "the task ticks item 3 of $PLAN, which is not its own: the task that ends an item ticks it."
}

test_integrate_an_ending_task_refuses_an_item_open_on_another_branch() {
  plan_of_three_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  # branch.sh opens one item at a time: the other branch and its record by hand.
  git branch feature/greet/default
  printf '%s\t2\ttask\n' "$PLAN" >.git/overload/items/feature/greet/default
  change_item_2
  tick_item 1
  verified_change 'docs(greet): change item 2'
  expect_refusal "item 2 of $PLAN is open on branch feature/greet/default: a revision changes no item a task works."
  remove_item_2
  verified_change 'docs(greet): remove item 2'
  expect_refusal "item 2 of $PLAN is open on branch feature/greet/default: a revision changes no item a task works."
}

test_integrate_an_ending_task_changes_an_item_beside_another_open_on_a_branch() {
  plan_of_three_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  # Item 3 is open, its branch and record by hand; the revision changes item 2.
  git branch feature/greet/docs
  printf '%s\t3\ttask\n' "$PLAN" >.git/overload/items/feature/greet/docs
  change_item_2
  tick_item 1
  verified_change 'docs(greet): change item 2'
  expect_integrated
}

test_integrate_a_revision_task_changes_an_item_beside_another_open_on_a_branch() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  rm .workflow/journal.md
  git switch -q main
  change_task P docs/greet/revise "$PLAN" >/dev/null
  change_item_2
  at_checkpoint p/checkpoint >/dev/null
  expect_integrated
}

# A spec whose path git quotes in a listing without -z.
ACCENTED_SPEC=.workflow/specs/caffè.md

# item_2_s_spec_on_main [<status>] [<path>]: item 2's spec, committed on the
# branch checked out, which is main.
item_2_s_spec_on_main() {
  local path="${2:-.workflow/specs/s.md}"
  item_spec "${1:-approved}" 2
  [[ "$path" == .workflow/specs/s.md ]] || mv .workflow/specs/s.md "$path"
  git add "$path" && git commit -qm "docs(greet): item 2's spec"
}

# s_item_before_item_2_s_spec [<status>] [<path>]: an S on item 1, opened
# before main holds item 2's spec, which it takes in with sync.sh.
s_item_before_item_2_s_spec() {
  plan_of_three_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  git switch -q main
  item_2_s_spec_on_main "$@"
  git switch -q feature/greet/name
  bash "$SCRIPTS/sync.sh" >/dev/null
  verified_change "Merge branch 'main'"
}

test_integrate_an_ending_task_removes_no_item_with_an_approved_spec() {
  s_item_before_item_2_s_spec
  remove_item_2
  tick_item 1
  verified_change 'docs(greet): remove item 2'
  expect_refusal "item 2 of $PLAN goes, and main holds its spec .workflow/specs/s.md approved: a task of its own removes it, /overload:task $PLAN."
}

# item_3_s_spec_on_main [<path>]: the approved spec of item 3, committed on the
# branch checked out, which is main.
item_3_s_spec_on_main() {
  local path="${1:-.workflow/specs/s.md}"
  item_spec approved 3
  [[ "$path" == .workflow/specs/s.md ]] || mv .workflow/specs/s.md "$path"
  git add "$path" && git commit -qm "docs(greet): item 3's spec"
}

test_integrate_an_ending_task_removes_an_item_beside_another_item_s_approved_spec() {
  plan_of_three_on_main
  # branch.sh opens no item beside a started one: item 3's spec reaches main
  # after the S opens.
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  git switch -q main
  item_3_s_spec_on_main
  git switch -q feature/greet/name
  bash "$SCRIPTS/sync.sh" >/dev/null
  verified_change "Merge branch 'main'"
  remove_item_2
  tick_item 1
  verified_change 'docs(greet): remove item 2'
  expect_integrated
  [[ "$(git show "main:$PLAN")" != *"2. Default"* ]] || fail "item 2 is still on main"
}

test_integrate_an_ending_task_removes_an_item_whose_spec_is_dropped() {
  s_item_before_item_2_s_spec dropped
  remove_item_2
  tick_item 1
  verified_change 'docs(greet): remove item 2'
  expect_integrated
  [[ "$(git show "main:$PLAN")" != *"2. Default"* ]] || fail "item 2 is still on main"
}

test_integrate_an_ending_task_removes_no_item_with_an_approved_spec_at_a_non_ascii_path() {
  s_item_before_item_2_s_spec approved "$ACCENTED_SPEC"
  remove_item_2
  tick_item 1
  verified_change 'docs(greet): remove item 2'
  expect_refusal "item 2 of $PLAN goes, and main holds its spec $ACCENTED_SPEC approved: a task of its own removes it, /overload:task $PLAN."
}

test_integrate_a_revision_task_removes_no_item_without_dropping_its_spec_at_a_non_ascii_path() {
  plan_of_three_on_main
  item_2_s_spec_on_main approved "$ACCENTED_SPEC"
  change_task P docs/greet/revise "$PLAN" >/dev/null
  remove_item_2
  at_checkpoint p/checkpoint >/dev/null
  expect_refusal "item 2 of $PLAN goes, and main holds its spec $ACCENTED_SPEC approved: drop it in this task"
}

test_integrate_a_revision_task_edits_no_spec_of_another_item_at_a_non_ascii_path() {
  plan_of_three_on_main
  item_3_s_spec_on_main "$ACCENTED_SPEC"
  change_task P docs/greet/revise "$PLAN" >/dev/null
  change_item_2
  printf '\nOne more line.\n' >>"$ACCENTED_SPEC"
  at_checkpoint p/checkpoint >/dev/null
  expect_refusal "the task changes $ACCENTED_SPEC, which is not the spec of an item it changes or removes"
}

test_integrate_a_revision_task_only_drops_a_removed_item_s_spec_at_a_non_ascii_path() {
  plan_of_three_on_main
  item_2_s_spec_on_main approved "$ACCENTED_SPEC"
  change_task P docs/greet/revise "$PLAN" >/dev/null
  remove_item_2
  drop_doc "$ACCENTED_SPEC"
  at_checkpoint p/checkpoint >/dev/null
  expect_refusal "the task changes $ACCENTED_SPEC, which it may only drop, with its reason"
}

test_integrate_a_revision_task_drops_a_removed_item_s_spec_at_a_non_ascii_path() {
  plan_of_three_on_main
  item_2_s_spec_on_main approved "$ACCENTED_SPEC"
  change_task P docs/greet/revise "$PLAN" >/dev/null
  remove_item_2
  drop_doc "$ACCENTED_SPEC" "Item 2 of the plan is gone."
  at_checkpoint p/checkpoint >/dev/null
  expect_integrated
  expect_eq "$(git show "main:$ACCENTED_SPEC" | sed -n 2p)" "status: dropped"
}

test_integrate_a_drop_of_the_plan_leaves_no_spec_approved_at_a_non_ascii_path() {
  plan_on_main
  item_2_s_spec_on_main approved "$ACCENTED_SPEC"
  change_task D docs/greet/drop "$PLAN" >/dev/null
  drop_doc "$PLAN" "Greeting moves to another service."
  at_checkpoint d/checkpoint >/dev/null
  close_docs_only
  expect_refusal "dropping $PLAN drops the approved spec of its item 2, $ACCENTED_SPEC: drop it in this task"
}

# lose_spec_of_main <path>: the blob of main's <path> gone from the object
# store, so that nothing reads the spec there.
lose_spec_of_main() {
  local blob
  blob="$(git rev-parse "main:$1")"
  rm ".git/objects/${blob:0:2}/${blob:2}"
  if git cat-file -e "$blob" 2>/dev/null; then fail "main's $1 can still be read"; fi
}

test_integrate_an_ending_task_refuses_when_it_cannot_read_a_spec_of_main() {
  s_item_before_item_2_s_spec
  remove_item_2
  tick_item 1
  verified_change 'docs(greet): remove item 2'
  lose_spec_of_main .workflow/specs/s.md
  expect_refusal "cannot read the specs of main."
}

test_integrate_a_revision_task_refuses_when_it_cannot_read_a_spec_of_main() {
  plan_of_three_on_main
  item_2_s_spec_on_main
  change_task P docs/greet/revise "$PLAN" >/dev/null
  remove_item_2
  at_checkpoint p/checkpoint >/dev/null
  lose_spec_of_main .workflow/specs/s.md
  expect_refusal "cannot read the specs of main."
}

test_integrate_an_ending_task_changes_an_item_with_an_approved_spec() {
  s_item_before_item_2_s_spec
  change_item_2
  tick_item 1
  verified_change 'docs(greet): change item 2'
  expect_integrated
  expect_eq "$(git show main:.workflow/specs/s.md | sed -n 2p)" "status: approved"
}

test_integrate_an_ending_task_changes_no_ticked_item() {
  plan_on_main
  tick_item 1
  git commit -qam "feat(greet): item 1"
  open_item S feature/greet/default 2 >/dev/null
  verified_commit "Default."
  sed -i.bak 's/greet by name;/greet by full name;/' "$PLAN" && rm "$PLAN.bak"
  tick_item 2
  verified_change 'docs(greet): change item 1'
  expect_refusal "item 1 is ticked and the revision changes it"
}

test_integrate_an_ending_task_numbers_its_new_items_after_the_last() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  add_item "- [ ] 5. Polish (S estimated): polish; depends on —"
  tick_item 1
  verified_change 'docs(greet): add item 5'
  expect_refusal "item 5 is new: the new items take 3 and on, one after the other"
}

test_integrate_an_ending_task_still_needs_its_tick_beside_a_revision() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Name."
  change_item_2
  verified_change 'docs(greet): change item 2'
  expect_refusal "item 1 of $PLAN is not ticked: the task's last commit ticks it"
}

test_integrate_an_item_s_spec_task_leaves_the_plan_s_revisions_to_its_build() {
  plan_on_main
  open_item L feature/greet/name 1 >/dev/null
  item_spec approved 1
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
  out="$(at_checkpoint l/checkpoint)"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
  change_item_2
  verified_change 'docs(greet): change item 2'
  expect_refusal "the task changes item 2 of $PLAN: an item's spec task leaves the plan's revisions to its build, in the spec's Plan revisions."
  sed -i.bak 's/the default name, from the config;/the default name;/' "$PLAN" && rm "$PLAN.bak"
  add_item "- [ ] 3. Polish (S estimated): polish; depends on —"
  verified_change 'docs(greet): add item 3'
  expect_refusal "the task changes item 3 of $PLAN: an item's spec task leaves the plan's revisions to its build, in the spec's Plan revisions."
}

test_integrate_a_revision_task_adds_no_item_already_ticked() {
  plan_on_main
  change_task P docs/greet/revise "$PLAN" >/dev/null
  add_item "- [x] 3. Polish (S estimated): polish; depends on —"
  at_checkpoint p/checkpoint >/dev/null
  expect_refusal "ticks item 3"
}

test_restart_keeps_the_item_of_an_s_item_turning_l() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  verified_commit "Attempt."
  bash "$SCRIPTS/restart.sh" "it is L" >/dev/null
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" L
  expect_eq "$(bash "$SCRIPTS/journal.sh" get plan)" "$PLAN"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get item)" 1
  [[ -f .git/overload/items/feature/greet/name ]] || fail "the item's record is gone"
}

# A change of a decision on main: the plan revised or dropped, a spec dropped.

change_task() {
  bash "$SCRIPTS/branch.sh" "$1" "$2" "$(intent)" --change "$3"
}

# drop_doc <doc> [<reason>]: sets the document dropped, whatever its status,
# with the reason under ## Dropped when one is given.
drop_doc() {
  sed -i.bak 's/^status: .*/status: dropped/' "$1" && rm "$1.bak"
  [[ -z "${2:-}" ]] || printf '\n## Dropped\n%s\n' "$2" >>"$1"
}

# at_checkpoint <phase>: commits the verified tree from a checkpoint, and
# prints commit.sh's output.
at_checkpoint() {
  bash "$SCRIPTS/journal.sh" set phase "$1"
  bash "$SCRIPTS/verify.sh" >/dev/null
  bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): change')"
}

# spec_on_main <status> <chunk mark>: a spec of no plan, committed on main.
spec_on_main() {
  mkdir -p .workflow/specs
  printf -- '---\nstatus: %s\n---\n\n# Greet\n\n## Chunks\n- [%s] 1. Greet (test-first): a.ts\n' "$1" "$2" >.workflow/specs/s.md
  git add -A && git commit -qm "docs(greet): spec, $1"
}

close_docs_only() {
  bash "$SCRIPTS/journal.sh" set phase close/check
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"docs only"*"phase: close/write"* ]] || fail "$out"
}

test_branch_opens_a_change_of_the_open_plan_or_of_an_approved_spec() {
  expect_fail "$PLAN is not a file on main" change_task P docs/greet/revise "$PLAN"
  plan_on_main
  out="$(change_task P docs/greet/revise "$PLAN")"
  [[ "$out" == *"tier P"*"It changes $PLAN."* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" p/plan
  expect_eq "$(bash "$SCRIPTS/journal.sh" get plan)" "$PLAN"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get change)" "$PLAN"
  leave_task
  change_task D docs/greet/drop "$PLAN" >/dev/null
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" D
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" d/drop
  expect_eq "$(bash "$SCRIPTS/journal.sh" get plan)" ""
  leave_task
  expect_fail "Usage" change_task S docs/greet/drop "$PLAN"
  expect_fail "Usage" bash "$SCRIPTS/branch.sh" P docs/greet/x "$(intent)" --item "$PLAN" 1 --change "$PLAN"
  expect_fail "tier D drops a plan or a spec: name it with --change <doc>" bash "$SCRIPTS/branch.sh" D docs/greet/x "$(intent)"
  expect_fail "is neither a plan" change_task D docs/greet/x README.md
  spec_on_main approved " "
  expect_fail "a spec approved on main changes only by its drop" change_task P docs/greet/x .workflow/specs/s.md
  change_task D docs/greet/drop .workflow/specs/s.md >/dev/null || fail "an approved spec is not dropped"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get spec)" ""
  leave_task
  spec_on_main "done" x
  expect_fail ".workflow/specs/s.md is not 'status: approved' but 'done'" change_task D docs/greet/drop .workflow/specs/s.md
  open_item S feature/greet/name 1 >/dev/null
  rm .workflow/journal.md
  git switch -q main
  expect_fail "item 1 of $PLAN is open on branch feature/greet/name: stop that task" change_task D docs/greet/drop "$PLAN"
  change_task P docs/greet/revise "$PLAN" >/dev/null || fail "a revision waits for no item"
}

test_a_revision_of_the_plan_commits_and_integrates_as_docs_only() {
  plan_on_main
  tick_item 1
  git commit -qam "feat(greet): item 1"
  change_task P docs/greet/revise "$PLAN" >/dev/null
  sed -i.bak 's/the default name;/the default name, from the config;/' "$PLAN" && rm "$PLAN.bak"
  echo "- [ ] 3. Docs (S estimated): the README; covers GREET-02; depends on 2" >>"$WORK/item"
  sed -i.bak "/^- \[ \] 2\./r $WORK/item" "$PLAN" && rm "$PLAN.bak"
  sed -i.bak 's/covers GREET-02; depends on 1/covers GREET-02; closes GREET-02; depends on 1/' "$PLAN" && rm "$PLAN.bak"
  out="$(at_checkpoint p/checkpoint)"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
  close_docs_only
  out="$(integrate_now)"
  [[ "$out" == *"integrated 'docs/greet/revise'"* ]] || fail "$out"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"next: item 2 (L estimated), Default → /overload:task $PLAN 2"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
}

test_integrate_refuses_a_revision_of_an_item_started_or_ticked() {
  plan_on_main
  open_item S feature/greet/name 1 >/dev/null
  rm .workflow/journal.md
  git switch -q main
  change_task P docs/greet/revise "$PLAN" >/dev/null
  sed -i.bak 's/greet by name;/greet by full name;/' "$PLAN" && rm "$PLAN.bak"
  at_checkpoint p/checkpoint >/dev/null
  expect_fail "item 1 of $PLAN is open on branch feature/greet/name: a revision changes no item a task works" integrate_now
  git branch -q -D feature/greet/name
  tick_item 2
  verified_change 'docs(greet): tick 2'
  expect_fail "the revision ticks item 2: the task that ends an item ticks it" integrate_now
  sed -i.bak 's/^- \[x\] 2\./- [ ] 2./' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): untick 2'
  integrate_now >/dev/null || fail "a revision of items nobody works is refused"
}

test_a_revision_drops_the_approved_spec_of_an_item_it_removes() {
  plan_on_main
  tick_item 1
  printf -- '- [ ] 3. Docs (S estimated): the README; covers GREET-02; closes GREET-02; depends on 1\n' >"$WORK/item"
  sed -i.bak "/^- \[ \] 2\./r $WORK/item" "$PLAN" && rm "$PLAN.bak"
  item_spec approved 2
  git add -A && git commit -qm "docs(greet): item 2's spec"
  change_task P docs/greet/revise "$PLAN" >/dev/null
  sed -i.bak '/^- \[ \] 2\./d' "$PLAN" && rm "$PLAN.bak"
  at_checkpoint p/checkpoint >/dev/null
  expect_fail "item 2 of $PLAN goes, and main holds its spec .workflow/specs/s.md approved: drop it in this task" integrate_now
  drop_doc .workflow/specs/s.md
  verified_change 'docs(greet): drop the spec'
  expect_fail "the task changes .workflow/specs/s.md, which it may only drop, with its reason" integrate_now
  printf '\n## Dropped\nItem 2 of the plan is gone.\n' >>.workflow/specs/s.md
  verified_change 'docs(greet): why'
  close_docs_only
  integrate_now >/dev/null || fail "a revision that drops its removed item's spec is refused"
}

test_integrate_refuses_a_change_that_touches_a_spec_it_does_not_drop() {
  plan_on_main
  spec_on_main approved " "
  change_task P docs/greet/revise "$PLAN" >/dev/null
  sed -i.bak 's/greet by name;/greet by full name;/' "$PLAN" && rm "$PLAN.bak"
  drop_doc .workflow/specs/s.md "Not needed."
  at_checkpoint p/checkpoint >/dev/null
  expect_fail "the task changes .workflow/specs/s.md, which is not the spec of an item it changes or removes" integrate_now
}

test_dropping_the_plan_drops_its_unbuilt_item_specs() {
  item_spec_on_main
  change_task D docs/greet/drop "$PLAN" >/dev/null
  drop_doc "$PLAN"
  out="$(at_checkpoint d/checkpoint)"
  [[ "$out" == *"phase stays d/checkpoint: no reason under ## Dropped"* ]] || fail "$out"
  printf '\n## Dropped\nGreeting moves to another service.\n' >>"$PLAN"
  out="$(at_checkpoint d/checkpoint)"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
  close_docs_only
  expect_fail "dropping $PLAN drops the approved spec of its item 1, .workflow/specs/s.md: drop it in this task" integrate_now
  drop_doc .workflow/specs/s.md "Its plan is dropped."
  sed -i.bak 's/greet by name;/greet by full name;/' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): drop the spec'
  expect_fail "dropping $PLAN changes its item 1: a drop leaves the items as they are" integrate_now
  sed -i.bak 's/greet by full name;/greet by name;/' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): item 1 back'
  close_docs_only
  out="$(integrate_now)"
  [[ "$out" == *"integrated"* ]] || fail "$out"
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- open plan: none"* && "$out" == *"- specs to build: none"* ]] || fail "$out"
  bash "$SCRIPTS/branch.sh" P docs/greet/plan "$(intent)" >/dev/null || fail "a dropped plan blocks a new one"
}

test_dropping_an_approved_spec_reopens_its_item() {
  item_spec_on_main
  change_task D docs/greet/drop .workflow/specs/s.md >/dev/null
  drop_doc .workflow/specs/s.md "The item needs another approach."
  out="$(at_checkpoint d/checkpoint)"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
  close_docs_only
  integrate_now >/dev/null || fail "the drop of a spec is refused"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"next: item 1 (S estimated), Name → /overload:task $PLAN 1"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
}

test_integrate_refuses_a_drop_without_its_reason() {
  item_spec_on_main
  change_task D docs/greet/drop .workflow/specs/s.md >/dev/null
  drop_doc .workflow/specs/s.md
  verified_change 'docs(greet): drop'
  expect_fail ".workflow/specs/s.md is not dropped with its reason: no reason under ## Dropped" integrate_now
}

test_a_revision_keeps_a_changed_item_s_spec_for_its_build_to_review() {
  item_spec_on_main
  change_task P docs/greet/revise "$PLAN" >/dev/null
  sed -i.bak 's/greet by name;/greet by full name;/' "$PLAN" && rm "$PLAN.bak"
  at_checkpoint p/checkpoint >/dev/null
  close_docs_only
  integrate_now >/dev/null || fail "a revision of an item whose spec is approved is refused"
  out="$(bash "$SCRIPTS/branch.sh" --build feature/greet/build .workflow/specs/s.md)"
  [[ "$out" == *"main changed the spec's files since its approval: $PLAN"* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" l/expiry
}

# A spec task too large for a spec: its spec, still a draft, becomes a plan,
# or for an item a revision of the plan that splits it.

test_restart_turns_a_spec_task_into_a_plan_task() {
  open_l_task
  write_spec draft "- [ ] 1. Greet (test-first): a.ts"
  printf 'the map\n' >"$WORK/map.md"
  bash "$SCRIPTS/journal.sh" keep map "$WORK/map.md" >/dev/null
  bash "$SCRIPTS/journal.sh" set phase l/checkpoint
  out="$(bash "$SCRIPTS/restart.sh" --plan "twelve chunks")"
  [[ "$out" == *"tier P, phase p/plan: a new plan"* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" P
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" p/plan
  expect_eq "$(bash "$SCRIPTS/journal.sh" get spec)" ""
  expect_eq "$(git branch --show-current)" feature/greet/default-name
  expect_eq "$(bash "$SCRIPTS/journal.sh" get draft)" .workflow/specs/s.md
  [[ "$(cat .workflow/specs/s.md)" == *"# Greet"* ]] || fail "the draft left the tree"
  [[ "$out" == *"The spec's draft stays as .workflow/specs/s.md"* ]] || fail "$out"
  [[ ! -e .git/overload/kept/feature/greet/default-name/spec.md ]] || fail "the draft is kept under the state folder"
  [[ -f "$(sed -n 's/^- .* map: //p' .workflow/journal.md)" ]] || fail "the map is gone"
  [[ "$(cat .workflow/journal.md)" == *"tier P: twelve chunks"* ]] || fail "reason not logged"
  # No spec on disk: no draft.
  leave_task
  rm -f .workflow/specs/s.md
  open_l_task feature/greet/other
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
  out="$(bash "$SCRIPTS/restart.sh" --plan "twelve chunks")"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get draft)" ""
  [[ "$out" != *"draft"* ]] || fail "$out"
}

test_restart_keeps_a_spec_while_a_plan_is_open() {
  plan_on_main
  open_l_task
  write_spec draft "- [ ] 1. Greet (test-first): a.ts"
  expect_fail "a plan is open on main, $PLAN: one plan at a time, the spec stays a spec" bash "$SCRIPTS/restart.sh" --plan "why"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" L
}

test_restart_turns_an_item_s_spec_task_into_a_revision_of_its_plan() {
  plan_on_main
  tick_item 1
  git commit -qam "feat(greet): item 1"
  open_item L feature/greet/default 2 >/dev/null
  item_spec draft 2
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
  out="$(bash "$SCRIPTS/restart.sh" --plan "item 2 splits in two")"
  [[ "$out" == *"tier P, phase p/plan: a revision of $PLAN that splits item 2"* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get plan)" "$PLAN"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get change)" "$PLAN"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get item)" ""
  expect_eq "$(bash "$SCRIPTS/journal.sh" get spec)" ""
  expect_eq "$(bash "$SCRIPTS/journal.sh" get draft)" .workflow/specs/s.md
  [[ -f .workflow/specs/s.md ]] || fail "the draft left the tree"
  [[ ! -e .git/overload/kept/feature/greet/default/spec.md ]] || fail "the draft is kept under the state folder"
  [[ ! -e .git/overload/items/feature/greet/default ]] || fail "the branch still works the item"
}

test_restart_to_a_plan_takes_only_a_spec_task_before_its_approval() {
  open_task
  expect_fail "turns into a plan the task of a spec not approved yet (tier L), not tier S" bash "$SCRIPTS/restart.sh" --plan "why"
  leave_task
  open_l_task
  write_spec draft "- [ ] 1. Greet (test-first): a.ts"
  bash "$SCRIPTS/journal.sh" set phase close/check
  expect_fail "phase close/check" bash "$SCRIPTS/restart.sh" --plan "why"
  expect_fail "Usage" bash "$SCRIPTS/restart.sh" --plan
}

# A draft turned into a plan stays in the repository, dropped, for the
# plan to cite.

# draft_to_plan: a spec task of no plan, its draft turned into a plan task
# that writes the approved plan.
draft_to_plan() {
  open_l_task
  write_spec draft "- [ ] 1. Greet (test-first): a.ts"
  bash "$SCRIPTS/restart.sh" --plan "twelve chunks" >/dev/null
  write_plan approved
  bash "$SCRIPTS/journal.sh" set plan "$PLAN"
}

# draft_to_revision: the spec task of item 2, turned into a revision of the
# plan that splits it.
draft_to_revision() {
  plan_on_main
  tick_item 1
  git commit -qam "feat(greet): item 1"
  open_item L feature/greet/default 2 >/dev/null
  item_spec draft 2
  bash "$SCRIPTS/journal.sh" set spec .workflow/specs/s.md
  bash "$SCRIPTS/restart.sh" --plan "item 2 splits in two" >/dev/null
  sed -i.bak 's/the default name;/the default name, from the config;/' "$PLAN" && rm "$PLAN.bak"
}

test_commit_ends_a_plan_task_once_its_draft_is_dropped_with_its_reason() {
  draft_to_plan
  out="$(at_checkpoint p/checkpoint)"
  [[ "$out" == *"phase stays p/checkpoint: the draft .workflow/specs/s.md is not dropped with its reason"* ]] || fail "$out"
  drop_doc .workflow/specs/s.md
  out="$(at_checkpoint p/checkpoint)"
  [[ "$out" == *"phase stays p/checkpoint: the draft .workflow/specs/s.md is not dropped with its reason: no reason under ## Dropped"* ]] || fail "$out"
  printf '\n## Dropped\nTurned into the plan %s.\n' "$PLAN" >>.workflow/specs/s.md
  out="$(at_checkpoint p/checkpoint)"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
}

test_integrate_takes_a_new_plan_with_its_draft_dropped_and_no_other_spec() {
  draft_to_plan
  at_checkpoint p/checkpoint >/dev/null
  expect_fail ".workflow/specs/s.md is not dropped with its reason: status is draft, not dropped" integrate_now
  drop_doc .workflow/specs/s.md "Turned into the plan $PLAN."
  mkdir -p .workflow/specs
  printf -- '---\nstatus: dropped\n---\n\n# Other\n\n## Dropped\nNot needed.\n' >.workflow/specs/other.md
  verified_change 'docs(greet): drop the draft'
  expect_fail "the task changes .workflow/specs/other.md: a new plan brings no spec but its draft, dropped" integrate_now
  git rm -q .workflow/specs/other.md
  verified_change 'docs(greet): no other spec'
  close_docs_only
  out="$(integrate_now)"
  [[ "$out" == *"integrated"* ]] || fail "$out"
  expect_eq "$(git show main:.workflow/specs/s.md | sed -n 2p)" "status: dropped"
}

test_integrate_takes_a_revision_with_its_new_draft_dropped() {
  draft_to_revision
  out="$(at_checkpoint p/checkpoint)"
  [[ "$out" == *"phase stays p/checkpoint: the draft .workflow/specs/s.md is not dropped"* ]] || fail "$out"
  drop_doc .workflow/specs/s.md "Turned into the plan $PLAN."
  out="$(at_checkpoint p/checkpoint)"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
  close_docs_only
  out="$(integrate_now)"
  [[ "$out" == *"integrated"* ]] || fail "$out"
}

test_integrate_refuses_a_draft_main_already_holds() {
  item_spec_on_main
  change_task P docs/greet/revise "$PLAN" >/dev/null
  sed -i.bak 's/the default name;/the default name, from the config;/' "$PLAN" && rm "$PLAN.bak"
  drop_doc .workflow/specs/s.md "Turned into the plan $PLAN."
  bash "$SCRIPTS/journal.sh" set draft .workflow/specs/s.md
  at_checkpoint p/checkpoint >/dev/null
  expect_fail "the draft .workflow/specs/s.md is on main already, and a draft is a spec the task wrote: put the file back as main holds it, move the draft to a path of its own and journal.sh set draft <path>" integrate_now
}

test_integrate_refuses_a_draft_whose_link_fails() {
  draft_to_revision
  sed -i.bak '/^plan: /d' .workflow/specs/s.md && rm .workflow/specs/s.md.bak
  drop_doc .workflow/specs/s.md "Turned into the plan $PLAN."
  at_checkpoint p/checkpoint >/dev/null
  expect_fail "a spec of a plan's item names both" integrate_now
}

test_integrate_refuses_a_draft_not_committed() {
  draft_to_plan
  rm .workflow/specs/s.md
  at_checkpoint p/checkpoint >/dev/null
  expect_fail "the draft .workflow/specs/s.md is not in the branch's last commit" integrate_now
}

test_integrate_refuses_a_spec_task_on_a_spec_main_holds() {
  for status in approved "done" dropped; do
    spec_on_main "$status" " "
    open_l_task "feature/greet/$status"
    write_spec approved "- [ ] 1. Greet (test-first): a.ts" "- [ ] 2. More (test-first): b.ts"
    out="$(at_checkpoint l/checkpoint)"
    [[ "$out" == *"phase: close/check"* ]] || fail "$out"
    expect_fail "main holds .workflow/specs/s.md already: a spec task writes a new spec" integrate_now
    leave_task
  done
}

# The acceptance: /overload:build <plan>, once every item is ticked.

ACCEPTANCE=test/greet/acceptance

# plan_built_on_main: the plan on main, both its items ticked.
plan_built_on_main() {
  plan_on_main
  tick_item 1
  tick_item 2
  git commit -qam "feat(greet): both items"
}

open_acceptance() {
  bash "$SCRIPTS/branch.sh" --build "$ACCEPTANCE" "$PLAN"
}

# step_outcome <passed|failed> [<status>]: the outcome of the plan's one
# step, and the plan's status (done by default when it passed).
step_outcome() {
  local status="${2:-}"
  sed -i.bak 's/^- \[[ x]\] GREET-02: \(.*hello, world\.\).*$/- [ ] GREET-02: \1/' "$PLAN" && rm "$PLAN.bak"
  if [[ "$1" == passed ]]; then
    sed -i.bak 's/^- \[ \] GREET-02:/- [x] GREET-02:/' "$PLAN" && rm "$PLAN.bak"
    status="${status:-done}"
  else
    sed -i.bak 's/hello, world\.$/hello, world. — failed: it says hello, undefined./' "$PLAN" && rm "$PLAN.bak"
    status="${status:-approved}"
  fi
  sed -i.bak "s/^status: .*/status: $status/" "$PLAN" && rm "$PLAN.bak"
}

# leave_open: back on main, the branch and its record kept, as a task left
# open in another session.
leave_open() {
  rm -f .workflow/journal.md
  git switch -q -f main
}

test_branch_opens_the_acceptance_once_every_item_is_ticked() {
  expect_fail "$PLAN is not a file on main" open_acceptance
  plan_on_main
  expect_fail "item 1 of $PLAN is not ticked: the acceptance runs once every item is" open_acceptance
  tick_item 1
  tick_item 2
  git commit -qam "feat(greet): both items"
  out="$(open_acceptance)"
  [[ "$out" == *"tier A"*"It runs the acceptance of $PLAN."* ]] || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get tier)" A
  expect_eq "$(bash "$SCRIPTS/journal.sh" get command)" build
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" a/run
  expect_eq "$(bash "$SCRIPTS/journal.sh" get plan)" "$PLAN"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get spec)" ""
  expect_eq "$(bash "$SCRIPTS/journal.sh" get item)" ""
  expect_eq "$(cat ".git/overload/items/$ACCEPTANCE")" "$PLAN	acceptance	build"
  leave_open
  expect_fail "the acceptance of $PLAN is open on branch $ACCEPTANCE" bash "$SCRIPTS/branch.sh" --build test/greet/again "$PLAN"
  expect_fail "the acceptance of $PLAN is open on branch $ACCEPTANCE: it ends first" change_task P docs/greet/revise "$PLAN"
  expect_fail "the acceptance of $PLAN is open on branch $ACCEPTANCE: stop that task" change_task D docs/greet/drop "$PLAN"
  git branch -q -D "$ACCEPTANCE"
  sed -i.bak 's/^status: approved/status: done/; s/^- \[ \] GREET-02:/- [x] GREET-02:/' "$PLAN" && rm "$PLAN.bak"
  git commit -qam "docs(greet): accepted"
  expect_fail "$PLAN is not 'status: approved' but 'done'" open_acceptance
}

test_commit_ends_the_acceptance_with_its_outcome_on_its_own() {
  plan_built_on_main
  open_acceptance >/dev/null
  out="$(verified_commit "Fix.")" || fail "$out"
  expect_eq "$(bash "$SCRIPTS/journal.sh" get phase)" a/run
  sed -i.bak 's/run greet without a name/run greet with no name/' "$PLAN" && rm "$PLAN.bak"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): step')")"
  [[ "$out" == *"phase stays a/run: acceptance step 1 has no outcome"* ]] || fail "$out"
  step_outcome passed approved
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): passed')")"
  [[ "$out" == *"phase stays a/run: every acceptance step passed: the plan is 'status: done'"* ]] || fail "$out"
  step_outcome failed "done"
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): failed')")"
  [[ "$out" == *"phase stays a/run"*"a done plan has every item ticked and every step passed"* ]] || fail "$out"
  step_outcome failed
  echo "Another fix." >>README.md
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): both')")"
  [[ "$out" == *"phase stays a/run: the outcome of the acceptance is committed on its own, after its fixes"* ]] || fail "$out"
  step_outcome passed
  bash "$SCRIPTS/verify.sh" >/dev/null
  out="$(bash "$SCRIPTS/commit.sh" "$(message 'docs(greet): accepted')")"
  [[ "$out" == *"phase: close/check"* ]] || fail "$out"
}

test_an_acceptance_without_fixes_runs_check_integrate_and_no_final_review() {
  slow_check
  plan_built_on_main
  open_acceptance >/dev/null
  step_outcome passed
  verified_change 'docs(greet): accepted'
  echo slow-red >>.git/info/exclude
  touch slow-red
  expect_fail "red" bash "$SCRIPTS/verify.sh" --integrate
  rm slow-red
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"check_integrate"*"no fixes: no final review"*"phase: close/lessons"* ]] || fail "$out"
  [[ "$out" != *"docs only"* ]] || fail "$out"
  out="$(integrate_now)"
  [[ "$out" == *"integrated '$ACCEPTANCE'"* ]] || fail "$out"
  expect_eq "$(git show "main:$PLAN" | sed -n 2p)" "status: done"
  [[ ! -e ".git/overload/items/$ACCEPTANCE" ]] || fail "the acceptance's record outlives its branch"
  [[ "$(bash "$SCRIPTS/status.sh")" == *"- open plan: none"* ]] || fail "$(bash "$SCRIPTS/status.sh")"
}

test_an_acceptance_that_moves_a_submodule_has_fixes_whatever_git_s_config_ignores() {
  hidden_submodule
  slow_check
  plan_built_on_main
  open_acceptance >/dev/null
  step_outcome passed
  git -C module commit -q --allow-empty -m "two"
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"check_integrate"* && "$out" != *"no fixes"* ]] || fail "$out"
}

test_an_acceptance_with_fixes_goes_to_the_final_review() {
  plan_built_on_main
  open_acceptance >/dev/null
  verified_commit "Fix."
  step_outcome passed
  verified_change 'docs(greet): accepted'
  out="$(bash "$SCRIPTS/verify.sh" --integrate)"
  [[ "$out" == *"phase: close/review"* ]] || fail "$out"
}

test_integrate_takes_an_acceptance_with_every_step_run_and_its_items_as_they_are() {
  plan_built_on_main
  open_acceptance >/dev/null
  sed -i.bak 's/run greet without a name/run greet with no name/' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): step'
  expect_fail "acceptance step 1 of $PLAN has no outcome: tick it, or add — failed: <what>" integrate_now
  step_outcome passed approved
  verified_change 'docs(greet): passed'
  expect_fail "every acceptance step of $PLAN passed: set 'status: done'" integrate_now
  step_outcome failed
  sed -i.bak 's/^- \[x\] 2\./- [ ] 2./' "$PLAN" && rm "$PLAN.bak"
  verified_change 'docs(greet): untick'
  expect_fail "the acceptance changes the items of $PLAN, which only a revision does, through /overload:task $PLAN:
item 2 is ticked and the revision changes it" integrate_now
  tick_item 2
  spec_on_main_here
  verified_change 'docs(greet): failed'
  expect_fail "the acceptance changes .workflow/specs/s.md: it changes no spec, and no plan but its own" integrate_now
  git rm -q .workflow/specs/s.md
  verified_change 'docs(greet): no spec'
  out="$(integrate_now)"
  [[ "$out" == *"integrated"* ]] || fail "$out"
  expect_eq "$(git show "main:$PLAN" | sed -n 2p)" "status: approved"
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"  - every item ticked, its acceptance failed at step 1 → /overload:task $PLAN <the change> adds the items that fix it; then /overload:build $PLAN runs it again"* ]] || fail "$out"
}

# spec_on_main_here: a spec of no plan in the working tree.
spec_on_main_here() {
  mkdir -p .workflow/specs
  printf -- '---\nstatus: approved\n---\n\n# Greet\n\n## Chunks\n- [ ] 1. Greet (test-first): a.ts\n' >.workflow/specs/s.md
}

test_integrate_refuses_an_acceptance_once_main_adds_an_item() {
  plan_built_on_main
  open_acceptance >/dev/null
  step_outcome failed
  verified_change 'docs(greet): failed'
  git switch -q main
  echo "- [ ] 3. Polish (S estimated): polish; depends on —" >>"$WORK/item"
  sed -i.bak "/^- \[x\] 2\./r $WORK/item" "$PLAN" && rm "$PLAN.bak"
  git commit -qam "docs(greet): item 3"
  git switch -q "$ACCEPTANCE"
  bash "$SCRIPTS/sync.sh" >/dev/null || true
  verified_change "Merge branch 'main'"
  expect_fail "item 3 of $PLAN is not ticked: the acceptance runs once every item is" integrate_now
}

test_integrate_refuses_a_revision_while_the_acceptance_is_open() {
  plan_built_on_main
  change_task P docs/greet/revise "$PLAN" >/dev/null
  sed -i.bak 's/run greet without a name/run greet with no name/' "$PLAN" && rm "$PLAN.bak"
  at_checkpoint p/checkpoint >/dev/null
  git switch -q main
  open_acceptance >/dev/null
  leave_open
  git switch -q docs/greet/revise
  expect_fail "the acceptance of $PLAN is open on branch $ACCEPTANCE: a revision waits for it to end" integrate_now
}

test_status_shows_the_acceptance_open_on_its_branch() {
  plan_built_on_main
  open_acceptance >/dev/null
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"- plan: $PLAN, 2 requirements, 2 items (2 ticked), 1 acceptance steps (0 passed)"* ]] || fail "$out"
  leave_open
  out="$(bash "$SCRIPTS/status.sh")"
  [[ "$out" == *"  - every item ticked, its acceptance open on branch $ACCEPTANCE, where /overload:build resumes it"* ]] || fail "$out"
}

test_plan_merge_finds_the_merge_on_main_that_ticked_an_item() {
  plan_on_main
  git switch -q -c feature/greet/name
  tick_item 1
  git commit -qam "feat(greet): name"
  git switch -q main
  git merge -q --no-ff -m "Merge branch 'feature/greet/name'" feature/greet/name
  sha="$(git rev-parse --short HEAD)"
  echo more >>README.md
  git commit -qam "docs(readme): more"
  expect_eq "$(bash "$SCRIPTS/plan.sh" merge "$PLAN" 1)" "$sha Merge branch 'feature/greet/name'"
  expect_fail "item 2 of $PLAN is not ticked on main" bash "$SCRIPTS/plan.sh" merge "$PLAN" 2
  expect_fail "item 9 of $PLAN is not ticked on main" bash "$SCRIPTS/plan.sh" merge "$PLAN" 9
}
