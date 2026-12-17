# SPDX-License-Identifier: MPL-2.0
"""Private ownCalendar sync origin. Bind only to loopback, deploy behind HTTPS."""
import argparse
import sharing
import base64
import hashlib
import json
import os
import secrets
import sqlite3
import time
import threading
from contextlib import closing, contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from uuid import UUID, uuid4

SCHEMA = """
CREATE TABLE IF NOT EXISTS accounts(
 id TEXT PRIMARY KEY, credential TEXT UNIQUE NOT NULL, seq INTEGER NOT NULL DEFAULT 0,
 window INTEGER NOT NULL DEFAULT 0, requests INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS sessions(
 token TEXT PRIMARY KEY, account TEXT REFERENCES accounts(id), expires REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS changes(
 account TEXT REFERENCES accounts(id), seq INTEGER, object TEXT NOT NULL, payload TEXT,
 operation TEXT NOT NULL, signature TEXT NOT NULL, PRIMARY KEY(account,seq), UNIQUE(account,operation)
);
CREATE INDEX IF NOT EXISTS latest ON changes(account,object,seq);
"""
MAX_PAYLOAD = 512_000


def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()


class Refusal(Exception):
    def __init__(self, status, delay=0):
        self.status, self.delay = status, delay


class Origin:
    def __init__(self, path, limit=120):
        self.path, self.limit = path, limit
        self.changed=threading.Condition()
        with self.transaction() as con:
            con.executescript(SCHEMA+sharing.SCHEMA)

    @contextmanager
    def transaction(self):
        with closing(sqlite3.connect(self.path, timeout=10)) as con:
            con.execute("PRAGMA foreign_keys=ON")
            con.row_factory = sqlite3.Row
            with con:
                con.execute("BEGIN IMMEDIATE")
                yield con

    def register(self):
        account, key = str(uuid4()), secrets.token_urlsafe(32)
        with self.transaction() as con:
            con.execute("INSERT INTO accounts(id,credential) VALUES(?,?)",(account,digest(key)))
        return account, key

    def rotate(self, account):
        key = secrets.token_urlsafe(32)
        with self.transaction() as con:
            if not con.execute("UPDATE accounts SET credential=? WHERE id=?",
                               (digest(key),account)).rowcount:
                raise ValueError("Cuenta desconocida")
            con.execute("DELETE FROM sessions WHERE account=?",(account,))
        return key

    def dispatch(self, path, credential, body):
        now = int(time.time())
        with self.transaction() as con:
            if path == "/session":
                row = con.execute("SELECT * FROM accounts WHERE credential=?",
                                  (digest(credential),)).fetchone()
            else:
                row = con.execute("""SELECT a.* FROM accounts a JOIN sessions s ON s.account=a.id
                    WHERE s.token=? AND s.expires>?""",(digest(credential),now)).fetchone()
            if not row:
                raise Refusal(401)
            account = row["id"]
            count = row["requests"] if row["window"] == now//60 else 0
            if count >= self.limit:
                raise Refusal(429,60-now%60)
            con.execute("UPDATE accounts SET requests=?,window=? WHERE id=?",
                        (count+1,now//60,account))
        if path == "/watch":
            cursor=body["cursor"]
            if type(cursor) is not int or cursor<0:
                raise Refusal(400)
            deadline=time.monotonic()+15
            with self.changed:
                while True:
                    with self.transaction() as con:
                        current=con.execute("""SELECT a.seq FROM accounts a JOIN sessions s ON a.id=s.account
                         WHERE s.token=? AND s.expires>? AND a.id=?""",
                         (digest(credential),time.time(),account)).fetchone()
                    if not current:
                        raise Refusal(401)
                    remaining=deadline-time.monotonic()
                    if current[0]!=cursor or remaining<=0:
                        return dict(cursor=current[0])
                    self.changed.wait(remaining)
        with self.transaction() as con:
            if path == "/session":
                if not con.execute("SELECT 1 FROM accounts WHERE id=? AND credential=?",
                                   (account,digest(credential))).fetchone():
                    raise Refusal(401)
                token = secrets.token_urlsafe(32)
                con.execute("DELETE FROM sessions WHERE expires<=?",(now,))
                con.execute("INSERT INTO sessions VALUES(?,?,?)",(digest(token),account,now+900))
                return dict(account=account,token=token)
            if not con.execute("SELECT 1 FROM sessions WHERE account=? AND token=? AND expires>?",
                               (account,digest(credential),time.time())).fetchone():
                raise Refusal(401)
            if path == "/sharing":
                return sharing.shared(con,account,body,Refusal)
            if path == "/changes":
                cursor = body["cursor"]
                if type(cursor) is not int or cursor < 0:
                    raise Refusal(400)
                head = con.execute("SELECT seq FROM accounts WHERE id=?",(account,)).fetchone()[0]
                if cursor > head:
                    raise Refusal(410)
                rows = con.execute("""SELECT seq,object,payload,operation FROM changes
                  WHERE account=? AND seq>? ORDER BY seq LIMIT 50""",(account,cursor))
                items, size = [], 0
                for item in rows:
                    size += len(item["payload"] or "")
                    if size > 2_000_000:
                        break
                    items.append(dict(item))
                end = items[-1]["seq"] if items else cursor
                return dict(cursor=end,more=end<head,changes=items)
            if path != "/write":
                raise Refusal(404)
            uid = str(UUID(body["object"]))
            operation = str(UUID(body["operation"]))
            payload, expected = body["payload"], body["expected"]
            if type(expected) is not int or expected<0:
                raise Refusal(400)
            if payload is not None:
                if not isinstance(payload,str) or not payload or len(payload)>MAX_PAYLOAD:
                    raise Refusal(413)
                base64.b64decode(payload,validate=True)
            signature = digest(json.dumps([uid,payload,expected]))
            prior = con.execute("SELECT seq,signature FROM changes WHERE account=? AND operation=?",
                                (account,operation)).fetchone()
            if prior:
                if prior["signature"]!=signature:
                    raise Refusal(409)
                return dict(seq=prior["seq"])
            latest = con.execute("SELECT COALESCE(MAX(seq),0) FROM changes WHERE account=? AND object=?",
                                 (account,uid)).fetchone()[0]
            if expected != latest:
                raise Refusal(409)
            seq = con.execute("UPDATE accounts SET seq=seq+1 WHERE id=? RETURNING seq",
                              (account,)).fetchone()[0]
            con.execute("INSERT INTO changes VALUES(?,?,?,?,?,?)",
                        (account,seq,uid,payload,operation,signature))
        with self.changed:
            self.changed.notify_all()
        return dict(seq=seq)


def handler(origin):
    class Service(BaseHTTPRequestHandler):
        def log_message(self,*args):
            pass

        def do_POST(self):
            status, delay = 200, 0
            try:
                auth = self.headers.get("Authorization","")
                if not auth.startswith("Bearer "):
                    raise Refusal(401)
                length = int(self.headers.get("Content-Length",0))
                if not 0 < length <= MAX_PAYLOAD+1024:
                    raise Refusal(413)
                self.connection.settimeout(15)
                body = json.loads(self.rfile.read(length))
                if not isinstance(body,dict):
                    raise Refusal(400)
                result = origin.dispatch(self.path,auth[7:],body)
                if self.path == "/sharing" and body.get("action") == "rename":
                    with origin.changed:
                        origin.changed.notify_all()
            except Refusal as err:
                status, delay, result = err.status,err.delay,{}
            except (TypeError,KeyError,ValueError,AttributeError,OverflowError,RecursionError):
                status,result = 400,{}
            except (sqlite3.Error,OSError):
                status,delay,result = 503,30,{}
            data=json.dumps(result).encode()
            self.send_response(status)
            if delay:
                self.send_header("Retry-After",str(delay))
            self.send_header("Cache-Control","no-store")
            self.send_header("Content-Type","application/json")
            self.send_header("Content-Length",str(len(data)))
            self.end_headers()
            self.wfile.write(data)
    return Service


if __name__=="__main__":
    os.umask(0o077)
    parser=argparse.ArgumentParser()
    parser.add_argument("command",choices=["serve","register","rotate"])
    parser.add_argument("--db",default="sync.sqlite")
    parser.add_argument("--account")
    parser.add_argument("--port",default=8766,type=int)
    args=parser.parse_args()
    origin=Origin(args.db)
    if args.command=="register":
        print(*origin.register())
    elif args.command=="rotate":
        print(origin.rotate(args.account))
    else:
        ThreadingHTTPServer(("127.0.0.1",args.port),handler(origin)).serve_forever()
