"""Run Swift against disposable Radicale and Xandikos collections on loopback."""
import base64
from http.server import BaseHTTPRequestHandler, HTTPServer
import threading
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time
from urllib.request import Request, urlopen

sys.path.insert(0,str(Path(__file__).resolve().parents[1] / "Services"))
import booking
import resources
import caldav_availability as dav


def check_availability(path, url, request, collection, authenticated):
    # Use a moving time window, independent of the import fixtures.
    start = int(time.time()) + 172800
    book = booking.Book(path / "booking.sqlite")
    token, admin = book.create("booking", "Test", 1,
        [(start,start+900),(start+1800,start+2700)], start)
    key = resources.create(book, "calendar")
    resources.bind(book, key, admin)
    def refresh(password="demo"):
        return dav.refresh(book, key, url, "user", password)
    def refused(slot):
        try:
            book.reply(token, "Visitor", 1, [slot], "pending")
        except booking.Conflict:
            return
        raise AssertionError("Unexpected booking")
    event = "\r\n".join(["BEGIN:VCALENDAR","VERSION:2.0","PRODID:-//ownCalendar//EN",
        "BEGIN:VEVENT","UID:private-test","SUMMARY:Private test title",
        "DTSTAMP:"+dav.stamp(start-86400), "DTSTART:"+dav.stamp(start+60),
        "DTEND:"+dav.stamp(start+120), "END:VEVENT","END:VCALENDAR",""])
    request("PUT", collection+"busy.ics", event)
    refused(1)
    refresh()
    with book.transaction() as con:
        assert [tuple(r) for r in con.execute("SELECT start,finish FROM occupied")] == [(start+60,start+120)]
    refused(1)
    if authenticated:
        try:
            refresh("invalid")
        except ValueError:
            pass
        else:
            raise AssertionError("Invalid calendar access accepted")
        refused(2)
        refresh()
    book.reply(token,"Second",1,[2],"other")
    request("DELETE",collection+"busy.ics")
    refresh()
    book.reply(token,"Visitor",1,[1],"pending")
    assert len(book.export(admin)) == 2
    assert b"Private test title" not in (path / "booking.sqlite").read_bytes()
    print("CalDAV free/busy, refresh and booking checks OK",flush=True)


def broken_resource(binary, folder):
    """Interrupt a refresh after a valid snapshot. No partial data may replace it."""
    class Broken(BaseHTTPRequestHandler):
        def do_PROPFIND(self):
            path = "/user/test/"
            body = f"""<multistatus xmlns="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
              <response><href>{path}</href><propstat><prop>
              <resourcetype><collection/><C:calendar/></resourcetype>
              </prop><status>HTTP/1.1 200 OK</status></propstat></response>
              <response><href>{path}new.ics</href><propstat><prop><getetag>"2"</getetag></prop>
              <status>HTTP/1.1 200 OK</status></propstat></response>
            </multistatus>""".encode()
            self.send_response(207)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        def do_GET(self):
            self.server.failed = True
            self.send_error(503)
    cache = Path(folder) / "snapshot"
    before = cache.read_bytes()
    with HTTPServer(("127.0.0.1",0),Broken) as http:
        http.failed = False
        worker = threading.Thread(target=http.serve_forever)
        worker.start()
        try:
            result = subprocess.run([binary, "--dav-check", str(http.server_port), str(cache), "edited"],timeout=20)
            assert result.returncode == 1 and http.failed and cache.read_bytes() == before
        finally:
            http.shutdown()
            worker.join()

def run(server, binary, folder):
    path = Path(folder)
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    root = f"http://127.0.0.1:{port}/"
    credentials = path / "test-users"
    credentials.write_text("user:demo\n")
    args = (["-C", os.devnull, "-H", f"127.0.0.1:{port}", "--auth-type", "htpasswd",
             "--auth-htpasswd-filename", str(credentials), "--auth-htpasswd-encryption", "plain",
             "--auth-delay", "0",
             "--storage-filesystem-folder", str(path / "store")]
            if server == "radicale" else
            ["serve", "--autocreate", "-l", "127.0.0.1", "-p", str(port),
             "-d", str(path / "store"), "--state-dir", str(path / "state")])
    collection = "user/test/" if server == "radicale" else "user/calendars/test/"
    def request(method, name="", body="", content="text/calendar"):
        headers = {"Authorization": "Basic " + base64.b64encode(b"user:demo").decode(),
                   "Content-Type": content, "Depth":"0"}
        with urlopen(Request(root + name, data=body.encode() if body else None,
                             method=method, headers=headers), timeout=5) as reply:
            return reply.read()

    proc = subprocess.Popen([Path(sys.executable).parent / server, *args], cwd=folder)
    try:
        for attempt in range(100):
            if proc.poll() is not None:
                raise RuntimeError(f"{server} stopped")
            try:
                request("OPTIONS")
                break
            except OSError:
                time.sleep(.1)
        else:
            raise TimeoutError(server)
        request("MKCALENDAR", collection, """<C:mkcalendar xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
          <D:set><D:prop><D:displayname>Agenda</D:displayname></D:prop></D:set></C:mkcalendar>""","application/xml")
        def put(kind, title):
            body = f"""BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//ownCalendar//EN
BEGIN:{kind}
UID:sample-{kind}
DTSTAMP:20251201T070000Z
DTSTART:20270101T100000Z
{'DUE' if kind == 'VTODO' else 'DTEND'}:20270101T110000Z
SUMMARY:{title}
X-PRIVATE-PROVIDER:keep
END:{kind}
END:VCALENDAR
"""
            request("PUT", collection + kind + ".ics", body.replace("\n","\r\n"))
        def read(stage):
            subprocess.run([binary, "--dav-check", str(port), str(path / "snapshot"),stage],
                           check=True, timeout=30)
        if binary is not None:
            put("VEVENT","Review")
            put("VTODO","Task")
            read("initial")
            read("cached")
            broken_resource(binary, folder)
            put("VEVENT","Changed")
            read("edited")
            request("DELETE",collection + "VTODO.ics")
            read("deleted")
            assert b"X-PRIVATE-PROVIDER:keep" in request("GET",collection + "VEVENT.ics")
            request("DELETE",collection+"VEVENT.ics")
        check_availability(path,root+collection,request,collection,server=="radicale")
        print(server, "OK",flush=True)
    finally:
        proc.terminate()
        proc.wait(timeout=10)

if __name__ == "__main__":
    binary = None if sys.argv[1:] == ["--availability-only"] else Path(subprocess.check_output(["swift","build","--show-bin-path"],text=True).strip())/"SyncChecks"
    for server in ("radicale","xandikos"):
        with tempfile.TemporaryDirectory() as folder:
            run(server,binary,folder)
