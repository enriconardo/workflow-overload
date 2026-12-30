"""Tests of the /runs skill's start.py, the round's start checks and names:
`python3 -m unittest discover -s tests`. Each test builds a small git repository of
its own and runs start.py from this repository's .claude/skills/runs/."""

import json
import os
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
START = os.path.join(ROOT, ".claude", "skills", "runs", "start.py")
sys.path.insert(0, os.path.join(ROOT, "server"))
import admin  # noqa: E402

URL = "http://localhost:8081"


def clean_env(**extra):
    env = {k: v for k, v in os.environ.items()
           if not k.startswith("GIT_") and k != "OVERLOAD_ADMIN_URL"}
    env.update(extra)
    return env


class Start(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.path = os.path.join(self.dir.name, "repo")
        os.makedirs(self.path)
        self.writes = 0
        self.git("init", "-q", "-b", "main")
        self.write("plugins/overload/.claude-plugin/plugin.json",
                   json.dumps({"name": "overload", "version": "0.7.0"}) + "\n")
        self.commit("start")

    def env(self, url=True):
        env = clean_env(HOME=self.dir.name, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com",
                        GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.com",
                        GIT_CONFIG_NOSYSTEM="1")
        if url:
            env["OVERLOAD_ADMIN_URL"] = URL
        return env

    def git(self, *args, cwd=None):
        return subprocess.run(["git"] + list(args), cwd=cwd or self.path, env=self.env(),
                              check=True, stdout=subprocess.PIPE,
                              universal_newlines=True).stdout

    def write(self, rel, text):
        path = os.path.join(self.path, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        # A time of its own for each write: git takes a file of the same size
        # and time for unchanged, and the clock of a container steps back.
        self.writes += 1
        os.utime(path, (1767225600 + self.writes,) * 2)

    def commit(self, subject):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", subject)

    def today(self):
        return time.strftime("%Y-%m-%d", time.gmtime())

    def start(self, *extra, cwd=None, url=True):
        before = self.today()
        result = subprocess.run([sys.executable, START] + list(extra),
                                cwd=cwd or self.path, env=self.env(url), stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, universal_newlines=True, timeout=60)
        after = self.today()
        return result, before, after

    def started(self, **kw):
        """A start that succeeds: its lines by key, and the date it read."""
        result, before, after = self.start(**kw)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual([l.split(" ", 1)[0] for l in lines],
                         ["starting", "admin", "date", "branch", "note", "previous", "version"],
                         result.stdout)
        got = dict(l.split(" ", 1) for l in lines)
        self.assertIn(got["date"], {before, after})
        return got

    def stopped(self, why, cwd=None):
        result, _, _ = self.start(cwd=cwd)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertTrue(result.stdout.startswith("stop: "), result.stdout)
        self.assertIn(why, result.stdout)
        self.assertNotIn("branch ", result.stdout)
        self.assertNotIn("Traceback", result.stderr)

    def test_a_clean_main_checkout(self):
        got = self.started()
        date = got["date"]
        self.assertEqual(got, {
            "starting": "main",
            "admin": URL,
            "date": date,
            "branch": "docs/repo/runs-" + date,
            "note": "docs/analyses/%s.md" % date,
            "previous": "none",
            "version": "0.7.0",
        })

    def test_the_default_url_without_the_variable(self):
        self.assertEqual(self.started(url=False)["admin"], admin.DEFAULT_URL)

    def test_a_branch_of_the_name_takes_the_next_suffix(self):
        date = self.today()
        self.git("branch", "docs/repo/runs-" + date)
        self.git("branch", "docs/repo/runs-%s-2" % date)
        got = self.started()
        if got["date"] == date:
            self.assertEqual(got["branch"], "docs/repo/runs-%s-3" % date)
            self.assertEqual(got["note"], "docs/analyses/%s-3.md" % date)

    def test_a_note_of_the_name_on_the_starting_branch_takes_the_next_suffix(self):
        date = self.today()
        self.write("docs/analyses/%s.md" % date, "# Runs\n")
        self.commit("note")
        got = self.started()
        if got["date"] == date:
            self.assertEqual(got["branch"], "docs/repo/runs-%s-2" % date)
            self.assertEqual(got["note"], "docs/analyses/%s-2.md" % date)

    def test_the_previous_note_is_the_latest_date_then_the_highest_suffix(self):
        for name in ("2026-01-01.md", "2026-01-02.md", "2026-01-02-3.md", "2026-01-02-2.md",
                     "README.md", "2026-01-09.txt"):
            self.write("docs/analyses/" + name, "x\n")
        self.commit("notes")
        self.assertEqual(self.started()["previous"], "docs/analyses/2026-01-02-3.md")

    def test_a_note_with_no_suffix_counts_as_1(self):
        for name in ("2026-01-02.md", "2026-01-01-5.md"):
            self.write("docs/analyses/" + name, "x\n")
        self.commit("notes")
        self.assertEqual(self.started()["previous"], "docs/analyses/2026-01-02.md")

    def test_another_starting_branch_and_its_version(self):
        self.git("switch", "-q", "-c", "scratch/try")
        self.write("plugins/overload/.claude-plugin/plugin.json",
                   json.dumps({"name": "overload", "version": "0.7.1"}) + "\n")
        self.commit("bump")
        got = self.started()
        self.assertEqual(got["starting"], "scratch/try")
        self.assertEqual(got["version"], "0.7.1")

    def test_a_dirty_tree_stops(self):
        self.write("new.txt", "x\n")
        self.stopped("clean")

    def test_a_journal_stops(self):
        self.write(".workflow/journal.md", "# Task journal\n")
        self.commit("journal")
        self.stopped("journal")

    def test_a_linked_worktree_stops(self):
        other = os.path.join(self.dir.name, "wt")
        self.git("worktree", "add", "-q", "-b", "wt", other)
        self.stopped("main checkout", cwd=other)

    def test_a_detached_head_stops(self):
        self.git("switch", "-q", "--detach", "HEAD")
        self.stopped("detached")

    def test_a_round_branch_stops(self):
        self.git("switch", "-q", "-c", "docs/repo/runs-2026-01-01")
        self.stopped("docs/repo/runs-")

    def test_an_argument_exits_2_with_the_usage(self):
        result, _, _ = self.start("extra")
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("usage", (result.stdout + result.stderr).lower())


if __name__ == "__main__":
    unittest.main()
