
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse
from threading import Lock
import socket
import time
import json

HOSTNAME = socket.gethostname()

active_requests = 0
peak_requests = 0

lock = Lock()


class Handler(BaseHTTPRequestHandler):

    protocol_version = "HTTP/1.1"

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

        global active_requests
        global peak_requests

        path = urlparse(self.path).path

        if path == "/health":
            self.respond(200, "HEALTHY\n")
            return

        if path == "/stats":

            with lock:
                data = {
                    "active_requests": active_requests,
                    "peak_requests": peak_requests
                }

            self.respond(200, json.dumps(data) + "\n")
            return

        with lock:
            active_requests += 1

            peak_requests = max(
                peak_requests,
                active_requests
            )

            current = active_requests

        print(
            f"START path={path} active={current}",
            flush=True
        )

        try:

            if path == "/slow":
                time.sleep(3)
                self.respond(200, "SLOW RESPONSE\n")

            elif path == "/fail":
                time.sleep(1)
                self.respond(503, "BACKEND FAILURE\n")

            else:
                self.respond(200, "SUCCESS\n")

        finally:

            with lock:
                active_requests -= 1
                current = active_requests

            print(
                f"END path={path} active={current}",
                flush=True
            )


server = ThreadingHTTPServer(
    ("0.0.0.0", 8000),
    Handler
)

print(f"Backend started: {HOSTNAME}", flush=True)

server.serve_forever()
