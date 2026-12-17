# SPDX-License-Identifier: MPL-2.0
import json
import tempfile
import threading
import time
import unittest
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from unittest.mock import patch
from booking import Book, Conflict, handler, ThreadingHTTPServer
import resources


class BookingResources(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.book = Book(tmp.name+"/reservations.sqlite")
        self.start = int(time.time())+86400
        self.slots = [(self.start,self.start+1800),(self.start+3600,self.start+5400)]
        self.room = resources.create(self.book,"room")
        self.calendar = resources.create(self.book,"calendar")

    def page(self, manual=False):
        token,admin = self.book.create("booking","Prueba",1,self.slots,self.start,profile={"manual":manual})
        for secret in (self.room,self.calendar):
            resources.bind(self.book,secret,admin)
            resources.exchange(self.book,secret,dict(revision=0,ttl=600,busy=[]))
        return token,admin

    def test_conflict_frees_hold(self):
        token,admin = self.page(True)
        self.book.reply(token,"A",1,[1],"1",email="a@example.org")
        before = resources.exchange(self.book,self.room,{})
        self.assertEqual(before["reservations"][0]["state"],"pending")
        resources.exchange(self.book,self.calendar,dict(revision=1,ttl=600,busy=[list(self.slots[0])]))
        with self.assertRaises(Conflict):
            self.book.review(self.book.inbox(admin)[0]["code"],"approved")
        self.assertEqual(resources.exchange(self.book,self.room,{})["reservations"],[])
        with self.assertRaises(Conflict):
            self.book.reply(token,"B",1,[1],"2")
        self.book.reply(token,"B",1,[2],"3")
        with self.book.transaction() as con:
            self.assertEqual(con.execute("SELECT subject FROM mail").fetchall()[0][0],"Reserva rechazada")

    def test_atomic_mail_and_replay(self):
        token,admin = self.page()
        with patch("booking.hooks.enqueue",side_effect=RuntimeError):
            with self.assertRaises(RuntimeError):
                self.book.reply(token,"A",1,[1],"one",email="a@example.org")
        for secret in (self.room,self.calendar):
            self.assertEqual(resources.exchange(self.book,secret,{})["reservations"],[])
        with self.book.transaction() as con:
            self.assertEqual(con.execute("SELECT count(*) FROM mail").fetchone()[0],0)
        code = self.book.reply(token,"A",1,[1],"one",email="a@example.org")
        self.book.reply(token,"A",1,[2],"two",code)
        self.assertEqual(code,self.book.reply(token,"A",1,[1],"one",email="a@example.org"))
        self.assertEqual(self.book.export(admin)[0]["start"],self.slots[1][0])
        with self.assertRaises(Conflict):
            self.book.reply(token,"A",1,[1],"one",email="b@example.org")
        with self.assertRaises(ValueError):
            resources.exchange(self.book,self.room,dict(revision=1,ttl=30,busy=[list(self.slots[1])]))

    def test_offline_origin(self):
        token,_ = self.page()
        with patch("time.time",return_value=time.time()+601):
            with self.assertRaises(Conflict):
                self.book.reply(token,"A",1,[1],"one")
        with self.assertRaises(ValueError):
            resources.exchange(self.book,self.calendar,dict(revision=0,ttl=60,busy=[]))
        with self.assertRaises(PermissionError):
            resources.exchange(self.book,"bad",{})

    def test_remote_http(self):
        token,_ = self.page()
        server = ThreadingHTTPServer(("127.0.0.1",0),handler(self.book))
        thread = threading.Thread(target=server.serve_forever,args=(0.02,))
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        def post(secret,body):
            url = "http://127.0.0.1:%s/api/resource" % server.server_port
            req = Request(url,json.dumps(body).encode(),{"Authorization":"Bearer "+secret,"Content-Type":"application/json"})
            with urlopen(req,timeout=3) as reply:
                return json.load(reply)
        with self.assertRaises(HTTPError) as err:
            post("wrong",{})
        self.assertEqual(err.exception.code,403)
        err.exception.close()
        self.assertEqual(post(self.room,dict(revision=1,ttl=300,busy=[]))["revision"],2)
        self.book.reply(token,"Private",1,[1],"request")
        result = post(self.room,{})
        self.assertNotIn("Private",json.dumps(result))
        self.assertEqual(result["reservations"][0]["state"],"approved")

    def test_coverage_and_revocation(self):
        token,_ = self.page()
        resources.exchange(self.book,self.room,dict(revision=1,ttl=600,busy=[],coverage=list(self.slots[0])))
        with self.assertRaises(Conflict):
            self.book.reply(token,"A",1,[2],"1")
        with self.book.transaction() as con:
            source = resources.authorized(con,self.room)
            con.execute("UPDATE resources SET revoked=1 WHERE id=?",(source["id"],))
        with self.assertRaises(Conflict):
            self.book.reply(token,"A",1,[1],"1")
        with self.assertRaises(PermissionError):
            resources.exchange(self.book,self.room,{})

    def test_crash_after_draft(self):
        import mailbox_export
        from pathlib import Path
        token,admin = self.page()
        self.book.reply(token,"A",1,[1],"1",email="a@example.org")
        with tempfile.TemporaryDirectory() as folder:
            original = mailbox_export.write_draft
            def interrupted(*args):
                original(*args)
                raise OSError("reinicio")
            with patch("mailbox_export.write_draft",interrupted):
                with self.assertRaises(OSError):
                    mailbox_export.export(self.book,admin,folder)
            self.assertEqual(mailbox_export.export(self.book,admin,folder),1)
            self.assertEqual(mailbox_export.export(self.book,admin,folder),0)
            self.assertEqual(len(list(Path(folder).glob("*.eml"))),1)
