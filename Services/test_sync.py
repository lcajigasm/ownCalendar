# SPDX-License-Identifier: MPL-2.0
import base64
from concurrent.futures import ThreadPoolExecutor
import json
import tempfile
import threading
import unittest
from unittest.mock import patch
from urllib.request import Request,urlopen
from urllib.error import HTTPError
from uuid import uuid4

from sync_server import Origin,handler,ThreadingHTTPServer


class SyncTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.origin=Origin(temp.name+"/sync.sqlite")
        self.account,self.key=self.origin.register()
        server=ThreadingHTTPServer(("127.0.0.1",0),handler(self.origin))
        self.url="http://127.0.0.1:"+str(server.server_port)
        thread=threading.Thread(target=server.serve_forever,args=(0.02,))
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        self.a=self.post("session",self.key)["token"]
        self.b=self.post("session",self.key)["token"]

    def post(self,path,key,**data):
        req=Request(self.url+"/"+path,json.dumps(data).encode(),{"Authorization":"Bearer "+key})
        try:
            with urlopen(req,timeout=5) as response:
                return json.load(response)
        except HTTPError as error:
            error.close()
            raise

    def write(self,uid=None,expected=0):
        return dict(operation=str(uuid4()),object=uid or str(uuid4()),expected=expected,
                    payload=base64.b64encode(b"item").decode())

    def test_calendar_grants(self):
        def client():
            uid,key = self.origin.register()
            return uid,self.post("session",key)["token"]
        delegate,d = client()
        editor,e = client()
        reader,r = client()
        def share(token,action,**kw):
            return self.post("sharing",token,action=action,**kw)
        def denied(token,action,**kw):
            with self.assertRaises(HTTPError) as err:
                share(token,action,**kw)
            self.assertEqual(err.exception.code,403)
        def event(title,private,uid=None,expected=0):
            change = self.write(uid,expected)
            change["payload"] = base64.b64encode(json.dumps(
                dict(title=title,confidential=private,hidden=False,unknown="keep")).encode()).decode()
            self.post("write",self.a,**change)
            return change["object"]
        first = event("Public",False)
        private = event("Private",True)
        parent = share(self.a,"grant",calendar=self.account,recipient=delegate,role="delegate")["id"]
        child = share(d,"grant",calendar=self.account,recipient=editor,role="editor")["id"]
        denied(d,"grant",calendar=self.account,recipient=reader,role="delegate")
        denied(e,"grant",calendar=self.account,recipient=reader,role="reader")
        denied(r,"read",id=child)
        denied(e,"rename",id=child,object=private,expected=2,title="hidden")
        publication = share(self.a,"publish",calendar=self.account)
        subscription = share(r,"subscribe",code=publication["code"])["id"]
        self.assertNotIn(publication["code"],json.dumps(share(self.a,"list")))
        self.assertEqual([x["object"] for x in share(r,"read",id=subscription)["items"]],[first])
        denied(r,"rename",id=subscription,object=first,expected=1,title="no")
        share(e,"rename",id=child,object=first,expected=1,title="Edited")
        with self.assertRaises(HTTPError) as err:
            share(e,"rename",id=child,object=first,expected=1,title="stale")
        self.assertEqual(err.exception.code,409)
        changed = self.post("changes",self.a,cursor=2)["changes"][0]
        row = json.loads(base64.b64decode(changed["payload"]))
        self.assertEqual((row["unknown"],row["title"]),("keep","Edited"))
        event("Now private",True,first,3)
        self.assertEqual(share(r,"read",id=subscription)["items"],[])
        denied(e,"rename",id=child,object=first,expected=4,title="leak")
        share(self.a,"revoke",id=parent)
        denied(d,"read",id=parent)
        denied(e,"read",id=child)
        self.assertEqual(share(e,"list")["grants"],[])
        share(self.a,"revoke",id=publication["id"])
        denied(r,"subscribe",code=publication["code"])
        denied(r,"read",id=subscription)

    def test_private_page_and_stale_subscription(self):
        uid,key = self.origin.register()
        reader = self.post("session",key)["token"]
        access = self.post("sharing",self.a,action="grant",calendar=self.account,
                           recipient=uid,role="reader")["id"]
        for n in range(52):
            item = self.write()
            item["payload"] = base64.b64encode(json.dumps(dict(
                title="Prueba",confidential=n<51,hidden=False)).encode()).decode()
            self.post("write",self.a,**item)
        page = self.post("sharing",reader,action="read",id=access,cursor=0)
        self.assertEqual((page["items"],page["cursor"],page["more"]),([],51,True))
        last = self.post("sharing",reader,action="read",id=access,cursor=51,revision=52)
        self.assertEqual([x["object"] for x in last["items"]],[item["object"]])
        deletion = self.write(item["object"],52)
        deletion["payload"] = None
        self.post("write",self.a,**deletion)
        with self.assertRaises(HTTPError) as err:
            self.post("sharing",reader,action="read",id=access,cursor=51,revision=52)
        self.assertEqual(err.exception.code,409)
        self.assertEqual(self.post("sharing",reader,action="read",id=access,cursor=51)["items"],[])

    def test_paging_and_isolation(self):
        for _ in range(52):
            self.post("write",self.a,**self.write())
        page=self.post("changes",self.b,cursor=0)
        self.assertEqual((page["cursor"],page["more"]),(50,True))
        self.assertEqual(self.post("changes",self.b,cursor=50)["cursor"],52)
        other=self.post("session",self.origin.register()[1])["token"]
        self.assertEqual(self.post("changes",other,cursor=0)["changes"],[])

    def test_lost_reply_and_conflict(self):
        change=self.write()
        self.post("write",self.a,**change)
        self.assertEqual(self.post("write",self.a,**change)["seq"],1)
        def attempt(token):
            try:
                return self.post("write",token,**self.write(change["object"],1))["seq"]
            except HTTPError as err:
                return err.code
        with ThreadPoolExecutor(2) as pool:
            self.assertEqual(sorted(pool.map(attempt,[self.a,self.b])),[2,409])
        deletion=self.write(change["object"],2)
        deletion["payload"]=None
        self.post("write",self.a,**deletion)
        self.assertIsNone(self.post("changes",self.b,cursor=2)["changes"][0]["payload"])

    def test_renewal_quota_rotation(self):
        import time
        with patch("sync_server.time.time",return_value=time.time()+1000):
            with self.assertRaises(HTTPError) as err:
                self.post("changes",self.a,cursor=0)
            self.assertEqual(err.exception.code,401)
            self.post("session",self.key)
        new=self.origin.rotate(self.account)
        for path,token in [("changes",self.b),("session",self.key)]:
            with self.assertRaises(HTTPError) as err:
                self.post(path,token,cursor=0)
            self.assertEqual(err.exception.code,401)
        self.post("session",new)
        self.origin.limit=0
        with self.assertRaises(HTTPError) as err:
            self.post("session",new)
        self.assertEqual(err.exception.code,429)
        self.assertGreater(int(err.exception.headers["Retry-After"]),0)

    def test_change_notification(self):
        notified=threading.Event()
        wait=self.origin.changed.wait
        def observed_wait(timeout):
            notified.set()
            return wait(timeout)
        with patch.object(self.origin.changed,"wait",observed_wait):
            with ThreadPoolExecutor(1) as pool:
                watcher=pool.submit(self.post,"watch",self.b,cursor=0)
                self.assertTrue(notified.wait(2))
                self.post("write",self.a,**self.write())
                self.assertEqual(watcher.result(timeout=3),{"cursor":1})
