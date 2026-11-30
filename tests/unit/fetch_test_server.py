# SPDX-License-Identifier: MIT
"""Local HTTP server for tests/unit/fetch.bats.

Serves two kinds of path on 127.0.0.1, on a port the OS picks:

  /flaky/<name>  answers 618 (the nonstandard status seen from GitHub's
                 release-asset host) the first time each <name> is asked for,
                 then 200 with the body "asset".
  /auth          answers 200 with the request's Authorization header, or
                 "none" when there is none.

The chosen port is written to the file named by the first argument once the
server is listening.
"""

import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

seen = set()


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/flaky/"):
            if self.path not in seen:
                seen.add(self.path)
                self.send_response(618)
                self.end_headers()
                return
            self.reply(b"asset")
        elif self.path == "/auth":
            self.reply(self.headers.get("Authorization", "none").encode())
        else:
            self.send_response(404)
            self.end_headers()

    def reply(self, body):
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w") as port_file:
    port_file.write(str(server.server_address[1]))
server.serve_forever()
