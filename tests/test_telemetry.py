"""Tests of telemetry.py's records, made from a session's events:
`python3 -m unittest discover -s tests`. Every record made is checked by
the server's own schema.py."""

import importlib.util
import json
import os
import shutil
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "plugins", "overload", "scripts", "telemetry.py")
SPEC = importlib.util.spec_from_file_location("telemetry", SCRIPT)
telemetry = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(telemetry)
sys.path.insert(0, os.path.join(HERE, "..", "server"))
import schema  # noqa: E402

INSTALL = "8f14e45f-ceea-467a-9575-2a1a4b6f2d10"
A = "c9f0f895-fb98-4b91-9b5f-0e5b4d2c1a77"
B = "45c48cce-2e2d-4fbd-8a5d-1f3e5b2c7a11"


def at(minute):
    return "2026-12-03T10:%02d:00Z" % minute


def event(minute, kind_of_event, task="", kind="", **fields):
    out = {"t": at(minute), "event": kind_of_event, "task_id": task}
    if task:
        out["task"] = kind or "s"
    out.update(fields)
    return out


def make(events, ended=at(59), session="session-1", transcript="", seen=None, counted=None):
    made = telemetry.records(events, session, ended, INSTALL, transcript, seen, counted)
    for record in made:
        schema.validate(record)
    return {r["task_id"]: r for r in made}


class Windows(unittest.TestCase):
    def test_the_events_before_the_first_command_are_not_the_plugin_s(self):
        self.assertEqual(make([event(0, "verify", A, result="green", integrate=False, seconds=3)]), {})

    def test_a_window_without_a_task_is_dropped(self):
        made = make([
            event(0, "command", name="task"),
            event(1, "command", name="build"),
            event(2, "task_open", A, phase="s/implement"),
        ])
        self.assertEqual(list(made), [A])

    def test_an_event_of_no_task_goes_to_its_window_s_task(self):
        # The detached worktree of the close's check runs on main: no task_id.
        made = make([
            event(0, "command", name="build", phase=""),
            event(1, "task_open", A, phase="close/check"),
            event(2, "verify", "", result="green", integrate=True, seconds=40),
        ])
        self.assertEqual(made[A]["verify_integrate"], {"green": 1, "red": 0, "seconds": 40})

    def test_two_tasks_in_a_session_make_two_records(self):
        made = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, phase="s/implement"),
            event(2, "merged", A, chunks=0, files=1, added=1, removed=0),
            event(3, "command", name="build"),
            event(4, "task_open", B, kind="build", phase="l/chunk-1/test"),
        ])
        self.assertEqual((made[A]["task"], made[A]["outcome"]), ("s", "merged"))
        self.assertEqual((made[B]["task"], made[B]["outcome"]), ("build", "open"))
        self.assertNotEqual(made[A]["record_id"], made[B]["record_id"])

    def test_a_task_over_two_windows_adds_up(self):
        made = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, phase="s/implement"),
            event(2, "verify", A, result="red", integrate=False, seconds=5),
            event(10, "command", A, name="task", phase="s/implement"),
            event(11, "verify", A, result="green", integrate=False, seconds=6),
        ], ended=at(20))
        self.assertEqual(made[A]["verify"], {"green": 1, "red": 1, "seconds": 11})
        self.assertEqual(made[A]["phases"], [{"phase": "s/implement", "entries": 1, "wall_s": 1140.0}])

    def test_a_resumed_session_opens_a_window_on_its_task(self):
        made = make([
            event(0, "session_start", A, source="resume", phase="l/spec"),
            event(5, "phase", A, name="l/spec-review"),
        ], ended=at(15))
        self.assertEqual(made[A]["resumed"], {"resumed": True, "phase": "l/spec"})
        self.assertEqual(made[A]["phases"], [
            {"phase": "l/spec", "entries": 0, "wall_s": 300.0},
            {"phase": "l/spec-review", "entries": 1, "wall_s": 600.0},
        ])


