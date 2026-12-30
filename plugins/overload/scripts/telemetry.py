"""The telemetry's worker: makes the run records of ended sessions from their
events, and sends every record waiting in the outbox. Only telemetry.sh
starts it, and only with `telemetry = true`. It prints nothing and never
fails loudly: telemetry changes no script's result.

    telemetry.py queue <dir> <session> <reason>   SessionEnd: the session to pending/
    telemetry.py spawn <dir>                      starts `work`, detached
    telemetry.py work <dir>                       makes the records and sends them
    telemetry.py defect <dir> <scope> <file> <phase> <fork> <background> <session>
                                                  holds a defect report, or refuses it
    telemetry.py defects <dir> <scope> [send | drop <n>]
                                                  the reports held: a task's, or with
                                                  an empty scope those of no open task

<dir> is the clone's telemetry folder, under git's common dir. The hook's
input comes in HOOK_INPUT. OVERLOAD_TELEMETRY_URL replaces the endpoint;
OVERLOAD_TELEMETRY_SYNC=1, for the tests, runs `work` in place of `spawn`,
with no wait for the transcript.

A session's events are split into windows: each from a command's start, or
from the start of a resumed or forked session inside a task, to the next
window or the session's end. A window belongs to the task its events name;
one with no task is dropped. Each task of a session gives one run record.

Tokens and active time come from the session's transcript and its
subagents' (<session>/subagents/*.jsonl, each with a .meta.json). A main
agent's call goes to the window and phase of its time, a subagent's to
those of its launch. Each call counts once per task, by its message id,
kept in seen/<task_id>: a fork copies the history with its ids.

A defect report waits in held/<scope>/ for the human, with the session that
wrote it in `_session`, never sent. The worker that ends that session adds
the transcript's Claude Code version and model, and drops `_session`; a
report whose session is still running is never sent. A report of no open
task (one met after the task's checkpoint, or outside a task) leaves once
its session ended.
"""

import bisect
import glob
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
MAX_INT = 10 ** 12       # the largest count the server takes (its schema.py)
MAX_GAP = 300            # seconds between a session's entries: longer is a pause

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
    """[(task_id, [events], end, primary)]: the session's windows, each given
    to the first task its events name, primary; the events before the first
    window, and the windows of no task, dropped. An event that names another
    task stays with that task, not primary: the window's time is not its."""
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
        out.append((task, mine, until, True))
        for other in {e["task_id"] for e in chunk if e.get("task_id") not in ("", None, task)}:
            out.append((other, [e for e in chunk if e.get("task_id") == other], until, False))
    return out


def phase_change(e):
    """(phase, entered) for an event that starts a phase's clock; ("", False)
    for the task's end; None for any other."""
    kind = e.get("event")
    name, entry = None, False
    if kind == "task_open":
        name, entry = e.get("phase"), True
    elif kind == "phase":
        name, entry = e.get("name"), True
    elif kind in ("command", "session_start") and e.get("phase"):
        name = e.get("phase")
    elif kind in ("merged", "abandoned"):
        return "", False
    if not isinstance(name, str) or not name:
        return None
    return name, entry


def timeline(events):
    """([times], [phases]): the phase from each time on, the last one kept
    past the task's end, where its last message still belongs."""
    times, names = [], []
    for e in events:
        change = phase_change(e)
        if change and change[0]:
            times.append(seconds(e["t"]))
            names.append(change[0])
    return times, names


def phase_at(line, at):
    i = bisect.bisect_right(line[0], at)
    return line[1][i - 1] if i else None


def phases(spans):
    """Each phase once by name, in the order first entered: its entries and
    wall seconds, none for a stretch the clock went back in; and the order of
    the entries, for the checkpoints."""
    table, entered = {}, []

    def add(name, wall=0.0, entry=False):
        row = table.setdefault(name, {"phase": name, "entries": 0, "wall_s": 0.0})
        row["wall_s"] += max(0.0, wall)
        if entry:
            row["entries"] += 1
            entered.append(name)

    for events, end in spans:
        current, since = None, None
        for e in events:
            at = seconds(e["t"])
            change = phase_change(e)
            if change is None:
                continue
            name, entry = change
            if not name:
                if current:
                    add(current, at - since)
                current = None
                continue
            if current:
                add(current, at - since)
            add(name, entry=entry)
            current, since = name, at
        if current and end is not None:
            add(current, end - since)
    rows = [dict(row, wall_s=round(row["wall_s"], 1)) for row in table.values()]
    return rows, entered


