"""Local booking, polling and RSVP pages. Run with Python 3.11+."""
import argparse
import accounts
import booking_web
import hooks
import resources
import teams
from policies import candidate_slots,day_bounds
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError, available_timezones
from urllib.parse import urlsplit
import html
import json
import secrets
import sqlite3
import time
from contextlib import contextmanager, closing
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs

SCHEMA = """
CREATE TABLE IF NOT EXISTS pages (
 token TEXT PRIMARY KEY, admin TEXT UNIQUE, kind TEXT, title TEXT,
 capacity INTEGER CHECK(capacity>0), closes INTEGER, active INTEGER DEFAULT 1
);
CREATE TABLE IF NOT EXISTS settings (
 page TEXT PRIMARY KEY REFERENCES pages(token), properties TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS invitations (
 code TEXT PRIMARY KEY, page TEXT REFERENCES pages(token), receipt TEXT UNIQUE
);
CREATE TABLE IF NOT EXISTS slots (
 id INTEGER PRIMARY KEY, page TEXT REFERENCES pages(token),
 start INTEGER, finish INTEGER CHECK(finish>start), selected INTEGER DEFAULT 0,
 UNIQUE(page,start)
);
CREATE TABLE IF NOT EXISTS answers (
 receipt TEXT PRIMARY KEY, page TEXT REFERENCES pages(token), name TEXT,
 seats INTEGER CHECK(seats>=0), request TEXT, UNIQUE(page,request)
);
CREATE TABLE IF NOT EXISTS reviews (
 receipt TEXT PRIMARY KEY, code TEXT UNIQUE, state TEXT NOT NULL, expires REAL NOT NULL,
 email TEXT NOT NULL, note TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS mail (
 id TEXT PRIMARY KEY, receipt TEXT NOT NULL, destination TEXT NOT NULL,
 subject TEXT NOT NULL, body TEXT NOT NULL, due REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS choices (
 receipt TEXT REFERENCES answers(receipt), slot INTEGER REFERENCES slots(id),
 PRIMARY KEY(receipt,slot)
);
"""
class Conflict(ValueError):
    pass


def key():
    return secrets.token_urlsafe(24)


