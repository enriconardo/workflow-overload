"""Tests of seeds/runs.py, run as a subprocess: `python3 -m unittest discover -s server`."""

import collections
import itertools
import os
import re
import statistics
import subprocess
import sys
import tempfile
import unittest

import admin
import schema
import store
from tests import records

SEEDS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                     "seeds", "runs.py")
BATCHES = ("few", "first", "second")
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
ON_12_02 = re.compile(r"^2026-12-02T.+Z$")
ON_12_03 = re.compile(r"^2026-12-03T.+Z$")
NOW = "2026-12-10T12:00:00Z"


def run_cost(run):
    """The run's dollars as `--per-run` prints them: None when it has no tokens or an
    unpriced model."""
    record = run["record"]
    if "tokens" not in record:
        return None
    costs = [admin.cost(entry) for entry in record["tokens"]]
    return None if None in costs else sum(costs)


def wall(run):
    return sum(phase["wall_s"] for phase in run["record"].get("phases", []))


def review_rounds(run):
    """The sum of the `reviews` column's counts; None for a run with no `reviews` (`?`)."""
    record = run["record"]
    if "reviews" not in record:
        return None
    return sum(len(review["rounds"]) for review in record["reviews"])


def median(runs, value):
    """The median over the runs whose cell prints a number."""
    numbers = [value(run) for run in runs if value(run) is not None]
    assert numbers, "no run with a number to take the median of"
    return statistics.median(numbers)


def of_task(runs, task):
    return [run for run in runs if run["record"]["task"] == task]


def review_round_outliers(builds):
    """The build runs with 4 review rounds or more, at 3 times the builds' median."""
    middle = median(builds, review_rounds)
    return [run for run in builds
            if (review_rounds(run) or 0) >= 4 and review_rounds(run) >= 3 * middle]


def wall_outliers(builds):
    """The build runs at 3 times the builds' median wall, with guard_denies and a refusal."""
    middle = median(builds, wall)
    return [run for run in builds
            if wall(run) > 0 and wall(run) >= 3 * middle
            and run["record"].get("guard_denies", 0) > 0
            and run["record"].get("refusals")]


def holders_of_1h_writes(runs):
    """The runs holding a token entry with `cache_write_1h` above 0."""
    return [run for run in runs
            if any(entry.get("cache_write_1h", 0) > 0
                   for entry in run["record"].get("tokens", []))]


class SeedsTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.db = os.path.join(self.dir.name, "db.sqlite")

    def call(self, *args):
        return subprocess.run([sys.executable, SEEDS] + list(args), cwd=self.dir.name,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              universal_newlines=True, timeout=60)

    def load(self, batch, db=None):
        return self.call(db or self.db, batch)

    def loaded(self, batch, db=None):
        """Loads a batch and returns its runs: those the database gained."""
        exists = os.path.exists(db or self.db)
        before = {run["record_id"] for run in self.runs(db)} if exists else set()
        result = self.load(batch, db)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        added = [run for run in self.runs(db) if run["record_id"] not in before]
        self.assertTrue(added, "%s added no run" % batch)
        self.assertEqual(result.stdout.strip(), "%d runs added" % len(added))
        return added

    def runs(self, db=None):
        return store.Store(db or self.db).runs(None)

    def ids(self):
        return [(run["record_id"], run["received_at"]) for run in self.runs()]

    def assert_refused(self, result):
        """Exit 1 with a message of its own, not a crash."""
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        self.assertTrue((result.stdout + result.stderr).strip(), "exit 1 without saying why")
        self.assertNotRegex(result.stdout, r"\d+ runs added")

    def every_batch(self):
        """Each batch's runs, loaded in the order the acceptance loads them."""
        few = self.loaded("few", os.path.join(self.dir.name, "few.sqlite"))
        first = self.loaded("first")
        second = self.loaded("second")
        return {"few": few, "first": first, "second": second}


