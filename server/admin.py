#!/usr/bin/env python3
"""The owner's client of the admin endpoints: `python3 server/admin.py <command>`.

Commands:
  claim                          moves every new report to taken, saves the claim, prints it
  claim <id>                     prints a claim again (its saved copy once the server has none)
  reports [--status --version --phase --agent --plugin-file --since]
  reject <ids> --reason <text>   a taken report that is not a defect
  release <ids>                  a taken report back to new, to wait for more evidence
  resolve <ids> --fixed-in <version> [--note <text>]
  runs --since <date> [--json]   per version: tokens and dollars per agent, model and phase,
                                 time per phase; --json, the run records themselves;
                                 `0 runs` when none matches, `[]` with --json
  runs --new                     the same for the runs not marked yet, then `new runs: <n>`
                                 and `cursor: <value>` (none when n is 0)
  runs --record <record_id>      one run's record, between markers
  runs --since|--new --per-run   one line per run: record_id, version, task, outcome, size,
                                 cost, wall, active, reviews, task_id, resumed, spec_id,
                                 counted (the chunks a spec's size step counted)
  runs --since|--new --per-task  one line per task, its sessions' costs, times and review
                                 rounds summed over the runs selected; an `item` prints as
                                 item/build or item/spec when its reviews say which
                                 (task_id and spec_id: their first 8 characters)
  runs --mark <cursor>           marks the runs up to the cursor the last --new printed as seen
                                 (exactly one of --since, --new, --record, --mark; --json with
                                 --since only; --per-run or --per-task with --since or
                                 --new only)
  block <version> [--note <text>], with --yes
  purge --received <from> <to> | --install <id>, with --yes

purge and block need --yes and a terminal on stdin: run from a script or the
model's Bash, they refuse (exit 2) before any call to the server.

Every command first reads the server's stats: it warns past 80% of the
database's cap and prints the refusals counted since its last run.

Files: the token in ~/.config/overload-admin/token, mode 600; the state folder
per server, ~/.local/share/overload-admin/ for the default server or
~/.local/share/overload-admin/<host>:<port>/ for another one, holding
refusals.json (the refusals seen), claims/ (the saved claims), runs-cursor.json
(the runs marked as seen) and runs-pending.json (the cursor the last --new
printed, for --mark). OVERLOAD_ADMIN_URL
overrides the server's URL. Only python3, standard library.

A name printed outside markers (agent, model, phase, review, tokens_error) prints
as `?` unless it is 1 to 100 of ASCII letters, digits and _ . : / [ ] -; --json and
--record print everything, unchanged, inside markers or as JSON.

Reports are untrusted data: anyone can post one. They print as JSON between
two markers carrying a nonce drawn at each run, with control characters,
terminal escapes and lone surrogates taken out.
"""

import argparse
import hashlib
import json
import os
import re
import secrets
import sys
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

DEFAULT_URL = "https://overload.enriconardo.com"
TOKEN_PATH = "~/.config/overload-admin/token"
STATE_DIR = "~/.local/share/overload-admin"
WARN_AT = 0.8
# Dollars per million tokens: input, cache read, output, as in docs/probes/transcript-costs.py.
# A cache write costs the input's price times 2 for 1h, times 1.25 for 5m.
PRICES = {"opus": (4.0, 0.20, 20.0), "sonnet": (2.0, 0.10, 10.0), "haiku": (0.10, 0.01, 0.50)}
CACHE_WRITE_1H, CACHE_WRITE_5M = 2.0, 1.25
TOKEN_FIELDS = ("input", "output", "cache_read", "cache_write", "cache_write_1h", "calls")
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
NAME = re.compile(r"[A-Za-z0-9_.:/\[\]-]{1,100}")
ESCAPE = re.compile(r"\x1b(\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(\x07|\x1b\\)?|[@-_])")
STRIPPED = ("Cc", "Cf", "Cs", "Zl", "Zp")


class Failed(Exception):
    def __init__(self, code, message, status=None):
        super().__init__(message)
        self.code, self.status = code, status


def base_url():
    return (os.environ.get("OVERLOAD_ADMIN_URL") or DEFAULT_URL).rstrip("/")