class Book:
    def __init__(self, path):
        self.path = path
        with self.transaction() as con:
            con.executescript(SCHEMA+hooks.SCHEMA+teams.SCHEMA+accounts.SCHEMA+resources.SCHEMA)

    @contextmanager
    def transaction(self):
        with closing(sqlite3.connect(self.path, timeout=5)) as con:
            con.row_factory = sqlite3.Row
            con.execute("PRAGMA foreign_keys=ON")
            with con:
                con.execute("BEGIN IMMEDIATE")
                yield con

    def create(self, kind, title, capacity, slots=None, closes=None, policy=None, profile=None):
        with self.transaction() as con:
            return self._create(con,kind,title,capacity,slots,closes,policy,profile)

    def _create(self, con, kind, title, capacity, slots=None, closes=None, policy=None, profile=None):
        config = dict(profile or {})
        if policy:
            slots = candidate_slots(policy,time.time())
            config["zone"] = policy["zone"]
            config["daily"] = policy.get("daily",0)
        ZoneInfo(config.get("zone","UTC"))
        if int(config.get("daily",0))<0:
            raise Conflict("Máximo diario incorrecto")
        if kind not in ("poll", "booking", "rsvp") or not slots or capacity < 1 or not closes:
            raise Conflict("Configuración incorrecta")
        if kind == "rsvp" and len(slots) != 1:
            raise Conflict("RSVP requiere una fecha")
        token, admin = key(), key()
        con.execute("INSERT INTO pages VALUES(?,?,?,?,?,?,1)",
                    (token, admin, kind, title, capacity, closes))
        con.execute("INSERT INTO settings VALUES(?,?)",(token,json.dumps(config)))
        con.executemany("INSERT INTO slots(page,start,finish) VALUES(?,?,?)",
                        [(token, start, end) for start, end in slots])
        hooks.enqueue(con,token,"page.created",kind=kind)
        return token, admin

    @staticmethod
    def settings(con,token):
        row = con.execute("SELECT properties FROM settings WHERE page=?",(token,)).fetchone()
        return json.loads(row[0]) if row else {}

    def invite(self,admin):
        with self.transaction() as con:
            page = con.execute("SELECT token FROM pages WHERE admin=? AND active=1",(admin,)).fetchone()
            if not page:
                raise Conflict("Página no disponible")
            code = key()
            con.execute("INSERT INTO invitations VALUES(?,?,NULL)",(code,page[0]))
            return page[0],code

    @staticmethod
    def resolve(con,token,receipt,settings):
        code = con.execute("SELECT receipt FROM invitations WHERE page=? AND code=?",
                           (token,receipt)).fetchone()
        if code:
            return code[0]
        if settings.get("private") and not con.execute(
                "SELECT 1 FROM invitations WHERE page=? AND receipt=?",(token,receipt)).fetchone():
            raise Conflict("Se necesita un enlace individual")
        return receipt

    @staticmethod
    def available(con,page,settings,slot):
        if slot["start"] <= time.time():
            return False
        if page["kind"] == "poll":
            return True
        if slot["used"] >= page["capacity"]:
            return False
        if page["kind"] != "booking":
            return True
        if settings.get("validUntil",float("inf")) <= time.time():
            return False
        if resources.blocked(con,page["token"],slot):
            return False
        limit = int(settings.get("daily",0))
        if limit:
            a,b = day_bounds(slot["start"],settings.get("zone","UTC"))
            total = con.execute("""
                SELECT COUNT(*) FROM answers a JOIN choices c ON a.receipt=c.receipt
                JOIN slots s ON c.slot=s.id WHERE a.page=? AND a.seats>0 AND s.start>=? AND s.start<?
                """,(page["token"],a,b)).fetchone()[0]
            if total >= limit:
                return False
        return not con.execute("""
            SELECT 1 FROM slots s JOIN pages p ON p.token=s.page
            WHERE (SELECT team FROM ownership WHERE page=p.token)
               IS (SELECT team FROM ownership WHERE page=?)
            AND s.id<>? AND s.start<? AND s.finish>? AND (
                (p.kind='booking' AND EXISTS(
                  SELECT 1 FROM choices c JOIN answers a ON a.receipt=c.receipt
                  WHERE c.slot=s.id AND a.seats>0))
                OR (p.kind='poll' AND p.active=1 AND (s.selected=1 OR
                  (p.closes>? AND NOT EXISTS(SELECT 1 FROM slots z WHERE z.page=p.token AND z.selected=1)))))
            """,(page["token"],slot["id"],slot["finish"],slot["start"],time.time())).fetchone()

    @staticmethod
    def page(con, token):
        row = con.execute("SELECT * FROM pages WHERE token=? AND active=1", (token,)).fetchone()
        if not row or row["closes"] <= time.time():
            raise Conflict("Página cerrada")
        return row

    @staticmethod
    def slots(con, token):
        return con.execute("""
            SELECT s.*, COALESCE(SUM(a.seats),0) AS used FROM slots s
            LEFT JOIN choices c ON c.slot=s.id
            LEFT JOIN answers a ON a.receipt=c.receipt
            WHERE s.page=? GROUP BY s.id ORDER BY s.start
            """, (token,)).fetchall()

    @staticmethod
    def expire(con):
        due = con.execute("""SELECT r.receipt,a.page FROM reviews r
            JOIN answers a ON a.receipt=r.receipt WHERE r.state='pending' AND r.expires<=?""",
            (time.time(),)).fetchall()
        for row in due:
            con.execute("UPDATE reviews SET state='expired' WHERE receipt=?",(row["receipt"],))
            con.execute("UPDATE answers SET seats=0 WHERE receipt=?",(row["receipt"],))
            hooks.enqueue(con,row["page"],"booking.expired",row["receipt"])

    def inbox(self,admin):
        with self.transaction() as con:
            self.expire(con)
            return [dict(row) for row in con.execute("""
            SELECT r.code,r.state,r.note,a.name,s.start,a.seats FROM reviews r
            JOIN answers a ON a.receipt=r.receipt JOIN pages p ON p.token=a.page
            JOIN choices c ON c.receipt=a.receipt JOIN slots s ON s.id=c.slot
            WHERE p.admin=? AND p.active=1 ORDER BY s.start""",(admin,))]

    def review(self,code,action,message=""):
        if action not in ("approved","rejected") or len(message)>500:
            raise Conflict("Decisión no válida")
        with self.transaction() as con:
            record=con.execute("""SELECT r.*,a.page,p.active,p.closes FROM reviews r
                JOIN answers a ON a.receipt=r.receipt JOIN pages p ON p.token=a.page
                WHERE r.code=?""",(code,)).fetchone()
            if not record or not record["active"] or record["state"]!="pending" or min(record["expires"],record["closes"])<=time.time():
                raise Conflict("Solicitud no disponible")
            receipt=record["receipt"]
            conflict = False
            if action=="approved":
                config = self.settings(con,record["page"])
                slot = con.execute("SELECT s.* FROM slots s JOIN choices c ON s.id=c.slot WHERE c.receipt=?",
                                   (receipt,)).fetchone()
                if not slot or config.get("validUntil",float("inf"))<=time.time() or resources.blocked(con,record["page"],slot):
                    action="rejected"
                    conflict=True
                    message="Horario ocupado o disponibilidad caducada. Elige otra fecha."
            con.execute("UPDATE reviews SET state=? WHERE code=?",(action,code))
            con.execute("DELETE FROM mail WHERE receipt=? AND subject='Revisar reserva'",(receipt,))
            if action=="rejected":
                con.execute("UPDATE answers SET seats=0 WHERE receipt=?",(receipt,))
                con.execute("DELETE FROM mail WHERE receipt=?",(receipt,))
            hooks.enqueue(con,record["page"],"booking."+action,receipt)
            if record["email"]:
                con.execute("INSERT INTO mail VALUES(?,?,?,?,?,?)",
                    (key(),receipt,record["email"],"Reserva aceptada" if action=="approved" else "Reserva rechazada",message,time.time()))

        if conflict:
            raise Conflict("La franja ya no está disponible. Se ha liberado la solicitud.")

    def reply(self, token, name, seats, ids, request, receipt=None,email="",note=""):
        if len(note)>500 or len(email)>254 or (email and ("@" not in email or any(c in email for c in "\r\n"))):
            raise Conflict("Correo o respuesta incorrectos")
        if not name.strip() or len(name)>100 or not request or len(request)>100 or seats<0:
            raise Conflict("Respuesta incorrecta")
        with self.transaction() as con:
            self.expire(con)
            page = self.page(con, token)
            settings = self.settings(con,token)
            identity = resources.digest(json.dumps([name,seats,sorted(set(ids)),receipt or "",email,note]))
            prior = con.execute("SELECT fingerprint,receipt FROM requests WHERE page=? AND operation=?",
                                (token,request)).fetchone()
            if prior:
                if prior["fingerprint"] != identity:
                    raise Conflict("Petición repetida con cambios")
                return prior["receipt"]
            invitation = receipt
            receipt = self.resolve(con,token,receipt,settings)
            existing = con.execute("SELECT * FROM answers WHERE page=? AND request=?",
                                   (token, request)).fetchone()
            if existing:
                if existing["name"] != name or existing["seats"] != seats or set(ids) != {
                    r[0] for r in con.execute("SELECT slot FROM choices WHERE receipt=?", (existing["receipt"],))
                }:
                    raise Conflict("Petición repetida con cambios")
                return existing["receipt"]
            modifying=bool(receipt)
            if receipt:
                if not con.execute("SELECT 1 FROM answers WHERE receipt=? AND page=?",
                                   (receipt, token)).fetchone():
                    raise Conflict("Enlace no válido")
                con.execute("DELETE FROM mail WHERE receipt=?",(receipt,))
                con.execute("DELETE FROM reviews WHERE receipt=?",(receipt,))
                con.execute("DELETE FROM choices WHERE receipt=?", (receipt,))
                con.execute("DELETE FROM answers WHERE receipt=?", (receipt,))
            else:
                receipt = key()
            slots = {s["id"]: s for s in self.slots(con, token)}
            poll = page["kind"] == "poll"
            if poll and any(s["selected"] for s in slots.values()):
                raise Conflict("Sondeo finalizado")
            if not ids or not set(ids) <= slots.keys() or (not poll and len(ids)!=1):
                raise Conflict("Selecciona una fecha válida")
            if poll and seats != 1:
                raise Conflict("Un voto por opción")
            for i in ids:
                slot = slots[i]
                if slot["start"] <= time.time() or (not poll and slot["used"]+seats > page["capacity"]):
                    raise Conflict("Fecha o plazas no disponibles")
                if seats and not self.available(con,page,settings,slot):
                    raise Conflict("La franja ya no está disponible. Actualiza la página para ver alternativas.")
            con.execute("UPDATE invitations SET receipt=? WHERE page=? AND code=?",(receipt,token,invitation))
            con.execute("INSERT INTO answers VALUES(?,?,?,?,?)",(receipt,token,name,seats,request))
            con.executemany("INSERT INTO choices VALUES(?,?)",[(receipt,i) for i in set(ids)])
            event = "response.cancelled" if not seats else "response.updated" if modifying else "response.created"
            if page["kind"]=="booking":
                event=event.replace("response","booking")
                pending=bool(seats and settings.get("manual"))
                state="pending" if pending else "approved" if seats else "cancelled"
                code=key()
                start=slots[ids[0]]["start"]
                expires=min(start,page["closes"],time.time()+settings.get("approvalMinutes",60)*60)
                con.execute("INSERT INTO reviews VALUES(?,?,?,?,?,?)",(receipt,code,state,expires,email,note))
                if pending:
                    event="booking.requested"
                    if settings.get("replyTo"):
                        con.execute("INSERT INTO mail VALUES(?,?,?,?,?,?)",(key(),receipt,settings["replyTo"],
                            "Revisar reserva","http://127.0.0.1:8765/review/"+code,time.time()))
                elif seats and email:
                    con.execute("INSERT INTO mail VALUES(?,?,?,?,?,?)",(key(),receipt,email,"Reserva confirmada",
                        settings.get("message","Reserva confirmada"),time.time()))
                if seats and email:
                    con.execute("INSERT INTO mail VALUES(?,?,?,?,?,?)",(key(),receipt,email,"Recordatorio",
                        page["title"],max(time.time(),start-3600)))
            con.execute("INSERT INTO requests VALUES(?,?,?,?)",(token,request,identity,receipt))
            hooks.enqueue(con,token,event,receipt,seats=seats,starts=[slots[i]["start"] for i in ids])
            return receipt

    def decide(self, admin, chosen=None):
        with self.transaction() as con:
            page = con.execute("SELECT * FROM pages WHERE admin=? AND active=1 AND kind='poll'",
                               (admin,)).fetchone()
            if not page:
                raise Conflict("Sondeo no disponible")
            slots = self.slots(con,page["token"])
            if any(s["selected"] for s in slots):
                raise Conflict("Ya existe una decisión")
            future = [s for s in slots if s["start"]>time.time()]
            if not future:
                raise Conflict("Sin fechas futuras")
            if chosen is None:
                chosen = max(future,key=lambda s:s["used"])["id"]
            if chosen not in {s["id"] for s in future}:
                raise Conflict("Fecha incorrecta")
            con.execute("UPDATE slots SET selected=1 WHERE id=?",(chosen,))
            hooks.enqueue(con,page["token"],"poll.decided",slot=chosen)
            return chosen

    def export(self, admin):
        with self.transaction() as con:
            return [dict(row) for row in con.execute("""
                SELECT a.name,a.seats,s.start,s.finish,s.selected FROM pages p
                JOIN answers a ON a.page=p.token JOIN choices c ON c.receipt=a.receipt
                JOIN slots s ON s.id=c.slot WHERE p.admin=? ORDER BY s.start
                """,(admin,))]

    def revoke(self,admin):
        with self.transaction() as con:
            page=con.execute("SELECT token FROM pages WHERE admin=? AND active=1",(admin,)).fetchone()
            if page:
                con.execute("UPDATE pages SET active=0 WHERE admin=?",(admin,))
                hooks.enqueue(con,page["token"],"page.revoked")


