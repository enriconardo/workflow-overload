"""Tests of server.py over HTTP: `python3 -m unittest discover -s server`."""

import http.client
import json
import os
import socket
import tempfile
import threading
import unittest

import server
from tests import records

TOKEN = "s3cret-token"


class ServerTest(unittest.TestCase):
    limits = {}

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.now = "2026-12-10T12:00:00Z"
        self.app = server.App(os.path.join(self.dir.name, "db.sqlite"), TOKEN,
                              clock=lambda: self.now, **self.limits)
        self.httpd = server.make_server(self.app, "127.0.0.1", 0)
        self.port = self.httpd.server_address[1]
        self.thread = threading.Thread(target=self.httpd.serve_forever,
                                       kwargs={"poll_interval": 0.01}, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        self.dir.cleanup()

    def request(self, method, path, body=None, token=None, ip=None, raw=None, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        send = dict(headers or {})
        if body is not None:
            raw = json.dumps(body).encode()
        if raw is not None:
            send.setdefault("Content-Type", "application/json")
        if token:
            send["Authorization"] = "Bearer " + token
        if ip:
            send["X-Client-IP"] = ip
        conn.request(method, path, body=raw, headers=send)
        response = conn.getresponse()
        data = response.read()
        conn.close()
        return response.status, (json.loads(data) if data else None)

    def post(self, record, ip="203.0.113.7"):
        return self.request("POST", "/v1/records", body=record, ip=ip)[0]

    def admin(self, method, path, body=None):
        status, data = self.request(method, path, body=body, token=TOKEN)
        self.assertEqual(status, 200, data)
        return data

    def refusals(self):
        return {r["reason"]: r["count"] for r in self.admin("GET", "/v1/stats")["refusals"]}


class Records(ServerTest):
    def test_a_record_answers_202_with_no_body(self):
        status, data = self.request("POST", "/v1/records", body=records.run(), ip="203.0.113.7")
        self.assertEqual((status, data), (202, None))

    def test_a_duplicate_answers_202_and_is_stored_once(self):
        record = records.run()
        self.assertEqual(self.post(record), 202)
        self.assertEqual(self.post(record), 202)
        self.assertEqual(len(self.admin("GET", "/v1/runs")["runs"]), 1)

    def test_unknown_422_malformed_400(self):
        self.assertEqual(self.post(records.run(schema=2)), 422)
        self.assertEqual(self.post(records.run(escalations="x")), 400)
        status, _ = self.request("POST", "/v1/records", raw=b"{not json", ip="203.0.113.7")
        self.assertEqual(status, 400)
        self.assertEqual(self.refusals(), {"unknown": 1, "malformed": 2})

    def test_what_the_database_cannot_take_answers_400(self):
        for fields in ({"rule": "\ud800"}, {"phase": "\ud800"}, {"agent": "\ud800"},
                       {"plugin_version": "0.7.0\ud800"}, {"kind": []}):
            with self.subTest(fields=fields):
                self.assertEqual(self.post(records.defect(**fields)), 400)
        self.assertEqual(self.refusals(), {"malformed": 5})

    def test_the_filter_answers_400(self):
        self.assertEqual(self.post(records.defect(what="see https://example.com")), 400)
        self.assertEqual(self.refusals(), {"filter": 1})

    def test_a_body_over_24_kb_is_not_read(self):
        record = records.run(config_keys=["k" * 40] * 100)
        record["phases"] = record["phases"] * 150
        raw = json.dumps(record).encode()
        self.assertGreater(len(raw), 24 * 1024)
        status, _ = self.request("POST", "/v1/records", raw=raw, ip="203.0.113.7")
        self.assertEqual(status, 413)
        self.assertEqual(self.refusals(), {"too_large": 1})

    def test_no_content_length(self):
        sock = socket.create_connection(("127.0.0.1", self.port), timeout=5)
        sock.sendall(b"POST /v1/records HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")
        answer = sock.recv(100)
        sock.close()
        self.assertIn(b" 411 ", answer)

    def test_a_blocked_version_answers_410(self):
        self.admin("POST", "/v1/versions/block", {"version": "0.7.0", "note": "wrong phases"})
        self.assertEqual(self.post(records.run()), 410)
        self.assertEqual(self.post(records.run(plugin_version="0.7.1")), 202)
        self.assertEqual(self.post(records.run(escalations="x")), 410)
        self.assertEqual(self.refusals(), {"blocked": 2})

    def test_unknown_paths_and_methods(self):
        self.assertEqual(self.request("GET", "/v1/records")[0], 405)
        self.assertEqual(self.request("GET", "/")[0], 404)
        self.assertEqual(self.request("POST", "/v2/records", body={})[0], 404)


class Limits(ServerTest):
    limits = {"per_day": 5, "defects_per_day": 2, "total_per_day": 8, "db_cap": 10 ** 9}

    def test_the_defaults_are_the_design(self):
        self.assertEqual(server.LIMITS, {
            "per_minute": 60, "per_day": 2000, "defects_per_day": 50,
            "total_per_day": 5000, "db_cap": 500 * 1000 * 1000, "body_cap": 24 * 1024,
        })

    def test_per_minute(self):
        self.app.limits.update(per_day=1000, total_per_day=1000)
        for _ in range(60):
            self.assertEqual(self.post(records.run()), 202)
        self.assertEqual(self.post(records.run()), 429)
        self.assertEqual(self.post(records.run(), ip="203.0.113.8"), 202)
        self.now = "2026-12-10T12:01:00Z"
        self.assertEqual(self.post(records.run()), 202)
        self.assertEqual(self.refusals(), {"rate_ip": 1})

    def test_per_day(self):
        for _ in range(5):
            self.assertEqual(self.post(records.run()), 202)
        self.assertEqual(self.post(records.run()), 429)
        self.now = "2026-12-11T00:00:01Z"
        self.assertEqual(self.post(records.run()), 202)

    def test_garbage_counts_against_the_ip(self):
        for _ in range(5):
            self.request("POST", "/v1/records", raw=b"x", ip="203.0.113.7")
        self.assertEqual(self.post(records.run()), 429)

    def test_ipv6_by_64(self):
        for i in range(5):
            self.assertEqual(self.post(records.run(), ip="2001:db8:1:2::%x" % (i + 1)), 202)
        self.assertEqual(self.post(records.run(), ip="2001:db8:1:2:ffff::1"), 429)
        self.assertEqual(self.post(records.run(), ip="2001:db8:1:3::1"), 202)

    def test_the_socket_address_without_the_header(self):
        for _ in range(5):
            self.assertEqual(self.request("POST", "/v1/records", body=records.run())[0], 202)
        self.assertEqual(self.request("POST", "/v1/records", body=records.run())[0], 429)

    def test_defects_per_day(self):
        self.assertEqual(self.post(records.defect()), 202)
        self.assertEqual(self.post(records.defect()), 202)
        self.assertEqual(self.post(records.defect()), 429)
        self.assertEqual(self.post(records.run()), 202)
        self.assertEqual(self.refusals(), {"rate_defect": 1})

    def test_records_in_all(self):
        for i in range(8):
            self.assertEqual(self.post(records.run(), ip="198.51.100.%d" % i), 202)
        self.assertEqual(self.post(records.run(), ip="198.51.100.9"), 503)
        self.assertEqual(self.refusals(), {"rate_total": 1})

    def test_the_database_cap(self):
        self.app.limits["db_cap"] = 1
        self.assertEqual(self.post(records.run()), 503)
        self.assertEqual(self.refusals(), {"db_full": 1})

    def test_no_ip_kept_in_the_database(self):
        self.post(records.run(), ip="203.0.113.77")
        self.post(records.defect(), ip="203.0.113.77")
        self.post(records.run(escalations="x"), ip="203.0.113.77")
        for name in os.listdir(self.dir.name):
            with open(os.path.join(self.dir.name, name), "rb") as f:
                self.assertNotIn(b"203.0.113.77", f.read())


class Admin(ServerTest):
    def test_the_token(self):
        for token in (None, "wrong", TOKEN + "x"):
            status, _ = self.request("GET", "/v1/stats", token=token)
            self.assertEqual(status, 401)

    def test_no_token_configured_refuses_everyone(self):
        self.app.token = ""
        self.assertEqual(self.request("GET", "/v1/stats", token="")[0], 401)
        self.assertEqual(self.request("GET", "/v1/stats", headers={"Authorization": "Bearer "})[0], 401)

    def test_claim_and_its_states(self):
        for _ in range(3):
            self.post(records.defect())
        claim = self.admin("POST", "/v1/claims")
        ids = [r["id"] for r in claim["reports"]]
        self.assertEqual(len(ids), 3)
        self.assertEqual(self.admin("GET", "/v1/claims/" + claim["claim_id"]), claim)
        self.assertEqual(self.request("GET", "/v1/claims/nope", token=TOKEN)[0], 404)
        self.assertEqual(self.admin("POST", "/v1/reports/resolve",
                                    {"ids": ids[:1], "fixed_in": "0.7.1", "note": "fixed"}),
                         {"changed": ids[:1], "skipped": []})
        self.assertEqual(self.admin("POST", "/v1/reports/reject",
                                    {"ids": ids[1:2], "reason": "not a defect"})["changed"], ids[1:2])
        self.assertEqual(self.admin("POST", "/v1/reports/release", {"ids": ids[2:]})["changed"], ids[2:])
        statuses = {r["id"]: r["status"] for r in self.admin("GET", "/v1/reports")["reports"]}
        self.assertEqual(statuses, {ids[0]: "resolved", ids[1]: "rejected", ids[2]: "new"})

    def test_admin_bodies_are_checked(self):
        for path, body in (("/v1/reports/resolve", {"ids": [1], "note": "x"}),
                           ("/v1/reports/resolve", {"ids": [1], "fixed_in": "next"}),
                           ("/v1/reports/reject", {"ids": [1]}),
                           ("/v1/reports/release", {"ids": "1"}),
                           ("/v1/versions/block", {"version": "x"})):
            self.assertEqual(self.request("POST", path, body=body, token=TOKEN)[0], 400, path)

    def test_report_and_run_filters(self):
        self.post(records.defect(phase="task/spec"))
        self.post(records.defect())
        self.post(records.run())
        reports = self.admin("GET", "/v1/reports?status=new&phase=task%2Fspec")["reports"]
        self.assertEqual(len(reports), 1)
        self.assertEqual(reports[0]["record"]["phase"], "task/spec")
        self.assertEqual(len(self.admin("GET", "/v1/runs?since=2026-12-10")["runs"]), 1)
        self.assertEqual(len(self.admin("GET", "/v1/runs?since=2026-12-11")["runs"]), 0)
        self.assertEqual(self.request("GET", "/v1/runs?since=yesterday", token=TOKEN)[0], 400)
        self.assertEqual(self.request("GET", "/v1/reports?colour=red", token=TOKEN)[0], 400)

    def test_stats(self):
        stats = self.admin("GET", "/v1/stats")
        self.assertEqual(stats["db_cap"], 500 * 1000 * 1000)
        self.assertGreater(stats["db_bytes"], 0)
        self.assertEqual(stats["refusals"], [])

    def test_purges(self):
        self.post(records.run())
        self.post(records.defect(install_id="11111111-2222-4333-8444-555555555555"))
        self.assertEqual(self.admin("DELETE", "/v1/installs/11111111-2222-4333-8444-555555555555"),
                         {"runs": 0, "reports": 1})
        self.assertEqual(self.admin("DELETE", "/v1/records?from=2026-12-10&to=2026-12-11"),
                         {"runs": 1, "reports": 0})
        self.assertEqual(self.request("DELETE", "/v1/records?from=2026-12-10", token=TOKEN)[0], 400)


if __name__ == "__main__":
    unittest.main()
