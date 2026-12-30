# shellcheck shell=bash
# Shared by the plugin's scripts: the project's config, the journal, the
# verified tree. Sourced, never run. Every script runs from the project's
# root, the directory Claude Code works in.

OVERLOAD_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export OVERLOAD_SCRIPTS

CONFIG_FILE=".workflow/config"
JOURNAL_FILE=".workflow/journal.md"
# The test-author's throwaway reference model: the plugin's, not the project's.
# shellcheck disable=SC2034 # read by suite.sh
REFERENCE_DIR=".workflow/reference"
CONFIG_VERSION=1
# Every key of this version. `check` has no default: a config without it is
# refused, and a project with no checks writes `check =`, empty, on purpose.
CONFIG_KEYS="version check check_workflow_files check_integrate run_tests run_integrate_tests main integrate rules backlog tests_glob integrate_tests_glob red_types telemetry"

# The refusal, recorded with where it was made, never its message, which can
# hold a branch or a path.
die() {
  echo "overload: $*" >&2
  telemetry_event refusal script="$(basename -- "$0")" at="$(basename -- "${BASH_SOURCE[1]:-$0}"):${BASH_LINENO[0]}"
  exit 1
}

# The project's root, or a refusal outside a git work tree.
in_project() {
  local root
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a git repository."
  cd "$root" || die "cannot enter $root."
}

# Defaults of the keys a config may leave out.
config_default() {
  case "$1" in
    main) echo main ;;
    integrate) echo merge ;;
    backlog) echo .workflow/backlog.md ;;
    rules) echo CLAUDE.md ;;
    tests_glob) echo '**/__tests__/**, **/*.test.*, **/*.spec.*, **/test_*.py, **/*_test.py, **/*_test.go' ;;
    red_types) echo 'AssertionError, NotImplemented' ;;
    telemetry) echo false ;;
    check_workflow_files) echo false ;;
    *) echo '' ;;
  esac
}

