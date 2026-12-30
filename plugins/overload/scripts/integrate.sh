#!/usr/bin/env bash
set -euo pipefail

# Integrates a task's branch after the human's go at the last checkpoint:
# refuses a tree that is not the verified one; a branch that does not hold
# main, brought up to its upstream first (sync.sh takes it in); and, when the
# config has a `check_integrate`, a branch where `verify.sh --integrate` has
# not run green since main last moved. Then merges with --no-ff into main
# without the journal, whose result is the branch's verified tree, and
# deletes the branch and its records. A branch with a spec holds it as its
# command leaves it: approved with a chunk to build after /overload:task,
# done after /overload:build; a spec task's spec is new to main. A spec's
# draft turned into a plan (the journal's `draft`) is committed, new to
# main, dropped with its reason, and names its plan and item well, or
# neither. A plan task brings its plan approved, in format, no item ticked,
# no other plan open on main, and no spec but its draft. The task that ends
# an item of the plan, an S or the build of its spec, leaves its item ticked
# and may revise the others as `spec.py revision` allows: it ticks none,
# changes none another branch works, and removes none whose spec main holds
# approved. The task of an L item's spec, whose build ticks it, changes no
# other item. An acceptance (/overload:build <plan>) leaves every step of the
# plan with its outcome, passed or failed, and the plan done when every step
# passed, approved otherwise; it changes no item, and every item is ticked, a
# revision merged meanwhile included; it changes no spec, and no plan but its
# own. A change of a decision main holds (the journal's `change`) changes
# that plan or spec as its tier allows: a revision (P) changes no item
# ticked, ticks none, one it adds included, changes none a branch works, and
# may bring its draft; a drop (D) leaves the document dropped with its reason
# and its plan's items as they are; a revision waits while the plan's
# acceptance is open on a branch. Either drops, with its reason, the approved
# spec of each item it removes or drops, and changes no other spec or plan. A
# submodule the task put where main has something else is refused while it
# has a checkout here, which the switch to main would delete. A refusal
# leaves main as it was.
#
#   integrate.sh

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
in_project
require_config
on_task_branch

branch="$(current_branch)"
main="$(cfg main)"
mode="$(cfg integrate)"
[[ "$mode" == merge ]] || die "integrate = '$mode' is not supported yet: this version merges locally (integrate = merge)."

dirty="$(uncommitted -- . ":(exclude)$JOURNAL_FILE")"
[[ -z "$dirty" ]] || die "the working tree has uncommitted changes: verify and commit them first.
$dirty"

verified="$(verified_file)"
[[ -f "$verified" && "$(cut -d' ' -f1 "$verified")" == "$(commit_tree_hash HEAD)" ]] ||
  die "HEAD is not the tree the last green verify recorded: run verify.sh first."

git show-ref --verify --quiet "refs/heads/$main" || die "no local '$main' to integrate into."
main_from_upstream "$main"
git merge-base --is-ancestor "$main" HEAD ||
  die "'$main' moved since '$branch' last took it in: run sync.sh, verify and commit the merge, then integrate again."

# The slow but local tests, when the project has them, ran green on this
# branch since main last moved: once per task, again after a sync.
integrated="$(integrated_file)"
if [[ -n "$(cfg check_integrate)" ]]; then
  read -r _ ran_on _ ran_with 2>/dev/null <"$integrated" || ran_on="" ran_with=""
  [[ "$ran_on" == "$branch" && "$ran_with" == "$(git rev-parse -q --verify "refs/heads/$main" || echo none)" ]] ||
    die "check_integrate has not run green on '$branch' since '$main' last moved: run verify.sh --integrate, then integrate again."
fi

# other_branch_of <plan> <n>: the branch other than this one that works item
# <n> of <plan>; fails when none does.
other_branch_of() {
  local other of n
  while IFS=$'\t' read -r other of n _; do
    [[ "$of" == "$1" && "$n" == "$2" && "$other" != "$branch" ]] || continue
    printf '%s\n' "$other"
    return 0
  done < <(item_records)
  return 1
}

# ticks_item <n> <added|removed|changed>: true when the task ticks the item
# of a revision, one it adds included: a ticked item does not change, so one
# ticked in $items was ticked here.
ticks_item() {
  [[ "$2" != removed && "$(awk -F'\t' -v n="$1" '$1 == n { print $2 }' <<<"$items")" == "done" ]]
}

