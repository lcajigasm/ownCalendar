# SPDX-License-Identifier: MPL-2.0
from email.message import Message
import tempfile
import time
import unittest
from unittest.mock import patch

from booking import Book, Conflict
import resources
import caldav_availability as dav


class CalDAVAvailability(unittest.TestCase):
    def setUp(self):
        self.start = int(time.time()) + 86400
        self.end = self.start + 3600

    def calendar(self, *lines):
        return "\r\n".join(("BEGIN:VCALENDAR", "VERSION:2.0", "BEGIN:VFREEBUSY",
                            "DTSTART:"+dav.stamp(self.start), "DTEND:"+dav.stamp(self.end),
                            *lines, "END:VFREEBUSY", "END:VCALENDAR", "")).encode()

    def test_durations_lists_and_folded_periods(self):
        t = lambda n: dav.stamp(self.start+n)
        data = self.calendar(f"FREEBUSY;FBTYPE=FREE:{t(0)}/PT1H",
            f"FREEBUSY;VALUE=PERIOD:{t(-60)}/PT2M,{t(300)}/", " "+t(420),
            f"FREEBUSY;FBTYPE=BUSY-TENTATIVE:{t(900)}/P1D")
        self.assertEqual(dav.intervals(data,self.start,self.end),
                         [[self.start,self.start+60], [self.start+300,self.start+420],
                          [self.start+900,self.end]])

    def test_reject_incomplete_ambiguous_or_malformed_periods(self):
        t = dav.stamp(self.start)
        for data in (b"",self.calendar()[:-10], self.calendar("DTSTART:"+t),
                     self.calendar("FREEBUSY:"+t+"/PT0S"), self.calendar("FREEBUSY:"+t+"/PT"),
                     self.calendar("FREEBUSY;FBTYPE=FREE;FBTYPE=BUSY:"+t+"/PT2M"),
                     self.calendar("REQUEST-STATUS:3.0"), self.calendar("FREEBUSY:"+t+"/bad"),
                     self.calendar().replace(t.encode(),dav.stamp(self.start+1).encode())):
            with self.assertRaises(ValueError):
                dav.intervals(data,self.start,self.end)

    def test_refuse_cleartext_and_inline_credentials(self):
        for url in ("http://example.org/c/", "https://user@example.org/c/",
                    "https://example.org/c/?password=abc","https://example.org/c.ics"):
            with self.assertRaises(ValueError):
                dav.query(url,"user","demo",self.start,self.end)

    @patch("caldav_availability.HTTPSConnection")
    def test_only_read_periods_and_expire_on_error(self,factory):
        with tempfile.TemporaryDirectory() as tmp:
            book = Book(tmp+"/test.sqlite")
            token, admin = book.create("booking","Page",1,[(self.start,self.end)],self.start)
            secret = resources.create(book,"calendar")
            resources.bind(book,secret,admin)
            response = factory.return_value.getresponse.return_value
            response.headers = Message()
            response.headers["Content-Type"] = "text/calendar; charset=utf-8"
            def update():
                return dav.refresh(book,secret,"https://calendar.example.org/path/","user","demo")
            for status, data in [(301,b""),(403,b""),(503,b""),(200,b"X"*1_000_001),
                                 (200,b"BEGIN:VCALENDAR")]:
                response.status = 200
                response.read.return_value = self.calendar()
                previous = update()
                response.status = status
                response.read.return_value = data
                with self.assertRaises(ValueError):
                    update()
                current = resources.exchange(book,secret,{})
                self.assertEqual((current["expires"],current["updated"]),(0,previous["updated"]))
                with self.assertRaises(Conflict):
                    book.reply(token,"Test",1,[1],"stale")
            self.assertEqual(factory.call_count,10)
            factory.assert_called_with("calendar.example.org",None,timeout=10)
            for args,kwargs in factory.return_value.request.call_args_list:
                self.assertEqual(args[:2],("REPORT","/path/"))
                self.assertIn(b"free-busy-query",args[2])
                self.assertNotIn(b"calendar-data",args[2])
                self.assertEqual(kwargs["headers"]["Depth"],"1")
            self.assertEqual(factory.return_value.close.call_count,10)
