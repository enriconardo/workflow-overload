#!/usr/bin/env bash
# PreToolUse hook on Bash, Read and Grep: inside a Workflow Overload task, refuses a `git commit`
# or `git merge` typed directly, since commits go through commit.sh, on the
# tree verify recorded, and merges through integrate.sh; one a command only
# mentions, in a quoted word or a heredoc, passes (typed_commit.py). Silent without a
# journal, and cheap: Python only runs when one exists. With the telemetry
# on, it records a denial, and the session's effort level when it changes,
# in the session the hook's input names: the only hook of the plugin whose
# input carries the effort, from the main agent's Bash calls only. Also
# refuses the test-author's Read, Grep or Bash command that reads the source
# its chunk changes (the spec's chunk line of the journal's phase
# l/chunk-<n>/<step>), as a deny the agent sees and goes on from: the other
# callers' Reads and Greps end before any Python starts. Fails open on
# whatever it cannot read.
journal="${CLAUDE_PROJECT_DIR:-$PWD}/.workflow/journal.md"
[[ -f "$journal" ]] || exit 0
input="$(cat)"
tool_re='"tool_name"[[:space:]]*:[[:space:]]*"(Read|Grep)"'
if [[ "$input" =~ $tool_re ]]; then
  [[ "$input" == *overload:step-test-author* ]] || exit 0
fi
scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export GUARD_SCRIPTS="$scripts"
if [[ "$input" == *overload:step-test-author* ]]; then
  root="${CLAUDE_PROJECT_DIR:-$PWD}"
  # shellcheck source=lib.sh
  source "$scripts/lib.sh"
  cd "$root" || exit 0
  GUARD_ROOT="$root"
  GUARD_PHASE="$(journal_get phase)"
  GUARD_SPEC="$(journal_get spec)"
  GUARD_TESTS_GLOB="$(cfg tests_glob)"
  GUARD_INTEGRATE_GLOB="$(cfg integrate_tests_glob)"
  GUARD_RULES="$(cfg rules)"
  export GUARD_ROOT GUARD_PHASE GUARD_SPEC GUARD_TESTS_GLOB GUARD_INTEGRATE_GLOB GUARD_RULES
fi
# The input goes on a descriptor of its own: an environment variable holds at
# most 128 KB on Linux, and Python's stdin is its program.
out="$(python3 - 3<<<"$input" <<'PY'
import json, os, re, subprocess, sys
try:
    with open(3, encoding="utf-8", errors="replace") as handle:
        data = json.loads(handle.read())
except (OSError, ValueError):
    sys.exit(0)
if not isinstance(data, dict):
    sys.exit(0)
tool_input = data.get("tool_input")
tool_input = tool_input if isinstance(tool_input, dict) else {}
command = str(tool_input.get("command", ""))
deny = ""


POSIX = {"alpha": "a-zA-Z", "digit": "0-9", "alnum": "a-zA-Z0-9", "upper": "A-Z",
         "lower": "a-z", "space": " \\t\\n\\r\\f\\v", "blank": " \\t",
         "punct": "!-/:-@\\[-`{-~", "xdigit": "0-9A-Fa-f",
         "cntrl": "\\x00-\\x1f\\x7f", "print": " -~", "graph": "!-~"}


def class_end(glob, i):
    """Index of the `]` closing the class opened at `i`, or -1."""
    j = i + 1
    if glob[j:j + 1] in ("!", "^"):
        j += 1
    if glob[j:j + 1] == "]":
        j += 1
    while j < len(glob):
        if glob.startswith("[:", j) and glob.find(":]", j + 2) > 0:
            j = glob.find(":]", j + 2) + 2
        elif glob[j] == "\\":
            j += 2
        elif glob[j] == "]":
            return j
        else:
            j += 1
    return -1


def glob_regex(glob, ripgrep=False):
    """The glob as git reads it, or as ripgrep does."""
    try:
        return glob_compile(glob, ripgrep)
    except re.error:
        return re.compile(r"(?!)")