# main_approved_specs <plan>: `<n> <spec>` for each spec of an item of <plan>
# that main holds approved; fails when it cannot read one of main's specs.
# Capture it, `x="$(...)" || die`: set -e does not reach inside, and a
# `<(...)` would lose its failure.
main_approved_specs() {
  local path text status linked linked_plan linked_item
  # -z: the paths as they are, a non-ASCII one not quoted.
  git ls-tree -r -z --name-only "refs/heads/$main" -- .workflow/specs/ |
    while IFS= read -r -d '' path; do
      text="$(git show "refs/heads/$main:$path")" || exit 1
      status="$(python3 "$OVERLOAD_SCRIPTS/spec.py" status - <<<"$text")" || exit 1
      [[ "$status" == approved ]] || continue
      linked="$(python3 "$OVERLOAD_SCRIPTS/spec.py" link - <<<"$text" 2>/dev/null)" || continue
      IFS=$'\t' read -r linked_plan linked_item <<<"$linked"
      [[ "$linked_plan" != "$1" ]] || printf '%s\t%s\n' "$linked_item" "$path"
    done
}

# The spec is in the state its command leaves it: a task's approved, with a
# chunk left to build; a build's done, every chunk ticked.
spec="$(journal_get spec)"
if [[ -n "$spec" ]]; then
  [[ -f "$spec" ]] || die "the journal's spec '$spec' does not exist."
  status="$(python3 "$OVERLOAD_SCRIPTS/spec.py" status "$spec")"
  chunks="$(python3 "$OVERLOAD_SCRIPTS/spec.py" chunks "$spec" 2>&1)" || die "$chunks"
  if [[ "$(journal_get command)" == build ]]; then
    if grep -q $'\topen\t' <<<"$chunks"; then
      die "$spec has chunks not ticked:
$(grep '^- \[ \]' "$spec")"
    fi
    [[ "$status" == "done" ]] || die "$spec is not 'status: done': set it, verify and commit, then integrate."
  else
    ! git cat-file -e "refs/heads/$main:$spec" 2>/dev/null ||
      die "main holds $spec already: a spec task writes a new spec, at a path of its own."
    [[ "$status" == approved ]] || die "$spec is not 'status: approved': the human approves it at the checkpoint, then it is committed."
    grep -q $'\topen\t' <<<"$chunks" || die "$spec has no chunk left to build: /overload:build would have nothing to do."
  fi
fi

# A spec's draft turned into a plan: in the repository, new, dropped, cited
# by the plan.
draft="$(journal_get draft)"
if [[ -n "$draft" ]]; then
  git cat-file -e "HEAD:$draft" 2>/dev/null ||
    die "the draft $draft is not in the branch's last commit: the plan task commits it, dropped, with the plan."
  ! git cat-file -e "refs/heads/$main:$draft" 2>/dev/null ||
    die "the draft $draft is on main already, and a draft is a spec the task wrote: put the file back as main holds it, move the draft to a path of its own and journal.sh set draft <path>."
  reason="$(python3 "$OVERLOAD_SCRIPTS/spec.py" dropped "$draft" 2>&1)" ||
    die "$draft is not dropped with its reason: ${reason#spec.py: "$draft": }."
  linked="$(python3 "$OVERLOAD_SCRIPTS/spec.py" link "$draft" 2>&1)" || die "$linked"
fi

# The plan as its task leaves it, and an item's task within its item.
plan="$(journal_get plan)"
item="$(journal_get item)"
if is_acceptance; then
  [[ -f "$plan" ]] || die "the journal's plan '$plan' does not exist."
  steps="$(python3 "$OVERLOAD_SCRIPTS/spec.py" steps "$plan" 2>&1)" || die "$plan is out of format:
$steps"
  was="$(mktemp)"
  trap 'rm -f "$was"' EXIT
  git show "refs/heads/$main:$plan" >"$was" 2>/dev/null || die "$main has no $plan: the acceptance's plan is gone."
  # Every item is ticked on main: any change to one is refused.
  changes="$(python3 "$OVERLOAD_SCRIPTS/spec.py" revision "$was" "$plan" 2>&1)" || changes="${changes//spec.py: $plan: /}"
  [[ -z "$changes" ]] || die "the acceptance changes the items of $plan, which only a revision does, through /overload:task $plan:
