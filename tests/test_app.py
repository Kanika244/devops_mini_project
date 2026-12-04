import io
import json
import unittest

from app import Handler


class Connection:
    """Exercise the real HTTP request parser without opening a network port."""
    def __init__(self, path):
        self.request = io.BytesIO(f"GET {path} HTTP/1.0\r\nHost: localhost\r\n\r\n".encode())
        self.response = io.BytesIO()

    def makefile(self, *args, **kwargs):
        return self.request

    def sendall(self, data):
        self.response.write(data)


class AppTests(unittest.TestCase):
    def get(self, path):
        connection = Connection(path)
        Handler(connection, ("127.0.0.1", 12345), None)
        headers, body = connection.response.getvalue().split(b"\r\n\r\n", 1)
        return int(headers.split(b" ", 2)[1]), body

    def test_home(self):
        status, body = self.get("/")
        self.assertEqual(status, 200)
        self.assertIn("message", json.loads(body))
        self.assertIn("version", json.loads(body))

    def test_health(self):
        self.assertEqual(self.get("/healthz"), (200, b'{"status":"ok"}'))

    def test_work(self):
        status, body = self.get("/work")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body)["message"], "Work completed")

    def test_error_is_counted(self):
        self.assertEqual(self.get("/error")[0], 500)
        status, body = self.get("/metrics")
        self.assertEqual(status, 200)
        self.assertIn(b'app_requests_total{path="/error",status="500"}', body)

    def test_unknown_paths_use_bounded_label(self):
        self.assertEqual(self.get("/does-not-exist")[0], 404)
        body = self.get("/metrics")[1]
        self.assertIn(b'path="other",status="404"', body)
        self.assertNotIn(b'path="/does-not-exist"', body)

    def test_query_string_does_not_change_route(self):
        self.assertEqual(self.get("/?test=1")[0], 200)


if __name__ == "__main__":
    unittest.main()
