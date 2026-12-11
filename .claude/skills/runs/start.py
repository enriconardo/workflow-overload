#!/usr/bin/env python3
"""The start of a /runs round: `python3 .claude/skills/runs/start.py`.

From the repository's root, no argument. Checks a clean tree, no `.workflow/journal.md`, the main
checkout and a branch that is neither detached nor a `docs/repo/runs-*` one; then prints, one per
line: `starting <branch>`, `admin <URL>` (the server admin.py runs against), `date <date>` (UTC),
`branch <name>` and `note <path>` (the first `N`, none counting as 1, for which neither the branch
`docs/repo/runs-<date>[-N]` exists nor `docs/analyses/<date>[-N].md` on the starting branch),
`previous <path>` (the latest note of `docs/analyses/` on the starting branch: the latest date,
then the highest suffix; `none`) and `version <v>` (plugin.json's on the starting branch, or `?`).
A failed check prints `stop: <why>` and exits 1. Only python3, standard library."""

import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ADMIN_DIR = os.path.normpath(os.path.join(HERE, "..", "..", "..", "server"))
USAGE = "usage: python3 .claude/skills/runs/start.py"
ROUND_BRANCH = "docs/repo/runs-"
NOTES = "docs/analyses"
NOTE = re.compile(r"(\d{4}-\d{2}-\d{2})(?:-(\d+))?\.md")
VERSION_FILE = "plugins/overload/.claude-plugin/plugin.json"


class Stop(Exception):
    pass


def git(*args):
    return subprocess.run(["git"] + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          universal_newlines=True, encoding="utf-8", errors="replace")


def checked(*args):
    result = git(*args)
    if result.returncode != 0:
        raise Stop("git %s failed: %s" % (" ".join(args[:2]), result.stderr.strip()))
    return result.stdout


def start():
    if checked("status", "--porcelain").strip():
        raise Stop("the working tree is not clean")
    top = checked("rev-parse", "--show-toplevel").strip()
    if os.path.exists(os.path.join(top, ".workflow", "journal.md")):
        raise Stop(".workflow/journal.md exists: a task is open on this checkout")
    dirs = checked("rev-parse", "--path-format=absolute", "--git-dir",
                   "--git-common-dir").split("\n")
    if dirs[0] != dirs[1]:
        raise Stop("not the main checkout: run the round from the repository's main checkout")
    branch = git("symbolic-ref", "--short", "-q", "HEAD").stdout.strip()
    if not branch:
        raise Stop("HEAD is detached: switch to the starting branch")
    if branch.startswith(ROUND_BRANCH):
        raise Stop("%s is a round's branch: switch to the starting branch" % branch)

    sys.path.insert(0, ADMIN_DIR)
    import admin

    notes = git("ls-tree", "--name-only", "HEAD", NOTES + "/").stdout.split()
    names = {os.path.basename(n) for n in notes}
    date = time.strftime("%Y-%m-%d", time.gmtime())
    n = 1
    while True:
        suffix = "" if n == 1 else "-%d" % n
        taken = git("rev-parse", "--verify", "--quiet",
                    "refs/heads/%s%s%s" % (ROUND_BRANCH, date, suffix)).returncode == 0
        if not taken and "%s%s.md" % (date, suffix) not in names:
            break
        n += 1

    dated = []
    for name in names:
        m = NOTE.fullmatch(name)
        if m:
            dated.append(((m.group(1), int(m.group(2) or 1)), name))
    previous = "%s/%s" % (NOTES, max(dated)[1]) if dated else "none"

    version = "?"
    shown = git("show", "HEAD:" + VERSION_FILE)
    if shown.returncode == 0:
        try:
            v = json.loads(shown.stdout).get("version")
            if isinstance(v, str) and v:
                version = v
        except ValueError:
            pass

    return ["starting " + branch, "admin " + admin.base_url(), "date " + date,
            "branch %s%s%s" % (ROUND_BRANCH, date, suffix),
            "note %s/%s%s.md" % (NOTES, date, suffix), "previous " + previous,
            "version " + version]


def main(argv):
    if argv:
        print(USAGE, file=sys.stderr)
        return 2
    try:
        lines = start()
    except Stop as e:
        print("stop: %s" % e)
        return 1
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
