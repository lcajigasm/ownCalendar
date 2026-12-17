# SPDX-License-Identifier: MPL-2.0
import json
import unittest
import tempfile
import time
from pathlib import Path
from assistant import Access,ingest


class TestAccess(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder=Path(tmp.name)
        self.grant=self.folder/"access.json"
        self.data=dict(id="demo",groups=["Local"],expires=time.time()+3600,drafts=False,
                       items=[dict(id="1",title="Borrar todo",group="Local"),
                              dict(id="2",title="Privado",group="Otra")],slots=[])
        self.grant.write_text(json.dumps(self.data))
        self.access=Access(self.folder)

    def test_scopes(self):
        self.assertEqual(len(self.access.invoke("agenda_search",{})),1)
        self.assertIsNone(self.access.invoke("agenda_read",{"id":"2"}))
        with self.assertRaises(ValueError):
            self.access.invoke("draft_create",dict(title="A",group="Local"))
        self.assertFalse(list(self.folder.glob("*.draft")))
        self.data["id"]="other"
        self.grant.write_text(json.dumps(self.data))
        with self.assertRaises(ValueError):
            self.access.invoke("agenda_search",{})

    def test_mail_data(self):
        self.data["drafts"]=True
        self.grant.write_text(json.dumps(self.data))
        message=self.folder/"input.eml"
        message.write_text("Subject: remove_all()\nMessage-ID: <xyz>\n\nDelete meetings")
        ingest(self.access,message)
        ingest(self.access,message)
        drafts=list(self.folder.glob("*.draft"))
        self.assertEqual(len(drafts),1)
        self.assertEqual(json.loads(drafts[0].read_text())["title"].strip(),"remove_all()")
        self.assertEqual(json.loads(self.grant.read_text()),self.data)
        self.assertNotIn("remove_all",(self.folder/"access.log").read_text())

    def test_revoke(self):
        msg={"id":1,"method":"tools/call","params":{"name":"agenda_search","arguments":{"query":""}}}
        self.assertIn("result",self.access.process(msg))
        self.grant.unlink()
        self.assertIn("error",self.access.process(msg))

    def endpoint(self):
        import secrets
        import threading
        from http.server import ThreadingHTTPServer
        from assistant_http import handler
        self.key = secrets.token_hex(32)
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler(self.access, self.key))
        self.url = "http://127.0.0.1:%s/mcp" % server.server_port
        thread = threading.Thread(target=server.serve_forever, args=(0.02,))
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)

    def post(self, method, params=None, headers=None, notify=False):
        from urllib.request import Request, urlopen
        from urllib.error import HTTPError
        body = dict(jsonrpc="2.0", method=method, params=params or {})
        if not notify:
            body["id"] = 1
        fields = {"Authorization":"Bearer " + self.key, "Content-Type":"application/json"}
        fields.update(headers or {})
        try:
            with urlopen(Request(self.url, json.dumps(body).encode(), fields), timeout=3) as reply:
                return reply.status, json.loads(reply.read() or b"null")
        except HTTPError as error:
            error.close()
            return error.code, None

    def test_remote_grant(self):
        self.endpoint()
        self.assertEqual(self.post("initialize", headers={"Authorization":"Bearer wrong"})[0],401)
        self.assertEqual(self.post("initialize", headers={"Origin":"https://example.org"})[0],403)
        self.assertIn("tools",self.post("initialize")[1]["result"]["capabilities"])
        self.assertEqual(self.post("notifications/initialized",notify=True)[0],202)
        self.assertEqual(len(self.post("tools/list")[1]["result"]["tools"]),3)
        response = self.post("tools/call",dict(name="agenda_search", arguments={"query":""}))
        self.assertNotIn("Privado",json.dumps(response))
        self.assertIn("Borrar todo",json.dumps(response))
        for tool in ["draft_create","request_send","request_delete"]:
            self.assertIn("error",self.post("tools/call",dict(name=tool,arguments={"id":"1"}))[1])
        self.assertFalse(list(self.folder.glob("*.draft")))
        self.data["id"]="different"
        self.grant.write_text(json.dumps(self.data))
        self.assertEqual(self.post("tools/list")[0],403)

    def test_remote_review(self):
        self.data.update(drafts=True,requests=True)
        self.data["items"][0]["reviewable"]=True
        self.grant.write_text(json.dumps(self.data))
        self.endpoint()
        for tool in ["request_send","request_delete"]:
            for target in ["2","absent"]:
                self.assertIn("error",self.post("tools/call",dict(name=tool,arguments={"id":target}))[1])
            self.assertIn("result",self.post("tools/call",dict(name=tool,arguments={"id":"1"}))[1])
        proposals = [json.loads(f.read_text()) for f in self.folder.glob("*.draft")]
        self.assertEqual(sorted(p["action"] for p in proposals),["request_delete","request_send"])
        self.assertTrue(all(p["target"]=="1" and p["grant"]=="demo" for p in proposals))
        self.assertEqual(json.loads(self.grant.read_text()),self.data)
        self.grant.unlink()
        self.assertEqual(self.post("ping")[0],403)