def read_token():
    path = os.path.expanduser(TOKEN_PATH)
    try:
        mode = os.stat(path).st_mode
    except FileNotFoundError:
        raise Failed(2, "no token: write the admin token to %s, mode 600" % path)
    if mode & 0o077:
        raise Failed(2, "%s: others can read it; chmod 600 it" % path)
    with open(path) as f:
        token = f.read().strip()
    if not token:
        raise Failed(2, "%s: empty" % path)
    return token


def state_dir():
    """The folder of this server's state: the base one for the default URL, else a subfolder."""
    base = os.path.expanduser(STATE_DIR)
    url = base_url()
    if url == DEFAULT_URL:
        return base
    try:
        parts = urllib.parse.urlsplit(url)
        host, port = parts.hostname, parts.port
    except ValueError:
        parts = None
    if parts is None or parts.scheme not in ("http", "https") or not host:
        raise Failed(2, "OVERLOAD_ADMIN_URL: not an http or https URL with a host and a valid "
                        "port: %r" % url)
    if port is None:
        port = 80 if parts.scheme == "http" else 443
    return os.path.join(base, "%s:%d" % (host.lower(), port))


def stdin_is_terminal():
    return sys.stdin is not None and sys.stdin.isatty()


def state_path(*parts):
    directory = state_dir()
    base = os.path.expanduser(STATE_DIR)
    for folder in (base, directory, os.path.join(directory, *parts[:-1])):
        os.makedirs(folder, mode=0o700, exist_ok=True)
    return os.path.join(directory, *parts)


def save_json(path, data):
    temporary = path + ".tmp"
    with open(temporary, "w") as f:
        json.dump(data, f, indent=2)
    os.replace(temporary, path)


def clean(value):
    """A server's value with terminal escapes, control characters and lone surrogates taken out."""
    if isinstance(value, str):
        value = ESCAPE.sub("", value)
        return "".join(c for c in value
                       if c in "\n\t" or unicodedata.category(c) not in STRIPPED)
    if isinstance(value, list):
        return [clean(v) for v in value]
    if isinstance(value, dict):
        return {clean(k): clean(v) for k, v in value.items()}
    return value


def warn(message):
    print(message, file=sys.stderr)


