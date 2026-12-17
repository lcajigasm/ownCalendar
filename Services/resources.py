# SPDX-License-Identifier: MPL-2.0
"""Transactional calendar and room occupancy for the booking origin."""
import argparse
import hashlib
from http.client import HTTPException
import json
import os
import secrets
import time

SCHEMA = """
CREATE TABLE IF NOT EXISTS resources(
 id INTEGER PRIMARY KEY, credential TEXT UNIQUE NOT NULL, kind TEXT NOT NULL,
 revision INTEGER NOT NULL DEFAULT 0, updated INTEGER, expires INTEGER, revoked INTEGER DEFAULT 0
);
CREATE TABLE IF NOT EXISTS bindings(
 resource INTEGER REFERENCES resources(id), page TEXT REFERENCES pages(token),
 PRIMARY KEY(resource,page)
);
CREATE INDEX IF NOT EXISTS page_resources ON bindings(page);
CREATE TABLE IF NOT EXISTS coverage(
 resource INTEGER PRIMARY KEY REFERENCES resources(id), first INTEGER, last INTEGER
);
CREATE TABLE IF NOT EXISTS occupied(
 resource INTEGER REFERENCES resources(id), start INTEGER, finish INTEGER,
 PRIMARY KEY(resource,start,finish)
);
CREATE TABLE IF NOT EXISTS requests(
 page TEXT REFERENCES pages(token), operation TEXT, fingerprint TEXT, receipt TEXT,
 PRIMARY KEY(page,operation)
);
"""

def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def create(book, kind):
    if kind not in ("calendar","room"):
        raise ValueError("Tipo incorrecto")
    secret = secrets.token_urlsafe(32)
    with book.transaction() as con:
        con.execute("INSERT INTO resources(credential,kind) VALUES(?,?)",(digest(secret),kind))
    return secret


def authorized(con, secret):
    source = con.execute("SELECT * FROM resources WHERE credential=? AND revoked=0",
                         (digest(secret),)).fetchone()
    if not source:
        raise PermissionError("Permiso inválido")
    return source


def bind(book, secret, admin):
    with book.transaction() as con:
        source = authorized(con,secret)
        page = con.execute("SELECT token FROM pages WHERE admin=? AND active AND kind='booking'",
                           (admin,)).fetchone()
        if not page:
            raise PermissionError("Página incorrecta")
        if con.execute("SELECT 1 FROM answers WHERE page=? AND seats>0",(page[0],)).fetchone():
            raise ValueError("Vincula los recursos antes de reservar")
        con.execute("INSERT OR IGNORE INTO bindings VALUES(?,?)",(source["id"],page[0]))


STALE = "r.revoked=1 OR r.updated IS NULL OR r.updated>:now OR r.expires IS NULL OR r.expires<=:now"


def freshness(con, token):
    row = con.execute(f"""
        SELECT min(r.updated), max({STALE})
        FROM bindings b JOIN resources r ON b.resource=r.id WHERE b.page=:page
    """, {"page": token, "now": time.time()}).fetchone()
    return row[0], bool(row[1])


def blocked(con, token, slot):
    return bool(con.execute(f"""
      SELECT 1 FROM bindings b JOIN resources r ON b.resource=r.id WHERE b.page=:page AND (
        {STALE} OR
        EXISTS(SELECT 1 FROM coverage v WHERE v.resource=r.id AND (v.first>:start OR v.last<:finish)) OR
        EXISTS(SELECT 1 FROM occupied o WHERE o.resource=r.id AND o.start<:finish AND o.finish>:start) OR
        EXISTS(SELECT 1 FROM bindings linked JOIN answers a ON a.page=linked.page
            JOIN choices c ON c.receipt=a.receipt JOIN slots s ON s.id=c.slot
            WHERE linked.resource=r.id AND s.id<>:slot AND a.seats>0 AND s.start<:finish AND s.finish>:start)
      ) LIMIT 1""", {"page": token, "slot": slot["id"], "now": time.time(),
                     "start": slot["start"], "finish": slot["finish"]}).fetchone())


