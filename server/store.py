"""The SQLite file: records, the reports' states, refusals, blocked versions.

Times are UTC text, `YYYY-MM-DDTHH:MM:SSZ`, so that they sort as text; a
bound given as a bare date (`YYYY-MM-DD`) means that day's start. No column
holds an IP.
"""

import contextlib
import datetime
import json
import sqlite3
import uuid

SCHEMA = """
CREATE TABLE IF NOT EXISTS reports (
    id INTEGER PRIMARY KEY,
    record_id TEXT NOT NULL UNIQUE,
    received_at TEXT NOT NULL,
    plugin_version TEXT NOT NULL,
    install_id TEXT NOT NULL,
    task_id TEXT NOT NULL,
    phase TEXT,
    agent TEXT,
    plugin_file TEXT,
    rule TEXT,
    category TEXT,
    status TEXT NOT NULL DEFAULT 'new',
    claim_id TEXT,
    claimed_at TEXT,
    fixed_in TEXT,
    note TEXT,
    payload TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS reports_status ON reports (status);
CREATE INDEX IF NOT EXISTS reports_claim ON reports (claim_id);
CREATE INDEX IF NOT EXISTS reports_received ON reports (received_at);
CREATE INDEX IF NOT EXISTS reports_install ON reports (install_id);
CREATE TABLE IF NOT EXISTS runs (
    id INTEGER PRIMARY KEY,
    record_id TEXT NOT NULL UNIQUE,
    received_at TEXT NOT NULL,
    plugin_version TEXT NOT NULL,
    install_id TEXT NOT NULL,
    task_id TEXT NOT NULL,
    payload TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS runs_received ON runs (received_at);
CREATE INDEX IF NOT EXISTS runs_install ON runs (install_id);
CREATE TABLE IF NOT EXISTS refusals (
    day TEXT NOT NULL,
    reason TEXT NOT NULL,
    count INTEGER NOT NULL,
    PRIMARY KEY (day, reason)
);
CREATE TABLE IF NOT EXISTS blocked_versions (
    version TEXT PRIMARY KEY,
    blocked_at TEXT NOT NULL,
    note TEXT
);
"""

REPORT_COLUMNS = ("id", "record_id", "received_at", "plugin_version", "install_id", "task_id",
                  "phase", "agent", "plugin_file", "rule", "category", "status", "claim_id",
                  "claimed_at", "fixed_in", "note")
REPORT_FILTERS = {"status": "status", "version": "plugin_version", "phase": "phase",
                  "agent": "agent", "plugin_file": "plugin_file"}
RETENTION_DAYS = 365
FREE_TEXT = ("what", "workaround")


def _ago(now, days):
    then = datetime.datetime.strptime(now, "%Y-%m-%dT%H:%M:%SZ") - datetime.timedelta(days=days)
    return then.strftime("%Y-%m-%dT%H:%M:%SZ")


