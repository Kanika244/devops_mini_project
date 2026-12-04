import json
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

MESSAGE = "Hello from the DevOps mini project v1!"
VERSION = os.getenv("APP_VERSION", "local")
REQUESTS = Counter("app_requests_total", "Application HTTP requests", ["path", "status"])
LATENCY = Histogram("app_request_duration_seconds", "Application response time", ["path"])


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        path = urlsplit(self.path).path
        started = time.perf_counter()
        status = 200
        content_type = "application/json"
        if path == "/metrics":
            body = generate_latest()
            content_type = CONTENT_TYPE_LATEST
        elif path == "/healthz":
            body = b'{"status":"ok"}'
        else:
            metric_path = path if path in ("/", "/work", "/error") else "other"
            if path == "/":
                payload = {"message": MESSAGE, "version": VERSION}
            elif path == "/work":
                time.sleep(0.1)
                payload = {"message": "Work completed", "version": VERSION}
            elif path == "/error":
                status, payload = 500, {"error": "Intentional demo failure"}
            else:
                status, payload = 404, {"error": "Not found"}
            body = json.dumps(payload).encode()
            REQUESTS.labels(metric_path, str(status)).inc()
            LATENCY.labels(metric_path).observe(time.perf_counter() - started)
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        print(json.dumps({"client": self.client_address[0], "request": fmt % args}), flush=True)


if __name__ == "__main__":
    print(f"Starting version {VERSION} on :8000", flush=True)
    ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