def exchange(book, secret, payload, *, observed=None):
    """Only free/busy intervals cross the source boundary. Reservations are SQL projections."""
    with book.transaction() as con:
        source = authorized(con,secret)
        book.expire(con)
        rid = source["id"]
        reservations = [dict(row) for row in con.execute("""
            SELECT DISTINCT s.start,s.finish,r.state FROM bindings b JOIN answers a ON a.page=b.page
            JOIN reviews r ON r.receipt=a.receipt JOIN choices c ON c.receipt=a.receipt
            JOIN slots s ON s.id=c.slot WHERE b.resource=? AND a.seats>0 AND s.finish>?
            ORDER BY s.start""",(rid,time.time()))]
        if payload:
            if set(payload) - {"coverage"} != {"revision","busy","ttl"} or payload["revision"] != source["revision"]:
                raise ValueError("Revisión incorrecta")
            ttl, busy = payload["ttl"],payload["busy"]
            if type(ttl) is not int or not 1 <= ttl <= 86400 or not isinstance(busy,list) or len(busy)>5000:
                raise ValueError("Datos incorrectos")
            for pair in busy:
                if not isinstance(pair,list) or len(pair)!=2 or not all(type(v) is int for v in pair) or not 0<pair[0]<pair[1]<253402300800:
                    raise ValueError("Intervalo incorrecto")
                if any(r["state"]=="approved" and r["start"]<pair[1] and r["finish"]>pair[0] for r in reservations):
                    raise ValueError("La fuente contiene una reserva ya confirmada")
            bounds = payload.get("coverage",[0,253402300800])
            if not isinstance(bounds,list) or len(bounds)!=2 or not all(type(v) is int for v in bounds) or not 0<=bounds[0]<bounds[1]<=253402300800:
                raise ValueError("Cobertura incorrecta")
            con.execute("INSERT OR REPLACE INTO coverage VALUES(?,?,?)",(rid,*bounds))
            now = int(time.time())
            if observed is not None:
                if not observed <= now < observed + ttl:
                    raise ValueError("La consulta ha caducado")
                now = observed
            con.execute("DELETE FROM occupied WHERE resource=?",(rid,))
            con.executemany("INSERT OR IGNORE INTO occupied VALUES(?,?,?)",[(rid,*pair) for pair in busy])
            con.execute("UPDATE resources SET updated=?,expires=?,revision=revision+1 WHERE id=?",
                        (now,now+ttl,rid))
            source = authorized(con,secret)
        return dict(kind=source["kind"], revision=source["revision"], updated=source["updated"],
                    expires=source["expires"],reservations=reservations)


def refresh_calendar(book, secret, fetch, ttl):
    now = int(time.time())
    with book.transaction() as con:
        resource = authorized(con, secret)
        if resource["kind"] != "calendar":
            raise ValueError("Se necesita un recurso de calendario")
        bounds = con.execute("""
            SELECT min(s.start),max(s.finish) FROM bindings b JOIN pages p ON p.token=b.page
            JOIN slots s ON s.page=b.page WHERE b.resource=? AND p.active AND p.closes>?
            AND s.finish>?""", (resource["id"], now, now)).fetchone()
    # Do not keep a SQLite write lock across a provider request.
    try:
        if not bounds[0] or type(ttl) is not int or not 1 <= ttl <= 3600:
            raise ValueError("Configuración o cobertura incorrecta")
        start, end = bounds[0], min(bounds[1], bounds[0] + 90 * 86400)
        busy = fetch(start, end)
        payload = dict(revision=resource["revision"], ttl=ttl, busy=busy, coverage=[start, end])
        return exchange(book, secret, payload, observed=now)
    except (ValueError, KeyError, TypeError, RecursionError, OverflowError, OSError, HTTPException):
        # A concurrent successful refresh must survive a late error from an older request.
        with book.transaction() as con:
            con.execute("""UPDATE resources SET expires=0,revision=revision+1
                           WHERE id=? AND revision=? AND revoked=0""",
                        (resource["id"], resource["revision"]))
        raise ValueError("Consulta fallida. Comprueba el acceso y la cobertura.") from None


def handle(book, request):
    def respond(status, body):
        data = json.dumps(body).encode()
        request.send_response(status)
        request.send_header("Cache-Control","no-store")
        request.send_header("Content-Type","application/json")
        request.send_header("Content-Length",str(len(data)))
        request.end_headers()
        request.wfile.write(data)
    if "Origin" in request.headers or not request.headers.get("Authorization","").startswith("Bearer "):
        return respond(401,{})
    try:
        size = int(request.headers.get("Content-Length","0"))
        if not 0<size<=300000 or request.headers.get_content_type()!="application/json":
            return respond(400,{})
        body = json.loads(request.rfile.read(size))
        if not isinstance(body,dict):
            return respond(400,{})
        result = exchange(book,request.headers["Authorization"][7:],body)
    except PermissionError:
        return respond(403,{})
    except (ValueError,TypeError,RecursionError):
        return respond(409,{})
    return respond(200,result)


if __name__ == "__main__":
    from booking import Book
    parser = argparse.ArgumentParser()
    parser.add_argument("command",choices=["calendar","room","bind","revoke"])
    parser.add_argument("--db",default="bookings.sqlite")
    opts = parser.parse_args()
    os.umask(0o077)
    book = Book(opts.db)
    if opts.command in ("calendar","room"):
        print(create(book,opts.command))
    elif opts.command == "bind":
        bind(book,os.environ["OWNCAL_RESOURCE"],os.environ["OWNCAL_ADMIN"])
    else:
        with book.transaction() as con:
            row = authorized(con,os.environ["OWNCAL_RESOURCE"])
            con.execute("UPDATE resources SET revoked=1 WHERE id=?",(row["id"],))
            con.execute("DELETE FROM occupied WHERE resource=?",(row["id"],))