$changes"
  open="$(python3 "$OVERLOAD_SCRIPTS/spec.py" items "$plan" | awk -F'\t' '$2 != "done" { print $1; exit }')"
  [[ -z "$open" ]] || die "item $open of $plan is not ticked: the acceptance runs once every item is."
  open="$(awk -F'\t' '$2 == "open" { print $1; exit }' <<<"$steps")"
  [[ -z "$open" ]] || die "acceptance step $open of $plan has no outcome: tick it, or add — failed: <what>."
  if ! grep -q $'\tfailed\t' <<<"$steps"; then
    [[ "$(python3 "$OVERLOAD_SCRIPTS/spec.py" status "$plan")" == "done" ]] ||
      die "every acceptance step of $plan passed: set 'status: done', verify and commit, then integrate."
  fi
  while IFS= read -r file; do
    [[ "$file" == "$plan" ]] || die "the acceptance changes $file: it changes no spec, and no plan but its own."
  done < <(git diff --name-only --no-renames "refs/heads/$main" HEAD -- .workflow/plans/ .workflow/specs/)
elif [[ -n "$plan" ]]; then
  [[ -f "$plan" ]] || die "the journal's plan '$plan' does not exist."
  items="$(python3 "$OVERLOAD_SCRIPTS/spec.py" items "$plan" 2>&1)" || die "$plan is out of format:
$items"
  plan_status="$(python3 "$OVERLOAD_SCRIPTS/spec.py" status "$plan")"
  [[ "$plan_status" == approved ]] || die "$plan is not 'status: approved' but '${plan_status:-none}': the human approves it at the checkpoint, then it is committed."
  if [[ -n "$(journal_get change)" ]]; then
    : # a revision, checked below
  elif [[ -z "$item" ]]; then
    ticked="$(awk -F'\t' '$2 == "done" { print $1; exit }' <<<"$items")"
    [[ -z "$ticked" ]] || die "item $ticked of $plan is ticked: a plan reaches main with no item ticked."
    other="$(open_plans | grep -vxF -- "$plan" | head -n 1 || true)"
    [[ -z "$other" ]] || die "a plan is open on main already, $other: one plan at a time."
    while IFS= read -r file; do
      [[ "$file" == "$draft" ]] || die "the task changes $file: a new plan brings no spec but its draft, dropped."
    done < <(git diff --name-only --no-renames "refs/heads/$main" HEAD -- .workflow/specs/)
  else
    was="$(mktemp)"
    if ! git show "refs/heads/$main:$plan" >"$was" 2>/dev/null; then
      rm -f "$was"
      die "$main has no $plan: the item's plan is gone."
    fi
    if ! changes="$(python3 "$OVERLOAD_SCRIPTS/spec.py" revision "$was" "$plan" 2>&1)"; then
      rm -f "$was"
      die "the task changes $plan as no revision may: $changes"
    fi
    rm -f "$was"
    state="$(awk -F'\t' -v n="$item" '$1 == n { print $2 }' <<<"$items")"
    if [[ -n "$spec" && "$(journal_get command)" != build ]]; then
      others="$(awk -F'\t' -v n="$item" '$1 != n { printf "%s%s", sep, $1; sep = ", " }' <<<"$changes")"
      [[ -z "$others" ]] || die "the task changes item $others of $plan: an item's spec task leaves the plan's revisions to its build, in the spec's Plan revisions."
      linked="$(python3 "$OVERLOAD_SCRIPTS/spec.py" link "$spec" 2>&1)" || die "$linked"
      IFS=$'\t' read -r linked_plan linked_item <<<"$linked"
      [[ "$linked_plan" == "$plan" && "$linked_item" == "$item" ]] ||
        die "$spec names item ${linked_item:-none} of ${linked_plan:-no plan}, not the task's: plan: $plan and item: $item."
      [[ "$state" != "done" ]] || die "item $item of $plan is ticked: the build of its spec ticks it."
    else
      # The task ends its item: what it revises of the others.
      while IFS=$'\t' read -r n kind; do
        [[ -n "$n" && "$n" != "$item" ]] || continue
        ! ticks_item "$n" "$kind" ||
          die "the task ticks item $n of $plan, which is not its own: the task that ends an item ticks it."
        [[ "$kind" != added ]] || continue
        if other_branch="$(other_branch_of "$plan" "$n")"; then
          die "item $n of $plan is open on branch $other_branch: a revision changes no item a task works."
        fi
        [[ "$kind" == removed ]] || continue
        approved="$(main_approved_specs "$plan")" || die "cannot read the specs of $main."
        spec_path="$(awk -F'\t' -v n="$n" '$1 == n { print $2; exit }' <<<"$approved")"
        [[ -z "$spec_path" ]] ||
          die "item $n of $plan goes, and main holds its spec $spec_path approved: a task of its own removes it, /overload:task $plan."
      done <<<"$changes"
      [[ "$state" == "done" ]] || die "item $item of $plan is not ticked: the task's last commit ticks it."
    fi
  fi