def handler(book):
    class Page(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def send(self, body, status=200):
            content,policy = booking_web.render(body,status)
            self.send_response(status)
            self.send_header("Content-Type","text/html; charset=utf-8")
            self.send_header("Content-Length",str(len(content)))
            self.send_header("Cache-Control","no-store")
            self.send_header("Referrer-Policy","no-referrer")
            self.send_header("Content-Security-Policy",policy)
            self.end_headers()
            self.wfile.write(content)

        def do_GET(self):
            token, _, receipt = urlsplit(self.path).path[1:].partition("/")
            try:
                if token=="inbox":
                    rows=book.inbox(receipt)
                    body="<h1>Solicitudes</h1>"
                    for row in rows:
                        label=html.escape(row["name"]+" · "+row["state"]+" · "+row["note"])
                        body+=f'<p><a href="/review/{row["code"]}">{label}</a></p>'
                    return self.send(body)
                if token=="review":
                    return self.send('<h1>Resolver solicitud</h1><form method="post"><label>Mensaje <input name="message" maxlength="500"></label><button name="action" value="approved">Aceptar</button><button name="action" value="rejected">Rechazar</button></form>')
                with book.transaction() as con:
                    book.expire(con)
                    token = urlsplit(self.path).path[1:].split("/")[0]
                    receipt = urlsplit(self.path).path[1:].partition("/")[2]
                    page = book.page(con,token)
                    settings = book.settings(con,token)
                    receipt = book.resolve(con,token,receipt,settings)
                    zone = ZoneInfo(parse_qs(urlsplit(self.path).query).get("zone",[settings.get("zone","UTC")])[0])
                    freshness = con.execute("""SELECT count(*),min(updated),min(expires),max(revoked)
                        FROM resources JOIN bindings ON id=resource WHERE page=?""",(token,)).fetchone()
                    slots = book.slots(con,token)
                    name, seats, ids = "", 1, set()
                    if receipt:
                        old = con.execute("SELECT * FROM answers WHERE receipt=? AND page=?",
                                          (receipt,token)).fetchone()
                        if not old:
                            raise Conflict("Enlace incorrecto")
                        name,seats = old["name"],old["seats"]
                        ids = {r[0] for r in con.execute("SELECT slot FROM choices WHERE receipt=?",(receipt,))}
                    slots = [slot for slot in slots if slot["selected"] or slot["id"] in ids
                             or book.available(con,page,settings,slot)]
                poll = page["kind"]=="poll"
                control = "checkbox" if poll else "radio"
                body = f'<h1>{html.escape(page["title"])}</h1>'
                body += '<form method="get"><label>Zona horaria <select name="zone">'
                for name_zone in sorted(available_timezones() | {zone.key}):
                    selected = " selected" if name_zone == zone.key else ""
                    body += f'<option{selected}>{html.escape(name_zone)}</option>'
                body += '</select></label><button>Mostrar horarios</button></form><form method="post">'
                body += "".join("<p>"+html.escape(str(settings.get(k,"")))+"</p>" for k in ("brand","description","host","location"))
                if settings.get("updated"):
                    body += "<p>Actualizado "+datetime.fromtimestamp(settings["updated"],zone).isoformat()+"</p>"
                if freshness[0]:
                    if freshness[1]:
                        body += "<p>Fuentes actualizadas desde "+datetime.fromtimestamp(freshness[1],zone).isoformat()+"</p>"
                    if freshness[3] or not freshness[2] or freshness[2]<=time.time():
                        body += "<p>Reservas suspendidas hasta renovar la disponibilidad.</p>"
                if not slots:
                    return self.send(body+"<p>Sin horarios disponibles</p></form>")
                body += f'<input type="hidden" name="request" value="{key()}">'
                body += f'<label>Nombre <input required autocomplete="name" maxlength="100" name="name" value="{html.escape(name)}"></label>'
                if page["kind"]=="booking":
                    body+='<p><label>Correo opcional <input name="email" autocomplete="email" type="email"></label></p>'
                    question=html.escape(settings.get("question") or "Observaciones")
                    body+=f'<p><label>{question}<input name="note" maxlength="500"></label></p>'
                    if settings.get("manual"):
                        body+="<p>La reserva requiere aprobación.</p>"
                if not poll:
                    body += f'<p><label>Plazas con acompañantes (0 para cancelar) <input name="seats" type="number" min="0" max="{page["capacity"]}" value="{seats}" required></label></p>'
                legend = "Elige uno o varios horarios" if poll else "Elige un horario"
                body += f'<fieldset><legend>{legend}</legend>'
                for slot in slots:
                    stamp = datetime.fromtimestamp(slot["start"],zone).strftime("%d/%m/%Y %H:%M %Z")+" · "+str((slot["finish"]-slot["start"])//60)+" min"
                    if slot["selected"]:
                        return self.send("<h1>Fecha elegida</h1>"+stamp)
                    checked = "checked" if slot["id"] in ids or len(slots)==1 else ""
                    body += f'<p><label><input type="{control}" name="slot" value="{slot["id"]}" {checked}>{stamp}</label></p>'
                self.send(body+'</fieldset><button>Guardar respuesta</button></form>')
            except (ZoneInfoNotFoundError,ValueError) as err:
                self.send(html.escape(str(err)) if isinstance(err, Conflict) else "Zona incorrecta",404)

        def do_POST(self):
            if self.path == "/api/account":
                return accounts.handle(book,self)
            if self.path == "/api/resource":
                return resources.handle(book,self)
            token, _, receipt = urlsplit(self.path).path[1:].partition("/")
            try:
                size = int(self.headers.get("Content-Length","0"))
                if not 0<size<=8192:
                    raise ValueError()
                data = parse_qs(self.rfile.read(size).decode(),max_num_fields=100)
                if token=="review":
                    book.review(receipt,data["action"][0],data.get("message",[""])[0])
                    return self.send("<h1>Decisión guardada</h1>")
                if "slot" not in data:
                    raise Conflict("Selecciona al menos un horario.")
                code = book.reply(token,data["name"][0],int(data.get("seats",["1"])[0]),
                                  [int(v) for v in data["slot"]],data["request"][0],receipt,data.get("email",[""])[0],data.get("note",[""])[0])
                self.send(f'<h1>Respuesta guardada</h1><a href="/{html.escape(token)}/{code}">Enlace privado para modificarla</a>')
            except Conflict as err:
                text = html.escape(str(err))
                if token and token != "review" and token.isascii() and all(c.isalnum() or c in "_-" for c in token):
                    text += '<p><a href="'+html.escape(urlsplit(self.path).path,quote=True)+'">Consultar alternativas</a></p>'
                self.send(text,409)
            except (KeyError,ValueError,OverflowError):
                self.send("Datos incorrectos",400)
    return Page


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("command",choices=["serve","create","decide","export","revoke","invite"])
    parser.add_argument("args",nargs="*")
    parser.add_argument("--db",default="bookings.sqlite")
    opts = parser.parse_args()
    book = Book(opts.db)
    if opts.command == "serve":
        ThreadingHTTPServer(("127.0.0.1",8765),handler(book)).serve_forever()
    elif opts.command == "create":
        with open(opts.args[0]) as source:
            token,admin = book.create(**json.load(source))
        print("http://127.0.0.1:8765/"+token,"Admin",admin,"Bandeja http://127.0.0.1:8765/inbox/"+admin)
    elif opts.command == "invite":
        token, invitation = book.invite(opts.args[0])
        print("http://127.0.0.1:8765/"+token+"/"+invitation)
    elif opts.command == "decide":
        print(book.decide(opts.args[0],int(opts.args[1]) if len(opts.args)>1 else None))
    elif opts.command == "export":
        print(json.dumps(book.export(opts.args[0]),ensure_ascii=False))
    else:
        book.revoke(opts.args[0])
