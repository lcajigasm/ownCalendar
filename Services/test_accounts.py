# SPDX-License-Identifier: MPL-2.0
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import tempfile
import threading
import time
import unittest
from unittest.mock import patch
from urllib.request import Request, urlopen
from urllib.error import HTTPError

import accounts
from booking import Book, ThreadingHTTPServer, handler
import resources
import teams
import worker


class Accounts(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.book = Book(str(self.folder/"test.sqlite"))
        self.owner = teams.manage(self.book,"create")
        self.key = self.owner["secret"]
        self.editor = teams.manage(self.book,"invite",self.key,"editor")
        self.start = int(time.time())+86400
        self.config = dict(kind="booking", title="Consulta", capacity=1,
                           slots=[[self.start,self.start+1800]], closes=self.start)
        teams.manage(self.book,"save",self.key,"consulta",self.config)

    def call(self,action,key=None,confirm=""):
        return accounts.account(self.book,action,key or self.key,confirm)

    def test_expiry_revocation_and_removal(self):
        session = self.call("login")
        key = session["session"]
        self.assertEqual(teams.manage(self.book,"list",key),["consulta"])
        with self.assertRaises(PermissionError):
            self.call("login",key)
        with patch("time.time",return_value=session["expires"]):
            with self.assertRaises(PermissionError):
                teams.manage(self.book,"list",key)
        editor = self.call("login",self.editor["secret"])["session"]
        teams.manage(self.book,"remove",self.key,self.editor["member"])
        for action,secret in [("export",editor),("recover",self.editor["recovery"])]:
            with self.assertRaises(PermissionError):
                self.call(action,secret)
        self.call("logout-all")
        with self.assertRaises(PermissionError):
            self.call("export",key)

    def test_recovery_is_atomic(self):
        old = self.call("login")["session"]
        def recover(_):
            try:
                return self.call("recover",self.owner["recovery"])
            except PermissionError:
                return None
        with ThreadPoolExecutor(4) as pool:
            result = [r for r in pool.map(recover,range(4)) if r]
        self.assertEqual(len(result),1)
        for key in (old,self.key):
            with self.assertRaises(PermissionError):
                self.call("export",key)
        with self.book.transaction() as con:
            self.assertFalse(any(k in "\n".join(con.iterdump()) for k in result[0].values() if k != self.owner["member"]))
        self.assertEqual(self.call("export",result[0]["secret"])["templates"]["consulta"],self.config)
        self.call("recover",result[0]["recovery"])

    def test_erase_team_isolation(self):
        other = teams.manage(self.book,"create")["secret"]
        teams.manage(self.book,"save",other,"consulta",self.config)
        second = teams.publish(self.book,other,"consulta")
        page = teams.publish(self.book,self.editor["secret"],"consulta")
        room = resources.create(self.book,"room")
        resources.bind(self.book,room,page["admin"])
        resources.bind(self.book,room,second["admin"])
        resources.exchange(self.book,room,dict(revision=0,ttl=600,busy=[]))
        code = self.book.reply(page["token"],"Visita",1,[2],"visit",email="a@example.org",note="nota")
        session = self.call("login")
        archive = self.call("export")
        self.assertEqual(archive["pages"][0]["answers"][0]["note"],"nota")
        for value in (page["token"],page["admin"],code,session["session"],self.key,self.owner["recovery"]):
            self.assertNotIn(value,json.dumps(archive))
        self.assertEqual(self.call("export",other)["pages"][0]["answers"],[])
        with self.assertRaises(ValueError):
            self.call("erase",other,archive["team"])
        with self.assertRaises(PermissionError):
            self.call("erase",session["session"],archive["team"])
        self.call("erase",self.key,archive["team"])
        with self.book.transaction() as con:
            self.assertEqual(con.execute("PRAGMA foreign_key_check").fetchall(),[])
            dump = "\n".join(con.iterdump())
            for value in ("Visita","a@example.org",code,page["token"],self.owner["member"]):
                self.assertNotIn(value,dump)
        self.book.reply(second["token"],"Otra",1,[1],"visit")
        self.assertEqual(len(resources.exchange(self.book,room,{})["reservations"]),1)

    def test_member_deletion(self):
        teams.publish(self.book,self.key,"consulta")
        teams.publish(self.book,self.editor["secret"],"consulta")
        record = self.call("export",self.editor["secret"])
        self.assertNotIn("templates",record)
        self.assertEqual(len(record["pages"]),1)
        self.call("erase",self.editor["secret"],record["member"])
        self.assertEqual(len(self.call("export")["pages"]),1)
        with self.assertRaises(PermissionError):
            self.call("recover",self.editor["recovery"])

    def test_http_lifecycle(self):
        with ThreadingHTTPServer(("127.0.0.1",0),handler(self.book)) as server:
            thread = threading.Thread(target=server.serve_forever)
            thread.start()
            def post(action, key, status=200, name="", **headers):
                req = Request(f"http://127.0.0.1:{server.server_port}/api/account",
                              json.dumps(dict(action=action,name=name)).encode(),
                              {"Content-Type":"application/json","Authorization":"Bearer "+key,**headers})
                try:
                    resp = urlopen(req,timeout=4)
                except HTTPError as exc:
                    resp = exc
                with resp:
                    self.assertEqual(resp.status,status)
                    self.assertEqual(resp.headers["Cache-Control"],"no-store")
                    return json.load(resp)
            try:
                post("login",self.key,401,Origin="https://example.org")
                key = post("login",self.key)["session"]
                self.assertEqual(post("list",key),["consulta"])
                self.assertEqual(len(post("members",key)),2)
                post("members",self.editor["secret"],403)
                self.assertEqual(post("read",key,name="consulta"),self.config)
                self.assertIn("admin",post("publish",key,name="consulta"))
                reader = teams.manage(self.book,"invite",self.key,"reader")
                post("publish",reader["secret"],403,name="consulta")
                post("logout",key)
                post("export",key,403)
                rotated = post("recover",self.owner["recovery"])
                post("login",self.key,403)
                post("login",rotated["secret"])
            finally:
                server.shutdown()
                thread.join()

    def test_worker_updates_and_revocation(self):
        page = teams.publish(self.book,self.key,"consulta")
        receipt = self.book.reply(page["token"],"Invitado",1,[1],"one",email="a@example.org")
        admin = page["admin"]
        worker.run(self.book,admin,self.folder,0,True)
        path, = self.folder.rglob("*.ics")
        self.assertIn("BEGIN:VEVENT",path.read_text())
        self.assertNotIn("Invitado",path.read_text())
        self.assertFalse(worker.refresh(self.book,admin,self.folder))
        self.assertEqual(len(list(self.folder.rglob("*.eml"))),1)
        self.book.reply(page["token"],"Invitado",0,[1],"two",receipt)
        worker.run(self.book,admin,self.folder,0,True)
        self.assertNotIn("BEGIN:VEVENT",path.read_text())
        self.book.revoke(admin)
        with self.assertRaises(ValueError):
            worker.run(self.book,admin,self.folder,0)
        self.assertFalse(path.exists())