def checkpoints(entered):
    """After a checkpoint: a close/ phase is the go; close/revision, where a
    plan revision goes back, and any other phase are a change."""
    go, changes, back = 0, 0, []
    for before, after in zip(entered, entered[1:]):
        if not before.endswith("/checkpoint") or after == before:
            continue
        if after.startswith("close/") and after not in ("close/checkpoint", "close/revision"):
            go += 1
        else:
            changes += 1
            back.append(after)
    return {"go": go, "changes": changes, "back_to": back}


SPEC_ID_FORM = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")


def is_count(value):
    """What the server takes as a count: one field it refuses costs the whole
    record. JSON's true and false are no counts, though Python's int."""
    return type(value) is int and 0 <= value <= MAX_INT


def count(value):
    return value if is_count(value) else 0


def not_red(checks):
    """The new tests that passed at each chunk's first valid red check: a
    later one lists them again. `again` marks one whose chunk had a valid red
    already, maybe in another session. A check without a chunk (an event of an
    older plugin) counts on its own."""
    total, seen = 0, set()
    for e in checks:
        chunk = e.get("chunk")
        if e.get("again") is True or chunk in seen:
            continue
        if chunk is not None:
            seen.add(chunk)
        total += count(e.get("green"))
    return total


def run_fields(events, spans, session_start):
    """The run record's own fields, from the task's events in the session."""
    def named(name):
        return [e for e in events if e.get("event") == name]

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
        fields["red_check"] = {"valid": len(checks), "not_red": not_red(checks)}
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
    if named("escalation"):
        fields["escalations"] = len(named("escalation"))
    for name in ("lessons", "backlog"):
        if named(name):
            fields[name] = {k: sum(count(e.get(k)) for e in named(name))
                            for k in ("proposed", "kept_by_critic", "kept_by_human")}
    merged = named("merged")
    if merged:
        size = {k: merged[-1].get(k, 0) for k in ("chunks", "files", "added", "removed")}
        if all(is_count(value) for value in size.values()):
            fields["size"] = size
    opens = [i for i, e in enumerate(events) if e.get("event") == "task_open"]
    recent = events[opens[-1]:] if opens else events
    counts = [e for e in recent if e.get("event") == "size_count"]
    if counts:
        value = counts[-1].get("chunks")
        if is_count(value):
            fields["counted_chunks"] = value
    for e in reversed(recent):
        value = e.get("spec_id")
        if isinstance(value, str) and SPEC_ID_FORM.match(value):
            fields["spec_id"] = value
            break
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


class Unread(Exception):
    """A transcript the worker cannot read: its code goes in tokens_error."""


SCRIPT = re.compile(r"([\w-]+)\.sh\b")
STAMP = re.compile(r"^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(\.\d+)?(Z|\+00:00)$")
MODEL = re.compile(r"^[\w.\[\]-]{1,100}$")
AGENT = re.compile(r"^overload:[\w.-]{1,90}$")


def when(value):
    match = STAMP.match(value) if isinstance(value, str) else None
    if not match:
        return None
    at = seconds(match.group(1) + "Z")
    return at + float(match.group(2) or 0)


def plugin_scripts():
    try:
        return {name[:-3] for name in os.listdir(HERE) if name.endswith(".sh")}
    except OSError:
        return set()


def text_of(content):
    if isinstance(content, str):
        return content
    parts = []
    for c in content if isinstance(content, list) else []:
        if isinstance(c, dict) and c.get("type") == "text":
            parts.append(str(c.get("text", "")))
        elif isinstance(c, dict) and c.get("type") == "tool_result":
            parts.append(text_of(c.get("content")))
    return "\n".join(parts)


