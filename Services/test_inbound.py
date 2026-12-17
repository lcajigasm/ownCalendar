# SPDX-License-Identifier: MPL-2.0
from email.message import EmailMessage
import unittest
import inbound


class MailTests(unittest.TestCase):
    def test_pipe(self):
        with inbound.database(":memory:") as con:
            address, owner = inbound.register(con, "example.org")
            _, other = inbound.register(con, "example.org")
            msg = EmailMessage()
            msg["Message-ID"] = "<one@example.org>"
            msg.set_content("Tarea comprar café\nLlamar mañana a las 10:00")
            msg.add_attachment(b"BEGIN:VCALENDAR\nEND:VCALENDAR", maintype="text",
                               subtype="calendar", filename="meeting.ics")
            msg.add_attachment(b"private", maintype="application", subtype="pdf", filename="../file.pdf")
            raw = msg.as_bytes()
            self.assertTrue(inbound.receive(con, address, raw))
            self.assertFalse(inbound.receive(con, address, raw))
            draft, = inbound.manage(con,owner,"review")
            self.assertEqual([i["kind"] for i in draft["items"]], ["task","event","ics"])
            self.assertNotIn("private", str(draft))
            self.assertEqual(len(draft["attachments"]), 1)
            self.assertEqual(inbound.manage(con,other,"review"), [])
            inbound.manage(con,owner,"discard",draft["id"])
            self.assertEqual(inbound.manage(con,owner,"review"), [])
            inbound.manage(con,owner,"revoke")
            with self.assertRaises(ValueError):
                inbound.receive(con,address,raw)
            with self.assertRaises(ValueError):
                inbound.manage(con,owner,"review")