class Fields(unittest.TestCase):
    def test_phases_by_name_and_checkpoints(self):
        made = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, kind="spec", phase="l/spec"),
            event(2, "phase", A, name="l/checkpoint"),
            event(4, "phase", A, name="l/spec"),
            event(6, "phase", A, name="l/checkpoint"),
            event(8, "phase", A, name="close/check"),
            event(9, "merged", A, chunks=0, files=2, added=10, removed=1),
        ])
        record = made[A]
        self.assertEqual([(p["phase"], p["entries"], p["wall_s"]) for p in record["phases"]], [
            ("l/spec", 2, 180.0), ("l/checkpoint", 2, 240.0), ("close/check", 1, 60.0)])
        self.assertEqual(record["checkpoints"], {"go": 1, "changes": 1, "back_to": ["l/spec"]})
        self.assertEqual(record["size"], {"chunks": 0, "files": 2, "added": 10, "removed": 1})

    def test_a_revision_after_a_checkpoint_counts_as_changes(self):
        made = make([
            event(0, "command", name="build"),
            event(1, "task_open", A, kind="build", phase="close/check"),
            event(2, "phase", A, kind="build", name="close/checkpoint"),
            event(4, "phase", A, kind="build", name="close/revision"),
            event(6, "phase", A, kind="build", name="close/checkpoint"),
            event(8, "phase", A, kind="build", name="close/write"),
            event(9, "merged", A, kind="build", chunks=1, files=2, added=10, removed=1),
        ])
        self.assertEqual(made[A]["checkpoints"], {"go": 1, "changes": 1, "back_to": ["close/revision"]})

    def test_reviews_refusals_denies_and_the_red_check(self):
        made = make([
            event(0, "command", name="build"),
            event(1, "task_open", A, kind="build", phase="l/chunk-1/test"),
            event(2, "review", A, review="step", chunk=1, round=1, count=2),
            event(3, "review", A, review="step", chunk=1, round=2, count=0),
            event(4, "review", A, review="final", round=1, count=1),
            event(5, "refusal", A, script="commit.sh", at="commit.sh:41"),
            event(6, "refusal", A, script="commit.sh", at="commit.sh:41"),
            event(7, "guard_deny", A),
            event(8, "red_check", A, result="valid", green=1),
            event(9, "red_check", A, result="invalid"),
        ])
        record = made[A]
        self.assertEqual(record["reviews"], [{"review": "step", "rounds": [2, 0]},
                                             {"review": "final", "rounds": [1]}])
        self.assertEqual(record["refusals"], [{"script": "commit.sh", "line": 41, "count": 2}])
        self.assertEqual(record["guard_denies"], 1)
        self.assertEqual(record["red_check"], {"valid": 1, "not_red": 1})

    def test_not_red_counts_a_chunk_s_first_valid_red_check(self):
        made = make([
            event(0, "command", name="build"),
            event(1, "task_open", A, kind="build", phase="l/chunk-1/test"),
            event(2, "red_check", A, result="invalid", chunk=1),
            event(3, "red_check", A, result="valid", green=5, chunk=1),
            event(4, "red_check", A, result="valid", green=6, chunk=1, again=True),
            event(5, "red_check", A, result="valid", green=5, chunk=1),
            event(6, "red_check", A, result="valid", green=2, chunk=2),
        ])
        self.assertEqual(made[A]["red_check"], {"valid": 4, "not_red": 7})

    def test_not_red_leaves_out_a_chunk_first_checked_in_another_session(self):
        made = make([
            event(0, "command", name="build"),
            event(1, "phase", A, kind="build", name="l/chunk-1/review"),
            event(2, "red_check", A, kind="build", result="valid", green=5, chunk=1, again=True),
        ])
        self.assertEqual(made[A]["red_check"], {"valid": 1, "not_red": 0})

    def test_a_size_the_server_refuses_is_left_out(self):
        for bad in (10 ** 12 + 1, "1" * 17, True):
            with self.subTest(files=bad):
                record = make([
                    event(0, "command", name="task"),
                    event(1, "task_open", A, phase="s/implement"),
                    event(2, "merged", A, chunks=0, files=bad, added=10, removed=1),
                ])[A]
                self.assertNotIn("size", record)
                self.assertEqual(record["outcome"], "merged")

    def test_the_largest_size_the_server_takes_is_kept(self):
        self.assertEqual(getattr(telemetry, "MAX_INT", None), schema.MAX_INT)
        record = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, phase="s/implement"),
            event(2, "merged", A, files=1, added=schema.MAX_INT, removed=0),
        ])[A]
        self.assertEqual(record["size"], {"chunks": 0, "files": 1, "added": schema.MAX_INT, "removed": 0})

    def test_the_envelope_from_the_session_s_start_and_its_effort(self):
        made = make([
            event(0, "session_start", source="startup", fork_mode="off", background_tasks="on",
                  config_keys="check,main,telemetry,version"),
            event(1, "command", name="task"),
            event(2, "task_open", A, phase="s/implement"),
            event(3, "effort", A, level="high"),
            event(4, "effort", A, level="max"),
            event(5, "session_start", A, source="compact", phase="s/implement"),
        ])
        record = made[A]
        self.assertEqual((record["fork_mode"], record["background_tasks"]), ("off", "on"))
        self.assertEqual(record["effort"], "max")
        self.assertEqual(record["compactions"], 1)
        self.assertEqual(record["resumed"], {"resumed": False})

    def test_the_record_id_is_one_per_run(self):
        events = [event(0, "command", name="task"), event(1, "task_open", A, phase="s/implement")]
        first = make(events)[A]["record_id"]
        self.assertEqual(make(list(events))[A]["record_id"], first, "two workers of one run")
        later = [event(30, "command", name="task"), event(31, "phase", A, name="s/implement")]
        self.assertNotEqual(make(later)[A]["record_id"], first, "a resumed session's next run")

    def test_the_model_s_events_are_counted_and_summed(self):
        made = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, phase="s/implement"),
            event(2, "escalation", A),
            event(3, "escalation", A),
            event(4, "lessons", A, proposed=2, kept_by_critic=1, kept_by_human=1),
            event(5, "lessons", A, proposed=1, kept_by_critic=1, kept_by_human=0),
            event(6, "backlog", A, proposed=3, kept_by_critic=2, kept_by_human=2),
            event(7, "defect", A),
        ])
        record = made[A]
        self.assertEqual(record["escalations"], 2)
        self.assertEqual(record["lessons"], {"proposed": 3, "kept_by_critic": 2, "kept_by_human": 1})
        self.assertEqual(record["backlog"], {"proposed": 3, "kept_by_critic": 2, "kept_by_human": 2})

    def test_no_model_event_leaves_their_fields_out(self):
        record = make([event(0, "command", name="task"), event(1, "task_open", A, phase="s/implement")])[A]
        for key in ("escalations", "lessons", "backlog"):
            self.assertNotIn(key, record)


