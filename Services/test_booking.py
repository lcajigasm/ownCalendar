# SPDX-License-Identifier: MPL-2.0
import os
import tempfile
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from booking import Book, Conflict


class BookingTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.book = Book(os.path.join(directory.name, "data"))
        self.start = int(time.time())+86400
        self.slots = [(self.start, self.start+3600), (self.start+3600, self.start+7200)]

    def create(self, kind, capacity=1):
        slots = self.slots[:1] if kind == "rsvp" else self.slots
        return self.book.create(kind, "Test", capacity, slots, self.start)

    def test_race(self):
        page, admin = self.create("booking")
        def reserve(name):
            try:
                return self.book.reply(page, name, 1, [1], name)
            except Conflict:
                return None
        with ThreadPoolExecutor(max_workers=2) as pool:
            result = list(pool.map(reserve, ["A", "B"]))
        self.assertEqual(result.count(None), 1)
        self.assertEqual(len(self.book.export(admin)), 1)
        winner = self.book.export(admin)[0]["name"]
        self.assertIn(reserve(winner), result)
        other, _ = self.create("booking")
        with self.assertRaises(Conflict):
            self.book.reply(other,"C",1,[3],"c")

    def test_rsvp(self):
        page, admin = self.create("rsvp", 3)
        receipt = self.book.reply(page,"A",2,[1],"1")
        self.book.reply(page,"B",1,[1],"2")
        with self.assertRaises(Conflict):
            self.book.reply(page,"A",3,[1],"3",receipt)
        self.assertEqual(sum(r["seats"] for r in self.book.export(admin)),3)
        self.book.reply(page,"A",0,[1],"4",receipt)
        self.assertEqual(sum(r["seats"] for r in self.book.export(admin)),1)
        self.book.revoke(admin)
        with self.assertRaises(Conflict):
            self.book.reply(page,"C",1,[1],"5")

    def test_poll(self):
        page, admin = self.create("poll")
        self.book.reply(page,"A",1,[1,2],"1")
        self.book.reply(page,"B",1,[2],"2")
        self.assertEqual(self.book.decide(admin),2)
        with self.assertRaises(Conflict):
            self.book.decide(admin,1)
        with self.assertRaises(Conflict):
            self.book.reply(page,"C",1,[1],"3")

    def test_isolation(self):
        first, admin = self.create("rsvp")
        second, _ = self.create("rsvp")
        receipt = self.book.reply(second,"Private",1,[2],"secret")
        with self.assertRaises(Conflict):
            self.book.reply(first,"A",1,[1],"1",receipt)
        self.assertEqual(self.book.export(admin),[])

    def test_form(self):
        import re
        import threading
        import urllib.request
        from http.server import ThreadingHTTPServer
        from booking import handler
        token, admin = self.create("rsvp")
        with ThreadingHTTPServer(("127.0.0.1",0), handler(self.book)) as server:
            thread = threading.Thread(target=server.serve_forever)
            thread.start()
            try:
                url = f"http://127.0.0.1:{server.server_port}/{token}"
                with urllib.request.urlopen(url,timeout=3) as response:
                    form = response.read().decode()
                request = re.search('name="request" value="([^"]+)"',form)[1]
                data = f"name=Ana&seats=1&slot=1&request={request}".encode()
                with urllib.request.urlopen(url,data,timeout=3) as response:
                    link = re.search('href="([^"]+)"',response.read().decode())[1]
                with urllib.request.urlopen(urllib.parse.urljoin(url,link),timeout=3) as response:
                    self.assertIn('value="Ana"',response.read().decode())
                self.assertEqual(self.book.export(admin)[0]["name"],"Ana")
            finally:
                server.shutdown()
                thread.join()

    def test_schedule(self):
        from policies import candidate_slots
        from datetime import datetime,timezone
        base = int(datetime(2026,1,5,8,tzinfo=timezone.utc).timestamp())
        slots = candidate_slots(dict(zone="UTC",days=3,week={"1":[[540,660]],"2":[[540,660]]},
                                     lead=80,step=30,duration=30,margin=10,
                                     busy=[[base+7200,base+9000]],
                                     vacations=[["2026-01-06","2026-01-06"]],
                                     exceptions={"2026-01-07":[[600,630]]}),base)
        self.assertEqual(slots,[(base+2*86400+7200,base+2*86400+9000)])

    def test_private_poll(self):
        token,admin=self.book.create("poll","Secret",1,self.slots,self.start,profile={"private":True})
        other,_=self.create("booking")
        with self.assertRaises(Conflict):
            self.book.reply(token,"A",1,[1],"1")
        _,code=self.book.invite(admin)
        self.book.reply(token,"A",1,[1],"1",code)
        self.book.reply(token,"A",1,[2],"2",code)
        self.assertEqual(len(self.book.export(admin)),1)
        with self.assertRaises(Conflict):
            self.book.reply(other,"B",1,[3],"3")
        self.assertEqual(self.book.decide(admin),2)
        self.book.reply(other,"B",1,[3],"3")
        with self.assertRaises(Conflict):
            self.book.reply(other,"C",1,[4],"4")

    def test_daily_and_stale(self):
        day = (self.start//86400+1)*86400
        slots = [(day,day+3600),(day+3600,day+7200)]
        token,_=self.book.create("booking","A",1,slots,day,profile={"daily":1})
        self.book.reply(token,"A",1,[1],"1")
        with self.assertRaises(Conflict):
            self.book.reply(token,"B",1,[2],"2")
        stale,_=self.book.create("booking","B",1,slots,day,profile={"validUntil":1})
        with self.assertRaises(Conflict):
            self.book.reply(stale,"C",1,[4],"3")

    def test_signed_delivery(self):
        import hooks
        import hashlib
        import hmac
        import json
        token,admin=self.create("booking")
        receipt=self.book.reply(token,"SecretName",1,[1],"req")
        self.book.reply(token,"SecretName",1,[1],"req")
        self.book.reply(token,"SecretName",1,[2],"mod",receipt)
        self.book.reply(token,"SecretName",0,[2],"cancel",receipt)
        self.book.revoke(admin)
        events=[]
        def fake(url,payload,headers):
            stamp=headers["X-OwnCalendar-Time"]
            digest=hmac.new(b"demo",stamp.encode()+b"."+payload,hashlib.sha256).hexdigest()
            self.assertEqual(headers["X-OwnCalendar-Signature"],digest)
            self.assertNotIn(receipt.encode(),payload)
            self.assertNotIn(b"SecretName",payload)
            events.append(json.loads(payload))
            return 503 if len(events)==1 else 204
        def run(offset):
            return hooks.deliver(self.book,admin,"https://hooks.example.invalid","demo",fake,self.start+offset)
        self.assertTrue(run(0))
        self.assertFalse(run(10))
        while run(31):
            pass
        self.assertEqual(events[0]["id"],events[1]["id"])
        self.assertEqual([x["event"] for x in events[1:]],["page.created","booking.created","booking.updated","booking.cancelled","page.revoked"])
        self.assertEqual(len(hooks.history(self.book,admin)),6)
        self.assertEqual(hooks.history(self.book,"unrelated"),[])

    def test_manual(self):
        token,admin=self.book.create("booking","M",1,self.slots,self.start,profile={"manual":True,"replyTo":"host@example.invalid"})
        receipt=self.book.reply(token,"A",1,[1],"1",email="a@example.invalid",note="abc")
        record=self.book.inbox(admin)[0]
        self.assertEqual(record["state"],"pending")
        self.assertEqual(record["note"],"abc")
        self.assertEqual(self.book.inbox("other"),[])
        self.book.review(record["code"],"rejected")
        self.book.reply(token,"B",1,[1],"2")
        code=next(r["code"] for r in self.book.inbox(admin) if r["name"]=="B")
        self.book.review(code,"approved")
        with self.assertRaises(Conflict):
            self.book.review(code,"rejected")
        self.book.reply(token,"B",0,[1],"3",next(iter(self.receipts(token,"B"))))
        self.assertTrue(all(r["seats"]==0 for r in self.book.inbox(admin)))

    def receipts(self,token,name):
        with self.book.transaction() as con:
            return [r[0] for r in con.execute("SELECT receipt FROM answers WHERE page=? AND name=?",(token,name))]

    def test_expired(self):
        token,admin=self.book.create("booking","Exp",1,self.slots,self.start,profile={"manual":True,"approvalMinutes":0})
        self.book.reply(token,"A",1,[1],"1")
        record=self.book.inbox(admin)[0]
        self.assertEqual(record["state"],"expired")
        with self.assertRaises(Conflict):
            self.book.review(record["code"],"approved")
        self.book.reply(token,"B",1,[1],"2")

    def test_mail_drafts(self):
        from mailbox_export import export
        token,admin=self.book.create("booking","M",1,self.slots,self.start,profile={"manual":True,"replyTo":"host@example.invalid"})
        self.book.reply(token,"A",1,[1],"1",email="a@example.invalid")
        with tempfile.TemporaryDirectory() as folder:
            self.assertEqual(export(self.book,"bad",folder),0)
            self.assertEqual(export(self.book,admin,folder),1)
            self.book.review(self.book.inbox(admin)[0]["code"],"approved","Hola")
            self.assertEqual(export(self.book,admin,folder),1)
            self.assertEqual(export(self.book,admin,folder),0)

    def test_inbox_http(self):
        import threading
        import urllib.request
        from http.server import ThreadingHTTPServer
        from booking import handler
        token,admin=self.book.create("booking","M",1,self.slots,self.start,profile={"manual":True})
        self.book.reply(token,"<Name>",1,[1],"1")
        with ThreadingHTTPServer(("127.0.0.1",0),handler(self.book)) as server:
            thread=threading.Thread(target=server.serve_forever)
            thread.start()
            try:
                base=f"http://127.0.0.1:{server.server_port}"
                code=self.book.inbox(admin)[0]["code"]
                with urllib.request.urlopen(base+"/inbox/"+admin,timeout=3) as response:
                    body=response.read().decode()
                    self.assertIn("&lt;Name&gt;",body)
                    self.assertIn("/review/"+code,body)
                with urllib.request.urlopen(base+"/review/"+code,b"action=approved&message=OK",timeout=3) as response:
                    self.assertEqual(response.status,200)
                self.assertEqual(self.book.inbox(admin)[0]["state"],"approved")
            finally:
                server.shutdown()
                thread.join()
