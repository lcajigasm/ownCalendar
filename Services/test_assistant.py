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