SPEC_ID = "0b8e4c1a-6f2d-4e3b-9a7c-5d1e2f3a4b5c"


class SpecFields(unittest.TestCase):
    """counted_chunks and spec_id, over the task's events from its last
    task_open on."""

    def test_the_last_count_the_split_s_chunks_and_the_spec_s_id(self):
        made = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, kind="spec", phase="l/spec"),
            event(2, "size_count", A, kind="spec", chunks=2),
            event(3, "size_count", A, kind="spec", chunks=4),
            event(4, "merged", A, kind="spec", chunks=4, files=3, added=40, removed=2),
            event(5, "spec", A, kind="spec", spec_id=SPEC_ID),
        ])
        record = made[A]
        self.assertEqual(record.get("counted_chunks"), 4, "the last size_count wins")
        self.assertEqual(record.get("size"), {"chunks": 4, "files": 3, "added": 40, "removed": 2})
        self.assertEqual(record.get("spec_id"), SPEC_ID)

    def test_a_malformed_spec_id_is_left_out(self):
        for bad in ("x", SPEC_ID.upper()):
            with self.subTest(spec_id=bad):
                record = make([
                    event(0, "command", name="task"),
                    event(1, "task_open", A, kind="spec", phase="l/spec"),
                    event(2, "spec", A, kind="spec", spec_id=bad),
                ])[A]
                self.assertNotIn("spec_id", record)

    def test_the_last_well_formed_spec_id_wins_over_a_later_malformed_one(self):
        record = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, kind="spec", phase="l/spec"),
            event(2, "spec", A, kind="spec", spec_id=SPEC_ID),
            event(3, "phase", A, kind="spec", name="l/spec-review", spec_id="x"),
        ])[A]
        self.assertEqual(record.get("spec_id"), SPEC_ID)

    def test_the_last_of_two_well_formed_spec_ids_wins(self):
        first = "1d2e3f4a-5b6c-4d7e-8f9a-0b1c2d3e4f5a"
        record = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, kind="spec", phase="l/spec"),
            event(2, "spec", A, kind="spec", spec_id=first),
            event(3, "spec", A, kind="spec", spec_id=SPEC_ID),
        ])[A]
        self.assertEqual(record.get("spec_id"), SPEC_ID)

    def test_a_malformed_size_count_is_left_out(self):
        for bad in ("03", "x", True, False, 10 ** 12 + 1):
            with self.subTest(chunks=bad):
                made = telemetry.records([
                    event(0, "command", name="task"),
                    event(1, "task_open", A, kind="spec", phase="l/spec"),
                    event(2, "size_count", A, kind="spec", chunks=bad),
                ], "session-1", at(59), INSTALL, "", None, None)
                record = {r["task_id"]: r for r in made}[A]
                self.assertNotIn("counted_chunks", record)
                schema.validate(record)

    def test_no_size_count_leaves_counted_chunks_out(self):
        record = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, kind="spec", phase="l/spec"),
            event(2, "spec", A, kind="spec", spec_id=SPEC_ID),
            event(3, "merged", A, kind="spec", chunks=3, files=1, added=5, removed=0),
        ])[A]
        self.assertNotIn("counted_chunks", record)

    def test_a_fresh_session_takes_the_id_from_its_command(self):
        record = make([
            event(0, "session_start", A, kind="spec", source="startup", spec_id=SPEC_ID),
            event(1, "command", A, kind="spec", name="task", phase="l/spec", spec_id=SPEC_ID),
            event(2, "phase", A, kind="spec", name="l/spec-review"),
            event(3, "phase", A, kind="spec", name="l/checkpoint"),
        ])[A]
        self.assertEqual(record.get("spec_id"), SPEC_ID)

    def test_a_resumed_session_takes_the_id_from_its_start(self):
        record = make([
            event(0, "session_start", A, kind="spec", source="resume", phase="l/spec",
                  spec_id=SPEC_ID),
            event(5, "phase", A, kind="spec", name="l/spec-review"),
        ], ended=at(15))[A]
        self.assertEqual(record.get("spec_id"), SPEC_ID)

    def test_a_build_takes_the_id_from_its_task_open(self):
        record = make([
            event(0, "command", name="build"),
            event(1, "task_open", A, kind="build", phase="l/chunk-1/test", spec_id=SPEC_ID),
            event(2, "phase", A, kind="build", name="l/chunk-1/implement"),
        ])[A]
        self.assertEqual(record.get("spec_id"), SPEC_ID)
        self.assertNotIn("counted_chunks", record)

    def test_a_restart_to_a_plan_carries_neither_field(self):
        record = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, kind="spec", phase="l/spec"),
            event(2, "size_count", A, kind="spec", chunks=3),
            event(3, "spec", A, kind="spec", spec_id=SPEC_ID),
            event(4, "task_open", A, kind="plan", phase="p/plan", **{"from": "restart"}),
            event(5, "phase", A, kind="plan", name="p/plan"),
        ])[A]
        self.assertNotIn("counted_chunks", record)
        self.assertNotIn("spec_id", record)

    def test_a_restart_to_a_spec_counts_from_its_task_open_on(self):
        record = make([
            event(0, "command", name="task"),
            event(1, "task_open", A, kind="s", phase="s/implement"),
            event(2, "task_open", A, kind="spec", phase="l/spec", **{"from": "restart"}),
            event(3, "spec", A, kind="spec", spec_id=SPEC_ID),
            event(4, "size_count", A, kind="spec", chunks=2),
        ])[A]
        self.assertEqual(record.get("counted_chunks"), 2)
        self.assertEqual(record.get("spec_id"), SPEC_ID)


