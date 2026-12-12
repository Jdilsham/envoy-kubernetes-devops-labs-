
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse
from collections import defaultdict
from threading import Lock
import time

attempts = defaultdict(int)
lock = Lock()


class Handler(BaseHTTPRequestHandler):

    def respond(self, status, message):
        body = message.encode()

        self.send_response(status)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()

        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            print("Client disconnected", flush=True)

    def do_GET(self):
        path = urlparse(self.path).path

        request_id = self.headers.get(
            "x-request-id", "unknown"
        )

        attempt = self.headers.get(
            "x-envoy-attempt-count", "unknown"
        )

        print(
            f"path={path} "
            f"request_id={request_id} "
            f"attempt={attempt}",
            flush=True
        )

        if path == "/slow":
            time.sleep(5)
            self.respond(200, "SLOW RESPONSE\n")

        elif path in ("/flaky", "/slow-retry"):
            key = (path, request_id)

            with lock:
                attempts[key] += 1
                count = attempts[key]

            if count == 1:
                if path == "/slow-retry":
                    time.sleep(3)
                    self.respond(200, "SLOW FIRST ATTEMPT\n")
                else:
                    self.respond(503, "TEMPORARY FAILURE\n")
            else:
                self.respond(200, "RECOVERED\n")

        elif path in ("/fail", "/no-retry"):
            self.respond(503, "SERVICE UNAVAILABLE\n")

        elif path == "/bad-request":
            self.respond(400, "BAD REQUEST\n")

        elif path == "/idle":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", "12")
            self.end_headers()

            try:
                self.wfile.write(b"START\n")
                self.wfile.flush()
                time.sleep(5)
                self.wfile.write(b"FINISH")
            except (BrokenPipeError, ConnectionResetError):
                print("Stream disconnected", flush=True)

        else:
            self.respond(200, "NORMAL RESPONSE\n")


server = ThreadingHTTPServer(("0.0.0.0", 8000), Handler)

print("Resilience backend started on port 8000", flush=True)

server.serve_forever()