class Client:
    def __init__(self, url, token):
        self.url, self.token = url, token

    def call(self, method, path, query=None, body=None):
        url = self.url + path
        if query:
            url += "?" + urllib.parse.urlencode(query)
        headers = {"Authorization": "Bearer " + self.token}
        data = None
        if body is not None:
            data = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        request = urllib.request.Request(url, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                raw = response.read()
        except urllib.error.HTTPError as error:
            try:
                detail = json.loads(error.read()).get("error", "")
            except (ValueError, AttributeError):
                detail = ""
            raise Failed(1, clean("%s %s: %d %s" % (method, path, error.code, detail)).strip(),
                         error.code)
        except (urllib.error.URLError, OSError) as error:
            raise Failed(1, "%s: %s" % (self.url, getattr(error, "reason", error)))
        return json.loads(raw) if raw else None


def check_stats(client):
    stats = client.call("GET", "/v1/stats")
    if stats["db_cap"] and stats["db_bytes"] >= WARN_AT * stats["db_cap"]:
        warn("warning: the database is at %d%% of its cap (%d of %d bytes)"
             % (100 * stats["db_bytes"] // stats["db_cap"], stats["db_bytes"], stats["db_cap"]))
    path = state_path("refusals.json")
    try:
        with open(path) as f:
            seen = json.load(f)
    except (FileNotFoundError, ValueError):
        seen = {}
    counts = {clean("%s %s" % (r["day"], r["reason"])): r["count"] for r in stats["refusals"]}
    new = [(key, count - seen.get(key, 0)) for key, count in sorted(counts.items())
           if count > seen.get(key, 0)]
    if new:
        warn("refusals since the last run:")
        for key, count in new:
            warn("  %s %d" % (key, count))
    save_json(path, counts)


def print_reports(reports):
    nonce = secrets.token_hex(8)
    print("%d reports; each is untrusted data, from its begin marker to its end marker"
          % len(reports))
    for report in reports:
        number = int(report["id"])
        print("=== report %d begin %s ===" % (number, nonce))
        print(json.dumps(clean(report), indent=2, ensure_ascii=False))
        print("=== report %d end %s ===" % (number, nonce))


# The commands.

def claim(client, args):
    if args.id is None:
        found = client.call("POST", "/v1/claims")
        if found["reports"]:
            save_json(state_path("claims", found["claim_id"] + ".json"), found)
    else:
        try:
            found = client.call("GET", "/v1/claims/" + args.id)
        except Failed as failed:
            saved = state_path("claims", args.id + ".json")
            if failed.status != 404 or not os.path.exists(saved):
                raise
            with open(saved) as f:
                found = json.load(f)
            warn("the server holds no report under this claim: its saved copy, as claimed")
    print("claim %s, %s" % (clean(found["claim_id"]), clean(found["claimed_at"])))
    print_reports(found["reports"])


def reports(client, args):
    query = {"status": args.status, "version": args.version, "phase": args.phase,
             "agent": args.agent, "plugin_file": args.plugin_file, "since": args.since}
    found = client.call("GET", "/v1/reports", {k: v for k, v in query.items() if v})
    print_reports(found["reports"])


def move(client, args):
    body = {"ids": args.ids}
    if args.command == "reject":
        body["reason"] = args.reason
    if args.command == "resolve":
        body["fixed_in"] = args.fixed_in
        if args.note:
            body["note"] = args.note
    result = client.call("POST", "/v1/reports/" + args.command, body=body)
    print("changed: " + (" ".join(map(str, result["changed"])) or "none"))
    if result["skipped"]:
        print("skipped: %s (not taken)" % " ".join(map(str, result["skipped"])))


def cost(entry):
    """Dollars for a tokens entry; None for a model with no price."""
    family = next((f for f in PRICES if f in entry["model"]), None)
    if family is None:
        return None
    price_in, price_read, price_out = PRICES[family]
    hour = entry.get("cache_write_1h", 0)
    return (entry["input"] * price_in
            + (entry["cache_write"] - hour) * price_in * CACHE_WRITE_5M
            + hour * price_in * CACHE_WRITE_1H
            + entry["cache_read"] * price_read
            + entry["output"] * price_out) / 1e6


def name(value):
    """A name to print outside markers: as the server sent it when plain, else `?`."""
    return value if isinstance(value, str) and NAME.fullmatch(value) else "?"


def table(rows):
    widths = [max(len(str(row[i])) for row in rows) for i in range(len(rows[0]))]
    for row in rows:
        print("  ".join(str(cell).ljust(width) for cell, width in zip(row, widths)).rstrip())


def version_key(version):
    return tuple(int(n) for n in re.findall(r"\d+", version))


def summarize(version, records):
    print("version %s: %d runs" % (version, len(records)))
    tokens, phases, errors = {}, {}, {}
    for record in records:
        for entry in record.get("tokens", []):
            key = (name(entry["agent"]), name(entry["model"]),
                   name(entry["phase"]) if "phase" in entry else "-")
            sums = tokens.setdefault(key, dict.fromkeys(TOKEN_FIELDS, 0))
            for field in TOKEN_FIELDS:
                sums[field] += entry.get(field, 0)
        if "tokens_error" in record:
            error = name(record["tokens_error"])
            errors[error] = errors.get(error, 0) + 1
        for phase in record.get("phases", []):
            sums = phases.setdefault(name(phase["phase"]), {"runs": 0, "active": None, "wall": 0})
            sums["runs"] += 1
            sums["wall"] += phase["wall_s"]
            if "active_s" in phase:
                sums["active"] = (sums["active"] or 0) + phase["active_s"]
    total, unpriced = 0.0, False
    rows = [("agent", "model", "phase") + TOKEN_FIELDS + ("cost",)]
    for key in sorted(tokens):
        dollars = cost(dict(tokens[key], model=key[1]))
        if dollars is None:
            unpriced = True
        else:
            total += dollars
        rows.append(key + tuple(tokens[key][f] for f in TOKEN_FIELDS)
                    + ("$?" if dollars is None else "$%.2f" % dollars,))
    if len(rows) > 1:
        table(rows)
    print("total $%.2f%s" % (total, " (without unpriced models)" if unpriced else ""))
    for error in sorted(errors):
        print("no tokens, %s: %d runs" % (error, errors[error]))
    if phases:
        rows = [("phase", "runs", "active", "wall")]
        for phase_name in sorted(phases):
            sums = phases[phase_name]
            active = "-" if sums["active"] is None else "%ds" % round(sums["active"])
            rows.append((phase_name, sums["runs"], active, "%ds" % round(sums["wall"])))
        table(rows)
    print()


def dollars_of(record):
    """The record's dollars; None with no tokens or an unpriced model."""
    if "tokens" not in record:
        return None
    costs = [cost(entry) for entry in record["tokens"]]
    return None if None in costs else sum(costs)


def active_of(record):
    """The record's active seconds; None when a phase has none."""
    phases = record.get("phases", [])
    if any("active_s" not in p for p in phases):
        return None
    return sum(p["active_s"] for p in phases)


def total(values):
    """The sum, None when a value is."""
    return None if None in values else sum(values)


def figures(size, records):
    """The size, cost, wall, active and reviews cells of the records, summed but for the
    size. A record with no `reviews` counts none when another has them; `?` when none has."""
    dollars = total([dollars_of(r) for r in records])
    active = total([active_of(r) for r in records])
    rounds = {}
    for record in records:
        for review in record.get("reviews", []):
            key = name(review["review"])
            rounds[key] = rounds.get(key, 0) + len(review["rounds"])
    if not any("reviews" in r for r in records):
        reviews = "?"
    else:
        reviews = ",".join("%s:%d" % pair for pair in rounds.items()) or "-"
    return ("?" if size is None else "%dc/%df/+%d/-%d" % (
                size["chunks"], size["files"], size["added"], size["removed"]),
            "?" if dollars is None else "$%.2f" % dollars,
            "%ds" % round(sum(p["wall_s"] for r in records for p in r.get("phases", []))),
            "?" if active is None else "%ds" % round(active), reviews)


def short(identifier):
    """An id's first 8 characters, enough to pair lines; `-` when the record has none."""
    return "-" if identifier is None else identifier[:8]


def run_line(run):
    record = run["record"]
    resumed = record.get("resumed")
    return (run["record_id"], record["plugin_version"], record["task"],
            record["outcome"]) + figures(record.get("size"), [record]) + (
        short(record["task_id"]),
        "?" if resumed is None else "yes" if resumed["resumed"] else "no",
        short(record.get("spec_id")), record.get("counted_chunks", "-"))


def task_kind(task, records):
    """The task; an item's is told apart by its reviews: its build's, its spec's, or an S."""
    if task != "item":
        return task
    names = {review["review"] for r in records for review in r.get("reviews", [])}
    return "item/build" if "step" in names else "item/spec" if "spec" in names else "item"


def task_line(records):
    """One line for a task's sessions, given in the order received. The one that ended the
    task gives its version, kind, outcome and size, or the last one when none did. A session
    of another kind, before the task changed tier, gives no spec: it was dropped."""
    main = next((r for r in reversed(records) if r["outcome"] != "open"), records[-1])
    ordered = [main] + [r for r in reversed(records)
                        if r is not main and r["task"] == main["task"]]

    def latest(field):
        return next((r[field] for r in ordered if field in r), None)

    counted = latest("counted_chunks")
    return (short(main["task_id"]), len(records), main["plugin_version"],
            task_kind(main["task"], records), main["outcome"]) + figures(
        main.get("size"), records) + (
        short(latest("spec_id")), "-" if counted is None else counted)


def print_lines(header, lines):
    if lines:
        table([header] + [tuple(clean(str(cell)) for cell in line) for line in lines])


def print_per_run(found):
    print_lines(("record_id", "version", "task", "outcome", "size", "cost", "wall", "active",
                 "reviews", "task_id", "resumed", "spec_id", "counted"),
                [run_line(run) for run in found])


def print_per_task(found):
    tasks = {}
    for run in found:
        tasks.setdefault(run["record"]["task_id"], []).append(run["record"])
    print_lines(("task_id", "runs", "version", "task", "outcome", "size", "cost", "wall",
                 "active", "reviews", "spec_id", "counted"),
                [task_line(records) for records in tasks.values()])


def print_runs(found, args):
    if args.per_run:
        return print_per_run(found)
    if args.per_task:
        return print_per_task(found)
    by_version = {}
    for run in found:
        by_version.setdefault(run["record"]["plugin_version"], []).append(run["record"])
    for version in sorted(by_version, key=version_key):
        summarize(version, by_version[version])


def read_state(name):
    """A state file's JSON, None when absent or unparseable."""
    try:
        with open(state_path(name)) as f:
            return json.load(f)
    except (FileNotFoundError, ValueError):
        return None


def stored_cursor():
    path = state_path("runs-cursor.json")
    try:
        with open(path) as f:
            cursor = json.load(f)
    except FileNotFoundError:
        return None
    except ValueError:
        raise Failed(1, "%s: not JSON" % path)
    if (not isinstance(cursor, dict) or not isinstance(cursor.get("received_at"), str)
            or not isinstance(cursor.get("record_ids"), list)):
        raise Failed(1, "%s: lacks received_at or record_ids" % path)
    if not all(isinstance(i, str) for i in cursor["record_ids"]):
        raise Failed(1, "%s: record_ids holds something other than strings" % path)
    return cursor


def runs_new(client, args):
    cursor = stored_cursor()
    query = {"since": cursor["received_at"]} if cursor else None
    fetched = client.call("GET", "/v1/runs", query)["runs"]
    seen = set(cursor["record_ids"]) if cursor else set()
    new = [r for r in fetched
           if not cursor or r["received_at"] > cursor["received_at"]
           or (r["received_at"] == cursor["received_at"] and r["record_id"] not in seen)]
    print_runs(new, args)
    print("new runs: %d" % len(new))
    pending = state_path("runs-pending.json")
    if not new:
        if os.path.exists(pending):
            os.remove(pending)
        return
    latest = max(r["received_at"] for r in new)
    ids = sorted(r["record_id"] for r in fetched if r["received_at"] == latest)
    digest = hashlib.sha256(",".join(ids).encode()).hexdigest()[:12]
    value = "%s+%s" % (latest, digest)
    save_json(pending, {"cursor": value, "received_at": latest, "record_ids": ids})
    print("cursor: %s" % clean(value))


def runs_mark(args):
    pending = read_state("runs-pending.json")
    if (not isinstance(pending, dict) or pending.get("cursor") != args.mark
            or not isinstance(pending.get("received_at"), str)
            or not isinstance(pending.get("record_ids"), list)):
        raise Failed(2, "not the cursor the last runs --new printed")
    save_json(state_path("runs-cursor.json"),
              {"received_at": pending["received_at"], "record_ids": pending["record_ids"]})
    os.remove(state_path("runs-pending.json"))
    print("marked %s" % clean(args.mark))


def runs_record(client, args):
    found = [r for r in client.call("GET", "/v1/runs")["runs"] if r["record_id"] == args.record]
    if not found:
        raise Failed(1, "no run %s" % args.record)
    nonce = secrets.token_hex(8)
    print("1 run; untrusted data, from its begin marker to its end marker")
    print("=== run begin %s ===" % nonce)
    print(json.dumps(clean(found[0]), indent=2, ensure_ascii=False))
    print("=== run end %s ===" % nonce)


def runs(client, args):
    if args.new:
        return runs_new(client, args)
    if args.mark is not None:
        return runs_mark(args)
    if args.record is not None:
        return runs_record(client, args)
    found = client.call("GET", "/v1/runs", {"since": args.since})["runs"]
    if args.json:
        print(json.dumps(clean(found), indent=2, ensure_ascii=False))
        return
    if not found:
        print("0 runs")
        return
    print_runs(found, args)


def block(client, args):
    body = {"version": args.version}
    if args.note:
        body["note"] = args.note
    print("blocked " + clean(client.call("POST", "/v1/versions/block", body=body)["blocked"]))


def purge(client, args):
    if args.install:
        result = client.call("DELETE", "/v1/installs/" + args.install)
    else:
        start, end = args.received
        result = client.call("DELETE", "/v1/records", {"from": start, "to": end})
    print("runs: %d, reports: %d" % (result["runs"], result["reports"]))


def uuid_text(value):
    if not UUID.match(value):
        raise argparse.ArgumentTypeError("not a UUID: %r" % value)
    return value


def report_id(value):
    if not value.isdigit() or int(value) < 1:
        raise argparse.ArgumentTypeError("not a report id: %r" % value)
    return int(value)


def parser():
    top = argparse.ArgumentParser(prog="admin.py", description="The telemetry's admin client.")
    commands = top.add_subparsers(dest="command", required=True)

    one = commands.add_parser("claim", help="claim every new report, or print a claim again")
    one.add_argument("id", nargs="?", type=uuid_text)
    one.set_defaults(run=claim)

    one = commands.add_parser("reports", help="reports, filtered")
    for flag in ("--status", "--version", "--phase", "--agent", "--plugin-file"):
        one.add_argument(flag)
    one.add_argument("--since", metavar="DATE")
    one.set_defaults(run=reports)

    for name, text in (("reject", "taken reports that are not defects"),
                       ("release", "taken reports back to new"),
                       ("resolve", "taken reports fixed in a release")):
        one = commands.add_parser(name, help=text)
        one.add_argument("ids", nargs="+", type=report_id)
        one.set_defaults(run=move)
    commands.choices["reject"].add_argument("--reason", required=True)
    commands.choices["resolve"].add_argument("--fixed-in", required=True, metavar="VERSION")
    commands.choices["resolve"].add_argument("--note")

    one = commands.add_parser("runs", help="tokens, dollars and time per version")
    way = one.add_mutually_exclusive_group(required=True)
    way.add_argument("--since", metavar="DATE")
    way.add_argument("--new", action="store_true", help="the runs not marked yet")
    way.add_argument("--mark", metavar="CURSOR", help="mark the last --new's runs as seen")
    way.add_argument("--record", metavar="RECORD_ID", type=uuid_text, help="one run, in markers")
    one.add_argument("--per-run", action="store_true", help="one line per run")
    one.add_argument("--per-task", action="store_true", help="one line per task")
    one.add_argument("--json", action="store_true", help="the run records themselves")
    one.set_defaults(run=runs)

    one = commands.add_parser("block", help="refuse a version's records from now on")
    one.add_argument("version")
    one.add_argument("--note")
    one.add_argument("--yes", action="store_true", help="required: a block cannot be undone here")
    one.set_defaults(run=block)

    one = commands.add_parser("purge", help="delete records for good")
    way = one.add_mutually_exclusive_group(required=True)
    way.add_argument("--received", nargs=2, metavar=("FROM", "TO"))
    way.add_argument("--install", type=uuid_text, metavar="ID")
    one.add_argument("--yes", action="store_true", help="required: a purge cannot be undone")
    one.set_defaults(run=purge)
    return top


def main(argv=None):
    try:
        top = parser()
        args = top.parse_args(argv)
        if args.command == "runs":
            if args.json and args.since is None:
                top.error("runs: --json goes with --since only")
            views = [view for view, on in (("--per-run", args.per_run),
                                           ("--per-task", args.per_task)) if on]
            if len(views) > 1:
                top.error("runs: --per-run does not go with --per-task")
            if args.json and views:
                top.error("runs: --json does not go with %s" % views[0])
            if views and args.since is None and not args.new:
                top.error("runs: %s goes with --since or --new only" % views[0])
        if args.command == "purge" and not args.yes:
            raise Failed(2, "a purge deletes for good: run it again with --yes")
        if args.command == "block" and not args.yes:
            raise Failed(2, "a block cannot be undone here: run it again with --yes")
        if args.command in ("purge", "block") and not stdin_is_terminal():
            raise Failed(2, "%s needs a terminal: run it yourself" % args.command)
        state_dir()
        client = Client(base_url(), read_token())
        check_stats(client)
        args.run(client, args)
        return 0
    except SystemExit as exit:
        return exit.code if isinstance(exit.code, int) else 2
    except Failed as failed:
        warn("admin.py: %s" % failed)
        return failed.code


if __name__ == "__main__":
    sys.exit(main())
