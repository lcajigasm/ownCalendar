# SPDX-License-Identifier: MPL-2.0
"""One administrator-scoped delivery worker, started explicitly from the CLI."""
import hashlib
import hmac
import json
import os
import time
import uuid
from urllib.parse import urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request

SCHEMA = """
CREATE TABLE IF NOT EXISTS deliveries(
 id TEXT PRIMARY KEY, page TEXT NOT NULL REFERENCES pages(token),
 body TEXT NOT NULL, attempts INTEGER DEFAULT 0, due REAL NOT NULL, done INTEGER DEFAULT 0
);
CREATE INDEX IF NOT EXISTS ready ON deliveries(page,done,due);
CREATE TABLE IF NOT EXISTS attempts(
 delivery TEXT NOT NULL REFERENCES deliveries(id), at REAL, status INTEGER
);
"""


def enqueue(con, page, event, receipt=None, **data):
    uid = uuid.uuid4().hex
    if receipt:
        data["response"] = hashlib.sha256(receipt.encode()).hexdigest()
    body = json.dumps(dict(id=uid, event=event, data=data), sort_keys=True)
    con.execute("INSERT INTO deliveries(id,page,body,due) VALUES(?,?,?,?)",
                (uid, page, body, time.time()))


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def send(url, payload, headers):
    request = Request(url, payload, headers, method="POST")
    with build_opener(NoRedirect()).open(request, timeout=10) as response:
        return response.status


def deliver(book, admin, url, secret, transport=send, now=None):
    parts = urlsplit(url)
    if parts.scheme != "https" or not parts.hostname or parts.username or not secret:
        raise ValueError("Se necesita un receptor HTTPS y una clave")
    now = time.time() if now is None else now
    with book.transaction() as con:
        job = con.execute("""
            SELECT d.* FROM deliveries d JOIN pages p ON p.token=d.page
            WHERE p.admin=? AND d.done=0 AND d.due<=?
            AND NOT EXISTS (SELECT 1 FROM deliveries x WHERE x.page=d.page
                            AND x.done=0 AND x.rowid<d.rowid)
            LIMIT 1""",(admin,now)).fetchone()
        if not job:
            return False
        con.execute("UPDATE deliveries SET due=?,attempts=attempts+1 WHERE id=?",
                    (now+60,job["id"]))
    payload = job["body"].encode()
    stamp = str(int(now))
    digest = hmac.new(secret.encode(),stamp.encode()+b"."+payload,hashlib.sha256).hexdigest()
    headers = {"Content-Type":"application/json","Idempotency-Key":job["id"],
               "X-OwnCalendar-Time":stamp,"X-OwnCalendar-Signature":digest}
    try:
        status = transport(url,payload,headers)
    except OSError as exc:
        status = getattr(exc,"code",0)
    with book.transaction() as con:
        # A team may have been erased while the request was in flight.
        if not con.execute("SELECT 1 FROM deliveries WHERE id=?", (job["id"],)).fetchone():
            return True
        con.execute("INSERT INTO attempts VALUES(?,?,?)",(job["id"],now,status))
        con.execute("UPDATE deliveries SET done=?,due=? WHERE id=?",
                    (int(200<=status<300),now+min(3600,30*2**min(7,job["attempts"])),job["id"]))
    return True


def history(book,admin):
    with book.transaction() as con:
        return [dict(row) for row in con.execute("""
            SELECT d.id,d.attempts,d.done,d.due,a.at,a.status FROM deliveries d
            JOIN pages p ON p.token=d.page LEFT JOIN attempts a ON a.delivery=d.id
            WHERE p.admin=? ORDER BY d.rowid,a.at""",(admin,))]


if __name__=="__main__":
    from booking import Book
    import argparse
    parser=argparse.ArgumentParser()
    parser.add_argument("command",choices=["deliver","history"])
    parser.add_argument("--db",default="bookings.sqlite")
    opts=parser.parse_args()
    book=Book(opts.db)
    admin=os.environ["OWNCAL_ADMIN"]
    if opts.command=="history":
        print(json.dumps(history(book,admin)))
    else:
        for _ in range(100):
            if not deliver(book,admin,os.environ["OWNCAL_WEBHOOK"],os.environ["OWNCAL_SIGNING_KEY"]):
                break
