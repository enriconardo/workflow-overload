"""The records the plugin sends, and the check of each one.

`validate(record)` returns nothing for a record the server stores and raises
`Refused` otherwise: 422 for what a newer plugin could send (a field, a
schema, a kind or a closed value this server does not know yet), which the
client retries; 400 for what no plugin sends, never retried.

Each release's records stay accepted for good: `server/fixtures/<version>/`.
"""

import re

SCHEMAS = (1,)
PLUGIN_FOLDERS = ("skills", "agents", "shared", "scripts", "hooks")

UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
VERSION = re.compile(r"^\d{1,4}\.\d{1,4}\.\d{1,4}$")
SURROGATE = re.compile("[\ud800-\udfff]")     # alone in a text: no UTF-8, so no SQLite column, holds it

MAX_INT = 10 ** 12
NAME = 100      # a phase, an agent, a script, a model: the plugin's names
LIST = 300      # entries of any list


class Refused(Exception):
    def __init__(self, status, reason, detail=""):
        super().__init__(detail or reason)
        self.status = status
        self.reason = reason
        self.detail = detail


# A field's type: a tuple (kind, ...) read by `_check`.
def string(cap, pattern=None):
    return ("str", cap, pattern)


def closed(*values):
    return ("enum", values)


def listof(item, cap=LIST):
    return ("list", item, cap)


def obj(required, optional=None):
    return ("obj", required, optional or {})


INT = ("int",)
NUM = ("num",)
BOOL = ("bool",)
NAME_STR = string(NAME)

ENVELOPE_REQUIRED = {
    "schema": INT,
    "kind": closed("run", "defect"),
    "record_id": string(36, UUID),
    "install_id": string(36, UUID),
    "task_id": string(36, UUID),
    "plugin_version": string(14, VERSION),
    "os": string(40),
    "fork_mode": closed("on", "off"),
    "background_tasks": closed("on", "off"),
    "config_keys": listof(string(40), 100),
}
ENVELOPE_OPTIONAL = {
    "claude_code_version": string(40),
    "model": NAME_STR,
    "effort": string(20),
}

COUNTS = obj({"proposed": INT, "kept_by_critic": INT, "kept_by_human": INT})
VERIFY = obj({"green": INT, "red": INT, "seconds": NUM})

RUN_REQUIRED = {
    "task": closed("s", "spec", "build", "plan", "item", "acceptance", "change"),
    "outcome": closed("merged", "abandoned", "open"),
    "phases": listof(obj({"phase": NAME_STR, "entries": INT, "wall_s": NUM}, {"active_s": NUM})),
}
RUN_OPTIONAL = {
    "reviews": listof(obj({"review": NAME_STR, "rounds": listof(INT)})),
    "escalations": INT,
    "verify": VERIFY,
    "verify_integrate": VERIFY,
    "red_check": obj({"valid": INT, "not_red": INT}),
    "refusals": listof(obj({"script": NAME_STR, "line": INT, "count": INT})),
    "guard_denies": INT,
    "checkpoints": obj({"go": INT, "changes": INT, "back_to": listof(NAME_STR)}),
    "lessons": COUNTS,
    "backlog": COUNTS,
    "size": obj({"chunks": INT, "files": INT, "added": INT, "removed": INT}),
    "counted_chunks": INT,
    "spec_id": string(36, UUID),
    "tokens": listof(obj({
        "agent": NAME_STR, "model": NAME_STR, "input": INT, "output": INT,
        "cache_read": INT, "cache_write": INT, "cache_write_1h": INT, "calls": INT,
    }, {"phase": NAME_STR})),
    "tokens_error": string(40),
    "main_context": obj({"median": INT, "p90": INT}),
    "main_calls": obj({"subagent": INT, "journal": INT, "script": INT, "text": INT}),
    "compactions": INT,
    "resumed": obj({"resumed": BOOL}, {"phase": NAME_STR}),
}

DEFECT_REQUIRED = {
    "phase": NAME_STR,
    "plugin_file": string(200),
    "category": closed("ambiguous rule", "missing rule", "wrong script",
                       "agent against its rule", "other"),
    "what": string(400),
    "workaround": string(200),
    "changed_result": BOOL,
}
DEFECT_OPTIONAL = {
    "agent": NAME_STR,
    "rule": string(600),
}

KINDS = {
    "run": (RUN_REQUIRED, RUN_OPTIONAL),
    "defect": (DEFECT_REQUIRED, DEFECT_OPTIONAL),
}


class _Problems:
    """Collects what is wrong: anything unknown makes the whole record 422."""

    def __init__(self):
        self.unknown = []
        self.malformed = []

    def raise_any(self):
        if self.unknown:
            raise Refused(422, "unknown", "; ".join(self.unknown))
        if self.malformed:
            raise Refused(400, "malformed", "; ".join(self.malformed))


