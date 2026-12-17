# SPDX-License-Identifier: MPL-2.0
"""Team administration for the local bookings service."""
import argparse
import accounts
import time
import hashlib
import json
import os
import secrets

SCHEMA = """
CREATE TABLE IF NOT EXISTS teams(id TEXT PRIMARY KEY, quota INTEGER CHECK(quota>0));
CREATE TABLE IF NOT EXISTS members(
 id TEXT PRIMARY KEY, team TEXT REFERENCES teams, credential TEXT UNIQUE,
 role TEXT CHECK(role IN ('owner','editor','reader')), UNIQUE(team,id));
CREATE TABLE IF NOT EXISTS templates(
 team TEXT REFERENCES teams, name TEXT, config TEXT, PRIMARY KEY(team,name));
CREATE TABLE IF NOT EXISTS ownership(
 page TEXT PRIMARY KEY REFERENCES pages, team TEXT, member TEXT,
 FOREIGN KEY(team,member) REFERENCES members(team,id));
"""


def digest(secret):
    return hashlib.sha256(secret.encode()).hexdigest()


def identify(con, secret, roles, primary=False):
    row = con.execute("SELECT * FROM members WHERE credential=?", (digest(secret),)).fetchone()
    if not row and not primary:
        row = con.execute("""SELECT m.* FROM team_sessions s JOIN members m ON m.id=s.member
            WHERE s.credential=? AND s.expires>? AND m.credential IS NOT NULL""",
            (digest(secret),time.time())).fetchone()
    if not row or row["role"] not in roles:
        raise PermissionError("Acceso de equipo denegado")
    return row


def add(con, team, role):
    member, secret = secrets.token_hex(16), secrets.token_urlsafe(32)
    con.execute("INSERT INTO members VALUES(?,?,?,?)", (member,team,digest(secret),role))
    return dict(member=member, secret=secret, recovery=accounts.issue_recovery(con,member))


def manage(book, action, secret="", name="", config=None, quota=10):
    with book.transaction() as con:
        if action == "create":
            if not 1 <= quota <= 1000:
                raise ValueError("Límite fuera de rango")
            team = secrets.token_hex(16)
            con.execute("INSERT INTO teams VALUES(?,?)", (team,quota))
            return add(con, team, "owner")
        user = identify(con,secret,{"owner","editor","reader"})
        team = user["team"]
        if action == "list":
            return [r[0] for r in con.execute("SELECT name FROM templates WHERE team=? ORDER BY name",(team,))]
        if action == "read":
            return template(con,user,name)
        if user["role"] != "owner":
            raise PermissionError("Se requiere propietario")
        if action == "members":
            return [dict(r) for r in con.execute(
                "SELECT id,role FROM members WHERE team=? AND credential IS NOT NULL",(team,))]
        if action == "invite" and name in ("reader","editor"):
            return add(con,team,name)
        if action == "remove":
            if not con.execute("""UPDATE members SET credential=NULL
                WHERE team=? AND id=? AND role<>'owner' AND credential IS NOT NULL""",(team,name)).rowcount:
                raise ValueError("Miembro no disponible")
            accounts.revoke(con,name)
            con.execute("""UPDATE pages SET active=0,admin=NULL WHERE token IN
                (SELECT page FROM ownership WHERE team=? AND member=?)""",(team,name))
            return
        if action == "save" and name.strip() and isinstance(config,dict):
            con.execute("INSERT OR REPLACE INTO templates VALUES(?,?,?)",(team,name,json.dumps(config)))
            return
        if action == "delete":
            con.execute("DELETE FROM templates WHERE team=? AND name=?",(team,name))
            return
        raise ValueError("Acción incorrecta")


def template(con,user,name):
    row = con.execute("SELECT config FROM templates WHERE team=? AND name=?",
                      (user["team"],name)).fetchone()
    if not row:
        raise ValueError("Plantilla no disponible")
    return json.loads(row[0])


def publish(book, secret, name):
    with book.transaction() as con:
        user = identify(con,secret,{"owner","editor"})
        team = user["team"]
        count = con.execute("""SELECT count(*) FROM ownership o JOIN pages p ON p.token=o.page
                             WHERE o.team=? AND p.active=1""",(team,)).fetchone()[0]
        if count >= con.execute("SELECT quota FROM teams WHERE id=?",(team,)).fetchone()[0]:
            raise ValueError("Límite de páginas activas")
        token,admin = book._create(con, **template(con,user,name))
        con.execute("INSERT INTO ownership VALUES(?,?,?)",(token,team,user["id"]))
        return dict(token=token,admin=admin)


if __name__ == "__main__":
    from booking import Book
    parser = argparse.ArgumentParser()
    parser.add_argument("action",choices="create members invite remove save list read delete publish login logout logout-all reset-recovery recover export erase".split())
    parser.add_argument("name",nargs="?",default="")
    parser.add_argument("--file")
    parser.add_argument("--quota",type=int,default=10)
    parser.add_argument("--db",default="bookings.sqlite")
    opts = parser.parse_args()
    secret = os.environ.get("OWNCAL_TEAM","")
    book = Book(opts.db)
    if opts.action in {"login","logout","logout-all","reset-recovery","recover","export","erase"}:
        result = accounts.account(book,opts.action,secret,opts.name)
    elif opts.action == "publish":
        result = publish(book,secret,opts.name)
    else:
        config = None
        if opts.file:
            with open(opts.file) as stream:
                config = json.load(stream)
        result = manage(book,opts.action,secret,opts.name,config,opts.quota)
    print(json.dumps(result,ensure_ascii=False))