def glob_compile(glob, ripgrep):
    out, i = "", 0
    while i < len(glob):
        opens = i == 0 or glob[i - 1] == "/"
        if glob.startswith("**/", i) and (opens or not ripgrep):
            out += "(?:.*/)?"
            i += 3
        elif glob[i:] == "**" and opens or not ripgrep and re.match(r"\*\*+\Z", glob[i:]):
            out += ".*"
            i = len(glob)
        elif glob[i] == "\0":
            out += ".*"
            i += 1
        elif glob[i] == "*":
            out += "[^/]*"
            while glob[i:i + 1] == "*":
                i += 1
        elif glob[i] == "\\" and i + 1 < len(glob):
            out += re.escape(glob[i + 1])
            i += 2
        elif glob[i] == "?":
            out += "[^/]"
            i += 1
        elif glob[i] == "[" and class_end(glob, i) > 0:
            end = class_end(glob, i)
            body = glob[i + 1:end]
            neg = body[:1] in ("!", "^")
            body = body[1:] if neg else body
            items, j = "", 0
            while j < len(body):
                named = re.match(r"\[:(\w+):\]", body[j:])
                if named and named.group(1) in POSIX:
                    items += POSIX[named.group(1)]
                    j += named.end()
                elif named:
                    raise re.error("unknown class")
                else:
                    if body[j] == "\\" and j + 1 < len(body):
                        first, j = body[j + 1], j + 2
                    else:
                        first, j = body[j], j + 1
                    items += re.escape(first)
                    if (body[j:j + 1] == "-" and j + 1 < len(body)
                            and not body.startswith("[:", j + 1)):
                        j += 1
                        if body[j] == "\\" and j + 1 < len(body):
                            last, j = body[j + 1], j + 2
                        else:
                            last, j = body[j], j + 1
                        if ord(last) >= ord(first):
                            items += "-" + re.escape(last)
            out += "(?!/)[" + ("^" if neg else "") + items + "]"
            i = end + 1
        else:
            out += re.escape(glob[i])
            i += 1
    return re.compile(out + r"\Z")


def split(value):
    return [item.strip() for item in (value or "").split(",") if item.strip()]


def is_source(rel, globs, rules):
    if any(g.match(rel) for g in globs):
        return False
    parts = rel.split("/")
    if set(parts[:-1]) & {"test", "tests", "__tests__", "spec", "specs",
                          "fixtures", "testdata", "__mocks__"}:
        return False
    if rel == ".workflow" or rel.startswith(".workflow/"):
        return False
    for rule in rules:
        rule = os.path.normpath(rule)
        if rel == rule or rel.startswith(rule + "/"):
            return False
    return not rel.endswith((".md", ".rst"))


def protected_files():
    """(real root, the chunk's protected files, relative), or None: any failure fails open."""
    env = os.environ
    match = re.match(r"^l/chunk-(\d+)/(\w+)$", env.get("GUARD_PHASE", ""))
    spec_file = env.get("GUARD_SPEC", "")
    root = env.get("GUARD_ROOT", "")
    if not (match and spec_file and root and os.path.isfile(spec_file)):
        return None
    sys.path.insert(0, env["GUARD_SCRIPTS"])
    import spec
    with open(spec_file, encoding="utf-8") as handle:
        chunk = spec.sources(handle.read(), int(match.group(1)))
    chunk = [os.path.normpath(c) for c in chunk if not re.search(r"[*?\[]", c)]
    if not chunk:
        return None
    globs = [glob_regex(g) for g in split(env.get("GUARD_TESTS_GLOB")) + split(env.get("GUARD_INTEGRATE_GLOB"))]
    rules = split(env.get("GUARD_RULES"))
    real_root = os.path.realpath(root)
    listed = subprocess.run(["git", "ls-tree", "-r", "-z", "--name-only", "HEAD"],
                            cwd=root, capture_output=True).stdout
    files = set(n.decode("utf-8", "surrogateescape") for n in listed.split(b"\0") if n)
    if match.group(2) in ("implement", "verify", "review", "commit"):
        for c in chunk:
            start = os.path.join(root, c)
            if os.path.isfile(start):
                files.add(c)
            for dirpath, dirs, names in os.walk(start):
                dirs[:] = [d for d in dirs if d != ".git"]
                files.update(os.path.relpath(os.path.join(dirpath, n), root) for n in names)
    found = []
    for rel in sorted(files):
        if not any(rel == c or rel.startswith(c + "/") for c in chunk):
            continue
        if is_source(rel, globs, rules):
            found.append(rel)
    return real_root, found