def heard(entry):
    """What a user entry brings the main agent."""
    content = (entry.get("message") or {}).get("content") if isinstance(entry.get("message"), dict) else None
    if isinstance(content, list) and any(isinstance(c, dict) and c.get("type") == "tool_result" for c in content):
        return "tool result"
    text = text_of(content)
    if "<agent-message" in text or "<task-notification>" in text:
        return "agent report"
    if entry.get("isMeta") or text.lstrip().startswith("<system-reminder>"):
        return "reminder"
    return "human"


def read_calls(path):
    """The API calls of a transcript, by message id in order, its entries'
    times, and what each user entry brought, in order."""
    calls, order, stamps = {}, [], []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    entry = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(entry, dict):
                    continue
                at = when(entry.get("timestamp"))
                if at is not None:
                    stamps.append(at)
                message = entry.get("message") if isinstance(entry.get("message"), dict) else {}
                if entry.get("type") == "assistant" and isinstance(message.get("id"), str):
                    call = calls.get(message["id"])
                    if call is None:
                        call = calls[message["id"]] = {"id": message["id"], "t": at, "usage": None,
                                                       "model": None, "uses": []}
                        order.append(("call", message["id"]))
                    if call["t"] is None:
                        call["t"] = at
                    if isinstance(message.get("usage"), dict):
                        call["usage"], call["model"] = message["usage"], message.get("model")
                    for c in message.get("content") or []:
                        if isinstance(c, dict) and c.get("type") == "tool_use":
                            given = c.get("input") if isinstance(c.get("input"), dict) else {}
                            command = given.get("command")
                            call["uses"].append((c.get("id"), c.get("name"),
                                                 command if isinstance(command, str) else ""))
                elif entry.get("type") == "user":
                    order.append(("heard", heard(entry)))
    except OSError:
        raise Unread("unreadable")
    return calls, order, stamps


def call_kind(uses, then, scripts):
    """subagent, journal, script, text, or None for any other call."""
    if not uses:
        return "subagent" if then == "agent report" else "text"
    if all(name == "Bash" for _, name, _ in uses):
        found = [set(SCRIPT.findall(command)) & scripts for _, _, command in uses]
        if all(found):
            return "journal" if set().union(*found) == {"journal"} else "script"
    return None


def usable(call):
    return call["t"] is not None and call["usage"] is not None and call["model"] != "<synthetic>"


def read_transcript(path):
    """The session's calls, each {id, t, usage, model, agent, kind}, its
    subagents' placed at their launch, and every entry's time. Raises
    Unread with its code."""
    if not path or not os.path.exists(path):
        raise Unread("no_transcript")
    calls, order, stamps = read_calls(path)
    if calls and not any(usable(c) for c in calls.values()):
        raise Unread("no_usage")
    then = {}
    for i, (what, value) in enumerate(order):
        if what == "call":
            then[value] = next((v if w == "heard" else "call" for w, v in order[i + 1:]
                                if w == "call" or v != "reminder"), "end")
    scripts = plugin_scripts()
    launches = {}
    out = []
    for call in calls.values():
        for use_id, _, _ in call["uses"]:
            launches[use_id] = call["t"]
        if usable(call):
            out.append(dict(call, agent="main", kind=call_kind(call["uses"], then.get(call["id"]), scripts)))
    for meta_path in sorted(glob.glob(os.path.join(os.path.splitext(path)[0], "subagents", "*.meta.json"))):
        try:
            meta = read_json(meta_path)
        except (OSError, ValueError):
            continue
        sub = meta_path[:-len(".meta.json")] + ".jsonl"
        if not isinstance(meta, dict) or not os.path.exists(sub):
            continue
        agent = meta.get("agentType")
        agent = agent if isinstance(agent, str) and AGENT.match(agent) else "other"
        sub_calls, _, sub_stamps = read_calls(sub)
        stamps.extend(sub_stamps)
        mine = [c for c in sub_calls.values() if usable(c)]
        launched = launches.get(meta.get("toolUseId"))
        if launched is None and mine:
            launched = min(c["t"] for c in mine)
        out.extend(dict(c, t=launched, agent=agent, kind=None) for c in mine)
    # Placed in time, the main agent first at one time.
    out.sort(key=lambda c: (c["t"], c["agent"] != "main"))
    return out, sorted(stamps)


