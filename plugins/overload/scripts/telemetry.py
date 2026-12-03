"""The telemetry's worker: makes the run records of ended sessions from their
events, and sends every record waiting in the outbox. Only telemetry.sh
starts it, and only with `telemetry = true`. It prints nothing and never
fails loudly: telemetry changes no script's result.

    telemetry.py queue <dir> <session> <reason>   SessionEnd: the session to pending/
    telemetry.py spawn <dir>                      starts `work`, detached
    telemetry.py work <dir>                       makes the records and sends them

<dir> is the clone's telemetry folder, under git's common dir. The hook's
input comes in HOOK_INPUT. OVERLOAD_TELEMETRY_URL replaces the endpoint;
OVERLOAD_TELEMETRY_SYNC=1, for the tests, runs `work` in place of `spawn`,
with no wait for the transcript.

A session's events are split into windows: each from a command's start, or
from the start of a resumed or forked session inside a task, to the next
window or the session's end. A window belongs to the task its events name;
one with no task is dropped. Each task of a session gives one run record.
"""

import json
import os
import platform
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timezone

ENDPOINT = "https://overload.enriconardo.com/v1/records"
NAMESPACE = uuid.UUID("6f0a3c52-9d1e-4b7a-8c2f-3e5d7a9b1c40")
HOUR = 3600
DAY = 24 * HOUR
KEEP = 30 * DAY          # outbox, sent/, rejected/
STALE = HOUR             # working/ and sending/ go back after it
CRASHED = 6 * HOUR       # an events file idle this long, with no end, is taken
TRANSCRIPT_WAIT = 5
TIMEOUT = 5
OPENERS = ("resume", "fork")

HERE = os.path.dirname(os.path.abspath(__file__))


def plugin_version():
    try:
        with open(os.path.join(HERE, "..", ".claude-plugin", "plugin.json"), encoding="utf-8") as f:
            return json.load(f)["version"]
    except (OSError, ValueError, KeyError):
        return "0.0.0"


def seconds(stamp):
    try:
        return datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp()
    except (TypeError, ValueError):
        return None


