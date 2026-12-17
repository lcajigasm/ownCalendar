# SPDX-License-Identifier: MPL-2.0
from pathlib import Path
import tempfile
import unittest
from booking import Book
from snapshot import copy_database
from hooks import history
import inbound


class RestoreTests(unittest.TestCase):
    def test_booking_restore(self):
        with tempfile.TemporaryDirectory() as folder:
            original, backup, restored = [Path(folder)/n for n in ("live","backup","restored")]
            live = Book(original)
            token, admin = live.create("rsvp","Evento",2,[(4102444800,4102448400)],4102441200)
            live.reply(token,"Demo",1,[1],"uid")
            before = live.export(admin)
            copy_database(original, backup)
            live.revoke(admin)
            with self.assertRaises(FileExistsError):
                copy_database(original, backup)
            copy_database(backup, restored)
            self.assertEqual(Book(restored).export(admin), before)
            self.assertEqual(len(history(Book(restored),admin)),2)
            self.assertEqual(restored.stat().st_mode & 0o077,0)

    def test_mail_restore(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/"mail"
            with inbound.database(path) as con:
                addr, owner = inbound.register(con, "example.org")
                inbound.receive(con,addr,b"Subject: Hola\n\nTarea llamar")
            copy_database(path, path.with_suffix(".backup"))
            with inbound.database(path.with_suffix(".backup")) as con:
                self.assertEqual(len(inbound.manage(con,owner,"review")),1)
            path.write_bytes(b"")
            with self.assertRaises(ValueError):
                copy_database(path, Path(folder)/"bad")
            self.assertFalse((Path(folder)/"bad").exists())