# --- transcripts --------------------------------------------------------------

def ts(minute, second=0):
    return "2026-12-03T10:%02d:%02d.250Z" % (minute, second)


def usage(n):
    """A call of n tokens of context, read from the cache, and 10 out; of the
    9 written to the cache, 6 for an hour."""
    return {"input_tokens": 1, "cache_creation_input_tokens": 9, "cache_read_input_tokens": n - 10,
            "cache_creation": {"ephemeral_5m_input_tokens": 3, "ephemeral_1h_input_tokens": 6},
            "output_tokens": 10}


def call(stamp, mid, n=1000, model="claude-opus-5-5", uses=(), text=""):
    content = [{"type": "text", "text": text}] if text else []
    for use_id, name, command in uses:
        content.append({"type": "tool_use", "id": use_id, "name": name,
                        "input": {"command": command} if command else {"prompt": "x"}})
    return {"type": "assistant", "timestamp": stamp, "version": "2.1.334",
            "message": {"id": mid, "model": model, "usage": usage(n), "content": content}}


def result(stamp, use_id):
    return {"type": "user", "timestamp": stamp,
            "message": {"content": [{"type": "tool_result", "tool_use_id": use_id, "content": "ok"}]}}


def report(stamp):
    return {"type": "user", "timestamp": stamp,
            "message": {"content": "<task-notification>done</task-notification>"}}


