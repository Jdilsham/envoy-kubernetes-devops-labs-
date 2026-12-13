
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse
from pathlib import Path
import socket
import time

HOSTNAME = socket.gethostname()

HEALTH_FLAG = Path("/tmp/unhealthy")
FAILURE_FLAG = Path("/tmp/failing")


class Handler(BaseHTTPRequestHandler):

    def respond(self, status, message):
        body = message.encode()

        self.send_response(status)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Backend-Pod", HOSTNAME)
        self.end_headers()

        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self):
        path = urlparse(self.path).path

        if path == "/ready":
            self.respond(200, "READY\n")
            return

        if path == "/health":
            if HEALTH_FLAG.exists():
                self.respond(503, "UNHEALTHY\n")
            else:
                self.respond(200, "HEALTHY\n")
            return

        print(
            f"pod={HOSTNAME} "
            f"path={path} "
            f"user={self.headers.get('x-user-id', '-')}",
            flush=True
        )

        if FAILURE_FLAG.exists():
            self.respond(503, f"FAILED: {HOSTNAME}\n")
            return

        if path == "/slow":
            time.sleep(3)

        self.respond(200, f"{HOSTNAME}\n")


server = ThreadingHTTPServer(
    ("0.0.0.0", 8000),
    Handler
)

print(f"Backend started: {HOSTNAME}", flush=True)

server.serve_forever()
