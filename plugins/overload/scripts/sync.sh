#!/usr/bin/env bash
set -euo pipefail

# Takes a moved main into the task's branch, so that a red caused by the
# meeting of the two shows on the branch and is fixed there, in the normal
# loop: brings main up to its upstream, then merges it without committing.
# The merge is committed like any other change, after a green verify, with
# its fixes; the journal's base becomes main's commit, so that <base>..HEAD
# still holds the branch's own changes only. integrate.sh refuses a branch
# that does not hold main.
#
# git moves a submodule's pointer and leaves its checkout, which the next
# commit would record again: each submodule whose merged pointer is not the
# branch's is updated, and one without a checkout is named, never initialized.
# A removal by main of one with a checkout is refused before the merge: git
# would leave the folder. Of two commits, one containing the other, git takes
# the later, said in one line; any other two moves, a removal against a move
# included, stay in conflict for the human.
# --abort brings back those it finds at main's commit, and names what else it
# leaves.
#
#   sync.sh          takes main in; a conflict is left to resolve
#   sync.sh --abort  undoes a sync not yet committed, the base included

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
in_project
require_config
on_task_branch

branch="$(current_branch)"
main="$(cfg main)"
merging="$(git rev-parse --git-path MERGE_HEAD)"
saved_base="$(state_dir)/sync-base"

case "${1:-}" in
  "") ;;
  --abort)
    [[ -f "$merging" ]] || die "no sync under way on '$branch'."
    theirs="$(git rev-parse MERGE_HEAD)"
    # Without recursion, whatever git's config says: the submodules are
    # brought back below, and one at a third commit stays there.
    git -c submodule.recurse=false merge --abort
    if [[ -f "$saved_base" ]]; then
      bash "$OVERLOAD_SCRIPTS/journal.sh" set base "$(cat "$saved_base")"
      rm -f "$saved_base"
    fi
    bash "$OVERLOAD_SCRIPTS/journal.sh" log "sync with $main undone"
    echo "sync undone: '$branch' is as it was before it."
    failures=""
    while IFS= read -r -d '' -u 3 entry && IFS= read -r -d '' -u 3 path; do
      read -r old mode was now_main _ <<<"$entry"
      [[ "$mode" == 160000 ]] || continue
      head="$(submodule_head "$path")" || continue
      if [[ "$old" != :160000 ]]; then
        echo "the folder of the submodule '$path', which $main added, is still there: the next commit would add it. Empty it, keeping what you need from it."
      elif [[ "$head" == "$now_main" ]]; then
        failure="$(update_submodule "$path" "$was")" || failures+="$failure"$'\n'
      elif [[ "$head" != "$was" ]]; then
        echo "the submodule '$path' is left at $head, neither the branch's commit $was nor $main's."
      fi
    done 3< <(git diff-tree -r -z --no-renames --ignore-submodules=none HEAD "$theirs")
    [[ -z "$failures" ]] || die "the sync is undone, but:
${failures%$'\n'}"
    exit 0
    ;;
  *) die "usage: sync.sh [--abort]" ;;
esac

[[ ! -f "$merging" ]] || die "a merge is under way: resolve it, verify and commit it, or undo it with sync.sh --abort."
dirty="$(uncommitted -- . ":(exclude)$JOURNAL_FILE")"
[[ -z "$dirty" ]] || die "the working tree has uncommitted changes: verify and commit them first.
$dirty"
git show-ref --verify --quiet "refs/heads/$main" || die "no local '$main' to take in."

main_from_upstream "$main"
target="$(git rev-parse --short "refs/heads/$main")"
if git merge-base --is-ancestor "$main" HEAD; then
  echo "'$branch' already holds '$main' ($target): nothing to take in."
  exit 0
fi

# What main did to each submodule since the two parted, read before the merge.
removed=()
both=()
# Without a common commit nothing is read, and git refuses the merge below.
base="$(git merge-base HEAD "refs/heads/$main")" || base="refs/heads/$main"
while IFS= read -r -d '' -u 3 entry && IFS= read -r -d '' -u 3 path; do
  read -r old mode was now_main _ <<<"$entry"
  [[ "$old" == :160000 ]] || continue
  if [[ "$mode" != 160000 ]]; then
    ! submodule_head "$path" >/dev/null || removed+=("$path")
    continue
  fi
  read -r mode _ ours _ < <(git ls-tree HEAD -- "$path") || continue
  [[ "$mode" == 160000 && "$ours" != "$was" && "$ours" != "$now_main" ]] || continue
  both+=("$now_main $path")
