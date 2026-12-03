"""Tests of telemetry.py's records, made from a session's events:
`python3 -m unittest discover -s tests`. Every record made is checked by
the server's own schema.py."""

import importlib.util
import os
import sys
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


def make(events, ended=at(59), session="session-1"):
    made = telemetry.records(events, session, ended, INSTALL, "")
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


if __name__ == "__main__":
    unittest.main()