class Store:
    def __init__(self, path):
        self.path = path
        with self._db() as db:
            db.execute("PRAGMA journal_mode=WAL")
            db.executescript(SCHEMA)

    @contextlib.contextmanager
    def _db(self):
        db = sqlite3.connect(self.path, timeout=10, isolation_level=None)
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA busy_timeout=10000")
        try:
            yield db
        finally:
            db.close()

    @contextlib.contextmanager
    def _transaction(self):
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            try:
                yield db
            except BaseException:
                db.execute("ROLLBACK")
                raise
            db.execute("COMMIT")

    # The write side.

    def add(self, record, now):
        """Stores a validated record; False when its record_id is already there."""
        common = (record["record_id"], now, record["plugin_version"], record["install_id"],
                  record["task_id"])
        payload = json.dumps(record, separators=(",", ":"))
        with self._db() as db:
            if record["kind"] == "run":
                cursor = db.execute(
                    "INSERT OR IGNORE INTO runs (record_id, received_at, plugin_version,"
                    " install_id, task_id, payload) VALUES (?, ?, ?, ?, ?, ?)",
                    common + (payload,))
            else:
                cursor = db.execute(
                    "INSERT OR IGNORE INTO reports (record_id, received_at, plugin_version,"
                    " install_id, task_id, phase, agent, plugin_file, rule, category, payload)"
                    " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    common + (record["phase"], record.get("agent"), record["plugin_file"],
                              record.get("rule"), record["category"], payload))
            return cursor.rowcount == 1

    def received_since(self, since):
        with self._db() as db:
            return sum(db.execute("SELECT count(*) FROM %s WHERE received_at >= ?" % table,
                                  (since,)).fetchone()[0] for table in ("runs", "reports"))

    def size_bytes(self):
        with self._db() as db:
            pages = db.execute("PRAGMA page_count").fetchone()[0]
            return pages * db.execute("PRAGMA page_size").fetchone()[0]

    def refuse(self, reason, now):
        with self._db() as db:
            db.execute("INSERT INTO refusals (day, reason, count) VALUES (?, ?, 1)"
                       " ON CONFLICT (day, reason) DO UPDATE SET count = count + 1",
                       (now[:10], reason))

    def refusals(self):
        with self._db() as db:
            return [dict(row) for row in db.execute(
                "SELECT day, reason, count FROM refusals ORDER BY day DESC, reason")]

    def is_blocked(self, version):
        with self._db() as db:
            return db.execute("SELECT 1 FROM blocked_versions WHERE version = ?",
                              (version,)).fetchone() is not None

    def block(self, version, note, now):
        with self._db() as db:
            db.execute("INSERT OR IGNORE INTO blocked_versions (version, blocked_at, note)"
                       " VALUES (?, ?, ?)", (version, now, note))

    # Reports and their states.

    @staticmethod
    def _report(row):
        report = {key: row[key] for key in REPORT_COLUMNS}
        report["record"] = json.loads(row["payload"])
        return report

    def reports(self, filters):
        where, args = [], []
        for key, value in filters.items():
            if key == "since":
                where.append("received_at >= ?")
            else:
                where.append(REPORT_FILTERS[key] + " = ?")
            args.append(value)
        sql = "SELECT * FROM reports"
        if where:
            sql += " WHERE " + " AND ".join(where)
        with self._db() as db:
            return [self._report(row) for row in db.execute(sql + " ORDER BY id", args)]

    def claim(self, now):
        claim_id = str(uuid.uuid4())
        with self._transaction() as db:
            db.execute("UPDATE reports SET status = 'taken', claim_id = ?, claimed_at = ?"
                       " WHERE status = 'new'", (claim_id, now))
        return {"claim_id": claim_id, "claimed_at": now, "reports": self._claimed(claim_id)}

    def _claimed(self, claim_id):
        with self._db() as db:
            return [self._report(row) for row in db.execute(
                "SELECT * FROM reports WHERE claim_id = ? ORDER BY id", (claim_id,))]

    def get_claim(self, claim_id):
        with self._db() as db:
            row = db.execute("SELECT claimed_at FROM reports WHERE claim_id = ? LIMIT 1",
                             (claim_id,)).fetchone()
        if row is None:
            return None
        return {"claim_id": claim_id, "claimed_at": row["claimed_at"],
                "reports": self._claimed(claim_id)}

    def _from_taken(self, ids, assignments, args):
        changed = []
        with self._transaction() as db:
            for report_id in ids:
                cursor = db.execute("UPDATE reports SET %s WHERE id = ? AND status = 'taken'"
                                    % assignments, args + (report_id,))
                if cursor.rowcount:
                    changed.append(report_id)
        return {"changed": changed, "skipped": [i for i in ids if i not in changed]}

    def resolve(self, ids, fixed_in, note):
        return self._from_taken(ids, "status = 'resolved', fixed_in = ?, note = ?", (fixed_in, note))

    def reject(self, ids, reason):
        return self._from_taken(ids, "status = 'rejected', note = ?", (reason,))

    def release(self, ids):
        return self._from_taken(ids, "status = 'new', claim_id = NULL, claimed_at = NULL", ())

    # Runs, purges, retention.

    def runs(self, since):
        sql, args = "SELECT * FROM runs", ()
        if since:
            sql, args = sql + " WHERE received_at >= ?", (since,)
        with self._db() as db:
            return [{"id": row["id"], "record_id": row["record_id"],
                     "received_at": row["received_at"], "record": json.loads(row["payload"])}
                    for row in db.execute(sql + " ORDER BY id", args)]

    def _purge(self, where, args):
        with self._transaction() as db:
            return {table: db.execute("DELETE FROM %s WHERE %s" % (table, where), args).rowcount
                    for table in ("runs", "reports")}

    def purge_received(self, start, end):
        return self._purge("received_at >= ? AND received_at < ?", (start, end))

    def purge_install(self, install_id):
        return self._purge("install_id = ?", (install_id,))

    def retain(self, now):
        """Twelve months: runs and open reports go whole; a resolved or rejected
        report keeps its structured fields and loses its free text."""
        cutoff = _ago(now, RETENTION_DAYS)
        with self._transaction() as db:
            db.execute("DELETE FROM runs WHERE received_at < ?", (cutoff,))
            db.execute("DELETE FROM reports WHERE received_at < ? AND status IN ('new', 'taken')",
                       (cutoff,))
            rows = db.execute("SELECT id, payload FROM reports WHERE received_at < ?",
                              (cutoff,)).fetchall()
            for row in rows:
                record = json.loads(row["payload"])
                if any(key in record for key in FREE_TEXT):
                    for key in FREE_TEXT:
                        record.pop(key, None)
                    db.execute("UPDATE reports SET payload = ? WHERE id = ?",
                               (json.dumps(record, separators=(",", ":")), row["id"]))
