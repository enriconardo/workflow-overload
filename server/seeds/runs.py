"""Seed runs for the /runs acceptance: `python3 server/seeds/runs.py <db> <batch>`.

Adds a batch of synthetic run records to the database (created when absent) and prints
`<n> runs added`. Batches: `few` (6 runs), `first` (the first round's runs, with outliers) and
`second` (the next round's, at 0.7.0). Exits 1, changing nothing, when the database is not in
the state the batch expects; exits 2 with the usage on a wrong call.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import schema  # noqa: E402
import store  # noqa: E402

USAGE = "usage: runs.py <db> few|first|second"
FIRST_DAY, SECOND_DAY = "2026-12-02", "2026-12-03"
INSTALLS = ("a1c4e5f0-1111-4a2b-8c3d-000000000001", "b2d5f6a1-2222-4b3c-9d4e-000000000002",
            "c3e6a7b2-3333-4c4d-8e5f-000000000003")


def run(n, task, version, day, minute, scale=1, rounds=(0,), wall=1800, guard_denies=0,
        refusals=None, one_hour=False):
    """One run record; `scale` multiplies the token counts, so the cost."""
    cache_write = int(100000 * scale)
    record = {
        "schema": 1,
        "kind": "run",
        "record_id": "0f5e7a10-7a05-4000-8000-%012d" % n,
        "install_id": INSTALLS[n % len(INSTALLS)],
        "task_id": "5d0c1b7e-3a42-4f6b-9a1e-%012d" % n,
        "plugin_version": version,
        "claude_code_version": "2.3.1",
        "model": "claude-opus-5-5",
        "os": "Linux",
        "effort": "high",
        "fork_mode": "on",
        "background_tasks": "off",
        "config_keys": ["test", "lint", "telemetry"],
        "task": task,
        "outcome": "merged",
        "phases": [{"phase": "%s/work" % task, "entries": 3, "active_s": wall / 2,
                    "wall_s": wall}],
        "guard_denies": guard_denies,
        "tokens": [{"agent": "main", "model": "claude-opus-5-5", "input": int(50000 * scale),
                    "output": int(20000 * scale), "cache_read": int(2000000 * scale),
                    "cache_write": cache_write,
                    "cache_write_1h": cache_write * 9 // 10 if one_hour else 0,
                    "calls": 40}],
    }
    if task == "build":
        record["reviews"] = [{"review": "step", "rounds": list(rounds)}]
    if refusals:
        record["refusals"] = refusals
    return record, "%sT%02d:%02d:00Z" % (day, 9 + minute // 60, minute % 60)


def few():
    return [run(1, "s", "0.7.0", FIRST_DAY, 0), run(2, "s", "0.7.0", FIRST_DAY, 1),
            run(3, "s", "0.7.0", FIRST_DAY, 2, scale=2), run(4, "build", "0.7.0", FIRST_DAY, 3),
            run(5, "build", "0.7.0", FIRST_DAY, 4), run(6, "spec", "0.7.0", FIRST_DAY, 5)]


def first():
    d, runs, n = FIRST_DAY, [], 100
    for i, scale in enumerate((1, 1, 1, 1.5, 1, 1.5, 12)):  # the last one: the cost outlier
        n += 1
        runs.append(run(n, "s", "0.6.4" if i < 4 else "0.7.0", d, i, scale=scale))
    builds = [  # (version, rounds, wall, scale)
        ("0.6.4", (0,), 1800, 5), ("0.6.4", (0,), 1900, 5), ("0.7.0", (0,), 1700, 6),
        ("0.7.0", (0,), 1800, 5),
        ("0.7.0", (1, 1, 1, 1, 1), 1850, 5),   # the review-rounds outlier
        ("0.6.4", (0,), 9000, 5),              # the wall outlier
        ("0.7.0", (0,), 1800, 30),             # the cost outlier, with the 1-hour writes
    ]
    for i, (version, rounds, wall, scale) in enumerate(builds):
        n += 1
        extra = {}
        if wall == 9000:
            extra = {"guard_denies": 3, "refusals": [{"script": "commit.sh", "line": 41,
                                                       "count": 2}]}
        runs.append(run(n, "build", version, d, 10 + i, scale=scale, rounds=rounds, wall=wall,
                        one_hour=scale == 30, **extra))
    for i in range(3):
        n += 1
        runs.append(run(n, "spec", "0.7.0", d, 20 + i))
    return runs


def second():
    d, runs, n = SECOND_DAY, [], 200
    for i, scale in enumerate((1, 1, 1.5, 1, 1, 1.5, 12)):
        n += 1
        runs.append(run(n, "s", "0.7.0", d, i, scale=scale))
    for i, rounds in enumerate(((0,), (0, 0), (0, 0), (0,), (0, 0), (0,))):
        n += 1
        runs.append(run(n, "build", "0.7.0", d, 10 + i, scale=5, rounds=rounds))
    return runs


BATCHES = {"few": few, "first": first, "second": second}


def main(argv):
    if len(argv) != 3 or argv[2] not in BATCHES:
        print(USAGE, file=sys.stderr)
        return 2
    db, batch = argv[1], argv[2]
    existing = store.Store(db).runs(None) if os.path.exists(db) else []
    have = {r["record_id"] for r in existing}
    if batch == "second":
        need = {run_[0]["record_id"] for run_ in first()}
        if not need <= have:
            print("refused: %s does not hold the first batch's runs" % db, file=sys.stderr)
            return 1
        if have & {run_[0]["record_id"] for run_ in second()}:
            print("refused: %s already holds the second batch" % db, file=sys.stderr)
            return 1
    elif existing:
        print("refused: %s already holds a run" % db, file=sys.stderr)
        return 1
    batch_runs = BATCHES[batch]()
    for record, _ in batch_runs:
        schema.validate(record)
    db_store = store.Store(db)
    for record, received in batch_runs:
        db_store.add(record, received)
    print("%d runs added" % len(batch_runs))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
