"""The telemetry API: `python3 server.py`, behind nginx.

Environment: OVERLOAD_DB (the SQLite file, default /data/overload.db),
OVERLOAD_ADMIN_TOKEN (the admin endpoints' bearer token; unset, they answer
401 to everyone), OVERLOAD_PORT (default 8080).

The write side is open, so it limits instead: a body of at most 24 KB, rate
limits per client IP (per /64 for IPv6), taken from `X-Client-IP`, which nginx
sets, and limits in all. No IP is stored or logged.
"""

import datetime
import hmac
import http.server
import ipaddress
import json
import os
import re
import sys
import threading
import traceback
import urllib.parse

import schema
import store as store_module

LIMITS = {
    "per_minute": 60,
    "per_day": 2000,
    "defects_per_day": 50,
    "total_per_day": 5000,
    "db_cap": 500 * 1000 * 1000,
    "body_cap": 24 * 1024,
}
ADMIN_BODY_CAP = 64 * 1024
DRAIN_CAP = 64 * 1024       # what nginx lets through: read and dropped after a 413
RETAIN_EVERY = 24 * 3600
TIME = re.compile(r"^\d{4}-\d\d-\d\d(T\d\d:\d\d:\d\dZ)?$")
STATUSES = ("new", "taken", "resolved", "rejected")


def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class Window:
    """Counts per key within one bucket (a minute or a day); a new bucket starts at zero."""

    def __init__(self):
        self.bucket = None
        self.counts = {}

    def hit(self, bucket, key, cap):
        """Counts one more for key; True when that goes over cap."""
        if bucket != self.bucket:
            self.bucket, self.counts = bucket, {}
        self.counts[key] = self.counts.get(key, 0) + 1
        return self.counts[key] > cap


class App:
    def __init__(self, db_path, token, clock=utc_now, **limits):
        self.store = store_module.Store(db_path)
        self.token = token or ""
        self.clock = clock
        self.limits = dict(LIMITS, **limits)
        self.lock = threading.Lock()
        self.minute = Window()
        self.day = Window()
        self.defects = Window()

    def authorized(self, header):
        if not self.token or not header or not header.startswith("Bearer "):
            return False
        return hmac.compare_digest(header[len("Bearer "):].encode(), self.token.encode())

    @staticmethod
    def client_key(header, peer):
        for value in (header, peer):
            try:
                address = ipaddress.ip_address((value or "").strip())
            except ValueError:
                continue
            if address.version == 6 and address.ipv4_mapped:
                address = address.ipv4_mapped
            if address.version == 6:
                return str(ipaddress.ip_network(str(address) + "/64", strict=False))
            return str(address)
        return "unknown"

    def over_ip(self, key, now):
        with self.lock:
            minute = self.minute.hit(now[:16], key, self.limits["per_minute"])
            day = self.day.hit(now[:10], key, self.limits["per_day"])
        return minute or day

    def over_defects(self, key, now):
        with self.lock:
            return self.defects.hit(now[:10], key, self.limits["defects_per_day"])

    def post_record(self, raw, key):
        """The answer to POST /v1/records, as (status, refusal reason or None)."""
        now = self.clock()
        if self.over_ip(key, now):
            return 429, "rate_ip"
        try:
            record = json.loads(raw)
        except (ValueError, RecursionError):
            return 400, "malformed"
        version = record.get("plugin_version") if isinstance(record, dict) else None
        if (isinstance(version, str) and schema.VERSION.match(version)
                and self.store.is_blocked(version)):
            return 410, "blocked"
        try:
            schema.validate(record)
        except schema.Refused as refused:
            return refused.status, refused.reason
        if record["kind"] == "defect" and self.over_defects(key, now):
            return 429, "rate_defect"
        if self.store.received_since(now[:10]) >= self.limits["total_per_day"]:
            return 503, "rate_total"
        if self.store.size_bytes() >= self.limits["db_cap"]:
            return 503, "db_full"
        self.store.add(record, now)
        return 202, None

    def refuse(self, reason):
        self.store.refuse(reason, self.clock())


class BadRequest(Exception):
    pass


def _ids(body):
    ids = body.get("ids")
    if (type(ids) is not list or not ids or len(ids) > 1000
            or any(type(i) is not int for i in ids)):
        raise BadRequest("ids: a list of report ids")
    return ids


def _text(body, key, required):
    value = body.get(key)
    if value is None and not required:
        return None
    if type(value) is not str or not value.strip() or len(value) > 2000:
        raise BadRequest(key + ": a text of at most 2000 characters")
    return value


def _version(body, key):
    value = body.get(key)
    if type(value) is not str or not schema.VERSION.match(value):
        raise BadRequest(key + ": a version, MAJOR.MINOR.PATCH")
    return value


def _time(query, key, required):
    values = query.get(key)
    if not values:
        if required:
            raise BadRequest(key + ": required")
        return None
    if not TIME.match(values[-1]):
        raise BadRequest(key + ": YYYY-MM-DD or YYYY-MM-DDTHH:MM:SSZ")
    return values[-1]