def stamp(at):
    return datetime.fromtimestamp(at, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json(path, value):
    """Written whole or not at all: a reader never sees half a file."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = "%s.%d.tmp" % (path, os.getpid())
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(value, f, separators=(",", ":"))
    os.replace(tmp, path)


def read_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def claim(src, dst):
    """Moves a file to a folder of its own; only one worker wins."""
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    try:
        os.rename(src, dst)
    except OSError:
        return False
    os.utime(dst)
    return True


def files(folder):
    try:
        return sorted(os.path.join(folder, name) for name in os.listdir(folder)
                      if not name.endswith(".tmp"))
    except OSError:
        return []


def age(path, now):
    try:
        return now - os.path.getmtime(path)
    except OSError:
        return 0


# --- the session's end ----------------------------------------------------

def hook_transcript(folder):
    """The transcript the hook's input names; its folder is kept, where a
    crashed session's transcript is found."""
    try:
        data = json.loads(os.environ.get("HOOK_INPUT") or "{}")
    except ValueError:
        data = {}
    transcript = data.get("transcript_path") if isinstance(data, dict) else None
    if not isinstance(transcript, str) or not transcript:
        return ""
    with open(os.path.join(folder, "transcript_dir"), "w", encoding="utf-8") as f:
        f.write(os.path.dirname(transcript))
    return transcript


def queue(folder, session, reason):
    write_json(os.path.join(folder, "pending", session + ".json"), {
        "session": session, "transcript": hook_transcript(folder), "reason": reason,
        "ended": stamp(time.time()),
    })


def spawn(folder):
    hook_transcript(folder)
    if os.environ.get("OVERLOAD_TELEMETRY_SYNC") == "1":
        work(folder)
        return
    devnull = subprocess.DEVNULL
    # start_new_session, not setsid, which macOS lacks; no output held, or
    # the hook would wait for the worker.
    subprocess.Popen([sys.executable, os.path.abspath(__file__), "work", folder],
                     stdin=devnull, stdout=devnull, stderr=devnull,
                     start_new_session=True, close_fds=True)


# --- the records ------------------------------------------------------------

def read_events(path):
    events = []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                if isinstance(event, dict) and seconds(event.get("t")) is not None:
                    events.append(event)
    except OSError:
        pass
    return events


def windows(events, end):
    """[(task_id, [events], end)]: the session's windows, each given to the
    first task its events name; the events before the first window, and
    the windows of no task, dropped. An event that names another task
    stays with that task."""
    starts = [i for i, e in enumerate(events)
              if e.get("event") == "command"
              or (e.get("event") == "session_start" and e.get("source") in OPENERS
                  and e.get("task_id"))]
    out = []
    for n, first in enumerate(starts):
        last = starts[n + 1] if n + 1 < len(starts) else len(events)
        chunk = events[first:last]
        until = seconds(events[last]["t"]) if last < len(events) else end
        task = next((e["task_id"] for e in chunk if e.get("task_id")), "")
        if not task:
            continue
        mine = [e for e in chunk if e.get("task_id") in ("", None, task)]
        out.append((task, mine, until))
        for other in {e["task_id"] for e in chunk if e.get("task_id") not in ("", None, task)}:
            out.append((other, [e for e in chunk if e.get("task_id") == other], until))
    return out


def phases(spans):
    """Each phase once by name, in the order first entered: its entries and
    wall seconds; and the order of the entries, for the checkpoints."""
    table, entered = {}, []

    def add(name, wall=0.0, entry=False):
        row = table.setdefault(name, {"phase": name, "entries": 0, "wall_s": 0.0})
        row["wall_s"] += wall
        if entry:
            row["entries"] += 1
            entered.append(name)

    for events, end in spans:
        current, since = None, None
        for e in events:
            at = seconds(e["t"])
            kind = e.get("event")
            name, entry = None, False
            if kind == "task_open":
                name, entry = e.get("phase"), True
            elif kind == "phase":
                name, entry = e.get("name"), True
            elif kind in ("command", "session_start") and e.get("phase"):
                name = e.get("phase")
            elif kind in ("merged", "abandoned"):
                if current:
                    add(current, at - since)
                current = None
                continue
            if not isinstance(name, str) or not name:
                continue
            if current:
                add(current, at - since)
            add(name, entry=entry)
            current, since = name, at
        if current and end is not None:
            add(current, max(0.0, end - since))
    rows = [dict(row, wall_s=round(row["wall_s"], 1)) for row in table.values()]
    return rows, entered


def checkpoints(entered):
    """After a checkpoint: a close/ phase is the go, any other a change."""
    go, changes, back = 0, 0, []
    for before, after in zip(entered, entered[1:]):
        if not before.endswith("/checkpoint") or after == before:
            continue
        if after.startswith("close/") and after != "close/checkpoint":
            go += 1
        else:
            changes += 1
            back.append(after)
    return {"go": go, "changes": changes, "back_to": back}


def run_fields(events, spans, session_start):
    """The run record's own fields, from the task's events in the session."""
    def named(name):
        return [e for e in events if e.get("event") == name]

    def count(value):
        return value if isinstance(value, int) and value >= 0 else 0

    rows, entered = phases(spans)
    fields = {"phases": rows}
    if any(name.endswith("/checkpoint") for name in entered):
        fields["checkpoints"] = checkpoints(entered)
    reviews = {}
    for e in named("review"):
        if isinstance(e.get("review"), str) and e["review"]:
            reviews.setdefault(e["review"], []).append(count(e.get("count")))
    if reviews:
        fields["reviews"] = [{"review": k, "rounds": v} for k, v in reviews.items()]
    for key, integrate in (("verify", False), ("verify_integrate", True)):
        runs = [e for e in named("verify") if bool(e.get("integrate")) == integrate]
        if runs:
            fields[key] = {
                "green": sum(e.get("result") == "green" for e in runs),
                "red": sum(e.get("result") == "red" for e in runs),
                "seconds": sum(count(e.get("seconds")) for e in runs),
            }
    checks = [e for e in named("red_check") if e.get("result") == "valid"]
    if named("red_check"):
        fields["red_check"] = {"valid": len(checks), "not_red": sum(count(e.get("green")) for e in checks)}
    refusals = {}
    for e in named("refusal"):
        match = re.match(r"^([\w.-]+):(\d+)$", str(e.get("at") or ""))
        if match:
            key = (match.group(1), int(match.group(2)))
            refusals[key] = refusals.get(key, 0) + 1
    if refusals:
        fields["refusals"] = [{"script": s, "line": n, "count": c} for (s, n), c in refusals.items()]
    if named("guard_deny"):
        fields["guard_denies"] = len(named("guard_deny"))
    merged = named("merged")
    if merged:
        fields["size"] = {k: count(merged[-1].get(k)) for k in ("chunks", "files", "added", "removed")}
    fields["compactions"] = sum(e.get("source") == "compact" for e in named("session_start"))
    if session_start and session_start.get("source") in OPENERS and session_start.get("phase") \
            and session_start in events:
        fields["resumed"] = {"resumed": True, "phase": session_start["phase"]}
    else:
        fields["resumed"] = {"resumed": False}
    if merged:
        fields["outcome"] = "merged"
    elif named("abandoned"):
        fields["outcome"] = "abandoned"
    else:
        fields["outcome"] = "open"
    return fields


def transcript_facts(path):
    """The Claude Code version and the model of the transcript's last
    assistant entry; nothing when it cannot be read."""
    facts = {}
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - 2 * 1024 * 1024))
            lines = f.read().decode("utf-8", errors="replace").splitlines()
    except OSError:
        return facts
    for line in reversed(lines):
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        if not isinstance(entry, dict) or entry.get("type") != "assistant":
            continue
        version = entry.get("version")
        model = (entry.get("message") or {}).get("model") if isinstance(entry.get("message"), dict) else None
        if isinstance(version, str) and re.match(r"^[\w.+-]{1,40}$", version):
            facts.setdefault("claude_code_version", version)
        if isinstance(model, str) and re.match(r"^[\w.-]{1,100}$", model) and model != "<synthetic>":
            facts.setdefault("model", model)
        if len(facts) == 2:
            break
    return facts


