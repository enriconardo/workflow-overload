"""Tests of admin.py against a real server in a thread, HOME in a temp dir."""

import contextlib
import io
import json
import os
import re
import tempfile
import threading
import unittest
from unittest import mock

import admin
import server
from tests import records

TOKEN = "s3cret-token"


class AdminTest(unittest.TestCase):
    limits = {}

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.home = os.path.join(self.dir.name, "home")
        os.makedirs(os.path.join(self.home, ".config", "overload-admin"))
        self.now = "2026-12-10T12:00:00Z"
        self.app = server.App(os.path.join(self.dir.name, "db.sqlite"), TOKEN,
                              clock=lambda: self.now, **self.limits)
        self.httpd = server.make_server(self.app, "127.0.0.1", 0)
        thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        thread.start()
        self.port = self.httpd.server_address[1]
        url = "http://127.0.0.1:%d" % self.port
        env = mock.patch.dict(os.environ, {"HOME": self.home, "OVERLOAD_ADMIN_URL": url})
        env.start()
        self.addCleanup(env.stop)
        self.write_token(TOKEN, 0o600)

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        self.dir.cleanup()

    def write_token(self, token, mode):
        path = os.path.join(self.home, ".config", "overload-admin", "token")
        with open(path, "w") as f:
            f.write(token + "\n")
        os.chmod(path, mode)

    def run_admin(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = admin.main(list(argv))
        return code, out.getvalue(), err.getvalue()

    def ok(self, *argv):
        code, out, err = self.run_admin(*argv)
        self.assertEqual(code, 0, out + err)
        return out, err

    def add(self, record):
        self.assertTrue(self.app.store.add(record, self.now))
        return record

    def report_ids(self, status=None):
        filters = {"status": status} if status else {}
        return [r["id"] for r in self.app.store.reports(filters)]

    def base_dir(self):
        return os.path.join(self.home, ".local", "share", "overload-admin")

    def state_dir(self):
        return os.path.join(self.base_dir(), "127.0.0.1:%d" % self.port)

    def terminal(self, answer):
        """Patches the terminal check of purge and block for the rest of the test."""
        patch = mock.patch.object(admin, "stdin_is_terminal", return_value=answer)
        patch.start()
        self.addCleanup(patch.stop)

    def state_files(self, name):
        """Every file or folder called name under ~/.local/share."""
        found = []
        for root, dirs, files in os.walk(os.path.join(self.home, ".local", "share")):
            found += [os.path.join(root, f) for f in dirs + files if f == name]
        return found


class Token(AdminTest):
    def test_no_token_file_is_refused_naming_its_path(self):
        os.remove(os.path.join(self.home, ".config", "overload-admin", "token"))
        code, out, err = self.run_admin("reports")
        self.assertEqual(code, 2)
        self.assertIn(".config/overload-admin/token", err)

    def test_a_token_readable_by_others_is_refused(self):
        self.write_token(TOKEN, 0o644)
        code, out, err = self.run_admin("reports")
        self.assertEqual(code, 2)
        self.assertIn("600", err)

    def test_a_wrong_token_fails_with_the_status(self):
        self.write_token("wrong", 0o600)
        code, out, err = self.run_admin("reports")
        self.assertEqual(code, 1)
        self.assertIn("401", err)

    def test_the_default_url(self):
        with mock.patch.dict(os.environ):
            del os.environ["OVERLOAD_ADMIN_URL"]
            self.assertEqual(admin.base_url(), "https://overload.enriconardo.com")


class Stats(AdminTest):
    def test_refusals_since_the_last_run(self):
        self.app.refuse("malformed")
        self.app.refuse("malformed")
        _, err = self.ok("reports")
        self.assertIn("2026-12-10 malformed 2", err)
        _, err = self.ok("reports")
        self.assertNotIn("malformed", err)
        self.app.refuse("malformed")
        self.app.refuse("rate_ip")
        _, err = self.ok("reports")
        self.assertIn("2026-12-10 malformed 1", err)
        self.assertIn("2026-12-10 rate_ip 1", err)

    def test_refusals_are_kept_in_the_servers_folder(self):
        self.app.refuse("malformed")
        self.ok("reports")
        self.assertEqual(self.state_files("refusals.json"),
                         [os.path.join(self.state_dir(), "refusals.json")])

    def test_no_warning_below_80_percent(self):
        _, err = self.ok("reports")
        self.assertNotIn("cap", err)


class NearTheCap(AdminTest):
    limits = {"db_cap": 1}

    def test_a_warning_past_80_percent(self):
        _, err = self.ok("reports")
        self.assertIn("warning", err)
        self.assertIn("cap", err)


class Reports(AdminTest):
    def fenced(self, out):
        """The reports printed, by id, and the nonce of each fence."""
        found = re.findall(r"^=== report (\d+) begin ([0-9a-f]{16}) ===\n(.*?)\n"
                           r"=== report \1 end \2 ===$", out, re.M | re.S)
        return {int(i): (nonce, json.loads(body)) for i, nonce, body in found}

    def test_claim_saves_and_reads_again(self):
        self.add(records.defect())
        self.add(records.defect(phase="task/spec"))
        out, _ = self.ok("claim")
        claim_id = re.search(r"claim ([0-9a-f-]{36})", out).group(1)
        self.assertEqual(sorted(self.fenced(out)), self.report_ids())
        self.assertEqual(self.report_ids("taken"), self.report_ids())
        saved = os.path.join(self.state_dir(), "claims", claim_id + ".json")
        self.assertTrue(os.path.isfile(saved), self.state_files(claim_id + ".json"))
        with open(saved) as f:
            self.assertEqual(json.load(f)["claim_id"], claim_id)
        again, _ = self.ok("claim", claim_id)
        self.assertEqual(sorted(self.fenced(again)), self.report_ids())

    def test_a_released_claim_reads_from_its_saved_copy(self):
        self.add(records.defect())
        out, _ = self.ok("claim")
        claim_id = re.search(r"claim ([0-9a-f-]{36})", out).group(1)
        self.ok("release", *map(str, self.report_ids()))
        again, err = self.ok("claim", claim_id)
        self.assertIn("saved", err)
        self.assertEqual(sorted(self.fenced(again)), self.report_ids())

    def test_an_unknown_claim(self):
        code, _, err = self.run_admin("claim", "00000000-0000-4000-8000-000000000000")
        self.assertEqual(code, 1)
        self.assertIn("404", err)

    def test_the_fence_has_a_nonce_per_run_and_strips_controls(self):
        self.add(records.defect(what="a \x1b[31mred\x1b[0m line‮\x07 and more"))
        first, _ = self.ok("reports")
        second, _ = self.ok("reports")
        (nonce1, report), = self.fenced(first).values()
        (nonce2, _), = self.fenced(second).values()
        self.assertNotEqual(nonce1, nonce2)
        self.assertEqual(report["record"]["what"], "a red line and more")
        self.assertNotIn("\x1b", first)

    def test_filters(self):
        self.add(records.defect())
        no_agent = records.defect(phase="task/spec", plugin_file="skills/task/phases/spec.md")
        del no_agent["agent"]
        self.add(no_agent)
        out, _ = self.ok("reports", "--phase", "task/spec")
        (report,) = [r for _, r in self.fenced(out).values()]
        self.assertEqual(report["phase"], "task/spec")
        out, _ = self.ok("reports", "--plugin-file", "agents/code-explorer.md",
                         "--status", "new", "--version", "0.7.0", "--agent", "code-explorer",
                         "--since", "2026-12-10")
        self.assertEqual([r["phase"] for _, r in self.fenced(out).values()], ["build/l-chunk"])
        out, _ = self.ok("reports", "--since", "2026-12-11")
        self.assertEqual(self.fenced(out), {})

    def test_reject_release_resolve(self):
        for _ in range(3):
            self.add(records.defect())
        self.ok("claim")
        first, second, third = self.report_ids()
        code, _, err = self.run_admin("reject", str(first))
        self.assertEqual(code, 2)
        out, _ = self.ok("reject", str(first), "--reason", "a wrong hypothesis")
        self.assertIn("changed: %d" % first, out)
        self.ok("release", str(second))
        out, _ = self.ok("resolve", str(third), str(first), "--fixed-in", "0.7.1",
                         "--note", "fixed the line ranges")
        self.assertIn("changed: %d" % third, out)
        self.assertIn("skipped: %d" % first, out)
        states = {r["id"]: (r["status"], r["fixed_in"], r["note"])
                  for r in self.app.store.reports({})}
        self.assertEqual(states, {first: ("rejected", None, "a wrong hypothesis"),
                                  second: ("new", None, None),
                                  third: ("resolved", "0.7.1", "fixed the line ranges")})

    def test_a_server_refusal_is_shown(self):
        self.add(records.defect())
        self.ok("claim")
        code, _, err = self.run_admin("resolve", "1", "--fixed-in", "next")
        self.assertEqual(code, 1)
        self.assertIn("400", err)
        self.assertIn("fixed_in", err)


class StateFolder(AdminTest):
    default = "https://overload.enriconardo.com"

    def state_dir_for(self, url):
        with mock.patch.dict(os.environ):
            if url is None:
                del os.environ["OVERLOAD_ADMIN_URL"]
            else:
                os.environ["OVERLOAD_ADMIN_URL"] = url
            return admin.state_dir()

    def test_the_default_url_keeps_the_base_folder(self):
        for url in (None, "", self.default, self.default + "/"):
            with self.subTest(url=url):
                self.assertEqual(self.state_dir_for(url), self.base_dir())

    def test_another_server_gets_its_host_and_port(self):
        self.assertEqual(self.state_dir_for("http://localhost:8081"),
                         os.path.join(self.base_dir(), "localhost:8081"))
        self.assertEqual(self.state_dir_for("https://Example.org"),
                         os.path.join(self.base_dir(), "example.org:443"))
        self.assertEqual(self.state_dir_for("http://Example.org/some/path"),
                         os.path.join(self.base_dir(), "example.org:80"))

    def test_an_ipv6_host_prints_without_brackets(self):
        self.assertEqual(self.state_dir_for("http://[::1]:8081"),
                         os.path.join(self.base_dir(), "::1:8081"))

    def test_a_port_that_does_not_parse_is_refused(self):
        os.environ["OVERLOAD_ADMIN_URL"] = "http://localhost:notaport"
        try:
            code, out, err = self.run_admin("reports")
        except Exception as e:  # an exception is no refusal
            self.fail("not refused, raised %r" % e)
        self.assertEqual(code, 2, out + err)
        self.assertIn("OVERLOAD_ADMIN_URL", err)

    def test_another_scheme_or_no_host_is_refused(self):
        for url in ("ftp://host:21", "http://:8081"):
            with self.subTest(url=url):
                os.environ["OVERLOAD_ADMIN_URL"] = url
                try:
                    code, out, err = self.run_admin("reports")
                except Exception as e:  # an exception is no refusal
                    self.fail("not refused, raised %r" % e)
                self.assertEqual(code, 2, out + err)
                self.assertIn("OVERLOAD_ADMIN_URL", err)

    def test_state_files_go_in_the_servers_folder_mode_700(self):
        self.app.refuse("malformed")
        self.add(records.defect())
        out, _ = self.ok("claim")
        claim_id = re.search(r"claim ([0-9a-f-]{36})", out).group(1)
        self.assertEqual(os.listdir(self.base_dir()), ["127.0.0.1:%d" % self.port])
        self.assertTrue(os.path.isfile(os.path.join(self.state_dir(), "refusals.json")))
        self.assertTrue(os.path.isfile(
            os.path.join(self.state_dir(), "claims", claim_id + ".json")))
        for folder in (self.base_dir(), self.state_dir()):
            with self.subTest(folder=folder):
                self.assertEqual(os.stat(folder).st_mode & 0o777, 0o700)


class Terminal(unittest.TestCase):
    def test_stdin_is_terminal(self):
        class Tty(io.StringIO):
            def isatty(self):
                return True

        for stdin, expected in ((Tty(), True), (io.StringIO(), False), (None, False)):
            with self.subTest(stdin=stdin), mock.patch("sys.stdin", stdin):
                self.assertIs(admin.stdin_is_terminal(), expected)


class Runs(AdminTest):
    def test_tokens_cost_and_time_per_version(self):
        self.add(records.run())
        tokens = records.run()["tokens"]
        tokens[0]["phase"] = "build/l-chunk"
        self.add(records.run(tokens=tokens))
        self.add(records.run(plugin_version="0.7.1"))
        out, _ = self.ok("runs", "--since", "2026-12-01")
        first, second = out.split("version 0.7.1")
        self.assertIn("version 0.7.0: 2 runs", first)
        self.assertIn("1 runs", second)
        # main, opus: 120000*4 + 110000*4*1.25 + 300000*4*2 + 9800000*0.20 + 45000*20 per million.
        main = [line for line in first.splitlines() if line.startswith("main ")]
        self.assertEqual(len(main), 2)
        self.assertTrue(all("$6.29" in line for line in main), main)
        self.assertTrue(any("build/l-chunk" in line for line in main), main)
        # code-reviewer, sonnet: 9000*2 + 50000*2*1.25 + 700000*0.10 + 3000*10, twice.
        reviewer = [line for line in first.splitlines() if line.startswith("code-reviewer ")]
        self.assertEqual(len(reviewer), 1)
        self.assertIn("$0.49", reviewer[0])
        self.assertIn("total $13.07", first)
        self.assertRegex(first, r"build/l-chunk\s+2\s+2421s")

    def test_an_unknown_model_has_no_price(self):
        tokens = records.run()["tokens"]
        tokens[1]["model"] = "other-model"
        self.add(records.run(tokens=tokens))
        out, _ = self.ok("runs", "--since", "2026-12-01")
        (line,) = [line for line in out.splitlines() if line.startswith("code-reviewer ")]
        self.assertIn("$?", line)
        self.assertIn("total $6.29 (without unpriced models)", out)

    def test_json(self):
        record = self.add(records.run())
        self.add(records.run(plugin_version="0.6.4"))
        self.app.store.add(records.run(), "2026-11-01T00:00:00Z")
        out, _ = self.ok("runs", "--since", "2026-12-01", "--json")
        runs = json.loads(out)
        self.assertEqual(len(runs), 2)
        self.assertEqual(runs[0]["record"], record)

    def test_since_is_required(self):
        code, _, _ = self.run_admin("runs")
        self.assertEqual(code, 2)


class Block(AdminTest):
    def setUp(self):
        super().setUp()
        self.terminal(True)

    def test_block(self):
        self.ok("block", "0.7.0", "--note", "wrong tokens", "--yes")
        self.assertTrue(self.app.store.is_blocked("0.7.0"))

    def test_refused_without_yes(self):
        for terminal in (True, False):
            with self.subTest(terminal=terminal), \
                    mock.patch.object(admin, "stdin_is_terminal", return_value=terminal):
                code, _, err = self.run_admin("block", "0.7.0")
                self.assertEqual(code, 2)
                self.assertIn("a block cannot be undone here: run it again with --yes", err)
                self.assertNotIn("needs a terminal", err)
                self.assertFalse(self.app.store.is_blocked("0.7.0"))


class NoTerminal(AdminTest):
    def setUp(self):
        super().setUp()
        self.terminal(False)

    def test_purge_is_refused_and_calls_nothing(self):
        self.app.refuse("malformed")
        self.add(records.run())
        code, _, err = self.run_admin("purge", "--received", "2026-12-01", "2026-12-31", "--yes")
        self.assertEqual(code, 2)
        self.assertIn("purge needs a terminal: run it yourself", err)
        self.assertEqual(len(self.app.store.runs(None)), 1)
        self.assertEqual(self.state_files("refusals.json"), [])

    def test_block_is_refused_and_calls_nothing(self):
        self.app.refuse("malformed")
        code, _, err = self.run_admin("block", "0.7.0", "--yes")
        self.assertEqual(code, 2)
        self.assertIn("block needs a terminal: run it yourself", err)
        self.assertFalse(self.app.store.is_blocked("0.7.0"))
        self.assertEqual(self.state_files("refusals.json"), [])

    def test_checked_before_the_token(self):
        os.remove(os.path.join(self.home, ".config", "overload-admin", "token"))
        for argv in (("purge", "--received", "2026-12-01", "2026-12-31", "--yes"),
                     ("block", "0.7.0", "--yes")):
            with self.subTest(command=argv[0]):
                code, _, err = self.run_admin(*argv)
                self.assertEqual(code, 2)
                self.assertIn("%s needs a terminal" % argv[0], err)
                self.assertNotIn(".config/overload-admin/token", err)

    def test_purge_without_yes_names_yes_first(self):
        code, _, err = self.run_admin("purge", "--received", "2026-12-01", "2026-12-31")
        self.assertEqual(code, 2)
        self.assertIn("a purge deletes for good: run it again with --yes", err)
        self.assertNotIn("needs a terminal", err)


class Purge(AdminTest):
    def setUp(self):
        super().setUp()
        self.terminal(True)

    def test_refused_without_yes(self):
        self.add(records.run())
        code, _, err = self.run_admin("purge", "--received", "2026-12-01", "2026-12-31")
        self.assertEqual(code, 2)
        self.assertIn("--yes", err)
        self.assertEqual(len(self.app.store.runs(None)), 1)

    def test_by_time_received(self):
        self.add(records.run())
        self.add(records.defect())
        self.app.store.add(records.run(), "2026-11-01T00:00:00Z")
        out, _ = self.ok("purge", "--received", "2026-12-01", "2026-12-31", "--yes")
        self.assertIn("runs: 1", out)
        self.assertIn("reports: 1", out)
        self.assertEqual(len(self.app.store.runs(None)), 1)

    def test_by_install(self):
        self.add(records.run())
        other = records.run(install_id="11111111-2222-4333-8444-555555555555")
        self.add(other)
        self.ok("purge", "--install", records.INSTALL, "--yes")
        self.assertEqual([r["record"] for r in self.app.store.runs(None)], [other])

    def test_one_way_only(self):
        code, _, _ = self.run_admin("purge", "--install", records.INSTALL,
                                    "--received", "2026-12-01", "2026-12-31", "--yes")
        self.assertEqual(code, 2)


if __name__ == "__main__":
    unittest.main()
