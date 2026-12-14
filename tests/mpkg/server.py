#!/usr/bin/env python3
"""server.py ROOT PORTFILE - the test repositories of test-mpkg.sh over
HTTP on 127.0.0.1 (the guest's 10.0.2.2): ROOT/<repo>/<file>.  Like
GitHub Releases, /gh/<file> answers 302 to http://<host>/good/<file>.
/flaky/<file> answers the first request for each file with 503 Service
Unavailable (as a CDN may; libfetch passes it up, while it silently retries
broken-off keep-alive connections itself), then serves good/<file>.  Writes the
port it got to PORTFILE."""
import http.server
import os
import sys


failed = set()


class H(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/flaky/"):
            name = self.path[7:]
            if name not in failed:
                failed.add(name)
                self.send_error(503)
                return
            self.path = "/good/" + name
        if self.path.startswith("/gh/"):
            self.send_response(302)
            # absolute, as GitHub's (the base ftp(1) needs one)
            self.send_header("Location", "http://%s/good/%s" %
                             (self.headers.get("Host"), self.path[4:]))
            self.end_headers()
            return
        super().do_GET()

    def log_message(self, fmt, *args):
        sys.stderr.write("server: " + fmt % args + "\n")


os.chdir(sys.argv[1])
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
with open(sys.argv[2] + ".tmp", "w") as f:
    f.write("%d\n" % s.server_address[1])
os.rename(sys.argv[2] + ".tmp", sys.argv[2])
s.serve_forever()