def records(events, session, ended, install, transcript):
    """The session's run records, one per task."""
    if not events:
        return []
    first = events[0]["t"]
    end = seconds(ended) if ended else seconds(events[-1]["t"])
    starts = [e for e in events if e.get("event") == "session_start"]
    last_start = next((e for e in reversed(starts) if "fork_mode" in e), {})
    efforts = [e.get("level") for e in events if e.get("event") == "effort" and isinstance(e.get("level"), str)]
    keys = last_start.get("config_keys")
    envelope = {
        "schema": 1,
        "kind": "run",
        "install_id": install,
        "plugin_version": plugin_version(),
        "os": platform.system() or "unknown",
        "fork_mode": "off" if last_start.get("fork_mode") == "off" else "on",
        "background_tasks": "off" if last_start.get("background_tasks") == "off" else "on",
        "config_keys": [k for k in keys.split(",") if k] if isinstance(keys, str) else [],
    }
    if efforts:
        envelope["effort"] = efforts[-1]
    envelope.update(transcript_facts(transcript) if transcript else {})
    by_task = {}
    for task, chunk, until in windows(events, end):
        spans = by_task.setdefault(task, [])
        spans.append((chunk, until))
    out = []
    for task, spans in by_task.items():
        mine = [e for chunk, _ in spans for e in chunk]
        kinds = [e.get("task") for e in mine if e.get("task")]
        if not kinds or not re.match(r"^[0-9a-f-]{36}$", task):
            continue
        record = dict(envelope)
        record["record_id"] = str(uuid.uuid5(NAMESPACE, "/".join([install, session, task, "run", first])))
        record["task_id"] = task
        record["task"] = kinds[-1]
        record.update(run_fields(mine, spans, starts[0] if starts else None))
        out.append(record)
    return out


def make(folder, session, info, install, now):
    """Turns a claimed session into records in the outbox."""
    work_dir = os.path.join(folder, "working")
    events_file = os.path.join(work_dir, session + ".events.jsonl")
    if not os.path.exists(events_file):
        claim(os.path.join(folder, "events", session + ".jsonl"), events_file)
    transcript = info.get("transcript") or ""
    if transcript and os.environ.get("OVERLOAD_TELEMETRY_SYNC") != "1":
        waited = 0.0
        while not os.path.exists(transcript) and waited < TRANSCRIPT_WAIT:
            time.sleep(0.5)
            waited += 0.5
    version = plugin_version()
    if not os.path.exists(os.path.join(folder, "blocked", version)):
        for record in records(read_events(events_file), session, info.get("ended"), install, transcript):
            write_json(os.path.join(folder, "outbox", "%d-%s.json" % (now, record["record_id"])), record)
    for path in (events_file, os.path.join(work_dir, session + ".json")):
        try:
            os.remove(path)
        except OSError:
            pass


# --- the sending ------------------------------------------------------------