def expand_braces(glob):
    found = re.search(r"\{([^{}]*)\}", glob)
    if not found:
        return [glob]
    out = []
    # ripgrep drops an empty alternative.
    for alt in [a for a in found.group(1).split(",") if a] or [""]:
        out += expand_braces(glob[:found.start()] + alt + glob[found.end():])
    return out


def split_patterns(glob, whole):
    """The patterns Claude Code's Grep makes of its `glob`: split on whitespace and on commas
    outside braces, or, `whole`, as 2.1.332 does, no word with braces split on commas.
    ripgrep takes one that starts with `#` as a comment."""
    out = []
    for word in glob.split():
        if whole and "{" in word and "}" in word:
            out.append(word)
            continue
        depth, part = 0, ""
        for char in word:
            if char == "," and not depth:
                out.append(part)
                part = ""
                continue
            depth = max(0, depth + (char == "{") - (char == "}"))
            part += char
        out.append(part)
    return [p for p in out if p and not p.startswith("#")]


def pattern_matches(pattern, below, folder):
    """Whether one ripgrep glob matches the path below the folder searched: its bare name
    only without a slash, one at the end apart, which takes folders alone."""
    if pattern.endswith("/"):
        if not folder:
            return False
        pattern = pattern[:-1]
    subject = below if "/" in pattern else below.rsplit("/", 1)[-1]
    if pattern.startswith("/"):
        pattern = pattern[1:]
    if "{" in pattern:
        # ripgrep reads `**` before it expands the braces: one that ends an alternative
        # crosses slashes (NUL, for glob_compile) after a slash, and is a `*` alone.
        pattern = re.sub(r"/\*\*(?=[,}])", "/\0", pattern)
        pattern = re.sub(r"(?<=[{,])\*\*(?=[,}])", "*", pattern)
    return any(glob_regex(one, ripgrep=True).match(subject) for one in expand_braces(pattern))


def glob_hits(glob, below):
    """Whether a Grep `glob` searches the path below the folder, with either split of it."""
    return any(searches(split_patterns(glob, whole), below) for whole in (False, True))


def searches(patterns, below):
    """Whether ripgrep searches the path with these globs: the last that matches decides,
    a leading `!` excluding, a folder with all it holds; with none, only exclusions let
    the file in."""
    def last_match(path, folder):
        for pattern in reversed(patterns):
            if pattern_matches(pattern[pattern.startswith("!"):], path, folder):
                return pattern
        return ""

    parts = below.split("/")
    if any(last_match("/".join(parts[:i]), True).startswith("!") for i in range(1, len(parts))):
        return False
    last = last_match(below, False)
    return not last.startswith("!") if last else all(p.startswith("!") for p in patterns)


def named_in(command, rel, root):
    """Whether the command names `rel` as a word, an append to it apart."""
    forms = {rel, "./" + rel, os.path.join(root, rel), os.path.join(os.path.realpath(root), rel)}
    alt = "|".join(re.escape(f) for f in sorted(forms, key=len, reverse=True))
    end = r"""(?=$|[\s'";|&)])"""
    command = re.sub(r""">>\s*['"]?(?:""" + alt + r""")['"]?""" + end, " ", command)
    return re.search(r"""(?:^|[\s'"=<>])(?:""" + alt + r""")""" + end, command) is not None