class Records(SeedsTest):
    def test_every_record_of_each_batch_passes_validate(self):
        for batch, runs in self.every_batch().items():
            for run in runs:
                with self.subTest(batch=batch, record_id=run["record_id"]):
                    self.assertEqual(run["record"]["kind"], "run")
                    self.assertEqual(run["record_id"], run["record"]["record_id"])
                    self.assertRegex(run["record_id"], UUID)
                    schema.validate(run["record"])

    def test_the_ids_are_fixed(self):
        other = os.path.join(self.dir.name, "other.sqlite")
        for batch in ("first", "second"):
            with self.subTest(batch=batch):
                self.assertEqual(sorted(r["record_id"] for r in self.loaded(batch)),
                                 sorted(r["record_id"] for r in self.loaded(batch, other)))

    def test_each_token_entry_writes_no_more_1h_cache_than_cache(self):
        entries = 0
        for batch, runs in self.every_batch().items():
            for run in runs:
                for entry in run["record"].get("tokens", []):
                    entries += 1
                    with self.subTest(batch=batch, record_id=run["record_id"],
                                      agent=entry["agent"]):
                        self.assertLessEqual(entry.get("cache_write_1h", 0),
                                             entry["cache_write"])
        self.assertTrue(entries, "no token entry in any batch")


class Few(SeedsTest):
    def test_few_into_a_new_database_adds_6_runs_with_no_task_at_5(self):
        self.assertFalse(os.path.exists(self.db))
        runs = self.loaded("few")
        self.assertEqual(len(runs), 6)
        self.assertEqual(len(self.runs()), 6)
        for run in runs:
            with self.subTest(record_id=run["record_id"]):
                self.assertRegex(run["received_at"], ON_12_02)
        tasks = collections.Counter(run["record"]["task"] for run in runs)
        self.assertLess(max(tasks.values()), 5, tasks)


class First(SeedsTest):
    def test_first_into_a_new_database_has_the_counts_and_versions(self):
        self.assertFalse(os.path.exists(self.db))
        runs = self.loaded("first")
        self.assertGreaterEqual(len(runs), 16)
        for run in runs:
            with self.subTest(record_id=run["record_id"]):
                self.assertRegex(run["received_at"], ON_12_02)
        tasks = collections.Counter(run["record"]["task"] for run in runs)
        self.assertGreaterEqual(tasks["s"], 7, tasks)
        self.assertGreaterEqual(tasks["build"], 6, tasks)
        self.assertGreaterEqual(tasks["spec"], 2, tasks)
        self.assertLessEqual(tasks["spec"], 4, tasks)
        versions = {run["record"]["plugin_version"] for run in runs}
        self.assertIn("0.6.4", versions)
        self.assertIn("0.7.0", versions)

    def test_an_s_run_costs_3_times_the_s_median(self):
        s_runs = of_task(self.loaded("first"), "s")
        middle = median(s_runs, run_cost)
        outliers = [run["record_id"] for run in s_runs
                    if (run_cost(run) or 0) > 0 and run_cost(run) >= 3 * middle]
        self.assertTrue(outliers, "no s run at 3 times the s median cost $%.2f" % middle)

    def test_a_build_run_has_4_review_rounds_or_more_at_3_times_the_build_median(self):
        builds = of_task(self.loaded("first"), "build")
        self.assertTrue(review_round_outliers(builds),
                        "no build run with 4 review rounds or more at 3 times the build "
                        "median %s" % median(builds, review_rounds))

    def test_a_build_run_on_wall_has_guard_denies_and_a_refusal(self):
        builds = of_task(self.loaded("first"), "build")
        self.assertTrue(wall_outliers(builds),
                        "no build run at 3 times the build median wall %ss with "
                        "guard_denies and a refusal" % median(builds, wall))

    def test_the_1h_cache_writes_are_all_of_one_costly_build_run_at_0_7_0(self):
        runs = self.loaded("first")
        holders = holders_of_1h_writes(runs)
        self.assertEqual(len(holders), 1, [run["record_id"] for run in holders])
        [holder] = holders
        record = holder["record"]
        self.assertEqual(record["task"], "build")
        self.assertEqual(record["plugin_version"], "0.7.0")
        middle = median(of_task(runs, "build"), run_cost)
        self.assertGreaterEqual(run_cost(holder), 3 * middle)
        self.assertGreater(run_cost(holder), 0)
        for entry in record["tokens"]:
            if entry.get("cache_write_1h", 0) > 0:
                with self.subTest(agent=entry["agent"]):
                    self.assertGreater(entry["cache_write_1h"], entry["cache_write"] / 2)

    def test_the_three_build_outliers_are_three_different_runs(self):
        runs = self.loaded("first")
        builds = of_task(runs, "build")
        outliers = {
            "review rounds": {run["record_id"] for run in review_round_outliers(builds)},
            "wall": {run["record_id"] for run in wall_outliers(builds)},
            "1-hour writes": {run["record_id"] for run in holders_of_1h_writes(runs)
                              if run["record"]["task"] == "build"},
        }
        for name, ids in outliers.items():
            with self.subTest(outlier=name):
                self.assertTrue(ids, "no build run outlier on %s" % name)
        distinct = [choice for choice in itertools.product(*outliers.values())
                    if len(set(choice)) == 3]
        self.assertTrue(distinct, "the build outliers are not three different runs: %s"
                        % {name: sorted(ids) for name, ids in outliers.items()})


