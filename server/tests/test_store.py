"""Tests of store.py: `python3 -m unittest discover -s server`."""

import json
import os
import sqlite3
import tempfile
import unittest

import store
from tests import records

NOW = "2026-12-10T12:00:00Z"
YEAR_AGO = "2025-12-01T12:00:00Z"


class StoreTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.dir.name, "db.sqlite")
        self.store = store.Store(self.path)

    def tearDown(self):
        self.dir.cleanup()

    def report_ids(self, n, received=NOW):
        for _ in range(n):
            self.assertTrue(self.store.add(records.defect(), received))
        return [r["id"] for r in self.store.reports({})]


class Add(StoreTest):
    def test_wal_mode(self):
        with sqlite3.connect(self.path) as db:
            self.assertEqual(db.execute("PRAGMA journal_mode").fetchone()[0], "wal")

    def test_a_record_is_stored_once(self):
        record = records.run()
        self.assertTrue(self.store.add(record, NOW))
        self.assertFalse(self.store.add(record, NOW))
        self.assertEqual(len(self.store.runs(None)), 1)

    def test_a_defect_gets_its_columns_and_status_new(self):
        self.store.add(records.defect(), NOW)
        [report] = self.store.reports({})
        self.assertEqual(report["status"], "new")
        self.assertEqual(report["plugin_file"], "agents/code-explorer.md")
        self.assertEqual(report["category"], "agent against its rule")
        self.assertEqual(report["received_at"], NOW)
        self.assertEqual(report["record"]["what"], records.defect()["what"])

    def test_received_today_counts_both_kinds(self):
        self.store.add(records.run(), "2026-12-09T23:59:59Z")
        self.store.add(records.run(), NOW)
        self.store.add(records.defect(), NOW)
        self.assertEqual(self.store.received_since("2026-12-10T00:00:00Z"), 2)

    def test_no_ip_column_anywhere(self):
        with sqlite3.connect(self.path) as db:
            columns = [row[1] for table in ("reports", "runs", "refusals", "blocked_versions")
                       for row in db.execute("PRAGMA table_info(%s)" % table)]
        self.assertFalse([c for c in columns if "ip" in c.split("_") or "addr" in c])


class Claims(StoreTest):
    def test_a_claim_takes_every_new_report(self):
        self.report_ids(3)
        claim = self.store.claim(NOW)
        self.assertEqual(len(claim["reports"]), 3)
        self.assertTrue(all(r["status"] == "taken" for r in claim["reports"]))
        self.assertTrue(all(r["claim_id"] == claim["claim_id"] for r in claim["reports"]))
        self.assertEqual(claim["claimed_at"], NOW)
        self.assertEqual(self.store.get_claim(claim["claim_id"]), claim)
        self.assertEqual(self.store.claim(NOW)["reports"], [])

    def test_an_unknown_claim(self):
        self.assertIsNone(self.store.get_claim("nope"))

    def test_resolve_reject_release_only_from_taken(self):
        ids = self.report_ids(4)
        self.assertEqual(self.store.resolve(ids[:1], "0.7.1", "fixed"), {"changed": [], "skipped": ids[:1]})
        self.store.claim(NOW)
        self.assertEqual(self.store.resolve(ids[:1], "0.7.1", "fixed")["changed"], ids[:1])
        self.assertEqual(self.store.reject(ids[1:2], "a wrong hypothesis")["changed"], ids[1:2])
        self.assertEqual(self.store.release(ids[2:3])["changed"], ids[2:3])
        self.assertEqual(self.store.release(ids[:1])["skipped"], ids[:1])
        by_id = {r["id"]: r for r in self.store.reports({})}
        self.assertEqual((by_id[ids[0]]["status"], by_id[ids[0]]["fixed_in"], by_id[ids[0]]["note"]),
                         ("resolved", "0.7.1", "fixed"))
        self.assertEqual((by_id[ids[1]]["status"], by_id[ids[1]]["note"]),
                         ("rejected", "a wrong hypothesis"))
        self.assertEqual((by_id[ids[2]]["status"], by_id[ids[2]]["claim_id"], by_id[ids[2]]["claimed_at"]),
                         ("new", None, None))
        self.assertEqual(by_id[ids[3]]["status"], "taken")

    def test_a_released_report_leaves_its_claim(self):
        ids = self.report_ids(2)
        claim = self.store.claim(NOW)
        self.store.release(ids[:1])
        self.assertEqual([r["id"] for r in self.store.get_claim(claim["claim_id"])["reports"]], ids[1:])


