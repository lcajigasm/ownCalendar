# SPDX-License-Identifier: MPL-2.0
import tempfile
import time
import unittest
from concurrent.futures import ThreadPoolExecutor

from booking import Book, Conflict
from teams import manage, publish


class TeamTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.book = Book(folder.name+"/test.sqlite")
        self.owner = manage(self.book,"create",quota=1)["secret"]
        self.other = manage(self.book,"create")["secret"]
        start = int(time.time())+86400
        self.config = dict(kind="booking",title="Demo",capacity=1,
                           slots=[[start,start+3600]],closes=start)
        manage(self.book,"save",self.owner,"demo",self.config)

    def test_isolation(self):
        reader = manage(self.book,"invite",self.owner,"reader")["secret"]
        self.assertEqual(manage(self.book,"read",reader,"demo"),self.config)
        self.assertEqual(manage(self.book,"list",self.other),[])
        with self.assertRaises(PermissionError):
            publish(self.book,reader,"demo")
        with self.assertRaises(PermissionError):
            manage(self.book,"save",reader,"demo",{})
        with self.assertRaises(ValueError):
            publish(self.book,self.other,"demo")
        manage(self.book,"save",self.other,"demo",self.config)
        for index, owner in enumerate([self.owner,self.other],1):
            page = publish(self.book,owner,"demo")
            self.book.reply(page["token"],"A",1,[index],"same")

    def test_revocation(self):
        editor = manage(self.book,"invite",self.owner,"editor")
        page = publish(self.book,editor["secret"],"demo")
        with self.assertRaises(ValueError):
            manage(self.book,"remove",self.other,editor["member"])
        manage(self.book,"remove",self.owner,editor["member"])
        with self.assertRaises(PermissionError):
            publish(self.book,editor["secret"],"demo")
        with self.assertRaises(Conflict):
            self.book.invite(page["admin"])
        with self.assertRaises(Conflict):
            self.book.reply(page["token"],"A",1,[1],"test")
        publish(self.book,self.owner,"demo")

    def test_quota(self):
        def attempt(_):
            try:
                publish(self.book,self.owner,"demo")
                return 1
            except ValueError:
                return 0
        with ThreadPoolExecutor(4) as pool:
            self.assertEqual(sum(pool.map(attempt,range(4))),1)

    def test_calendar_export(self):
        from calendar_export import export
        config = dict(self.config,profile={"destination":"Trabajo","manual":True,
                                           "location":"Sala\nEND:VEVENT"})
        page,admin = self.book.create(**config)
        receipt = self.book.reply(page,"Persona",1,[1],"test")
        self.assertNotIn("BEGIN:VEVENT",export(self.book,admin))
        self.book.review(self.book.inbox(admin)[0]["code"],"approved")
        result = export(self.book,admin)
        self.assertIn("X-OWNCALENDAR-GROUP:Trabajo",result)
        self.assertEqual(result.count("\r\nEND:VEVENT"),1)
        self.assertNotIn(receipt,result)
        self.assertNotIn("Persona",result)
        self.book.revoke(admin)
        with self.assertRaises(ValueError):
            export(self.book,admin)
