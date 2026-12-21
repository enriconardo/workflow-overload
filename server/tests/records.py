"""Records the tests send: one run record and one defect report, valid."""

import copy
import uuid

INSTALL = "8f14e45f-ceea-467a-9575-2a1a4b6f2d10"
TASK = "c9f0f895-fb98-4b91-9b5f-0e5b4d2c1a77"
SPEC = "0b8e4c1a-6f2d-4e3b-9a7c-5d1e2f3a4b5c"


def envelope(kind):
    return {
        "schema": 1,
        "kind": kind,
        "record_id": str(uuid.uuid4()),
        "install_id": INSTALL,
        "task_id": TASK,
        "plugin_version": "0.7.0",
        "claude_code_version": "2.3.1",
        "model": "claude-opus-5-5",
        "os": "Linux",
        "effort": "high",
        "fork_mode": "on",
        "background_tasks": "off",
        "config_keys": ["test", "lint", "telemetry"],
    }


def run(**fields):
    record = envelope("run")
    record.update({
        "task": "build",
        "outcome": "merged",
        "phases": [
            {"phase": "build/l-chunk", "entries": 5, "active_s": 1210.5, "wall_s": 1830},
            {"phase": "build/checkpoint", "entries": 1, "active_s": 20, "wall_s": 400},
        ],
        "reviews": [{"review": "step", "rounds": [2, 0]}, {"review": "final", "rounds": [1]}],
        "escalations": 0,
        "verify": {"green": 6, "red": 1, "seconds": 84.2},
        "verify_integrate": {"green": 1, "red": 0, "seconds": 12},
        "red_check": {"valid": 4, "not_red": 1},
        "refusals": [{"script": "commit.sh", "line": 41, "count": 2}],
        "guard_denies": 1,
        "checkpoints": {"go": 1, "changes": 1, "back_to": ["build/l-chunk"]},
        "lessons": {"proposed": 2, "kept_by_critic": 1, "kept_by_human": 1},
        "backlog": {"proposed": 0, "kept_by_critic": 0, "kept_by_human": 0},
        "size": {"chunks": 5, "files": 12, "added": 640, "removed": 85},
        "counted_chunks": 3,
        "spec_id": SPEC,
        "tokens": [
            {"agent": "main", "model": "claude-opus-5-5", "input": 120000, "output": 45000,
             "cache_read": 9800000, "cache_write": 410000, "cache_write_1h": 300000,
             "calls": 230},
            {"agent": "code-reviewer", "model": "claude-sonnet-5-5", "input": 9000, "output": 3000,
             "cache_read": 700000, "cache_write": 50000, "cache_write_1h": 0, "calls": 31},
        ],
        "main_context": {"median": 62000, "p90": 118000},
        "main_calls": {"subagent": 14, "journal": 40, "script": 120, "text": 9},
        "compactions": 0,
        "resumed": {"resumed": True, "phase": "build/l-chunk"},
    })
    record.update(fields)
    return record


def defect(**fields):
    record = envelope("defect")
    record.update({
        "phase": "build/l-chunk",
        "agent": "code-explorer",
        "plugin_file": "agents/code-explorer.md",
        "rule": "Give each symbol with its file and line range.",
        "category": "agent against its rule",
        "what": "agents/code-explorer.md: the map gives line ranges past the end of a file "
                "(416-440 in a 200-line <file>)",
        "workaround": "the main agent read the files again and warned later agents",
        "changed_result": False,
    })
    record.update(fields)
    return record


def without(record, *path):
    """A copy of the record with the field at `path` taken out."""
    record = copy.deepcopy(record)
    node = record
    for key in path[:-1]:
        node = node[key]
    del node[path[-1]]
    return record