class Queries(StoreTest):
    def test_report_filters(self):
        self.store.add(records.defect(plugin_version="0.7.0", phase="task/spec"), "2026-12-01T00:00:00Z")
        self.store.add(records.defect(plugin_version="0.7.1", agent="code-reviewer",
                                      plugin_file="agents/code-reviewer.md"), NOW)
        self.assertEqual(len(self.store.reports({"version": "0.7.1"})), 1)
        self.assertEqual(len(self.store.reports({"phase": "task/spec"})), 1)
        self.assertEqual(len(self.store.reports({"agent": "code-reviewer"})), 1)
        self.assertEqual(len(self.store.reports({"plugin_file": "agents/code-reviewer.md"})), 1)
        self.assertEqual(len(self.store.reports({"since": "2026-12-05"})), 1)
        self.assertEqual(len(self.store.reports({"status": "new"})), 2)
        self.assertEqual(len(self.store.reports({"status": "taken"})), 0)

    def test_runs_since(self):
        self.store.add(records.run(), "2026-12-01T00:00:00Z")
        self.store.add(records.run(), NOW)
        self.assertEqual(len(self.store.runs("2026-12-05")), 1)
        self.assertEqual(self.store.runs(None)[1]["record"]["task"], "build")

    def test_refusals_counted_per_day_and_reason(self):
        self.store.refuse("malformed", "2026-12-09T10:00:00Z")
        self.store.refuse("malformed", "2026-12-09T11:00:00Z")
        self.store.refuse("rate_ip", NOW)
        self.assertEqual(self.store.refusals(), [
            {"day": "2026-12-10", "reason": "rate_ip", "count": 1},
            {"day": "2026-12-09", "reason": "malformed", "count": 2},
        ])

    def test_size_grows_with_records(self):
        before = self.store.size_bytes()
        for _ in range(200):
            self.store.add(records.run(), NOW)
        self.assertGreater(self.store.size_bytes(), before)


class Blocked(StoreTest):
    def test_block_a_version(self):
        self.assertFalse(self.store.is_blocked("0.7.0"))
        self.store.block("0.7.0", "sends wrong phases", NOW)
        self.store.block("0.7.0", "again", NOW)
        self.assertTrue(self.store.is_blocked("0.7.0"))
        self.assertFalse(self.store.is_blocked("0.7.1"))


class Purges(StoreTest):
    def test_by_time_received(self):
        self.store.add(records.run(), "2026-12-09T10:00:00Z")
        self.store.add(records.defect(), "2026-12-09T11:00:00Z")
        self.store.add(records.run(), NOW)
        self.assertEqual(self.store.purge_received("2026-12-09T00:00:00Z", "2026-12-10T00:00:00Z"),
                         {"runs": 1, "reports": 1})
        self.assertEqual(len(self.store.runs(None)), 1)

    def test_by_install(self):
        other = "11111111-2222-4333-8444-555555555555"
        self.store.add(records.run(), NOW)
        self.store.add(records.defect(install_id=other), NOW)
        self.store.add(records.run(install_id=other), NOW)
        self.assertEqual(self.store.purge_install(other), {"runs": 1, "reports": 1})
        self.assertEqual(len(self.store.runs(None)), 1)
        self.assertEqual(self.store.reports({}), [])


class Retention(StoreTest):
    def test_twelve_months(self):
        self.store.add(records.run(), YEAR_AGO)
        self.store.add(records.run(), NOW)
        for _ in range(4):  # new, taken, resolved, rejected
            self.store.add(records.defect(), YEAR_AGO)
        ids = [r["id"] for r in self.store.reports({})]
        self.store.claim(YEAR_AGO)
        self.store.release(ids[:1])
        self.store.resolve(ids[2:3], "0.7.1", "fixed")
        self.store.reject(ids[3:4], "not a defect")
        self.store.add(records.defect(), NOW)

        self.store.retain(NOW)

        self.assertEqual(len(self.store.runs(None)), 1)
        left = {r["id"]: r for r in self.store.reports({})}
        self.assertNotIn(ids[0], left)               # new, old: whole
        self.assertNotIn(ids[1], left)               # taken, old: whole
        for kept in ids[2:4]:                        # resolved, rejected: fields kept, text gone
            record = left[kept]["record"]
            self.assertNotIn("what", record)
            self.assertNotIn("workaround", record)
            self.assertEqual(record["rule"], records.defect()["rule"])
            self.assertEqual(left[kept]["plugin_file"], "agents/code-explorer.md")
        self.assertEqual(left[ids[2]]["fixed_in"], "0.7.1")
        recent = [r for r in left.values() if r["received_at"] == NOW]
        self.assertIn("what", recent[0]["record"])


if __name__ == "__main__":
    unittest.main()