def refused_read():
    """(path, kind) of the chunk's source the call reads, or None."""
    tool = data.get("tool_name")
    protected = protected_files()
    if not protected or not protected[1]:
        return None
    real_root, files = protected
    root = os.environ["GUARD_ROOT"]
    real = {os.path.realpath(os.path.join(real_root, rel)): rel for rel in files}

    def resolve(path):
        return os.path.realpath(os.path.join(root, path))

    if tool == "Read":
        file_path = str(tool_input.get("file_path", ""))
        return (real.get(resolve(file_path)), "") if file_path else None
    if tool == "Grep":
        target = resolve(str(tool_input.get("path") or "") or ".")
        if target in real:
            return real[target], ""
        if tool_input.get("output_mode") != "content":
            return None
        glob = tool_input.get("glob")
        prefix = target.rstrip("/") + "/"
        for path, rel in real.items():
            if path.startswith(prefix):
                if not (isinstance(glob, str) and glob) or glob_hits(glob, path[len(prefix):]):
                    return rel, "dir"
        return None
    for rel in files:
        if named_in(command, rel, root):
            return rel, ""
    return None


def typed_commit():
    """Whether the command runs a commit or a merge; False on a text it cannot read."""
    if not re.search("commit|merge", command):
        return False
    sys.path.insert(0, os.environ["GUARD_SCRIPTS"])
    try:
        from typed_commit import runs_commit_or_merge
        return runs_commit_or_merge(command)
    except Exception:
        return False


hit = None
if data.get("agent_type") == "overload:step-test-author" and os.environ.get("GUARD_ROOT"):
    try:
        hit = refused_read()
    except Exception:
        hit = None
if hit and hit[0]:
    found, kind = hit
    if kind == "dir":
        advice = "Narrow the Grep with `path` or `glob` to the tests, helpers and declarations."
    else:
        advice = f"Take signatures from the spec and from the declarations it does not change; append a stub at the file's end with `cat >> {found}` without reading it; report a signature found only in that source as a gap of the spec, and stop."
    deny = json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": f"{found} is source this chunk changes, and the test-author does not read it. {advice}",
    }})
    print(deny)
    print(str(data.get("session_id") or "") if re.match(r"^[A-Za-z0-9-]+$", str(data.get("session_id") or "")) else "")
    print("")
    sys.exit(0)
if data.get("tool_name") in ("Read", "Grep"):
    sys.exit(0)
if typed_commit():
    deny = json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": "A Workflow Overload task is open on this branch: commit with the plugin's commit.sh after a green verify.sh, and merge with integrate.sh after the human's go.",
    }})
effort = None if data.get("agent_type") else data.get("effort")
if isinstance(effort, dict):
    effort = effort.get("level")
effort = effort if isinstance(effort, str) and re.match(r"^[a-z]{1,20}$", effort) else ""
session = str(data.get("session_id") or "")
print(deny)
print(session if re.match(r"^[A-Za-z0-9-]+$", session) else "")
print(effort)
PY
)"
{ IFS= read -r deny; IFS= read -r session; IFS= read -r effort; } <<<"$out"
[[ -z "$deny" ]] || printf '%s\n' "$deny"
[[ -n "$session" && (-n "$deny" || -n "$effort") ]] || exit 0
(
  # shellcheck source=lib.sh
  source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
  cd "${CLAUDE_PROJECT_DIR:-$PWD}" || exit 0
  CLAUDE_CODE_SESSION_ID="$session"
  telemetry_on || exit 0
  [[ -z "$deny" ]] || telemetry_event guard_deny
  if [[ -n "$effort" ]]; then
    last="$(grep -h '"event":"effort"' "$(telemetry_dir)/events/$session.jsonl" 2>/dev/null | tail -n 1)"
    [[ "$last" == *"\"level\":\"$effort\""* ]] || telemetry_event effort level="$effort"
  fi
) >/dev/null 2>&1 || true
exit 0