def post(record):
    """The server's status, or None when it could not be reached."""
    body = json.dumps(record, separators=(",", ":")).encode("utf-8")
    request = urllib.request.Request(
        os.environ.get("OVERLOAD_TELEMETRY_URL") or ENDPOINT, data=body, method="POST",
        headers={"Content-Type": "application/json", "User-Agent": "overload-telemetry"})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as answer:
            return answer.status, b""
    except urllib.error.HTTPError as error:
        try:
            text = error.read(2000)
        except Exception:
            text = b""
        return error.code, text
    except Exception:
        return None, b""


def send(folder, now):
    for path in files(os.path.join(folder, "outbox")):
        name = os.path.basename(path)
        made = re.match(r"^(\d+)-", name)
        if made and now - int(made.group(1)) > KEEP:
            remove(path)
            continue
        sending = os.path.join(folder, "sending", name)
        if not claim(path, sending):
            continue
        try:
            record = read_json(sending)
        except (OSError, ValueError):
            remove(sending)
            continue
        version = str(record.get("plugin_version"))
        if os.path.exists(os.path.join(folder, "blocked", version)):
            remove(sending)
            continue
        status, text = post(record)
        if status is not None and 200 <= status < 300:
            claim(sending, os.path.join(folder, "sent", name))
        elif status == 410:
            remove(sending)
            os.makedirs(os.path.join(folder, "blocked"), exist_ok=True)
            open(os.path.join(folder, "blocked", version), "w").close()
            for other in files(os.path.join(folder, "outbox")):
                try:
                    if str(read_json(other).get("plugin_version")) == version:
                        remove(other)
                except (OSError, ValueError):
                    pass
        elif status is None or status in (422, 429) or status >= 500:
            os.rename(sending, path)
        else:
            write_json(os.path.join(folder, "rejected", name), {
                "status": status, "answer": text.decode("utf-8", errors="replace"), "record": record})
            remove(sending)


def remove(path):
    try:
        os.remove(path)
    except OSError:
        pass


# --- the worker ---------------------------------------------------------------

def recover(folder, now):
    """What a worker killed midway left: back where the next one takes it."""
    for path in files(os.path.join(folder, "working")):
        if path.endswith(".json") and age(path, now) > STALE:
            claim(path, os.path.join(folder, "pending", os.path.basename(path)))
    for path in files(os.path.join(folder, "sending")):
        if age(path, now) > STALE:
            try:
                os.rename(path, os.path.join(folder, "outbox", os.path.basename(path)))
            except OSError:
                pass
    for sub in ("sent", "rejected"):
        for path in files(os.path.join(folder, sub)):
            if age(path, now) > KEEP:
                remove(path)


def crashed(folder, now):
    """A session with events, no end and 6 idle hours ended without
    SessionEnd: queued with its transcript beside the last one known."""
    try:
        with open(os.path.join(folder, "transcript_dir"), encoding="utf-8") as f:
            transcripts = f.read().strip()
    except OSError:
        transcripts = ""
    for path in files(os.path.join(folder, "events")):
        session = os.path.basename(path)[:-len(".jsonl")]
        if not path.endswith(".jsonl") or age(path, now) <= CRASHED:
            continue
        if any(os.path.exists(os.path.join(folder, sub, session + ".json")) for sub in ("pending", "working")):
            continue
        write_json(os.path.join(folder, "pending", session + ".json"), {
            "session": session, "reason": "crashed", "ended": "",
            "transcript": os.path.join(transcripts, session + ".jsonl") if transcripts else "",
        })


def work(folder):
    now = int(time.time())
    recover(folder, now)
    crashed(folder, now)
    try:
        with open(os.path.join(folder, "install_id"), encoding="utf-8") as f:
            install = f.read().strip()
    except OSError:
        install = ""
    for path in files(os.path.join(folder, "pending")):
        session = os.path.basename(path)[:-len(".json")]
        mine = os.path.join(folder, "working", session + ".json")
        if not path.endswith(".json") or not claim(path, mine):
            continue
        try:
            info = read_json(mine)
        except (OSError, ValueError):
            info = {}
        if re.match(r"^[0-9a-f-]{36}$", install):
            make(folder, session, info, install, now)
        else:
            remove(mine)
    send(folder, now)


def main(argv):
    try:
        if argv[:1] == ["queue"] and len(argv) == 4:
            queue(argv[1], argv[2], argv[3])
        elif argv[:1] == ["spawn"] and len(argv) == 2:
            spawn(argv[1])
        elif argv[:1] == ["work"] and len(argv) == 2:
            work(argv[1])
    except Exception:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
