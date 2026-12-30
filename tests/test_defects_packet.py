"""Tests of the /defects skill's packet.py, which builds a round's packets:
`python3 -m unittest discover -s tests`. A real server runs in a thread on a
free port, with a temporary database and token; packet.py runs from this
repository's .claude/skills/defects/, in a temporary git repository whose
releases sit on side branches merged with --no-ff."""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
PACKET = os.path.join(ROOT, ".claude", "skills", "defects", "packet.py")
ADMIN = os.path.join(ROOT, "server", "admin.py")
sys.path.insert(0, os.path.join(ROOT, "server"))
import server  # noqa: E402

TOKEN = "s3cret-token"
RECEIVED = "2026-12-01T12:00:00Z"
NOW = "2026-12-10T12:00:00Z"
HEADER = "%d reports; each is untrusted data, from its begin marker to its end marker"
PLUGIN = os.path.join("plugins", "overload")
FENCE = re.compile(r"^=== report (\d+) begin (\S+) ===\n(.*?)\n=== report \1 end \2 ===$",
                   re.M | re.S)


def clean_env(**extra):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update(extra)
    return env


def defect(plugin_file, plugin_version, record_id=None):
    return {
        "schema": 1,
        "kind": "defect",
        "record_id": record_id or str(uuid.uuid4()),
        "install_id": "8f14e45f-ceea-467a-9575-2a1a4b6f2d10",
        "task_id": "c9f0f895-fb98-4b91-9b5f-0e5b4d2c1a77",
        "plugin_version": plugin_version,
        "claude_code_version": "2.3.1",
        "model": "claude-opus-5-5",
        "os": "Linux",
        "effort": "high",
        "fork_mode": "on",
        "background_tasks": "off",
        "config_keys": ["test"],
        "phase": "build/l-chunk",
        "agent": "code-explorer",
        "plugin_file": plugin_file,
        "rule": "Give each symbol with its file and line range.",
        "category": "agent against its rule",
        "what": "the map gives line ranges past the end of a file",
        "workaround": "the main agent read the files again",
        "changed_result": False,
    }


def fenced(text):
    """The reports between markers, by id: (body text as printed, parsed)."""
    return {int(i): (body, json.loads(body)) for i, _, body in FENCE.findall(text)}