def _check(value, kind, path, problems):
    tag = kind[0]
    if tag == "int":
        if type(value) is not int or not 0 <= value <= MAX_INT:
            problems.malformed.append(path + ": not a count")
    elif tag == "num":
        if type(value) not in (int, float) or not 0 <= value <= MAX_INT:
            problems.malformed.append(path + ": not a number")
    elif tag == "bool":
        if type(value) is not bool:
            problems.malformed.append(path + ": not true or false")
    elif tag == "str":
        _, cap, pattern = kind
        if type(value) is not str or len(value) > cap or not value.strip():
            problems.malformed.append(path + ": not a string of at most %d" % cap)
        elif SURROGATE.search(value):
            problems.malformed.append(path + ": a lone surrogate")
        elif pattern is not None and not pattern.match(value):
            problems.malformed.append(path + ": bad form")
    elif tag == "enum":
        if type(value) is not str:
            problems.malformed.append(path + ": not a string")
        elif value not in kind[1]:
            problems.unknown.append(path + ": unknown value")
    elif tag == "list":
        _, item, cap = kind
        if type(value) is not list or len(value) > cap:
            problems.malformed.append(path + ": not a list of at most %d" % cap)
        else:
            for i, each in enumerate(value):
                _check(each, item, "%s[%d]" % (path, i), problems)
    elif tag == "obj":
        _fields(value, kind[1], kind[2], path, problems)


def _fields(value, required, optional, path, problems):
    if type(value) is not dict:
        problems.malformed.append((path or "record") + ": not an object")
        return
    prefix = path + "." if path else ""
    for key in value:
        if key not in required and key not in optional:
            problems.unknown.append(prefix + str(key)[:40] + ": unknown field")
    for key, kind in required.items():
        if key not in value:
            problems.malformed.append(prefix + key + ": missing")
        else:
            _check(value[key], kind, prefix + key, problems)
    for key, kind in optional.items():
        if key in value:
            _check(value[key], kind, prefix + key, problems)


def validate(record):
    if type(record) is not dict:
        raise Refused(400, "malformed", "record: not an object")
    if record.get("schema") not in SCHEMAS or type(record.get("schema")) is not int:
        raise Refused(422, "unknown", "schema: unknown")
    kind = record.get("kind")
    if type(kind) is not str:
        raise Refused(400, "malformed", "kind: not a string")
    if kind not in KINDS:
        raise Refused(422, "unknown", "kind: unknown")
    required, optional = KINDS[kind]
    problems = _Problems()
    _fields(record,
            dict(ENVELOPE_REQUIRED, **required),
            dict(ENVELOPE_OPTIONAL, **optional),
            "", problems)
    problems.raise_any()
    if kind == "run" and "tokens" in record and "tokens_error" in record:
        raise Refused(400, "malformed", "tokens and tokens_error together")
    if kind == "defect":
        _filter(record)


# The filter: what the plugin's terms never hold.
EMAIL = re.compile(r"[\w.+-]+@[\w-]+(\.[\w-]+)+")
URL = re.compile(r"\b[a-zA-Z][\w+.-]*://|\bwww\.", re.IGNORECASE)
ABSOLUTE = re.compile(r"(^|[\s(\[{\"'`=:,])/[\w.~-]+/")
HOME = re.compile(r"(^|[\s(\[{\"'`=:,])~[\w/]")
DRIVE = re.compile(r"\b[A-Za-z]:[\\/]")
PATHLIKE = re.compile(r"[\w.<>@-]+(?:/[\w.<>@-]*)+")
EXTENSION = re.compile(r"\.\w{1,10}$")


def _plugin_path(path):
    parts = path.split("/")
    first = parts[0]
    if ".." in parts:
        return False
    return first in PLUGIN_FOLDERS or (first.startswith("<") and first.endswith(">"))


def _outside_paths(text):
    for match in PATHLIKE.finditer(text):
        token = match.group(0)
        is_path = token.count("/") >= 2 or token.endswith("/") or EXTENSION.search(token)
        if is_path and not _plugin_path(token.rstrip("/")):
            return True
    return False


def _filter(record):
    for key in ("what", "workaround"):
        text = record[key]
        if (EMAIL.search(text) or URL.search(text) or ABSOLUTE.search(text)
                or HOME.search(text) or DRIVE.search(text) or _outside_paths(text)):
            raise Refused(400, "filter", key)
    plugin_file = record["plugin_file"]
    if not re.match(r"^[\w.-]+(/[\w.-]+)+$", plugin_file) or not _plugin_path(plugin_file) \
            or plugin_file.split("/")[0].startswith("<"):
        raise Refused(400, "filter", "plugin_file")