class Second(SeedsTest):
    def test_second_after_first_is_later_and_at_0_7_0(self):
        first = self.loaded("first")
        second = self.loaded("second")
        latest_first = max(run["received_at"] for run in first)
        for run in second:
            with self.subTest(record_id=run["record_id"]):
                self.assertRegex(run["received_at"], ON_12_03)
                self.assertGreater(run["received_at"], latest_first)
        s_runs, builds = of_task(second, "s"), of_task(second, "build")
        self.assertGreaterEqual(len(s_runs), 6)
        self.assertGreaterEqual(len(builds), 5)
        for run in s_runs + builds:
            with self.subTest(record_id=run["record_id"]):
                self.assertEqual(run["record"]["plugin_version"], "0.7.0")

    def test_second_repeats_the_s_cost_outlier(self):
        self.loaded("first")
        s_runs = of_task(self.loaded("second"), "s")
        middle = median(s_runs, run_cost)
        outliers = [run["record_id"] for run in s_runs
                    if (run_cost(run) or 0) > 0 and run_cost(run) >= 3 * middle]
        self.assertTrue(outliers, "no s run at 3 times the s median cost $%.2f" % middle)

    def test_second_has_no_build_run_at_twice_the_review_rounds_median(self):
        self.loaded("first")
        builds = of_task(self.loaded("second"), "build")
        middle = median(builds, review_rounds)
        outliers = [(run["record_id"], review_rounds(run)) for run in builds
                    if (review_rounds(run) or 0) > 0 and review_rounds(run) >= 2 * middle]
        self.assertEqual(outliers, [], "build median %s" % middle)


class Refusal(SeedsTest):
    def test_second_into_a_new_database_is_refused(self):
        self.assert_refused(self.load("second"))
        self.assertEqual(self.ids(), [])

    def test_second_without_first_is_refused(self):
        self.loaded("few")
        before = self.ids()
        self.assert_refused(self.load("second"))
        self.assertEqual(self.ids(), before)

    def test_second_twice_is_refused_the_second_time(self):
        self.loaded("first")
        self.loaded("second")
        before = self.ids()
        self.assert_refused(self.load("second"))
        self.assertEqual(self.ids(), before)

    def test_few_or_first_into_a_database_holding_a_run_is_refused(self):
        for batch in ("few", "first"):
            with self.subTest(batch=batch):
                db = os.path.join(self.dir.name, "%s.sqlite" % batch)
                self.assertTrue(store.Store(db).add(records.run(), NOW))
                before = [(r["record_id"], r["received_at"]) for r in self.runs(db)]
                self.assert_refused(self.load(batch, db))
                self.assertEqual([(r["record_id"], r["received_at"]) for r in self.runs(db)],
                                 before)

    def test_few_or_first_after_a_batch_is_refused(self):
        for earlier, batch in (("few", "few"), ("few", "first"), ("first", "first"),
                               ("first", "few")):
            with self.subTest(earlier=earlier, batch=batch):
                db = os.path.join(self.dir.name, "%s-%s.sqlite" % (earlier, batch))
                self.loaded(earlier, db)
                before = [(r["record_id"], r["received_at"]) for r in self.runs(db)]
                self.assert_refused(self.load(batch, db))
                self.assertEqual([(r["record_id"], r["received_at"]) for r in self.runs(db)],
                                 before)


class Usage(SeedsTest):
    def assert_usage(self, result):
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        self.assertRegex(result.stdout + result.stderr, r"(?i)usage")

    def test_no_argument_exits_2_with_the_usage(self):
        self.assert_usage(self.call())

    def test_a_wrong_argument_count_exits_2_with_the_usage(self):
        for args in ((self.db,), (self.db, "first", "second")):
            with self.subTest(args=len(args)):
                self.assert_usage(self.call(*args))
                if os.path.exists(self.db):
                    self.assertEqual(self.ids(), [])

    def test_an_unknown_batch_exits_2_with_the_usage(self):
        self.assert_usage(self.call(self.db, "other"))
        if os.path.exists(self.db):
            self.assertEqual(self.ids(), [])


if __name__ == "__main__":
    unittest.main()
