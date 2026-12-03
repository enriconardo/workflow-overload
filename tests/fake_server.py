"""A stand-in for the telemetry server, for the tests: answers each POST with
the next status of its list (the last one repeated) and appends the body
to a log, a line each.

    python3 fake_server.py <port-file> <log-file> <status>...
"""

import os
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

port_file, log_file = sys.argv[1], sys.argv[2]
statuses = [int(s) for s in sys.argv[3:]] or [202]


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        with open(log_file, "ab") as f:
            f.write(body.replace(b"\n", b" ") + b"\n")
        status = statuses.pop(0) if len(statuses) > 1 else statuses[0]
        self.send_response(status)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *args):
        pass


server = HTTPServer(("127.0.0.1", 0), Handler)
with open(port_file + ".tmp", "w") as f:
    f.write(str(server.server_address[1]))
os.replace(port_file + ".tmp", port_file)
server.serve_forever()