done 3< <(git diff-tree -r -z --no-renames --ignore-submodules=none "$base" "refs/heads/$main")

if ((${#removed[@]})); then
  commands=""
  for path in "${removed[@]}"; do
    printf -v quoted '%q' "$path"
    commands+="
  '$path': git submodule deinit -- $quoted"
  done
  die "'$main' removes these submodules, or puts something else at their path, and each has a checkout here: nothing was merged. Empty each folder, keeping what you need from it, then run this again. The command does it, and refuses on local changes, but deletes the files the submodule ignores; with no entry in .gitmodules it does nothing, and the folder is emptied by hand.$commands"
fi

# git cannot tell that one commit contains the other without both.
declare -A unfetched=()
for entry in ${both[@]+"${both[@]}"}; do
  now_main="${entry%% *}"
  path="${entry#* }"
  submodule_head "$path" >/dev/null || continue
  ! git -C "$path" cat-file -e "$now_main^{commit}" 2>/dev/null || continue
  git -C "$path" fetch --quiet --recurse-submodules=no >/dev/null 2>&1 || true
  git -C "$path" cat-file -e "$now_main^{commit}" 2>/dev/null || unfetched["$path"]=1
done

journal_get base >"$saved_base"
bash "$OVERLOAD_SCRIPTS/journal.sh" set base "$target"
bash "$OVERLOAD_SCRIPTS/journal.sh" log "sync: took in $main at $target; base was $(cat "$saved_base")"

merged=0
git merge --no-ff --no-commit --quiet "$main" >/dev/null 2>&1 || merged=$?
conflicts=""
if ((merged != 0)); then
  [[ -n "$(git diff --name-only --diff-filter=U --ignore-submodules=none)" ]] || {
    git merge --abort 2>/dev/null || true
    bash "$OVERLOAD_SCRIPTS/journal.sh" set base "$(cat "$saved_base")"
    rm -f "$saved_base"
    die "git could not merge '$main' into '$branch'; nothing changed."
  }
fi

# The submodules in conflict, apart from the other files.
choices=""
others=(.)
while read -r -d '' -u 3 theirs ours path; do
  # git has an empty folder for a submodule without a checkout; without one,
  # git add -A would drop the choice.
  [[ -e "$path" ]] || mkdir -p "$path"
  others+=(":(exclude,literal)$path")
  choices+="$(submodule_choice "$path" "$theirs" "$ours")"$'\n'
  if [[ -n "${unfetched[$path]:-}" ]]; then
    printf -v quoted '%q' "$path"
    choices+="  main's commit could not be fetched, so the two were not compared: run git -C $quoted fetch before the choice, or sync.sh --abort and sync again once the remote is back"$'\n'
  fi
done 3< <(submodule_conflicts)
((merged == 0)) || conflicts="$(git diff --name-only --diff-filter=U --ignore-submodules=none -- "${others[@]}")"

# Both moved it and it is not in conflict: git took the later commit.
for entry in ${both[@]+"${both[@]}"}; do
  path="${entry#* }"
  read -r mode commit stage _ < <(git ls-files -s -- ":(literal)$path") || continue
  [[ "$mode" == 160000 && "$stage" == 0 ]] || continue
  echo "the submodule '$path' was moved by '$branch' and by '$main': the later commit, which holds both moves, is taken, $commit."
done

# The submodules whose merged pointer is not the branch's. One in conflict has
# no merged pointer.
failures=""
while IFS= read -r -d '' -u 3 entry && IFS= read -r -d '' -u 3 path; do
  read -r _ mode _ commit _ <<<"$entry"
  [[ "$mode" == 160000 ]] || continue
  if submodule_head "$path" >/dev/null; then
    failure="$(update_submodule "$path" "$commit")" || failures+="$failure"$'\n'
  else
    printf -v quoted '%q' "$path"
    echo "the submodule '$path' has no checkout here, $main's commit is recorded: git submodule update --init -- $quoted gets it."
  fi
done 3< <(git diff-index --cached -z --no-renames --ignore-submodules=none HEAD)

report="${choices}${failures}"
report="${report%$'\n'}"
if [[ -n "$conflicts" ]]; then
  die "taking in '$main' ($target) conflicts on these files, left with their markers:
$conflicts
Resolve them, verify and commit the merge with commit.sh; or undo it with sync.sh --abort.${report:+
$report}"
fi
[[ -z "$report" ]] || die "took in '$main' at $target, not committed, but:
$report
Then verify and commit the merge with commit.sh; or undo it with sync.sh --abort."
echo "took in '$main' at $target, not committed: verify, then commit the merge with commit.sh."
