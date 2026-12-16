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