# The config file's lines as `key<TAB>value`. Lines are `key = value`; a `#`
# after whitespace starts a comment; nothing is evaluated.
config_entries() {
  local line k v
  [[ -f "$CONFIG_FILE" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%[[:space:]]#*}"
    [[ "$line" == \#* ]] && continue
    [[ "$line" == *=* ]] || continue
    k="${line%%=*}"
    v="${line#*=}"
    k="${k//[[:space:]]/}"
    v="${v#"${v%%[![:space:]]*}"}"
    v="${v%"${v##*[![:space:]]}"}"
    printf '%s\t%s\n' "$k" "$v"
  done <"$CONFIG_FILE"
}

# config_get <key>: the value from OVERLOAD_<KEY> when that variable is set,
# even to empty (a session where the project's container is out of reach
# sets OVERLOAD_CHECK), else from .workflow/config, else the default.
config_get() {
  local key="$1" var k v found=""
  var="OVERLOAD_$(printf '%s' "$key" | tr '[:lower:]' '[:upper:]')"
  if [[ -n "${!var+x}" ]]; then
    printf '%s\n' "${!var}"
    return
  fi
  while IFS=$'\t' read -r k v; do
    if [[ "$k" == "$key" ]]; then
      found=1
      printf '%s\n' "$v"
    fi
  done < <(config_entries)
  [[ -n "$found" ]] || config_default "$key"
}

# Why the config cannot be read, a line each, then where to fix it; nothing
# when it can. Read from the file alone: an environment variable changes a
# value, not the config.
config_problems() {
  local found
  found="$(config_problems_found)"
  [[ -n "$found" ]] || return 0
  printf '%s\n' "$found"
  echo "Fix it on main, or, with a task open, on its branch in a commit of its own (verify.sh, then commit.sh)."
}

config_problems_found() {
  local k v version="" has_check=0
  local -a keys=()
  while IFS=$'\t' read -r k v; do
    [[ "$k" == version ]] && version="$v"
    [[ "$k" == check ]] && has_check=1
    [[ "$k" != telemetry && "$k" != check_workflow_files ]] || [[ "$v" == true || "$v" == false ]] ||
      echo "'$k' is true or false, not '$v'."
    keys+=("$k")
  done < <(config_entries)
  if [[ "$version" != "$CONFIG_VERSION" ]]; then
    echo "$CONFIG_FILE has version '$version', this plugin reads version $CONFIG_VERSION."
  else
    for k in ${keys[@]+"${keys[@]}"}; do
      [[ " $CONFIG_KEYS " == *" $k "* ]] && continue
      echo "'$k' is not a key of version $CONFIG_VERSION, whose keys are: ${CONFIG_KEYS// /, }."
    done
    ((has_check)) || echo "no 'check': the command that checks the tree before each commit, or 'check =' for a project with no checks."
  fi
}

require_config() {
  [[ -f "$CONFIG_FILE" ]] || die "no $CONFIG_FILE in this project: run /overload:setup first."
  local problems
  problems="$(config_problems)"
  [[ -z "$problems" ]] || die "$CONFIG_FILE is refused:
$problems"
}

# The last value of a key, for keys given once.
cfg() {
  config_get "$1" | tail -n 1
}

# Runs a project command in bash, with pipefail, so that `check | tail`
# cannot turn a red run green.
run_project() {
  bash -o pipefail -c "$1"
}

# with_files <command> <file>...: the command with its {files} replaced by
# the files, each quoted for bash.
with_files() {
  local command="$1" quoted="" file
  shift
  for file in "$@"; do
    quoted+="$(printf '%q' "$file") "
  done
  printf '%s\n' "${command//\{files\}/${quoted% }}"
}

current_branch() {
  git branch --show-current
}

on_task_branch() {
  local branch main
  branch="$(current_branch)"
  main="$(cfg main)"
  [[ -n "$branch" && "$branch" != "$main" ]] || die "on '${branch:-a detached HEAD}': this runs on a task's branch."
  [[ -f "$JOURNAL_FILE" ]] || die "'$branch' has no $JOURNAL_FILE: it is not a Workflow Overload task."
}

# Brings the local main up to its upstream, fast-forward only, without
# switching to it. Nothing to do without an upstream, or when main is ahead.
main_from_upstream() {
  local main="$1" remote old new
  remote="$(git config "branch.$main.remote" || true)"
  [[ -n "$remote" ]] || return 0
  # Without the submodules: one whose remote is out of reach would fail the
  # fetch with git's own error, before a script can say what to do.
  git fetch --quiet --recurse-submodules=no "$remote" || die "cannot fetch '$main' from '$remote': settle that, then run this again."
  new="$(git rev-parse -q --verify "$main@{upstream}")" || return 0
  old="$(git rev-parse "refs/heads/$main")"
  [[ "$old" != "$new" ]] || return 0
  git merge-base --is-ancestor "$new" "$old" && return 0
  git merge-base --is-ancestor "$old" "$new" ||
    die "'$main' and its upstream have diverged: settle that by hand, then run this again."
  git update-ref "refs/heads/$main" "$new" "$old"
}

# The plugin's state for this clone: the verified tree, the last green
# `check` (verify.sh's last-check) and the runs' output.
# Inside .git, so that it never lands in a commit.
state_dir() {
  local dir
  dir="$(git rev-parse --git-path overload)"
  mkdir -p "$dir"
  printf '%s\n' "$dir"
}

# stage_all <pathspec>...: git add -A, with the submodules that moved
# whatever .gitmodules ignores: since git 2.54, git add leaves out in silence
# one whose `ignore` is `all`. It acts on GIT_INDEX_FILE, when set.
stage_all() {
  local entry path mode
  git add -A -- "$@" || return 1
  # Each entry is `:<old mode> <new mode> <old id> <new id> <status>`, then
  # its path. What git add left out for another reason stays out.
  while IFS= read -r -d '' entry && IFS= read -r -d '' path; do
    read -r _ mode _ <<<"$entry"
    [[ "$mode" != 160000 ]] || git update-index -- "$path" || return 1
  done < <(git diff-files -z --no-renames --ignore-submodules=dirty -- "$@")
}

# A submodule's pointer is the commit a tree or the index holds for it (mode
# 160000); its checkout, the commit its folder is at.

# submodule_head <path>: the commit of its checkout; fails when it has none.
# The .git is tested first: without one, git answers for the project itself.
submodule_head() {
  git rev-parse --resolve-git-dir "$1/.git" >/dev/null 2>&1 || return 1
  git -C "$1" rev-parse -q --verify HEAD
}

# update_submodule <path> <commit>: brings the checkout to the commit, which
# is the index's pointer. Never with --init or --force, and a checkout already
# there is not touched. git exits 0 when it did nothing, so the checkout is
# read again. A failure prints what to do and fails.
update_submodule() {
  local path="$1" commit="$2" output status=0 head quoted command error=""
  [[ "$(submodule_head "$path")" != "$commit" ]] || return 0
  output="$(git submodule update --checkout --recursive -- "$path" 2>&1)" || status=$?
  head="$(submodule_head "$path")" || head=""
  ((status != 0)) || [[ "$head" != "$commit" ]] || return 0
  printf -v quoted '%q' "$path"
  command="git submodule update --checkout --recursive -- $quoted"
  # Exit 0 without a move: git's config does not register the submodule.
  ((status != 0)) || command="git -C $quoted checkout $commit"
  [[ "$status" == 0 || -z "$output" ]] || error="
git: ${output##*$'\n'}"
  printf "the submodule '%s' should be at %s and could not be brought there.%s\nOnce the cause is settled, run: %s\n" \
    "$path" "$commit" "$error" "$command"
  return 1
}

# name_without_checkout <path>: the line that names a submodule main moved or
# added that has no checkout here; nothing is initialized.
name_without_checkout() {
  local quoted
  printf -v quoted '%q' "$1"
  echo "the submodule '$1' has no checkout here, only its new commit is recorded: git submodule update --init -- $quoted gets it."
}

# how_to_empty <path>...: the way to empty the folders of submodules that main
# removed or replaced, to end a refusal's message.
how_to_empty() {
  local path
  printf '%s' "Empty each folder, keeping what you need from it, then run this again. The command does it, and refuses on local changes, and on a submodule not yet committed on this branch, which takes --force once what you need is out; it deletes the files the submodule ignores; with no entry in .gitmodules it does nothing, and the folder is emptied by hand."
  for path in "$@"; do
    printf "\n  '%s': git submodule deinit -- %q" "$path" "$path"
  done
}

# replaced_at <commit> <path>: true when the commit has something other than a
# submodule at the path, or anything but a folder at one of its parents.
replaced_at() {
  local path="$2" mode
  read -r mode _ < <(git ls-tree "$1" -- "$path") || mode=""
  [[ -z "$mode" ]] || { [[ "$mode" != 160000 ]]; return; }
  while [[ "$path" == */* ]]; do
    path="${path%/*}"
    read -r mode _ < <(git ls-tree "$1" -- "$path") || continue
    [[ "$mode" != 040000 ]]
    return
  done
  return 1
}

# keep_replaced_submodules <commit> <name>: dies, naming the commit as the
# name says, when moving the working tree to it would put something else in place of a submodule, of HEAD or the
# index, that has a checkout here. git deletes the folder for a file or a
# symlink, its .git included, and says nothing; for a folder, a forced switch
# overwrites the files of the same name.
keep_replaced_submodules() {
  local entry path replaced=()
  local -A seen=()
  while IFS= read -r -d '' -u 3 entry; do
    path="${entry#*$'\t'}"
    [[ "$entry" == 160000\ * && -z "${seen[$path]:-}" ]] || continue
    seen["$path"]=1
    submodule_head "$path" >/dev/null || continue
    ! replaced_at "$1" "$path" || replaced+=("$path")
  done 3< <(git ls-tree -r -z HEAD && git ls-files -s -z)
  ((${#replaced[@]} == 0)) ||
    die "'$2' has something else at the path of these submodules, and each has a checkout here, which git would delete or overwrite: the working tree was not touched. $(how_to_empty "${replaced[@]}")"
}

# submodule_conflicts: each submodule in conflict in the index, as
# `<main's commit> <the task's> <path>`, NUL-ended; `removed` stands for the
# commit of the side that removed it.
submodule_conflicts() {
  local entry path mode commit stage
  local -a conflicted=()
  local -A seen=() gitlink=() ours=() theirs=()
  while IFS= read -r -d '' entry; do
    path="${entry#*$'\t'}"
    read -r mode commit stage <<<"${entry%%$'\t'*}"
    [[ -n "${seen[$path]:-}" ]] || {
      conflicted+=("$path")
      seen["$path"]=1
    }
    [[ "$mode" == 160000 ]] || continue
    gitlink["$path"]=1
    [[ "$stage" != 2 ]] || ours["$path"]="$commit"
    [[ "$stage" != 3 ]] || theirs["$path"]="$commit"
  done < <(git ls-files -u -z)
  for path in ${conflicted[@]+"${conflicted[@]}"}; do
    [[ -n "${gitlink[$path]:-}" ]] || continue
    printf '%s %s %s\0' "${theirs[$path]:-removed}" "${ours[$path]:-removed}" "$path"
  done
}

# submodule_choice <path> <main's commit> <the task's>: the conflict and the
# commands that record a choice, as submodule_conflicts gives the commits.
# Never git in the folder of one without a checkout: it would act on the project.
submodule_choice() {
  local path="$1" main_commit="$2" task_commit="$3" quoted kept
  printf -v quoted '%q' "$path"
  printf "'%s' is in conflict: main's commit %s, the task's %s.\n" "$path" "$main_commit" "$task_commit"
  if [[ "$main_commit" == removed || "$task_commit" == removed ]]; then
    kept="$main_commit"
    [[ "$kept" != removed ]] || kept="$task_commit"
    printf '  removed: git rm -- %s\n' "$quoted"
    printf '  kept: git update-index --cacheinfo 160000,%s,%s, and its section in .gitmodules, put back if the merge dropped it\n' "$kept" "$quoted"
  elif submodule_head "$path" >/dev/null; then
    printf '  with X the commit chosen: git -C %s checkout X, then git add -- %s\n' "$quoted" "$quoted"
  else
    printf '  with X the commit chosen: git update-index --cacheinfo 160000,X,%s\n' "$quoted"
  fi
}

# unsettled_submodules: each submodule of a merge under way that a commit
# would record unsettled, with how to settle it; nothing when there is none.
unsettled_submodules() {
  local entry path quoted mode commit old status head theirs ours
  while read -r -d '' theirs ours path; do
    submodule_choice "$path" "$theirs" "$ours"
  done < <(submodule_conflicts)
  while IFS= read -r -d '' entry && IFS= read -r -d '' path; do
    read -r old mode _ commit status <<<"$entry"
    [[ "$status" != U && ("$old" == :160000 || "$mode" == 160000) ]] || continue
    head="$(submodule_head "$path")" || continue
    printf -v quoted '%q' "$path"
    if [[ "$mode" != 160000 ]]; then
      printf "'%s' is removed, but its folder still has a checkout: empty the folder, keeping what you need from it, or keep the submodule with git add -- %s\n" \
        "$path" "$quoted"
    elif [[ "$head" != "$commit" ]]; then
      printf "'%s' is to be committed at %s, but its checkout is at %s.\n" "$path" "$commit" "$head"
      printf "  to take main's commit: git submodule update --checkout --recursive -- %s\n" "$quoted"
      printf "  or, when git's config does not register the submodule: git -C %s checkout %s\n" "$quoted" "$commit"
      printf "  to keep the checkout's commit instead of main's: git add -- %s\n" "$quoted"
    fi
  done < <(git diff-index --cached -z --no-renames --ignore-submodules=none HEAD)
}

# require_settled_submodules: on a task's branch with a merge under way, dies
# when a submodule is not settled, so that a stop of sync.sh that nobody
# settled cannot become a commit.
require_settled_submodules() {
  local branch found
  branch="$(current_branch)"
  [[ -f "$JOURNAL_FILE" && -n "$branch" && "$branch" != "$(cfg main)" ]] || return 0
  [[ -f "$(git rev-parse --git-path MERGE_HEAD)" ]] || return 0
  found="$(unsettled_submodules)"
  [[ -z "$found" ]] || die "a submodule of the merge under way is not settled:
$found"
}

# keep_unchecked_out_pointers <index>: in the index, a submodule without a
# checkout whose folder exists takes the real index's pointer, or none, as
# commit.sh stages it: a sync may have moved, added or removed it.
keep_unchecked_out_pointers() {
  local entry path old mode commit status
  git rev-parse --verify --quiet HEAD >/dev/null || return 0
  while IFS= read -r -d '' -u 3 entry && IFS= read -r -d '' -u 3 path; do
    read -r old mode _ commit status <<<"$entry"
    [[ "$status" != U && ("$old" == :160000 || "$mode" == 160000) && -d "$path" ]] || continue
    ! submodule_head "$path" >/dev/null || continue
    if [[ "$mode" == 160000 ]]; then
      GIT_INDEX_FILE="$1" git update-index --add --replace --cacheinfo "160000,$commit,$path"
    else
      GIT_INDEX_FILE="$1" git update-index --force-remove -- "$path"
    fi
  done 3< <(git diff-index --cached -z --no-renames --ignore-submodules=none HEAD)
}

# The tree of the working directory as a commit would record it, untracked
# files included and ignored files left out, without the journal: updating
# it never invalidates a verify. Built in an index of its own, so that the
# real index stays as it is, and is read for the submodules without a checkout.
work_tree_hash() {
  local index
  index="$(mktemp)"
  # From HEAD's tree, not a copy of the index: a copied index carries stat
  # data that a same-size edit within the same second matches, and git then
  # takes the old content for the file's. Entries read from a tree have none,
  # so every file is hashed.
  if git rev-parse --verify --quiet HEAD >/dev/null; then
    GIT_INDEX_FILE="$index" git read-tree HEAD
  else
    rm -f "$index"
  fi
  keep_unchecked_out_pointers "$index"
  GIT_INDEX_FILE="$index" stage_all . >/dev/null 2>&1 || {
    rm -f "$index"
    die "git add failed while hashing the working tree."
  }
  GIT_INDEX_FILE="$index" git rm -q --cached --ignore-unmatch -- "$JOURNAL_FILE" >/dev/null
  GIT_INDEX_FILE="$index" git write-tree
  rm -f "$index"
}

# The same hash for a commit's tree.
commit_tree_hash() {
  local index
  index="$(mktemp)"
  GIT_INDEX_FILE="$index" git read-tree "$1"
  GIT_INDEX_FILE="$index" git rm -q --cached --ignore-unmatch -- "$JOURNAL_FILE" >/dev/null
  GIT_INDEX_FILE="$index" git write-tree
  rm -f "$index"
}

# uncommitted [<git status argument>...]: the uncommitted changes, as git
# status --porcelain lists them. --ignore-submodules=dirty, whatever git's
# config or .gitmodules ignores: a submodule that moved counts, as in
# work_tree_hash; changes inside one do not, since no commit of the project
# can hold them.
uncommitted() {
  git status --porcelain --ignore-submodules=dirty "$@"
}

# The tree that may be committed, as `<tree> <branch> <time>`: the last green
# verify's, whether its `check` ran, was skipped or is empty.
verified_file() {
  printf '%s/verified\n' "$(state_dir)"
}

# The last green `verify.sh --integrate`, check_integrate included, as
# `<tree> <branch> <time> <main's commit>`: integrate.sh wants one on the
# branch since main last moved, not one on every tree, so that the slow tests
# run once per task and again after a sync, not after every fix.
integrated_file() {
  printf '%s/verified-integrate\n' "$(state_dir)"
}

# Succeeds when the working tree is the one the last green verify recorded.
is_verified() {
  local file
  file="$(verified_file)"
  [[ -f "$file" ]] || return 1
  [[ "$(cut -d' ' -f1 "$file")" == "$(work_tree_hash)" ]]
}

now() {
  date -u +%Y-%m-%dT%H:%M:%SZ
}

# Telemetry: with `telemetry = true`, the scripts record events, which a
# worker turns into the records sent to the plugin's maintainer. With it
# off, nothing is written, not even locally. Its state is in git's common
# dir, not in state_dir: every worktree of a clone shares it, so that a
# clone has one install_id and the events of a worktree outlive it. The
# variables OVERLOAD_TELEMETRY_* are the telemetry's own: no config key
# starts with `telemetry_`.

# Succeeds when the scripts record: the key on and a session to record in,
# from CLAUDE_CODE_SESSION_ID, which Claude Code sets in the model's Bash.
telemetry_on() {
  [[ "${CLAUDE_CODE_SESSION_ID:-}" =~ ^[A-Za-z0-9-]+$ ]] || return 1
  [[ "$(cfg telemetry 2>/dev/null)" == true ]]
}

# The clone's telemetry folder, an absolute path.
telemetry_dir() {
  local common
  common="$(git rev-parse --git-common-dir 2>/dev/null)" || return 1
  common="$(cd "$common" && pwd)" || return 1
  printf '%s/overload/telemetry\n' "$common"
}

# telemetry_event [--branch <branch>] <name> [<key>=<value>...]: appends the
# event to the session's file, with its UTC time and the task_id of the
# branch's task (of <branch>, once a merge left it), empty outside a task. A
# value of digits, or true or false, is written as such, any other as a
# string. Never fails, never prints, never exits: telemetry changes no
# script's result.
telemetry_event() {
  telemetry_on 2>/dev/null || return 0
  (telemetry_write "$@") >/dev/null 2>&1 || true
}

telemetry_write() {
  local dir branch="" task="" line pair key value
  if [[ "$1" == --branch ]]; then
    branch="$2"
    shift 2
  elif [[ -f "$JOURNAL_FILE" ]]; then
    branch="$(current_branch)"
    [[ "$branch" != "$(cfg main)" ]] || branch=""
  fi
  dir="$(telemetry_dir)"
  mkdir -p "$dir/events"
  [[ -s "$dir/install_id" ]] || telemetry_uuid >"$dir/install_id"
  [[ -z "$branch" ]] || task="$(telemetry_task_id "$dir" "$branch")"
  line="{\"t\":\"$(now)\",\"event\":$(telemetry_json "$1"),\"task_id\":$(telemetry_json "$task")"
  [[ -z "$task" ]] || line+=",\"task\":$(telemetry_json "$(sed -n 2p "$dir/tasks/$branch")")"
  shift
  for pair in "$@"; do
    key="${pair%%=*}" value="${pair#*=}"
    if [[ "$value" =~ ^(0|[1-9][0-9]{0,15}|true|false)$ ]]; then
      line+=",$(telemetry_json "$key"):$value"
    else
      line+=",$(telemetry_json "$key"):$(telemetry_json "$value")"
    fi
  done
  printf '%s}\n' "$line" >>"$dir/events/$CLAUDE_CODE_SESSION_ID.jsonl"
}

# A JSON string: the plugin's names and numbers, control characters dropped.
telemetry_json() {
  local text="${1//[$'\001'-$'\037']/}"
  text="${text//\\/\\\\}"
  printf '"%s"' "${text//\"/\\\"}"
}

telemetry_uuid() {
  python3 -c 'import uuid; print(uuid.uuid4())'
}

# telemetry_spec_id <path>: prints the spec's id, an HMAC of its path under
# the clone's spec_key, written when missing; prints nothing and fails when
# the telemetry folder cannot be had. Call it only under telemetry_on.
telemetry_spec_id() {
  local dir path="$1"
  dir="$(telemetry_dir)" || return 1
  mkdir -p "$dir" 2>/dev/null || return 1
  [[ -s "$dir/spec_key" ]] || { telemetry_uuid >"$dir/spec_key"; } 2>/dev/null || return 1
  [[ -s "$dir/spec_key" ]] || return 1
  while [[ "$path" == ./* ]]; do path="${path#./}"; done
  python3 - "$dir/spec_key" "$path" 2>/dev/null <<'PY' || return 1
import hashlib, hmac, sys, uuid
key = open(sys.argv[1], encoding="utf-8").read().strip()
digest = hmac.new(key.encode(), sys.argv[2].encode(), hashlib.sha256).digest()
print(uuid.UUID(bytes=digest[:16], version=4))
PY
}

# telemetry_task_id <dir> <branch>: the task's random id, made by its first
# event, kept until its merge; the file's second line is the task's kind, as
# the journal says it at each event, for the events after the merge and
# the sessions that resume the task.
telemetry_task_id() {
  local file="$1/tasks/$2" id kind
  if [[ ! -s "$file" ]]; then
    mkdir -p "$(dirname -- "$file")"
    telemetry_uuid >"$file"
  fi
  id="$(head -n 1 -- "$file")"
  if [[ -f "$JOURNAL_FILE" ]]; then
    kind="$(telemetry_task_kind)"
    [[ "$(sed -n 2p -- "$file")" == "$kind" ]] || printf '%s\n%s\n' "$id" "$kind" >"$file"
  fi
  printf '%s\n' "$id"
}

# The kind of the journal's task, as a run record names it.
telemetry_task_kind() {
  local tier
  tier="$(journal_get tier)"
  if [[ "$tier" == A ]]; then
    echo acceptance
  elif [[ "$tier" == D || ("$tier" == P && -n "$(journal_get change)") ]]; then
    echo change
  elif [[ "$tier" == P ]]; then
    echo plan
  elif [[ -n "$(journal_get item)" ]]; then
    echo item
  elif [[ "$(journal_get command)" == build ]]; then
    echo build
  elif [[ "$tier" == S ]]; then
    echo s
  else
    echo spec
  fi
}

# telemetry_task_end <branch>: the task ended; its id goes.
telemetry_task_end() {
  local dir
  dir="$(telemetry_dir 2>/dev/null)" || return 0
  rm -f -- "$dir/tasks/$1" 2>/dev/null || true
}

# journal_get <key>: a `key: value` line of the journal's header.
journal_get() {
  [[ -f "$JOURNAL_FILE" ]] || return 0
  sed -n "s/^$1: *//p" "$JOURNAL_FILE" | head -n 1
}

# glob_pathspecs <key>: a key's comma-separated globs as git pathspecs, one
# per line.
glob_pathspecs() {
  local glob
  local -a globs=()
  IFS=',' read -ra globs <<<"$(cfg "$1")"
  for glob in ${globs[@]+"${globs[@]}"}; do
    glob="${glob#"${glob%%[![:space:]]*}"}"
    glob="${glob%"${glob##*[![:space:]]}"}"
    [[ -n "$glob" ]] && printf ':(glob)%s\n' "$glob"
  done
}

# Every test file as git pathspecs: those `check` runs (`tests_glob`) and
# those it leaves out (`integrate_tests_glob`), which the suite records and
# guards alike.
tests_pathspecs() {
  glob_pathspecs tests_glob
  glob_pathspecs integrate_tests_glob
}

# The config's test globs, for a message.
tests_globs() {
  local outside
  outside="$(cfg integrate_tests_glob)"
  printf 'tests_glob: %s%s\n' "$(cfg tests_glob)" "${outside:+; integrate_tests_glob: $outside}"
}

# outside_check <file>...: those of the files, present in the working tree,
# that `integrate_tests_glob` matches. They run through `run_integrate_tests`,
# the others through `run_tests`; a file both globs match is outside check,
# since a project sets that glob on purpose and the default `tests_glob` is
# broad.
outside_check() {
  local file
  local -a specs=()
  local -A matched=()
  mapfile -t specs < <(glob_pathspecs integrate_tests_glob)
  ((${#specs[@]})) || return 0
  while IFS= read -r file; do
    matched["$file"]=1
  done < <(git ls-files -c -o --exclude-standard -- "${specs[@]}")
  for file in "$@"; do
    [[ -n "${matched[$file]:-}" ]] && printf '%s\n' "$file"
  done
  return 0
}

# green_lists <branch>: the folder of a branch's green lists, the new tests
# a valid red found passing already, for the step review. A list is named
# after the HEAD it was made on: the next chunk, on another HEAD, finds none.
green_lists() {
  printf '%s/red-check-green/%s\n' "$(state_dir)" "$1"
}

# The green list of this branch and HEAD; the file exists after a valid red
# on them, empty when no new test passed.
green_list() {
  printf '%s/%s.txt\n' "$(green_lists "$(current_branch)")" "$(git rev-parse HEAD)"
}

# head_names_dir <branch>: the folder of the names the red check keeps of the
# tests HEAD has, for the later red checks of the same chunk.
head_names_dir() {
  printf '%s/red-check-names/%s\n' "$(state_dir)" "$1"
}

# The kept names of this branch and HEAD, `<test-file>\t<name>` per line: a
# file with no line has none kept. The file is there after a valid red only.
head_names() {
  printf '%s/%s.txt\n' "$(head_names_dir "$(current_branch)")" "$(git rev-parse HEAD)"
}

# The config's `rules` entries, files and folders, one per line, trimmed.
rules_entries() {
  local entry
  local -a entries=()
  IFS=',' read -ra entries <<<"$(cfg rules)"
  for entry in ${entries[@]+"${entries[@]}"}; do
    entry="${entry#"${entry%%[![:space:]]*}"}"
    entry="${entry%"${entry##*[![:space:]]}"}"
    [[ -n "$entry" ]] && printf '%s\n' "$entry"
  done
  return 0
}

# docs_only <tree>: succeeds when the task is one of /overload:task that
# decides on main (a spec in the journal; a plan and no item; a change of
# a plan or spec main holds) and its changes from its base to <tree> are
# documents only: specs, plans, their inputs, the backlog, the files of the
# config's `rules` (a decision record added, marked superseded, a rule), in
# any change. Such a task closes without `check_integrate` and without the
# final review: its reviewer judged the spec or plan and its decision
# records, the human approved them, or the drop, at its checkpoint. The
# journal is never part of the change.
# --ignore-submodules=none, here and in acceptance_without_fixes: a
# diff.ignoreSubmodules in git's config would hide a submodule that moved.
docs_only() {
  local tree="$1" base backlog entry file
  local -a rules=()
  [[ "$(journal_get command)" != build ]] || return 1
  [[ -n "$(journal_get spec)" || -n "$(journal_get change)" || (-n "$(journal_get plan)" && -z "$(journal_get item)") ]] || return 1
  base="$(journal_get base)"
  [[ -n "$base" ]] || return 1
  backlog="$(cfg backlog)"
  mapfile -t rules < <(rules_entries)
  while IFS= read -r file; do
    case "$file" in
      "$JOURNAL_FILE" | "$backlog" | .workflow/specs/* | .workflow/plans/* | .workflow/inputs/*) continue ;;
    esac
    for entry in ${rules[@]+"${rules[@]}"}; do
      entry="${entry%/}"
      [[ "$file" == "$entry" || "$file" == "$entry"/* ]] && continue 2
    done
    return 1
  done < <(git diff --name-only --no-renames --ignore-submodules=none "$base" "$tree")
  return 0
}

# is_acceptance: the task is a plan's acceptance, /overload:build <plan>: a
# build with a plan and no spec.
is_acceptance() {
  [[ "$(journal_get command)" == build && -z "$(journal_get spec)" && -n "$(journal_get plan)" ]]
}

# acceptance_without_fixes <tree>: succeeds on an acceptance whose changes
# from its base to <tree> are its plan alone, the steps' outcome: no code to
# review, though check_integrate still runs on the code the items built.
acceptance_without_fixes() {
  local base file plan
  is_acceptance || return 1
  base="$(journal_get base)" plan="$(journal_get plan)"
  [[ -n "$base" ]] || return 1
  while IFS= read -r file; do
    [[ "$file" == "$JOURNAL_FILE" || "$file" == "$plan" ]] || return 1
  done < <(git diff --name-only --no-renames --ignore-submodules=none "$base" "$1")
  return 0
}

# close_next <tree>: the step after a green `verify.sh --integrate` on the
# tree: close/write for a task of docs only that decides on main, whose
# lessons and backlog went to its checkpoint; close/lessons for an
# acceptance without fixes; close/review otherwise.
close_next() {
  if docs_only "$1"; then
    echo close/write
  elif acceptance_without_fixes "$1"; then
    echo close/lessons
  else
    echo close/review
  fi
}

# Phases set by the scripts: running a script is the decision, so its
# outcome moves the phase, only from the phases its header names, and only
# when what it checked is what the next phase needs. A red never moves it;
# any other phase is left alone.

# phase_to <phase>: sets the journal's phase, and says so.
phase_to() {
  bash "$OVERLOAD_SCRIPTS/journal.sh" set phase "$1"
  echo "phase: $1"
}

# phase_stays <why>: a phase the outcome could have moved, left as it is.
phase_stays() {
  echo "phase stays $(journal_get phase): $1"
}

# spec_chunks [<commit>]: the chunks of the journal's spec, a line each as
# spec.py prints them, from the working tree or from a commit (none when the
# commit lacks the spec). Fails with spec.py's message.
# shellcheck disable=SC2120 # the commit is optional
spec_chunks() {
  local spec
  spec="$(journal_get spec)"
  [[ -n "$spec" ]] || {
    echo "the journal names no spec" >&2
    return 1
  }
  if [[ -z "${1:-}" ]]; then
    python3 "$OVERLOAD_SCRIPTS/spec.py" chunks "$spec"
  elif git cat-file -e "$1:$spec" 2>/dev/null; then
    git show "$1:$spec" | python3 "$OVERLOAD_SCRIPTS/spec.py" chunks -
  fi
}

# next_chunk_phase <chunks>: the first open chunk's first step, or the close.
next_chunk_phase() {
  local n state first
  while IFS=$'\t' read -r n state _ first; do
    if [[ "$state" == open ]]; then
      echo "l/chunk-$n/$first"
      return
    fi
  done <<<"$1"
  echo close/check
}

suite_refs() {
  # for-each-ref matches a pattern up to a slash: the records of fix/x/y are
  # not those of fix/x/y-other.
  git for-each-ref --format='%(refname)' "refs/overload/suite/$1" | sort -V
}

# The plans: .workflow/plans/<name>.md, beside the specs. One is open at a
# time: approved on main, until its acceptance makes it done or a task drops
# it. An item of the open plan is worked by one task at a time, recorded
# under the state folder while its branch lives: the plan, on main, cannot
# tell an item whose branch is open from one nobody started. Its acceptance
# is recorded the same way, as the work `acceptance`.

# The plans and specs main's working tree tracks, a path per line.
tracked_plans() { git ls-files -- '.workflow/plans/*.md'; }
tracked_specs() { git ls-files -- '.workflow/specs/*.md'; }

# open_plans: the tracked plans with 'status: approved', a path per line.
open_plans() {
  local plan
  while IFS= read -r plan; do
    [[ -n "$plan" && "$(python3 "$OVERLOAD_SCRIPTS/spec.py" status "$plan")" == approved ]] && printf '%s\n' "$plan"
  done < <(tracked_plans)
  return 0
}

item_records_dir() {
  printf '%s/items\n' "$(state_dir)"
}

# record_item <plan> <n|acceptance> <command>: this branch works item <n>
# of <plan>, or its acceptance.
record_item() {
  local file
  file="$(item_records_dir)/$(current_branch)"
  mkdir -p "$(dirname "$file")"
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >"$file"
}

# item_records: `<branch> <plan> <n|acceptance> <command>` for each branch
# that works an item, or the acceptance, and still exists: a record whose
# branch is gone counts no more.
item_records() {
  local dir file branch
  dir="$(item_records_dir)"
  [[ -d "$dir" ]] || return 0
  while IFS= read -r file; do
    branch="${file#"$dir"/}"
    git show-ref --verify --quiet "refs/heads/$branch" || continue
    printf '%s\t%s\n' "$branch" "$(cat "$file")"
  done < <(find "$dir" -type f | sort)
}

# clear_branch_records <branch>: removes what the scripts keep of a branch
# outside its tree: the suite's records, the stubs' state, the kept files,
# the green lists, the old tests' names, the item it works. Fails when there
# was nothing.
clear_branch_records() {
  local ref path found=1
  while IFS= read -r ref; do
    git update-ref -d "$ref"
    found=0
  done < <(git for-each-ref --format='%(refname)' "refs/overload/suite/$1" "refs/overload/base/$1")
  for path in "$(state_dir)/kept/$1" "$(green_lists "$1")" "$(head_names_dir "$1")" "$(item_records_dir)/$1"; do
    [[ -e "$path" ]] || continue
    rm -rf -- "$path"
    found=0
  done
  return "$found"
}

# work_name <n|acceptance>: a record's work, for a message.
work_name() {
  if [[ "$1" == acceptance ]]; then echo "the acceptance"; else echo "item $1"; fi
}

# item_open_elsewhere <plan>: the first record of the plan on a branch other
# than this one, as `<branch> <n|acceptance> <command>`; fails when there is
# none.
item_open_elsewhere() {
  local branch plan n command current
  current="$(current_branch)"
  while IFS=$'\t' read -r branch plan n command; do
    if [[ "$plan" == "$1" && "$branch" != "$current" ]]; then
      printf '%s\t%s\t%s\n' "$branch" "$n" "$command"
      return 0
    fi
  done < <(item_records)
  return 1
}

# plan_in_head <plan>: dies unless HEAD holds the plan approved.
plan_in_head() {
  local status
  git cat-file -e "HEAD:$1" 2>/dev/null || die "$1 is not a file on $(cfg main): a task approves a plan, and its merge brings it there."
  status="$(git show "HEAD:$1" | python3 "$OVERLOAD_SCRIPTS/spec.py" status -)"
  [[ "$status" == approved ]] || die "$1 is not 'status: approved' but '${status:-none}': only the open plan has items to work, or changes."
}

# item_can_open <plan> <n>: prints `<n> <S|L> <title>` when a task can open
# the item of the plan, on main; dies with why it cannot.
item_can_open() {
  local plan="$1" n="$2" other line branch n_other
  local -a specs=()
  plan_in_head "$plan"
  if other="$(item_open_elsewhere "$plan")"; then
    IFS=$'\t' read -r branch n_other _ <<<"$other"
    die "$(work_name "$n_other") of $plan is open on branch $branch: one item at a time."
  fi
  mapfile -t specs < <(tracked_specs)
  line="$(python3 "$OVERLOAD_SCRIPTS/spec.py" opens "$plan" "$n" ${specs[@]+"${specs[@]}"} 2>&1)" ||
    die "${line#spec.py: }"
  printf '%s\n' "$line"
}