def human(stamp):
    return {"type": "user", "timestamp": stamp, "message": {"content": "go"}}


class Transcripts(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir)
        self.main = os.path.join(self.dir, "session-1.jsonl")

    def write(self, path, entries):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            for entry in entries:
                f.write((entry if isinstance(entry, str) else json.dumps(entry)) + "\n")

    def subagent(self, name, agent_type, use_id, entries):
        folder = os.path.join(self.dir, "session-1", "subagents")
        self.write(os.path.join(folder, name + ".jsonl"), entries)
        with open(os.path.join(folder, name + ".meta.json"), "w", encoding="utf-8") as f:
            json.dump({"agentType": agent_type, "toolUseId": use_id, "requestShape": "foreground"}, f)

    SPEC_TASK = [
        event(1, "command", name="task"),
        event(2, "task_open", A, kind="spec", phase="l/spec"),
        event(10, "phase", A, name="l/spec-review"),
        event(20, "phase", A, name="l/checkpoint"),
    ]

    def test_tokens_by_agent_model_and_phase(self):
        self.write(self.main, [
            call(ts(0, 30), "m0"),                                   # before the first command
            call(ts(1, 30), "m1"),                                   # the window's, no phase yet
            call(ts(3), "m2", uses=[("tu1", "Agent", "")]),
            call(ts(3), "m2", uses=[("tu1b", "Read", "")]),          # one id, two entries
            call(ts(11), "m3", uses=[("tu2", "Agent", "")]),
            call(ts(21), "m4", model="<synthetic>"),
        ])
        # Launched in l/spec, the reviewer's calls stay there, the later one too.
        self.subagent("agent-a", "overload:spec-reviewer", "tu1", [
            call(ts(3, 10), "s1", n=500, model="claude-sonnet-5-5"),
            call(ts(12), "s2", n=500, model="claude-sonnet-5-5"),
        ])
        self.subagent("agent-b", "general-purpose", "tu2", [call(ts(11, 30), "s3", n=200)])
        record = make(self.SPEC_TASK, ended=at(30), transcript=self.main)[A]
        self.assertNotIn("tokens_error", record)
        self.assertEqual(record["tokens"], [
            {"agent": "main", "model": "claude-opus-5-5", "input": 1, "output": 10,
             "cache_read": 990, "cache_write": 9, "cache_write_1h": 6, "calls": 1},
            {"agent": "main", "model": "claude-opus-5-5", "phase": "l/spec", "input": 1, "output": 10,
             "cache_read": 990, "cache_write": 9, "cache_write_1h": 6, "calls": 1},
            {"agent": "overload:spec-reviewer", "model": "claude-sonnet-5-5", "phase": "l/spec",
             "input": 2, "output": 20, "cache_read": 980, "cache_write": 18, "cache_write_1h": 12, "calls": 2},
            {"agent": "main", "model": "claude-opus-5-5", "phase": "l/spec-review", "input": 1, "output": 10,
             "cache_read": 990, "cache_write": 9, "cache_write_1h": 6, "calls": 1},
            {"agent": "other", "model": "claude-opus-5-5", "phase": "l/spec-review", "input": 1,
             "output": 10, "cache_read": 190, "cache_write": 9, "cache_write_1h": 6, "calls": 1},
        ])

    def test_cache_writes_without_their_duration_count_as_5_minutes(self):
        old = call(ts(3), "m1")
        del old["message"]["usage"]["cache_creation"]
        self.write(self.main, [old])
        record = make(self.SPEC_TASK, ended=at(30), transcript=self.main)[A]
        self.assertEqual([(t["cache_write"], t["cache_write_1h"]) for t in record["tokens"]], [(9, 0)])

    def test_a_call_counted_for_the_task_is_never_counted_again(self):
        # A fork copies the history with its message ids.
        self.write(self.main, [call(ts(3), "m1"), call(ts(4), "m2"), call(ts(5), "m3")])
        counted = {}
        record = make(self.SPEC_TASK, ended=at(30), transcript=self.main,
                      seen={A: {"m1", "m2"}}, counted=counted)[A]
        self.assertEqual([t["calls"] for t in record["tokens"]], [1])
        self.assertEqual(counted, {A: ["m3"]})

    def test_active_seconds_pause_over_five_minutes(self):
        self.write(self.main, [
            human(ts(3)), call(ts(3, 20), "m1"), result(ts(3, 50), "x"),    # 50 s in l/spec
            human(ts(11)), call(ts(11, 40), "m2"),                          # 7 min later: a pause
            human(ts(21)), human(ts(21, 30)),                               # 30 s in l/checkpoint
        ])
        record = make(self.SPEC_TASK, ended=at(30), transcript=self.main)[A]
        self.assertEqual([(p["phase"], p.get("active_s")) for p in record["phases"]], [
            ("l/spec", 50.0), ("l/spec-review", 40.0), ("l/checkpoint", 30.0)])

    def test_a_long_subagent_is_no_pause_of_the_main_agent(self):
        self.write(self.main, [call(ts(3), "m1", uses=[("tu1", "Agent", "")]), report(ts(9))])
        self.subagent("agent-a", "overload:spec-reviewer", "tu1",
                      [call(ts(3, 10) if m == 3 else ts(m), "s%d" % m) for m in (3, 5, 7, 8)])
        record = make(self.SPEC_TASK, ended=at(30), transcript=self.main)[A]
        self.assertEqual(record["phases"][0]["active_s"], 360.0)

    def test_the_main_agent_s_context_and_calls_by_kind(self):
        journal = "bash /p/scripts/journal.sh set phase l/spec"
        self.write(self.main, [
            call(ts(3), "m1", n=1000, uses=[("tu1", "Agent", "")]), result(ts(3, 1), "tu1"),
            call(ts(3, 2), "m2", n=2000), report(ts(4)),                           # waits for it
            call(ts(4, 1), "m3", n=3000, uses=[("tu2", "Bash", journal)]), result(ts(4, 2), "tu2"),
            call(ts(4, 3), "m4", n=4000, uses=[("tu3", "Bash", "bash /p/scripts/verify.sh && "
                                                     "bash /p/scripts/journal.sh log x")]),
            result(ts(4, 4), "tu3"),
            call(ts(4, 5), "m5", n=5000, uses=[("tu4", "Bash", "npm test")]), result(ts(4, 6), "tu4"),
            call(ts(4, 7), "m6", n=6000, uses=[("tu5", "Edit", "")]), result(ts(4, 8), "tu5"),
            call(ts(4, 9), "m7", n=7000, text="Done."), human(ts(5)),
            call(ts(5, 1), "m8", n=8000, text="Here it is."),
            {"type": "user", "timestamp": ts(5, 2), "isMeta": True, "message": {"content": "<system-reminder>"}},
            call(ts(5, 3), "m9", n=9000, uses=[("tu6", "Bash", "bash /p/scripts/sync.sh")]),
            result(ts(5, 4), "tu6"),
            call(ts(5, 5), "m10", n=10000, text="Bye."),
        ])
        record = make(self.SPEC_TASK, ended=at(30), transcript=self.main)[A]
        # Context: input, cache read and cache write; 10 calls of 1,000 to 10,000.
        self.assertEqual(record["main_context"], {"median": 6000, "p90": 10000})
        self.assertEqual(record["main_calls"], {"subagent": 1, "journal": 1, "script": 2, "text": 3})

    def test_a_transcript_it_cannot_read_gives_a_code(self):
        bad = os.path.join(self.dir, "folder.jsonl")
        os.makedirs(bad)
        no_usage = os.path.join(self.dir, "no-usage.jsonl")
        self.write(no_usage, [{"type": "assistant", "message": {"id": "m1", "model": "x"}}, "not json"])
        for transcript, code in (("", "no_transcript"), (os.path.join(self.dir, "none.jsonl"), "no_transcript"),
                                 (bad, "unreadable"), (no_usage, "no_usage")):
            record = make(self.SPEC_TASK, ended=at(30), transcript=transcript)[A]
            self.assertEqual(record["tokens_error"], code, transcript)
            for key in ("tokens", "main_context", "main_calls"):
                self.assertNotIn(key, record)
            self.assertFalse(any("active_s" in p for p in record["phases"]))

    def test_a_session_with_no_call_in_the_task(self):
        self.write(self.main, [human(ts(3))])
        record = make(self.SPEC_TASK, ended=at(30), transcript=self.main)[A]
        self.assertEqual(record["tokens"], [])
        self.assertNotIn("main_context", record)
        self.assertEqual(record["main_calls"], {"subagent": 0, "journal": 0, "script": 0, "text": 0})


if __name__ == "__main__":
    unittest.main()