fi

# A change of a decision main holds: the open plan revised or dropped, a
# spec approved and not built dropped.
change="$(journal_get change)"
if [[ -n "$change" ]]; then
  tier="$(journal_get tier)"
  [[ -f "$change" ]] || die "the journal's change '$change' does not exist."
  was="$(mktemp)"
  trap 'rm -f "$was"' EXIT
  git show "refs/heads/$main:$change" >"$was" 2>/dev/null || die "$main has no $change: only a decision main holds changes."
  was_status="$(python3 "$OVERLOAD_SCRIPTS/spec.py" status "$was")"
  [[ "$was_status" == approved ]] || die "$change is '${was_status:-none}' on $main: only an approved plan or spec changes."
  changed_plan="" dropped_items=""
  if [[ "$tier" == D ]]; then
    reason="$(python3 "$OVERLOAD_SCRIPTS/spec.py" dropped "$change" 2>&1)" ||
      die "$change is not dropped with its reason: ${reason#spec.py: "$change": }."
  fi
  case "$change" in
    .workflow/plans/*)
      changed_plan="$change"
      changes="$(python3 "$OVERLOAD_SCRIPTS/spec.py" revision "$was" "$change" 2>&1)" ||
        die "the task changes $change as no revision may: $changes"
      if [[ "$tier" == D ]]; then
        [[ -z "$changes" ]] || die "dropping $change changes its item $(cut -f1 <<<"$changes" | paste -sd, - | sed 's/,/, /g'): a drop leaves the items as they are."
        if other="$(item_open_elsewhere "$change")"; then
          IFS=$'\t' read -r other_branch other_item _ <<<"$other"
          die "$(work_name "$other_item") of $change is open on branch $other_branch: stop that task, or end it, before the drop."
        fi
        dropped_items="all"
      else
        while IFS=$'\t' read -r other_branch of other_item _; do
          [[ "$of" == "$change" && "$other_item" == acceptance && "$other_branch" != "$branch" ]] &&
            die "the acceptance of $change is open on branch $other_branch: a revision waits for it to end."
        done < <(item_records)
        items="$(python3 "$OVERLOAD_SCRIPTS/spec.py" items "$change")"
        while IFS=$'\t' read -r n kind; do
          [[ -n "$n" ]] || continue
          if other_branch="$(other_branch_of "$change" "$n")"; then
            die "item $n of $change is open on branch $other_branch: a revision changes no item a task works."
          fi
          if ticks_item "$n" "$kind"; then
            die "the revision ticks item $n: the task that ends an item ticks it."
          fi
          dropped_items+=" $n "
        done <<<"$changes"
      fi
      ;;
    .workflow/specs/*)
      linked="$(python3 "$OVERLOAD_SCRIPTS/spec.py" link "$was" 2>/dev/null || true)"
      if [[ -n "$linked" ]]; then
        IFS=$'\t' read -r linked_plan linked_item <<<"$linked"
        while IFS=$'\t' read -r other_branch of other_item _; do
          [[ "$of" == "$linked_plan" && "$other_item" == "$linked_item" && "$other_branch" != "$branch" ]] &&
            die "item $other_item of $linked_plan is open on branch $other_branch: stop that task, or end it, before the drop."
        done < <(item_records)
      fi
      ;;
  esac
  # The specs main holds approved for the items the change removes or drops:
  # each is dropped, with its reason, in this task.
  allowed=" "
  [[ "$change" != .workflow/specs/* ]] || allowed+="$change "
  [[ -z "$draft" ]] || allowed+="$draft "
  if [[ -n "$changed_plan" ]]; then
    approved="$(main_approved_specs "$changed_plan")" || die "cannot read the specs of $main."
    while IFS=$'\t' read -r linked_item spec_path; do
      [[ -n "$spec_path" ]] || continue
      [[ "$dropped_items" == all || "$dropped_items" == *" $linked_item "* ]] || continue
      allowed+="$spec_path "
      [[ "$(python3 "$OVERLOAD_SCRIPTS/spec.py" status "$spec_path" 2>/dev/null)" == dropped ]] && continue
      if [[ "$tier" == D ]]; then
        die "dropping $change drops the approved spec of its item $linked_item, $spec_path: drop it in this task."
      elif ! grep -qx "$linked_item"$'\tremoved' <<<"$changes"; then
        continue
      fi
      die "item $linked_item of $change goes, and main holds its spec $spec_path approved: drop it in this task."
    done <<<"$approved"
  fi
  # -z: the paths as they are, a non-ASCII one not quoted.
  while IFS= read -r -d '' file; do
    case "$file" in
      .workflow/plans/*)
        [[ "$file" == "$changed_plan" ]] || die "the task changes $file: a change of $change changes no other plan."
        ;;
      .workflow/specs/*)
        [[ "$allowed" == *" $file "* ]] ||
          die "the task changes $file, which is not the spec of an item it changes or removes: a change of $change drops those specs alone."
        reason="$(python3 "$OVERLOAD_SCRIPTS/spec.py" dropped "$file" 2>&1)" ||
          die "the task changes $file, which it may only drop, with its reason: ${reason#spec.py: "$file": }."
        ;;
    esac
  done < <(git diff --name-only -z --no-renames "refs/heads/$main" HEAD -- .workflow/plans/ .workflow/specs/)
fi

# The task's size, for the telemetry, read before the merge drops the journal.
size=()
size_extra=()
if telemetry_on; then
  chunks=0
  if [[ -n "$spec" ]]; then
    if [[ "$(journal_get command)" == task ]]; then
      chunks="$(spec_chunks 2>/dev/null | grep -c . || true)"
    else
      chunks="$(spec_chunks 2>/dev/null | awk -F'\t' '$2 == "done"' | grep -c . || true)"
    fi
    if spec_id="$(telemetry_spec_id "$spec")"; then size_extra=(spec_id="$spec_id"); fi
  fi
  read -r files added removed < <(git diff --numstat --no-renames "$(journal_get base)" HEAD -- . ":(exclude)$JOURNAL_FILE" 2>/dev/null |
    awk '{ files++; if ($1 != "-") added += $1; if ($2 != "-") removed += $2 } END { print files + 0, added + 0, removed + 0 }') || true
  size=(chunks="${chunks:-0}" files="${files:-0}" added="${added:-0}" removed="${removed:-0}")
fi

# The switch to main puts back what main has at the path of a submodule the
# task put there, and deletes its checkout, with the work in it.
keep_replaced_submodules "refs/heads/$main" "$main"

# The journal is tracked on the branch: a local edit to it would block the
# switch, and the merge drops the file anyway.
git checkout --quiet -- "$JOURNAL_FILE" 2>/dev/null || true
git switch --quiet "$main"

back_to_branch() {
  git merge --abort 2>/dev/null || true
  git switch --quiet "$branch"
}

if ! git merge --no-ff --no-commit --quiet "$branch" >/dev/null 2>&1; then
  conflicts="$(git diff --name-only --diff-filter=U)"
  back_to_branch
  die "merging '$branch' into '$main' conflicts; '$main' is unchanged. Ask the human. Conflicting files:
$conflicts"
fi

git rm -q -f --ignore-unmatch -- "$JOURNAL_FILE"

# The subject branch.sh ran the project's commit-msg hook on: git's own
# adds " into <main>" when main is not the default branch.
if ! git commit --quiet -m "Merge branch '$branch'"; then
  back_to_branch
  die "the commit of the merge was refused (a commit-msg hook?); '$main' is unchanged."
fi
# The branch is the merge's second parent, so all of it is in main; -d would
# measure against the branch's upstream instead, and refuse one pushed and
# then committed on.
git branch -q -D "$branch"
clear_branch_records "$branch" || true
rm -f "$verified" "$integrated"
telemetry_event --branch "$branch" merged ${size[@]+"${size[@]}"} ${size_extra[@]+"${size_extra[@]}"}
telemetry_task_end "$branch"
git log -1 --format="integrated '$branch' into '$main' as %h %s"
