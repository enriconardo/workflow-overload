"""Tests of seeds/defects.py, run as a subprocess: `python3 -m unittest discover -s server`."""

import collections
import os
import re
import subprocess
import sys
import tempfile
import unittest

import schema
import store
from tests import records

SEEDS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                     "seeds", "defects.py")
VERSION = re.compile(r"[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}")
RECEIVED = re.compile(r"2026-12-01T.+Z")
NOW = "2026-12-10T12:00:00Z"


class SeedsTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.db = os.path.join(self.dir.name, "db.sqlite")

    def load(self):
        return subprocess.run([sys.executable, SEEDS, self.db], cwd=self.dir.name,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              universal_newlines=True, timeout=60)

    def loaded(self):
        result = self.load()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def reports(self):
        return store.Store(self.db).reports({})

    def states(self):
        return [(r["id"], r["record_id"], r["status"], r["claim_id"], r["claimed_at"],
                 r["fixed_in"], r["note"])
                for r in self.reports()]

    def assert_refused(self, result):
        """Exit 1 with a message of its own, not a crash, and nothing added."""
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        self.assertTrue((result.stdout + result.stderr).strip(), "exit 1 without saying why")
        self.assertNotRegex(result.stdout, r"\d+ reports added")


class Load(SeedsTest):
    def test_every_seed_record_passes_validate(self):
        self.loaded()
        reports = self.reports()
        self.assertTrue(reports)
        for report in reports:
            with self.subTest(record_id=report["record_id"]):
                self.assertEqual(report["record"]["kind"], "defect")
                schema.validate(report["record"])

    def test_a_new_database_gets_every_report_with_the_cases_states(self):
        self.assertFalse(os.path.exists(self.db))
        result = self.loaded()
        reports = self.reports()
        self.assertEqual(result.stdout.strip(), "%d reports added" % len(reports))
        statuses = collections.Counter(r["status"] for r in reports)
        self.assertEqual(set(statuses), {"new", "resolved"}, statuses)
        for report in reports:
            with self.subTest(record_id=report["record_id"]):
                self.assertRegex(report["received_at"], RECEIVED)
                self.assertEqual(report["record_id"], report["record"]["record_id"])
                if report["status"] == "resolved":
                    self.assertIsNotNone(report["fixed_in"])
                    self.assertRegex(report["fixed_in"], VERSION)
                else:
                    self.assertIsNone(report["fixed_in"])
                    self.assertIsNone(report["claim_id"])

    def test_the_cases_hold(self):
        self.loaded()
        reports = self.reports()
        by_file = collections.defaultdict(list)
        for report in reports:
            by_file[report["plugin_file"]].append(report["status"])
        self.assertGreaterEqual(len(by_file), 5, sorted(by_file))
        self.assertTrue(any(len(statuses) >= 3 for statuses in by_file.values()),
                        "no file with three reports: %r" % dict(by_file))
        self.assertTrue(any("resolved" in statuses and "new" in statuses
                            for statuses in by_file.values()),
                        "no file with a resolved report and a new one: %r" % dict(by_file))


class Refusal(SeedsTest):
    def test_a_second_load_exits_1_and_changes_no_state(self):
        self.loaded()
        before = self.states()
        self.assertTrue(before)
        self.assert_refused(self.load())
        self.assertEqual(self.states(), before)

    def test_a_database_with_another_new_report_is_refused_and_left_new(self):
        other = records.defect()
        self.assertTrue(store.Store(self.db).add(other, NOW))
        self.assert_refused(self.load())
        [report] = self.reports()
        self.assertEqual((report["record_id"], report["status"], report["claim_id"]),
                         (other["record_id"], "new", None))

    def test_a_database_with_no_new_report_but_others_is_refused_and_unchanged(self):
        # Spec: "when the database holds any report already" - taken, resolved and
        # rejected ones count, not only new ones.
        other = store.Store(self.db)
        for _ in range(3):
            self.assertTrue(other.add(records.defect(), NOW))
        ids = [r["id"] for r in other.reports({})]
        other.claim(NOW)
        self.assertEqual(other.resolve(ids[:1], "0.7.1", "fixed")["changed"], ids[:1])
        self.assertEqual(other.reject(ids[1:2], "not a defect")["changed"], ids[1:2])
        before = self.states()
        self.assertEqual(sorted(state[2] for state in before), ["rejected", "resolved", "taken"])
        self.assert_refused(self.load())
        self.assertEqual(self.states(), before)


if __name__ == "__main__":
    unittest.main()
