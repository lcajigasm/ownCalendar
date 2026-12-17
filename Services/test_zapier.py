# SPDX-License-Identifier: MPL-2.0
import json
import unittest
from unittest.mock import patch

import hooks
import zapier
from booking import Book
from tempfile import TemporaryDirectory


class ZapierTests(unittest.TestCase):
    def test_delivery(self):
        requests = []
        def receiver(url, payload, headers):
            requests.append(dict(raw=payload.decode(), timestamp=headers["X-OwnCalendar-Time"],
                                 signature=headers["X-OwnCalendar-Signature"], secret="test",
                                 key=headers["Idempotency-Key"]))
            return 503 if len(requests) == 1 else 200

        with TemporaryDirectory() as folder, patch("hooks.time.time", return_value=1000):
            book = Book(folder+"/test.sqlite")
            _, admin = book.create("rsvp", "Private", 2, [(2000, 2100)], 1900)
            for now in [1000, 1031]:
                self.assertTrue(hooks.deliver(book, admin, "https://example.invalid", "test",
                                              transport=receiver, now=now))
        first, retry = [zapier.verify(req, 1031) for req in requests]
        self.assertEqual(first, retry)
        self.assertEqual(first["event"], "page.created")
        self.assertEqual(json.loads(first["payload"]), {"kind": "rsvp"})
        for change in (dict(raw="{}"), dict(signature=""), dict(key="other"), dict(secret="")):
            with self.assertRaises(ValueError):
                zapier.verify({**requests[0], **change}, 1031)
        with self.assertRaises(ValueError):
            zapier.verify(requests[0], 1301)
