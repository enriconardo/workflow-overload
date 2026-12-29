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

journal_get base >"$saved_base"
bash "$OVERLOAD_SCRIPTS/journal.sh" set base "$target"
bash "$OVERLOAD_SCRIPTS/journal.sh" log "sync: took in $main at $target; base was $(cat "$saved_base")"

merged=0
git merge --no-ff --no-commit --quiet "$main" >/dev/null 2>&1 || merged=$?
conflicts=""
if ((merged != 0)); then
  conflicts="$(git diff --name-only --diff-filter=U --ignore-submodules=none)"
  [[ -n "$conflicts" ]] || {
    git merge --abort 2>/dev/null || true
    bash "$OVERLOAD_SCRIPTS/journal.sh" set base "$(cat "$saved_base")"
    rm -f "$saved_base"
    die "git could not merge '$main' into '$branch'; nothing changed."
  }
fi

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

if [[ -n "$conflicts" ]]; then
  die "taking in '$main' ($target) conflicts on these files, left with their markers:
$conflicts
Resolve them, verify and commit the merge with commit.sh; or undo it with sync.sh --abort.${failures:+
${failures%$'\n'}}"
fi
[[ -z "$failures" ]] || die "took in '$main' at $target, not committed, but:
${failures%$'\n'}
Then verify and commit the merge with commit.sh; or undo it with sync.sh --abort."
echo "took in '$main' at $target, not committed: verify, then commit the merge with commit.sh."