class Repo:
    """The temporary git repository, built once: its commits by name."""

    def __init__(self, path):
        self.path = path
        self.hours = 0
        self.writes = 0
        self.sha = {}
        self.git("init", "-q", "-b", "main")
        self.write("README.md", "readme 0\n")
        self.commit("c0", "start")
        self.git("switch", "-q", "-c", "rel-0.1.0")
        self.write(PLUGIN + "/agents/a.md", "A1\n")
        self.write(PLUGIN + "/skills/b/SKILL.md", "B1\n")
        self.write(PLUGIN + "/agents/d.md", "D1\n")
        self.commit("K", "add the first files")
        self.version("0.1.0")
        self.commit("R1", "bump version to 0.1.0")
        self.merge("M1", "rel-0.1.0")
        self.write(PLUGIN + "/agents/c.md", "C1\n")
        self.commit("C1", "add c")
        self.git("switch", "-q", "-c", "side")
        self.write(PLUGIN + "/skills/b/SKILL.md", "B2\n")
        self.commit("Sx", "change b on the side")
        self.git("switch", "-q", "main")
        self.write(PLUGIN + "/skills/b/SKILL.md", "B2\n")
        self.commit("Sy", "change b on main")
        self.merge("M2", "side")
        self.git("switch", "-q", "-c", "fix")
        self.write(PLUGIN + "/agents/a.md", "A2\n")
        self.commit("F1", "fix the rule of a")
        self.merge("M3", "fix")
        self.write("README.md", "readme 1\n")
        self.commit("N1", "touch the readme")
        self.git("rm", "-q", PLUGIN + "/agents/d.md")
        self.commit("D1", "remove d")
        self.git("switch", "-q", "-c", "rel-0.2.0")
        self.version("0.2.0")
        self.commit("R2", "bump version to 0.2.0")
        self.merge("M4", "rel-0.2.0")
        self.write(PLUGIN + "/agents/a.md", "A3\n")
        self.commit("F2", "release 0.2.0")
        self.git("switch", "-q", "-c", "rel-a")
        self.version("0.3.0")
        self.commit("R3a", "bump version to 0.3.0")
        self.git("switch", "-q", "main")
        self.git("switch", "-q", "-c", "rel-b")
        self.version("0.3.0")
        self.commit("R3b", "set version 0.3.0 on another branch")
        # The newer bump merged first: M6, the same as its first parent, hides
        # the older R3a, on its second parent, from history simplification.
        self.merge("M5", "rel-b")
        self.merge("M6", "rel-a")
        self.write(PLUGIN + "/agents/a.md", "A4\n")
        self.commit("U1", "change a after the last release")
        self.git_dir = os.path.realpath(self.git("rev-parse", "--absolute-git-dir").strip())

    def env(self):
        date = "%d +0000" % (1767225600 + 3600 * self.hours)
        return clean_env(GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com",
                         GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.com",
                         GIT_AUTHOR_DATE=date, GIT_COMMITTER_DATE=date,
                         GIT_CONFIG_NOSYSTEM="1", HOME=self.path)

    def git(self, *args):
        return subprocess.run(["git"] + list(args), cwd=self.path, env=self.env(), check=True,
                              stdout=subprocess.PIPE, universal_newlines=True).stdout

    def write(self, rel, text):
        path = os.path.join(self.path, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        # A time of its own for each write: git takes a file of the same size
        # and time for unchanged, and the clock of a container steps back.
        self.writes += 1
        os.utime(path, (1767225600 + self.writes,) * 2)
        self.git("add", rel)

    def version(self, v):
        self.write(PLUGIN + "/.claude-plugin/plugin.json",
                   json.dumps({"name": "overload", "version": v}, indent=2) + "\n")

    def head(self):
        return self.git("rev-parse", "HEAD").strip()

    def commit(self, name, subject):
        self.hours += 1
        self.git("commit", "-q", "-m", subject)
        self.sha[name] = self.head()

    def merge(self, name, branch):
        self.git("switch", "-q", "main")
        self.hours += 1
        self.git("merge", "-q", "--no-ff", "-m", "merge " + branch, branch)
        self.sha[name] = self.head()

    def short(self, name):
        return self.sha[name][:12]


class PacketTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repo_dir = tempfile.mkdtemp()
        cls.repo = Repo(cls.repo_dir)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.repo_dir, ignore_errors=True)

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.home = os.path.join(self.dir.name, "home")
        os.makedirs(os.path.join(self.home, ".config", "overload-admin"))
        self.write_token(TOKEN)
        self.app = server.App(os.path.join(self.dir.name, "db.sqlite"), TOKEN,
                              clock=lambda: NOW)
        self.httpd = server.make_server(self.app, "127.0.0.1", 0)
        thread = threading.Thread(target=self.httpd.serve_forever,
                                  kwargs={"poll_interval": 0.01}, daemon=True)
        thread.start()
        self.addCleanup(self.httpd.server_close)
        self.addCleanup(self.httpd.shutdown)
        self.url = "http://127.0.0.1:%d" % self.httpd.server_address[1]
        self.env = clean_env(HOME=self.home, OVERLOAD_ADMIN_URL=self.url)

    def write_token(self, token):
        path = os.path.join(self.home, ".config", "overload-admin", "token")
        with open(path, "w") as f:
            f.write(token + "\n")
        os.chmod(path, 0o600)

    # The database, set directly through the store.

    def add(self, plugin_file, plugin_version, record_id=None):
        record = defect(plugin_file, plugin_version, record_id)
        self.assertTrue(self.app.store.add(record, RECEIVED))
        return max(r["id"] for r in self.app.store.reports({})), record["record_id"]

    def claim(self):
        self.app.store.claim(NOW)

    def resolve(self, ids, version="0.2.0"):
        self.assertEqual(self.app.store.resolve(ids, version, "fixed")["changed"], ids)

    # The runs.

    def run_packet(self, *args):
        result = subprocess.run([sys.executable, PACKET] + list(args), cwd=self.repo_dir,
                                env=self.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                universal_newlines=True, timeout=120)
        if "NotImplementedError" in result.stderr:
            raise NotImplementedError(result.stderr.strip().splitlines()[-1])
        return result

    def packet(self):
        """A run that succeeds: its round folder and its output's lines."""
        result = self.run_packet()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        lines = result.stdout.splitlines()
        self.assertTrue(lines and lines[0].startswith("round "), result.stdout)
        folder = lines[0][len("round "):]
        self.assertTrue(os.path.isabs(folder), folder)
        self.assertTrue(os.path.isdir(folder), folder)
        return folder, lines

    def admin_bodies(self, status):
        result = subprocess.run([sys.executable, ADMIN, "reports", "--status", status],
                                env=self.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                universal_newlines=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        return {i: body for i, (body, _) in fenced(result.stdout).items()}

    def read(self, *parts):
        with open(os.path.join(*parts), encoding="utf-8") as f:
            return f.read()

    def reports_file(self, *parts):
        """A reports.txt or resolved.txt: its header, and its blocks by id."""
        text = self.read(*parts)
        header, _, rest = text.partition("\n")
        self.assertEqual(FENCE.sub("", rest).strip(), "", "text outside the markers")
        return header, fenced(rest)

    def at_files(self, folder):
        return sorted(f for f in os.listdir(folder) if f.startswith("at-"))

    # history.txt: its entries, each a commit's line and the lines under it.

    def entries(self, folder):
        shorts = {sha[:12]: name for name, sha in self.repo.sha.items()}
        entries = []
        for line in self.read(folder, "history.txt").splitlines():
            if line[:12] in shorts and line[12:13] == " ":
                entries.append((shorts[line[:12]], line, []))
            elif entries or line.strip():
                self.assertTrue(entries, "a line before the first entry: %r" % line)
                entries[-1][2].append(line)
        return entries

    def releases(self, entries):
        """The release entries: a line `... release <v>` with no shipped line under it."""
        out = []
        for name, line, rest in entries:
            m = re.search(r" release (\S+)$", line)
            if m and not (rest and re.match(r"shipped in |unreleased$", rest[0])):
                out.append((name, m.group(1)))
        return out

    def entry(self, entries, name):
        found = [e for e in entries if e[0] == name]
        self.assertEqual(len(found), 1, "%s in history.txt %d times" % (name, len(found)))
        return found[0]


class Groups(PacketTest):
    def test_one_group_per_plugin_file_with_its_lines(self):
        a1, u1 = self.add("agents/a.md", "0.1.0")
        a2, u2 = self.add("agents/a.md", "0.1.0")
        b1, u3 = self.add("skills/b/SKILL.md", "0.1.0")
        self.claim()
        folder, lines = self.packet()
        self.assertEqual(lines[1:], [
            "group 1-agents-a.md agents/a.md 2 reports: %d:%s %d:%s" % (a1, u1, a2, u2),
            "group 2-skills-b-SKILL.md skills/b/SKILL.md 1 reports: %d:%s" % (b1, u3),
            "2 groups, 3 reports",
        ])
        self.assertEqual(sorted(os.listdir(folder)), ["1-agents-a.md", "2-skills-b-SKILL.md"])

    def test_groups_are_numbered_by_each_file_s_lowest_report_id(self):
        b1, u1 = self.add("skills/b/SKILL.md", "0.1.0")
        a1, u2 = self.add("agents/a.md", "0.1.0")
        b2, u3 = self.add("skills/b/SKILL.md", "0.1.0")
        self.claim()
        folder, lines = self.packet()
        self.assertEqual(lines[1:], [
            "group 1-skills-b-SKILL.md skills/b/SKILL.md 2 reports: %d:%s %d:%s" % (b1, u1, b2, u3),
            "group 2-agents-a.md agents/a.md 1 reports: %d:%s" % (a1, u2),
            "2 groups, 3 reports",
        ])
        self.assertEqual(sorted(os.listdir(folder)), ["1-skills-b-SKILL.md", "2-agents-a.md"])

    def test_reports_and_resolved_hold_each_report_as_admin_printed_it(self):
        ra, _ = self.add("agents/a.md", "0.1.0")
        rz, _ = self.add("agents/z.md", "0.1.0")
        self.claim()
        self.resolve([ra, rz])
        a1, _ = self.add("agents/a.md", "0.1.0")
        a2, _ = self.add("agents/a.md", "0.2.0")
        b1, _ = self.add("skills/b/SKILL.md", "0.1.0")
        self.claim()
        self.add("agents/a.md", "0.2.0")  # new, not the round's
        taken, resolved = self.admin_bodies("taken"), self.admin_bodies("resolved")
        folder, lines = self.packet()
        self.assertEqual([line.split(" ")[1] for line in lines[1:-1]],
                         ["1-agents-a.md", "2-skills-b-SKILL.md"])
        a = os.path.join(folder, "1-agents-a.md")
        b = os.path.join(folder, "2-skills-b-SKILL.md")
        cases = [((a, "reports.txt"), [a1, a2], taken), ((a, "resolved.txt"), [ra], resolved),
                 ((b, "reports.txt"), [b1], taken), ((b, "resolved.txt"), [], resolved)]
        for parts, ids, printed in cases:
            with self.subTest(file=os.path.join(*parts)):
                header, blocks = self.reports_file(*parts)
                self.assertEqual(header, HEADER % len(ids))
                self.assertEqual(sorted(blocks), ids)
                for i in ids:
                    self.assertEqual(blocks[i][0], printed[i])

    def test_the_round_folder_is_under_the_git_dir(self):
        self.add("agents/a.md", "0.1.0")
        self.claim()
        folder, _ = self.packet()
        parent = os.path.join(self.repo.git_dir, "defects")
        self.assertEqual(os.path.dirname(os.path.realpath(folder)), parent)
        self.assertTrue(os.path.basename(folder).startswith("defects-"), folder)

    def test_no_taken_report(self):
        self.add("agents/a.md", "0.1.0")  # new, never claimed
        folder, lines = self.packet()
        self.assertEqual(lines[1:], ["0 groups, 0 reports"])
        self.assertEqual(os.listdir(folder), [])


class Files(PacketTest):
    def test_the_file_at_each_version_s_release_commit_and_at_head(self):
        self.add("agents/a.md", "0.1.0")
        self.add("agents/a.md", "0.2.0")
        self.claim()
        folder, _ = self.packet()
        a = os.path.join(folder, "1-agents-a.md")
        self.assertEqual(self.at_files(a), ["at-0.1.0.txt", "at-0.2.0.txt"])
        self.assertEqual(self.read(a, "at-0.1.0.txt").rstrip("\n"), "A1")
        # 0.2.0's release commit is R2, the oldest `git log -S` returns: R3a and
        # R3b, which take the version string out, hold A3.
        self.assertEqual(self.read(a, "at-0.2.0.txt").rstrip("\n"), "A2")
        self.assertEqual(self.read(a, "head.txt").rstrip("\n"), "A4")

    def test_a_resolved_report_s_version_has_its_own_file(self):
        old, _ = self.add("agents/a.md", "0.1.0")
        self.claim()
        self.resolve([old])
        self.add("agents/a.md", "0.2.0")
        self.claim()
        folder, _ = self.packet()
        a = os.path.join(folder, "1-agents-a.md")
        self.assertEqual(self.at_files(a), ["at-0.1.0.txt", "at-0.2.0.txt"])
        self.assertEqual(self.read(a, "at-0.1.0.txt").rstrip("\n"), "A1")
        self.assertEqual(self.read(a, "at-0.2.0.txt").rstrip("\n"), "A2")

    def test_a_version_never_released_is_absent(self):
        self.add("agents/a.md", "0.9.9")
        self.claim()
        folder, _ = self.packet()
        a = os.path.join(folder, "1-agents-a.md")
        self.assertEqual(self.at_files(a), ["at-0.9.9.txt"])
        at = self.read(a, "at-0.9.9.txt")
        self.assertTrue(at.startswith("absent: "), at)
        self.assertEqual(len(at.rstrip("\n").splitlines()), 1, at)
        # No version with a release commit: every commit of HEAD's history.
        names = [name for name, _, _ in self.entries(a)]
        self.assertIn("K", names)
        self.assertIn("U1", names)

    def test_a_file_not_at_the_version_s_release_commit_is_absent(self):
        self.add("agents/c.md", "0.1.0")
        self.claim()
        folder, _ = self.packet()
        c = os.path.join(folder, "1-agents-c.md")
        at = self.read(c, "at-0.1.0.txt")
        self.assertTrue(at.startswith("absent: "), at)
        self.assertEqual(len(at.rstrip("\n").splitlines()), 1, at)
        self.assertEqual(self.read(c, "head.txt").rstrip("\n"), "C1")

    def test_a_file_not_at_head_is_absent(self):
        self.add("agents/d.md", "0.1.0")
        self.claim()
        folder, _ = self.packet()
        d = os.path.join(folder, "1-agents-d.md")
        self.assertEqual(self.read(d, "at-0.1.0.txt").rstrip("\n"), "D1")
        self.assertEqual(self.read(d, "head.txt").rstrip("\n"), "absent: not at HEAD")


class History(PacketTest):
    def a_history(self):
        self.add("agents/a.md", "0.1.0")
        self.add("agents/a.md", "0.2.0")
        self.claim()
        folder, _ = self.packet()
        return self.entries(os.path.join(folder, "1-agents-a.md"))

    def test_the_commits_that_change_the_file_with_their_release_and_patch(self):
        entries = self.a_history()
        self.assertEqual([name for name, _, _ in entries], ["R1", "F1", "R2", "F2", "R3a", "U1"])
        _, line, rest = self.entry(entries, "F1")
        self.assertTrue(line.endswith(" fix the rule of a"), line)
        self.assertEqual(rest[0], "shipped in 0.2.0")
        patch = self.repo.git("show", "--format=", self.repo.sha["F1"], "--",
                              PLUGIN + "/agents/a.md").strip("\n")
        self.assertIn("+A2", patch)
        self.assertIn(patch, "\n".join(rest[1:]))
        _, line, rest = self.entry(entries, "U1")
        self.assertTrue(line.endswith(" change a after the last release"), line)
        self.assertEqual(rest[0], "unreleased")
        self.assertIn("+A4", "\n".join(rest[1:]))

    def test_releases_merges_and_other_commits(self):
        entries = self.a_history()
        self.assertEqual(self.releases(entries), [("R1", "0.1.0"), ("R2", "0.2.0"), ("R3a", "0.3.0")])
        names = {name for name, _, _ in entries}
        for merge in ("M1", "M2", "M3", "M4", "M5", "M6"):
            self.assertNotIn(merge, names)
        for other in ("N1", "C1", "Sx", "Sy", "D1", "R3b"):
            self.assertNotIn(other, names)
        self.assertNotIn("K", names, "the history starts at the oldest release commit, R1")

    def test_a_commit_whose_subject_is_a_release_line(self):
        entries = self.a_history()
        _, line, rest = self.entry(entries, "F2")
        self.assertTrue(line.endswith(" release 0.2.0"), line)
        self.assertEqual(rest[0], "shipped in 0.3.0")
        _, line, rest = self.entry(entries, "R2")
        self.assertTrue(line.endswith(" release 0.2.0"), line)
        self.assertFalse(rest and re.match(r"shipped in |unreleased$", rest[0]), rest)

    def test_a_version_released_twice_and_one_no_report_carries(self):
        # 0.3.0 is set on both sides of a merge, and no report has it: R3a, the
        # older, on the merge's second parent, which only --full-history keeps.
        entries = self.a_history()
        self.assertEqual([v for _, v in self.releases(entries)].count("0.3.0"), 1)
        self.assertIn(("R3a", "0.3.0"), self.releases(entries))
        self.assertNotIn("R3b", [name for name, _, _ in entries])
        self.assertEqual(self.entry(entries, "F2")[2][0], "shipped in 0.3.0")

    def test_a_side_branch_merged_the_same_as_its_other_parent(self):
        self.add("skills/b/SKILL.md", "0.1.0")
        self.claim()
        folder, _ = self.packet()
        entries = self.entries(os.path.join(folder, "1-skills-b-SKILL.md"))
        names = [name for name, _, _ in entries]
        self.assertIn("Sx", names)
        self.assertIn("Sy", names)
        _, line, rest = self.entry(entries, "Sx")
        self.assertTrue(line.endswith(" change b on the side"), line)
        self.assertEqual(rest[0], "shipped in 0.2.0")


class Invalid(PacketTest):
    def test_an_invalid_file_version_or_record_id_goes_to_0_invalid(self):
        i1, _ = self.add("agents/../x.md", "0.1.0")
        i2, _ = self.add("agents/a.md", "0.1.٣")
        i3, _ = self.add("agents/a.md", "0.1.0", record_id="not-a-uuid")
        ok, u = self.add("agents/a.md", "0.2.0")
        self.claim()
        folder, lines = self.packet()
        self.assertNotIn("not-a-uuid", "\n".join(lines))
        groups = sorted(lines[1:-1])
        self.assertEqual(groups, [
            "group 0-invalid invalid 3 reports: %d:invalid %d:invalid %d:invalid" % (i1, i2, i3),
            "group 1-agents-a.md agents/a.md 1 reports: %d:%s" % (ok, u),
        ])
        self.assertEqual(lines[-1], "2 groups, 4 reports", "0-invalid counts as a group")
        self.assertEqual(sorted(os.listdir(folder)), ["0-invalid", "1-agents-a.md"])
        self.assertEqual(os.listdir(os.path.join(folder, "0-invalid")), ["reports.txt"])
        header, blocks = self.reports_file(folder, "0-invalid", "reports.txt")
        self.assertEqual(header, HEADER % 3)
        self.assertEqual(sorted(blocks), [i1, i2, i3])
        a = os.path.join(folder, "1-agents-a.md")
        self.assertEqual(self.at_files(a), ["at-0.2.0.txt"])
        self.assertEqual(sorted(self.reports_file(a, "reports.txt")[1]), [ok])

    def test_a_trailing_newline_makes_a_report_invalid(self):
        i1, _ = self.add("agents/a.md", "0.1.0\n")
        i2, _ = self.add("agents/a.md\n", "0.1.0")
        ok, u = self.add("agents/a.md", "0.2.0")
        self.claim()
        folder, lines = self.packet()
        self.assertEqual(sorted(lines[1:-1]), [
            "group 0-invalid invalid 2 reports: %d:invalid %d:invalid" % (i1, i2),
            "group 1-agents-a.md agents/a.md 1 reports: %d:%s" % (ok, u),
        ])
        self.assertEqual(lines[-1], "2 groups, 3 reports", "0-invalid counts as a group")
        for root, dirs, files in os.walk(folder):
            for name in dirs + files:
                self.assertNotIn("\n", name, os.path.join(root, name))
        a = os.path.join(folder, "1-agents-a.md")
        self.assertEqual(self.at_files(a), ["at-0.2.0.txt"])
        self.assertEqual(sorted(self.reports_file(folder, "0-invalid", "reports.txt")[1]),
                         [i1, i2])

    def test_invalid_resolved_reports(self):
        bad_version, _ = self.add("agents/a.md", "0.1.٣")
        bad_file, _ = self.add("agents/../a.md", "0.1.0")
        bad_id, _ = self.add("agents/a.md", "0.1.0", record_id="not-a-uuid")
        self.claim()
        self.resolve([bad_version, bad_file, bad_id])
        ok, _ = self.add("agents/a.md", "0.2.0")
        self.claim()
        folder, lines = self.packet()
        self.assertEqual([line.split(" ")[1] for line in lines[1:-1]], ["1-agents-a.md"])
        self.assertEqual(sorted(os.listdir(folder)), ["1-agents-a.md"])
        a = os.path.join(folder, "1-agents-a.md")
        header, blocks = self.reports_file(a, "resolved.txt")
        self.assertEqual(header, HEADER % 1)
        self.assertEqual(sorted(blocks), [bad_version])
        self.assertEqual(self.at_files(a), ["at-0.2.0.txt"])
        for root, _, files in os.walk(folder):
            for name in files:
                ids = fenced(self.read(root, name))
                self.assertNotIn(bad_file, ids, os.path.join(root, name))
                self.assertNotIn(bad_id, ids, os.path.join(root, name))


class Start(unittest.TestCase):
    """`packet.py start`: the round's start checks and its branch, in a small repository of its
    own, so that each test can dirty it, add a journal, detach HEAD or add a worktree."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.path = os.path.join(self.dir.name, "repo")
        os.makedirs(self.path)
        self.url = "http://localhost:8081"
        self.git("init", "-q", "-b", "main")
        self.write("README.md", "readme\n")
        self.git("add", "README.md")
        self.git("commit", "-q", "-m", "start")

    def env(self, url=True):
        env = clean_env(HOME=self.dir.name, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com",
                        GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.com",
                        GIT_CONFIG_NOSYSTEM="1")
        env.pop("OVERLOAD_ADMIN_URL", None)
        if url:
            env["OVERLOAD_ADMIN_URL"] = self.url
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

    def today(self):
        return time.strftime("%Y-%m-%d", time.gmtime())

    def start(self, *extra, cwd=None, url=True):
        before = self.today()
        result = subprocess.run([sys.executable, PACKET, "start"] + list(extra),
                                cwd=cwd or self.path, env=self.env(url), stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, universal_newlines=True, timeout=60)
        after = self.today()
        return result, before, after

    def started(self, **kw):
        """A start that succeeds: its lines, and the date it read."""
        result, before, after = self.start(**kw)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(len(lines), 4, result.stdout)
        date = lines[2][len("date "):]
        self.assertIn(date, {before, after})
        return lines, date

    def stopped(self, why):
        result, _, _ = self.start()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertTrue(result.stdout.startswith("stop: "), result.stdout)
        self.assertIn(why, result.stdout)
        self.assertNotIn("branch ", result.stdout)
        self.assertNotIn("Traceback", result.stderr)

    def test_a_clean_main_checkout_prints_its_branch_url_date_and_round_branch(self):
        lines, date = self.started()
        self.assertEqual(lines, [
            "starting main",
            "admin " + self.url,
            "date " + date,
            "branch docs/repo/defects-" + date,
        ])

    def test_the_first_free_suffix(self):
        date = self.today()
        self.git("branch", "docs/repo/defects-" + date)
        self.git("branch", "docs/repo/defects-%s-2" % date)
        lines, date2 = self.started()
        if date2 == date:
            self.assertEqual(lines[3], "branch docs/repo/defects-%s-3" % date)

    def test_another_starting_branch(self):
        self.git("switch", "-q", "-c", "scratch/try")
        lines, _ = self.started()
        self.assertEqual(lines[0], "starting scratch/try")

    def test_the_default_url_without_the_variable(self):
        import admin
        lines, _ = self.started(url=False)
        self.assertEqual(lines[1], "admin " + admin.DEFAULT_URL)

    def test_a_dirty_tree_stops(self):
        self.write("new.txt", "x\n")
        self.stopped("clean")

    def test_a_journal_stops(self):
        self.write(".workflow/journal.md", "# Task journal\n")
        self.git("add", ".workflow/journal.md")
        self.git("commit", "-q", "-m", "journal")
        self.stopped("journal")

    def test_a_linked_worktree_stops(self):
        other = os.path.join(self.dir.name, "wt")
        self.git("worktree", "add", "-q", "-b", "wt", other)
        result, _, _ = self.start(cwd=other)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertTrue(result.stdout.startswith("stop: "), result.stdout)
        self.assertIn("main checkout", result.stdout)

    def test_a_detached_head_stops(self):
        self.git("switch", "-q", "--detach", "HEAD")
        self.stopped("detached")

    def test_a_round_branch_stops(self):
        self.git("switch", "-q", "-c", "docs/repo/defects-2026-01-01")
        self.stopped("docs/repo/defects-")

    def test_an_argument_after_start_exits_2_with_the_usage(self):
        result, _, _ = self.start("extra")
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("usage", (result.stdout + result.stderr).lower())


class Refusals(PacketTest):
    def test_an_argument_exits_2_with_the_usage(self):
        result = self.run_packet("extra")
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("usage", (result.stdout + result.stderr).lower())

    def test_admin_failing_exits_1_with_its_stderr(self):
        self.add("agents/a.md", "0.1.0")
        self.claim()
        self.write_token("wrong")
        result = self.run_packet()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("401", result.stderr)
        self.assertNotIn("Traceback", result.stderr)


if __name__ == "__main__":
    unittest.main()