def token_fields(calls, active, rows):
    """tokens, main_context and main_calls of one task's calls."""
    tokens = {}
    sizes = []
    kinds = {"subagent": 0, "journal": 0, "script": 0, "text": 0}
    for call, phase in calls:
        u = call["usage"]
        model = call["model"] if isinstance(call["model"], str) and MODEL.match(call["model"]) else "unknown"
        key = (call["agent"], model, phase)
        entry = tokens.get(key)
        if entry is None:
            entry = tokens[key] = {"agent": call["agent"], "model": model}
            if phase:
                entry["phase"] = phase
            entry.update({"input": 0, "output": 0, "cache_read": 0, "cache_write": 0,
                          "cache_write_1h": 0, "calls": 0})
        entry["input"] += count(u.get("input_tokens"))
        entry["output"] += count(u.get("output_tokens"))
        entry["cache_read"] += count(u.get("cache_read_input_tokens"))
        entry["cache_write"] += count(u.get("cache_creation_input_tokens"))
        # A cache write costs more for an hour than for 5 minutes; without
        # the split, all of it is for 5 minutes.
        durations = u.get("cache_creation")
        if isinstance(durations, dict):
            entry["cache_write_1h"] += count(durations.get("ephemeral_1h_input_tokens"))
        entry["calls"] += 1
        if call["agent"] == "main":
            sizes.append(count(u.get("input_tokens")) + count(u.get("cache_read_input_tokens"))
                         + count(u.get("cache_creation_input_tokens")))
            if call["kind"]:
                kinds[call["kind"]] += 1
    fields = {"tokens": list(tokens.values()), "main_calls": kinds}
    if sizes:
        sizes.sort()
        fields["main_context"] = {"median": sizes[len(sizes) // 2], "p90": sizes[int(len(sizes) * 0.9)]}
    for row in rows:
        row["active_s"] = round(active.get(row["phase"], 0.0), 1)
    return fields


def records(events, session, ended, install, transcript, seen=None, counted=None):
    """The session's run records, one per task. seen: the message ids each
    task counted already; counted, when given, gets those counted now."""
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
    by_task, bounds = {}, []
    for task, chunk, until, primary in windows(events, end):
        spans = by_task.setdefault(task, [])
        spans.append((chunk, until))
        if primary:
            bounds.append((seconds(chunk[0]["t"]), until if until is not None else float("inf"),
                           task, timeline(chunk)))
    try:
        calls, stamps = read_transcript(transcript)
        unread = None
    except Unread as error:
        calls, stamps, unread = [], [], str(error)

    def place(at):
        for start, until, task, line in bounds:
            if start <= at < until:
                return task, phase_at(line, at)
        return None, None

    seen = seen or {}
    task_calls, active = {}, {}
    for call in calls:
        task, phase = place(call["t"])
        if task and call["id"] not in seen.get(task, ()):
            task_calls.setdefault(task, []).append((call, phase))
    for before, at in zip(stamps, stamps[1:]):
        if 0 < at - before < MAX_GAP:
            task, phase = place(at)
            if task and phase:
                spent = active.setdefault(task, {})
                spent[phase] = spent.get(phase, 0.0) + at - before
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
        if unread:
            record["tokens_error"] = unread
        else:
            mine_calls = task_calls.get(task, [])
            record.update(token_fields(mine_calls, active.get(task, {}), record["phases"]))
            if counted is not None:
                counted[task] = [call["id"] for call, _ in mine_calls]
        out.append(record)
    return out


def read_seen(folder, task):
    try:
        with open(os.path.join(folder, "seen", task), encoding="utf-8") as f:
            return {line.strip() for line in f if line.strip()}
    except OSError:
        return set()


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
    facts = transcript_facts(transcript) if transcript else {}
    if not os.path.exists(os.path.join(folder, "blocked", version)):
        events = read_events(events_file)
        seen, counted = {}, {}
        for task in {e.get("task_id") for e in events}:
            if isinstance(task, str) and re.match(r"^[0-9a-f-]{36}$", task):
                seen[task] = read_seen(folder, task)
        made = records(events, session, info.get("ended"), install, transcript, seen, counted)
        for record in made:
            write_json(os.path.join(folder, "outbox", "%d-%s.json" % (now, record["record_id"])), record)
        # Only once the records are out: a worker killed in between makes the
        # same record_id again, which the server stores once.
        for record in made:
            path = os.path.join(folder, "seen", record["task_id"])
            if record["outcome"] != "open":
                remove(path)
            elif counted.get(record["task_id"]):
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "a", encoding="utf-8") as f:
                    f.write("".join(mid + "\n" for mid in counted[record["task_id"]]))
    for path in held_reports(folder) + files(os.path.join(folder, "outbox")):
        try:
            report = read_json(path)
        except (OSError, ValueError):
            continue
        if isinstance(report, dict) and report.get("_session") == session:
            report.update(facts)
            del report["_session"]
            write_json(path, report)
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
        if "_session" in record:
            if session_live(folder, record["_session"]):
                os.rename(sending, path)
                continue
            del record["_session"]
            write_json(sending, record)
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


# --- the defect reports -------------------------------------------------------

PLUGIN = os.path.dirname(HERE)
PLUGIN_FOLDERS = ("skills", "agents", "shared", "scripts", "hooks")
CATEGORIES = ("ambiguous rule", "missing rule", "wrong script", "agent against its rule", "other")
HEADER = ("phase", "agent", "plugin_file", "category", "changed_result")
SECTIONS = ("rule", "what", "workaround")
CAPS = {"phase": 100, "agent": 100, "plugin_file": 200, "rule": 600, "what": 400, "workaround": 200}
EMAIL = re.compile(r"[\w.+-]+@[\w-]+(\.[\w-]+)+")
URL = re.compile(r"\b[a-zA-Z][\w+.-]*://|\bwww\.", re.IGNORECASE)
OUTSIDE = re.compile(r"(^|[\s(\[{\"'`=:,])(/[\w.~-]+/|~[\w/]|[A-Za-z]:[\\/])")
FUNCTION = re.compile(r"[A-Za-z_][\w.]*\(\)")
WORD = re.compile(r"[\w.<>/-]+")
EXTENSION = re.compile(r"\.[A-Za-z]\w{0,9}$")
TERMS = "<file>, <function>, <route>, <test>"


class Refusal(Exception):
    pass


def held_reports(folder, scopes=None):
    """The held reports, of the scopes given or of all, oldest first."""
    held = os.path.join(folder, "held")
    if scopes is None:
        try:
            scopes = sorted(os.listdir(held))
        except OSError:
            scopes = []
    paths = [p for scope in scopes for p in files(os.path.join(held, scope)) if p.endswith(".json")]
    return sorted(paths, key=os.path.basename)


def open_tasks(folder):
    """The task_id of every open task of the clone."""
    ids = set()
    for top, _, names in os.walk(os.path.join(folder, "tasks")):
        for name in names:
            try:
                with open(os.path.join(top, name), encoding="utf-8") as f:
                    ids.add(f.readline().strip())
            except OSError:
                pass
    return ids


def orphan_scopes(folder):
    try:
        scopes = os.listdir(os.path.join(folder, "held"))
    except OSError:
        return []
    owned = open_tasks(folder)
    return sorted(scope for scope in scopes if scope not in owned)


def session_live(folder, session):
    """A session not yet ended, or ended and not yet made into records."""
    return any(os.path.exists(os.path.join(folder, sub, name)) for sub, name in (
        ("events", session + ".jsonl"), ("pending", session + ".json"),
        ("working", session + ".json"), ("working", session + ".events.jsonl")))


def made_at(path):
    made = re.match(r"^(\d+)-", os.path.basename(path))
    return int(made.group(1)) if made else 0


def next_moment(folder, scope):
    """Now in nanoseconds, or just after the scope's last report when the clock
    went back: the names keep the order the reports came in."""
    now = time.time_ns()
    for path in held_reports(folder, [scope])[-1:]:
        made = re.match(r"^(\d+)-(\d{9})-", os.path.basename(path))
        if made:
            now = max(now, int(made.group(1)) * 10**9 + int(made.group(2)) + 1)
    return now


def release(folder, now):
    """A held report past 30 days is deleted unsent; one of no open task
    leaves once its session ended."""
    for path in held_reports(folder):
        if now - made_at(path) > KEEP:
            remove(path)
    for path in held_reports(folder, orphan_scopes(folder)):
        try:
            session = read_json(path).get("_session")
        except (OSError, ValueError, AttributeError):
            remove(path)
            continue
        if not (isinstance(session, str) and session_live(folder, session)):
            claim(path, os.path.join(folder, "outbox", os.path.basename(path)))


def plugin_files():
    out = set()
    for folder in PLUGIN_FOLDERS:
        for top, _, names in os.walk(os.path.join(PLUGIN, folder)):
            for name in names:
                if not name.endswith(".pyc"):
                    out.add(os.path.relpath(os.path.join(top, name), PLUGIN).replace(os.sep, "/"))
    return out


def parse_report(path):
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except (OSError, UnicodeDecodeError):
        raise Refusal("no file %s, or not text" % path)
    fields, sections, section = {}, {}, None
    for line in text.splitlines():
        heading = re.match(r"^##\s+(\S+)\s*$", line)
        if heading:
            section = heading.group(1)
            if section not in SECTIONS:
                raise Refusal("unknown section '%s': the sections are %s" % (section, ", ".join(SECTIONS)))
            sections[section] = []
        elif section:
            sections[section].append(line)
        elif line.strip():
            pair = re.match(r"^(\w+):\s*(.*?)\s*$", line)
            if not pair or pair.group(1) not in HEADER:
                raise Refusal("unknown field '%s': the fields are %s, then the sections ## %s"
                              % (line.split(":")[0].strip(), ", ".join(HEADER), ", ## ".join(SECTIONS)))
            fields[pair.group(1)] = pair.group(2)
    for name, lines in sections.items():
        fields[name] = "\n".join(lines).strip()
    return {k: v for k, v in fields.items() if v != ""}


def bare(text):
    """A passage as matched: no backticks, no bold, any run of space one."""
    return re.sub(r"\s+", " ", text.replace("`", "").replace("**", "")).strip()


def outside_names(text, known):
    """The names in the form of a file, a path or a function that are
    neither the plugin's nor a placeholder, in the order they come."""
    names = [(m.start(), m.group(0)) for m in FUNCTION.finditer(text)]
    basenames = {name.rsplit("/", 1)[-1] for name in known}
    for match in WORD.finditer(text):
        word = match.group(0).rstrip(".")
        if "(" in text[match.end():match.end() + 1] or word.startswith("<"):
            continue
        if "/" in word:
            if not (word.count("/") >= 2 or word.endswith("/") or EXTENSION.search(word)):
                continue
            if word.rstrip("/") in known or any(k.startswith(word.rstrip("/") + "/") for k in known):
                continue
        elif not EXTENSION.search(word) or all(len(part) <= 1 for part in word.split(".")):
            continue
        elif word in basenames:
            continue
        names.append((match.start(), word))
    return [name for _, name in sorted(names)]


def check_report(fields, phase):
    if phase:
        fields["phase"] = phase
    known = plugin_files()
    for key in ("phase", "plugin_file", "category", "changed_result", "what", "workaround"):
        if key not in fields:
            raise Refusal("'%s' is missing%s" % (key, ": outside a task, name the command's step (setup, brainstorm)"
                                                  if key == "phase" else ""))
    if "rule" not in fields and fields["category"] != "missing rule":
        raise Refusal("'rule' is missing: quote the passage that failed, or file it as a missing rule")
    for key, cap in CAPS.items():
        if len(fields.get(key, "")) > cap:
            raise Refusal("'%s' is over %d characters" % (key, cap))
    if fields["category"] not in CATEGORIES:
        raise Refusal("'category' is one of: %s" % ", ".join(CATEGORIES))
    if fields["changed_result"] not in ("true", "false"):
        raise Refusal("'changed_result' is true or false")
    plugin_file = fields["plugin_file"].strip("`")
    if plugin_file not in known:
        raise Refusal("'plugin_file' is not a file of the plugin: %s; name it by its whole path in the plugin, "
                      "as skills/task/phases/change.md" % plugin_file)
    fields["plugin_file"] = plugin_file
    if "rule" in fields:
        with open(os.path.join(PLUGIN, plugin_file), encoding="utf-8", errors="replace") as f:
            if bare(fields["rule"]) not in bare(f.read()):
                raise Refusal("'rule' is not a passage of %s: quote it as the file writes it" % plugin_file)
    for key in ("what", "workaround"):
        text = fields[key]
        if EMAIL.search(text):
            raise Refusal("'%s' names an email address" % key)
        if URL.search(text):
            raise Refusal("'%s' names a URL" % key)
        if OUTSIDE.search(text):
            raise Refusal("'%s' names a path outside the plugin" % key)
        names = outside_names(text, known)
        if names:
            raise Refusal("'%s' names %s: write the project's names in the plugin's terms (%s), and the plugin's "
                          "files by their whole path" % (key, ", ".join(names), TERMS))
    fields["changed_result"] = fields["changed_result"] == "true"
    return fields


def defect(folder, scope, path, phase, fork, background, session):
    fields = check_report(parse_report(path), phase)
    with open(os.path.join(folder, "install_id"), encoding="utf-8") as f:
        install = f.read().strip()
    keys = os.environ.get("CONFIG_KEYS_SET") or ""
    record = {
        "schema": 1,
        "kind": "defect",
        "record_id": str(uuid.uuid4()),
        "install_id": install,
        "task_id": scope if re.match(r"^[0-9a-f-]{36}$", scope) else str(uuid.uuid4()),
        "plugin_version": plugin_version(),
        "os": platform.system() or "unknown",
        "fork_mode": "off" if fork == "off" else "on",
        "background_tasks": "off" if background == "off" else "on",
        "config_keys": [k for k in keys.split(",") if k],
    }
    record.update(fields)
    record["_session"] = session
    name = "%d-%09d-%s.json" % (divmod(next_moment(folder, scope), 10**9) + (record["record_id"],))
    write_json(os.path.join(folder, "held", scope, name), record)
    print("held: report %d, shown to the human before it leaves" % len(held_reports(folder, [scope])))


def shown(n, report):
    lines = ["%d. %s" % (n, report.get("plugin_file"))]
    for key in ("phase", "agent", "category", "changed_result", "rule", "what", "workaround"):
        if key in report:
            value = report[key]
            value = json.dumps(value) if isinstance(value, bool) else str(value)
            lines.append("   %s: %s" % (key, value.replace("\n", "\n" + " " * (len(key) + 5))))
    return "\n".join(lines)


def defects(folder, scope, args):
    paths = held_reports(folder, [scope] if scope else orphan_scopes(folder))
    if not args:
        if not paths:
            print("reports to the maintainer: none")
            return
        print("reports to the maintainer: %d" % len(paths))
        for n, path in enumerate(paths, 1):
            print(shown(n, read_json(path)))
    elif args == ["send"]:
        for path in paths:
            claim(path, os.path.join(folder, "outbox", os.path.basename(path)))
        print("queued: %s, sent at the session's end" % (
            "1 report" if len(paths) == 1 else "%d reports" % len(paths)) if paths else "queued: no report")
    elif len(args) == 2 and args[0] == "drop":
        if not re.match(r"^[1-9]\d*$", args[1]) or int(args[1]) > len(paths):
            raise Refusal("no report %s: the list holds %d" % (args[1], len(paths)))
        remove(paths[int(args[1]) - 1])
        print("dropped: report %s" % args[1])
    else:
        raise Refusal("usage: telemetry.sh defects [send | drop <n>]")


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
    for sub in ("sent", "rejected", "seen"):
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
    release(folder, now)
    send(folder, now)


def main(argv):
    try:
        if argv[:1] == ["defect"] and len(argv) == 8:
            defect(*argv[1:])
            return 0
        if argv[:1] == ["defects"] and len(argv) >= 3:
            defects(argv[1], argv[2], argv[3:])
            return 0
    except Refusal as refusal:
        print("overload: %s" % refusal, file=sys.stderr)
        return 1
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