class Handler(http.server.BaseHTTPRequestHandler):
    server_version = "overload"
    sys_version = ""
    timeout = 10

    # Routes: (method, path pattern, handler name, admin).
    ROUTES = (
        ("POST", r"/v1/records", "write", False),
        ("POST", r"/v1/claims", "claim", True),
        ("GET", r"/v1/claims/([^/]+)", "get_claim", True),
        ("POST", r"/v1/reports/(resolve|reject|release)", "move", True),
        ("GET", r"/v1/reports", "reports", True),
        ("GET", r"/v1/runs", "runs", True),
        ("GET", r"/v1/stats", "stats", True),
        ("POST", r"/v1/versions/block", "block", True),
        ("DELETE", r"/v1/records", "purge_received", True),
        ("DELETE", r"/v1/installs/([^/]+)", "purge_install", True),
    )

    def log_message(self, *args):
        pass

    def do_GET(self):
        self.route("GET")

    def do_POST(self):
        self.route("POST")

    def do_DELETE(self):
        self.route("DELETE")

    @property
    def app(self):
        return self.server.app

    def answer(self, status, data=None):
        body = b"" if data is None else json.dumps(data).encode()
        self.send_response(status)
        if body:
            self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(body)
        self.close_connection = True

    def route(self, method):
        parsed = urllib.parse.urlsplit(self.path)
        found = None
        for route_method, pattern, name, admin in self.ROUTES:
            match = re.fullmatch(pattern, parsed.path)
            if match:
                found = found or "method"
                if route_method == method:
                    found = (name, admin, match.groups())
                    break
        if found is None:
            return self.answer(404, {"error": "not found"})
        if found == "method":
            return self.answer(405, {"error": "method not allowed"})
        name, admin, groups = found
        if admin and not self.app.authorized(self.headers.get("Authorization")):
            return self.answer(401, {"error": "unauthorized"})
        query = urllib.parse.parse_qs(parsed.query)
        try:
            getattr(self, "on_" + name)(query, *groups)
        except BadRequest as bad:
            self.answer(400, {"error": str(bad)})

    def length(self):
        value = self.headers.get("Content-Length")
        if value is None or not value.isdigit():
            return None
        return int(value)

    # The write side.

    def on_write(self, query):
        length = self.length()
        if length is None:
            self.app.refuse("no_length")
            return self.answer(411)
        if length > self.app.limits["body_cap"]:
            self.app.refuse("too_large")
            self.rfile.read(min(length, DRAIN_CAP))
            return self.answer(413)
        raw = self.rfile.read(length)
        key = self.app.client_key(self.headers.get("X-Client-IP"), self.client_address[0])
        status, reason = self.app.post_record(raw, key)
        if reason:
            self.app.refuse(reason)
        self.answer(status)

    # The admin side.

    def body(self):
        length = self.length() or 0
        if length > ADMIN_BODY_CAP:
            raise BadRequest("body too large")
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
        except (ValueError, RecursionError):
            raise BadRequest("body: not JSON")
        if type(body) is not dict:
            raise BadRequest("body: not an object")
        return body

    def on_claim(self, query):
        self.answer(200, self.app.store.claim(self.app.clock()))

    def on_get_claim(self, query, claim_id):
        claim = self.app.store.get_claim(claim_id)
        if claim is None:
            return self.answer(404, {"error": "no such claim"})
        self.answer(200, claim)

    def on_move(self, query, action):
        body = self.body()
        ids = _ids(body)
        store = self.app.store
        if action == "resolve":
            result = store.resolve(ids, _version(body, "fixed_in"), _text(body, "note", False))
        elif action == "reject":
            result = store.reject(ids, _text(body, "reason", True))
        else:
            result = store.release(ids)
        self.answer(200, result)

    def on_reports(self, query):
        filters = {}
        for key, values in query.items():
            if key not in store_module.REPORT_FILTERS and key != "since":
                raise BadRequest(key + ": not a filter")
            filters[key] = values[-1]
        if "since" in filters:
            filters["since"] = _time(query, "since", True)
        if "status" in filters and filters["status"] not in STATUSES:
            raise BadRequest("status: one of " + ", ".join(STATUSES))
        self.answer(200, {"reports": self.app.store.reports(filters)})

    def on_runs(self, query):
        self.answer(200, {"runs": self.app.store.runs(_time(query, "since", False))})

    def on_stats(self, query):
        self.answer(200, {"db_bytes": self.app.store.size_bytes(),
                          "db_cap": self.app.limits["db_cap"],
                          "refusals": self.app.store.refusals()})

    def on_block(self, query):
        body = self.body()
        self.app.store.block(_version(body, "version"), _text(body, "note", False), self.app.clock())
        self.answer(200, {"blocked": body["version"]})

    def on_purge_received(self, query):
        start, end = _time(query, "from", True), _time(query, "to", True)
        self.answer(200, self.app.store.purge_received(start, end))

    def on_purge_install(self, query, install_id):
        if not schema.UUID.match(install_id):
            raise BadRequest("install id: a UUID")
        self.answer(200, self.app.store.purge_install(install_id))


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        # socketserver's own prints the client's address: the traceback alone.
        traceback.print_exc(file=sys.stderr)


def make_server(app, host, port):
    httpd = Server((host, port), Handler)
    httpd.app = app
    return httpd


def retain_forever(app, stop):
    while True:
        try:
            app.store.retain(app.clock())
        except Exception:
            traceback.print_exc(file=sys.stderr)
        if stop.wait(RETAIN_EVERY):
            return


def main():
    app = App(os.environ.get("OVERLOAD_DB", "/data/overload.db"),
              os.environ.get("OVERLOAD_ADMIN_TOKEN", ""))
    if not app.token:
        print("OVERLOAD_ADMIN_TOKEN is not set: the admin endpoints refuse everyone",
              file=sys.stderr)
    stop = threading.Event()
    threading.Thread(target=retain_forever, args=(app, stop), daemon=True).start()
    httpd = make_server(app, "0.0.0.0", int(os.environ.get("OVERLOAD_PORT", "8080")))
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        stop.set()
        httpd.server_close()


if __name__ == "__main__":
    main()
