# SPDX-License-Identifier: MPL-2.0
from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.request import urlopen

from booking import Book, Conflict, handler, ThreadingHTTPServer
import google_availability as google
import resources


class GoogleAvailability(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "reservations.sqlite"
        self.book = Book(self.path)
        self.calendar = "private@example.org"
        self.start = int(time.time()) + 86400
        self.end = self.start + 7200
        self.token, self.admin = self.book.create("booking", "Page", 1, [
            (self.start, self.start + 1800), (self.end - 1800, self.end)], self.start)
        self.key = resources.create(self.book, "calendar")
        resources.bind(self.book, self.key, self.admin)

    def stamp(self, value):
        return datetime.fromtimestamp(value, timezone.utc).isoformat()

    def fixture(self):
        return {"kind": "calendar#freeBusy", "timeMin": self.stamp(self.start),
                "timeMax": self.stamp(self.end), "calendars": {self.calendar: {"busy": [
                    {"start": self.stamp(self.start + 0.9), "end": self.stamp(self.start + 90.1)}
                ]}}}

    def refresh(self):
        return google.refresh(self.book, self.key, "test-secret", self.calendar)

    @patch("google_availability.HTTPSConnection")
    def test_remote_busy_only(self, factory):
        connection = factory.return_value
        reply = connection.getresponse.return_value
        reply.status = 200
        reply.read.return_value = json.dumps(self.fixture()).encode()
        result = self.refresh()
        self.assertEqual(result["revision"], 1)
        self.assertEqual(result["expires"] - result["updated"], 300)
        factory.assert_called_once_with("www.googleapis.com", timeout=10)
        args, kwargs = connection.request.call_args
        self.assertEqual(args, ("POST", "/calendar/v3/freeBusy"))
        self.assertEqual(kwargs["headers"]["Authorization"], "Bearer test-secret")
        self.assertEqual(json.loads(kwargs["body"]), {"timeMin": self.stamp(self.start),
                         "timeMax": self.stamp(self.end), "items": [{"id": self.calendar}]})
        connection.close.assert_called_once()
        with self.book.transaction() as con:
            self.assertEqual(tuple(con.execute("SELECT start,finish FROM occupied").fetchone()),
                             (self.start, self.start + 91))
        with self.assertRaises(Conflict):
            self.book.reply(self.token, "A", 1, [1], "one")
        self.book.reply(self.token, "B", 1, [2], "two")
        self.assertNotIn(self.calendar.encode(), self.path.read_bytes())
        self.assertNotIn(b"test-secret", self.path.read_bytes())

    @patch("google_availability.HTTPSConnection")
    def test_http_errors_expire_before_retry(self, factory):
        response = factory.return_value.getresponse.return_value
        for code in (302, 401, 403, 429, 503):
            response.status = 200
            response.read.return_value = json.dumps(self.fixture()).encode()
            self.refresh()
            response.status = code
            with self.assertRaises(ValueError):
                self.refresh()
            with self.assertRaises(Conflict):
                self.book.reply(self.token, "A", 1, [2], "two")
        self.assertEqual(factory.call_count, 10)

    def test_incomplete_or_stale_response(self):
        error = {"errors": [{"reason": "notFound"}], "busy": []}
        for change in ({"calendars": {}}, {"calendars": {self.calendar: error}},
                       {"timeMax": self.stamp(self.end - 1)}, {"groups": {"x": {}}},
                       {"calendars": {self.calendar: {"busy": [{"start": "yesterday"}]}}}):
            with patch.object(google, "query", return_value=self.fixture() | change):
                with self.assertRaises(ValueError):
                    self.refresh()
        with patch.object(google, "query", return_value=self.fixture()), \
                patch("time.time", side_effect=[self.start-500, self.start-500, self.start-50, self.start-50]):
            with self.assertRaises(ValueError):
                self.refresh()

    def test_late_failure_preserves_fresh_copy(self):
        def replace_then_timeout(*args):
            resources.exchange(self.book, self.key, {"revision": 0, "busy": [], "ttl": 120})
            raise TimeoutError
        with patch.object(google, "query", side_effect=replace_then_timeout):
            with self.assertRaises(ValueError):
                self.refresh()
        self.book.reply(self.token, "A", 1, [1], "one")
        self.assertEqual(resources.exchange(self.book, self.key, {})["revision"], 1)

    def test_expiry_without_publisher(self):
        room = resources.create(self.book, "room")
        resources.bind(self.book, room, self.admin)
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler(self.book))
        thread = threading.Thread(target=server.serve_forever, args=(0.02,))
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)

        def page():
            with urlopen(f"http://127.0.0.1:{server.server_port}/{self.token}", timeout=5) as response:
                return response.read().decode()

        with patch.object(google, "query", return_value=self.fixture()):
            self.refresh()
        self.assertIn("Reservas suspendidas", page())
        # The publisher has exited before the visitor opens the form.
        origin = f"http://127.0.0.1:{server.server_port}"
        publisher = """import json, sys
from urllib.request import Request, urlopen
key = sys.stdin.read()
request = Request(sys.argv[1] + '/api/resource',
                  json.dumps(dict(revision=0, ttl=3, busy=[])).encode(),
                  {'Authorization': 'Bearer ' + key, 'Content-Type': 'application/json'})
with urlopen(request, timeout=5) as response:
    print(response.read().decode())
"""
        result = subprocess.run([sys.executable, "-c", publisher, origin], input=room,
                                capture_output=True, text=True, timeout=10, check=True)
        status = json.loads(result.stdout)
        form = page()
        self.assertNotIn("Reservas suspendidas", form)
        with patch("time.time", return_value=status["updated"] - 60):
            self.assertIn("Reservas suspendidas", page())
            with self.assertRaises(Conflict):
                self.book.reply(self.token, "A", 1, [2], "clock")
        self.assertIn('name="slot" value="2"', form)
        self.assertNotIn('name="slot" value="1"', form)
        time.sleep(max(0, status["expires"] - time.time()) + 0.1)
        self.assertIn("Reservas suspendidas", page())
        request = b"name=Test&request=two&slot=2"
        with self.assertRaises(HTTPError) as error:
            urlopen(origin + "/" + self.token, request, timeout=5)
        self.assertEqual(error.exception.code, 409)
        error.exception.close()
        self.assertEqual(self.book.export(self.admin), [])
        resources.exchange(self.book, room, {"revision": 1, "ttl": 120, "busy": []})
        with urlopen(origin + "/" + self.token, request, timeout=5) as response:
            self.assertEqual(response.status, 200)
        self.assertEqual(len(self.book.export(self.admin)), 1)
