# SPDX-License-Identifier: MPL-2.0
"""Booking account lifecycle. Secrets never appear in request paths or exports."""
import json
import secrets
import time

SCHEMA = """
CREATE TABLE IF NOT EXISTS team_sessions(
 credential TEXT PRIMARY KEY, member TEXT NOT NULL REFERENCES members(id) ON DELETE CASCADE,
 expires INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS member_sessions ON team_sessions(member);
CREATE TABLE IF NOT EXISTS team_recovery(
 member TEXT PRIMARY KEY REFERENCES members(id) ON DELETE CASCADE, credential TEXT UNIQUE NOT NULL);
"""


def issue_recovery(con, member):
    from teams import digest
    key = secrets.token_urlsafe(32)
    con.execute("INSERT OR REPLACE INTO team_recovery VALUES(?,?)", (member, digest(key)))
    return key


def revoke(con, member):
    con.execute("DELETE FROM team_sessions WHERE member=?", (member,))
    con.execute("DELETE FROM team_recovery WHERE member=?", (member,))


def archive(con, user):
    team = user["team"]
    result = dict(version=1, member=user["id"], team=team, role=user["role"])
    if user["role"] == "owner":
        result["members"] = [dict(r) for r in con.execute(
            "SELECT id,role,credential IS NOT NULL AS active FROM members WHERE team=?", (team,))]
        result["templates"] = {r[0]: json.loads(r[1]) for r in con.execute(
            "SELECT name,config FROM templates WHERE team=?", (team,))}
        result["quota"] = con.execute("SELECT quota FROM teams WHERE id=?", (team,)).fetchone()[0]
    pages = []
    for row in con.execute("""SELECT p.*,o.member FROM pages p JOIN ownership o ON p.token=o.page
        WHERE o.team=? AND (o.member=? OR ?='owner')""", (team,user["id"],user["role"])):
        token = row["token"]
        page = {k: row[k] for k in ("kind","title","capacity","closes","active","member")}
        page["profile"] = json.loads(con.execute(
            "SELECT properties FROM settings WHERE page=?", (token,)).fetchone()[0])
        page["slots"] = [dict(s) for s in con.execute(
            "SELECT start,finish,selected FROM slots WHERE page=? ORDER BY start", (token,))]
        page["answers"] = []
        for answer in con.execute("""SELECT a.receipt,a.name,a.seats,r.state,r.email,r.note
                FROM answers a LEFT JOIN reviews r USING(receipt) WHERE a.page=?""", (token,)):
            entry = dict(answer)
            receipt = entry.pop("receipt")
            entry["starts"] = [s[0] for s in con.execute("""SELECT s.start FROM slots s
                JOIN choices c ON s.id=c.slot WHERE c.receipt=? ORDER BY s.start""", (receipt,))]
            page["answers"].append(entry)
        pages.append(page)
    result["pages"] = pages
    return result


def erase(con, user):
    # Scoped by the authenticated identity. Bound rooms can be shared across teams.
    owner = user["role"] == "owner"
    team, member = user["team"], user["id"]
    tokens = con.execute("SELECT page FROM ownership WHERE team=? AND (member=? OR ?)",
                         (team, member, owner)).fetchall()
    for (token,) in tokens:
        for table in ("choices", "reviews", "mail"):
            con.execute(f"DELETE FROM {table} WHERE receipt IN (SELECT receipt FROM answers WHERE page=?)",
                        (token,))
        con.execute("DELETE FROM attempts WHERE delivery IN (SELECT id FROM deliveries WHERE page=?)",
                    (token,))
        for table in ("bindings","requests","deliveries","answers","invitations","settings","slots","ownership"):
            con.execute(f"DELETE FROM {table} WHERE page=?", (token,))
        con.execute("DELETE FROM pages WHERE token=?", (token,))
    if owner:
        con.execute("DELETE FROM templates WHERE team=?", (team,))
        con.execute("DELETE FROM members WHERE team=?", (team,))
        con.execute("DELETE FROM teams WHERE id=?", (team,))
    else:
        con.execute("DELETE FROM members WHERE team=? AND id=?", (team,member))


def account(book, action, credential, confirm=""):
    from teams import digest, identify
    with book.transaction() as con:
        now = int(time.time())
        con.execute("DELETE FROM team_sessions WHERE expires<=?", (now,))
        if action == "recover":
            row = con.execute("""SELECT member FROM team_recovery JOIN members ON id=member
                WHERE team_recovery.credential=? AND members.credential IS NOT NULL""",
                (digest(credential),)).fetchone()
            if not row:
                raise PermissionError()
            member = row[0]
            revoke(con,member)
            key = secrets.token_urlsafe(32)
            con.execute("UPDATE members SET credential=? WHERE id=?", (digest(key), member))
            return dict(member=member, secret=key, recovery=issue_recovery(con,member))
        user = identify(con,credential,{"owner","editor","reader"}, primary=action in
                        {"login","reset-recovery","erase","logout-all"})
        member = user["id"]
        if action == "login":
            key = secrets.token_urlsafe(32)
            expires = now + 3600
            con.execute("INSERT INTO team_sessions VALUES(?,?,?)", (digest(key),member,expires))
            return dict(session=key, expires=expires, member=member, team=user["team"], role=user["role"])
        if action == "reset-recovery":
            return dict(recovery=issue_recovery(con,member))
        if action == "logout":
            if not con.execute("DELETE FROM team_sessions WHERE credential=?", (digest(credential),)).rowcount:
                raise PermissionError()
            return {}
        if action == "logout-all":
            con.execute("DELETE FROM team_sessions WHERE member=?", (member,))
            return {}
        if action == "export":
            return archive(con,user)
        if action == "erase":
            expected = user["team"] if user["role"] == "owner" else member
            if confirm != expected:
                raise ValueError("Identificador de confirmación incorrecto")
            erase(con,user)
            return {}
        raise ValueError("Operación de cuenta desconocida")


def handle(book, request):
    def send(status, value):
        data = json.dumps(value).encode()
        request.send_response(status)
        request.send_header("Content-Type","application/json")
        request.send_header("Content-Length",str(len(data)))
        request.send_header("Cache-Control","no-store")
        request.end_headers()
        request.wfile.write(data)

    auth = request.headers.get("Authorization","")
    if "Origin" in request.headers or not auth.startswith("Bearer "):
        return send(401,{})
    try:
        size = int(request.headers.get("Content-Length","0"))
        if not 0 < size <= 4096 or request.headers.get_content_type() != "application/json":
            raise ValueError()
        data = json.loads(request.rfile.read(size))
        if not isinstance(data,dict) or set(data)-{"action","confirm","name"} or not isinstance(data.get("action"),str):
            raise ValueError()
        action = data["action"]
        if action in ("list","members","read","publish"):
            from teams import manage, publish
            name = data.get("name","")
            if not isinstance(name,str):
                raise ValueError()
            if action == "publish":
                result = publish(book,auth[7:],name)
            else:
                result = manage(book,action,auth[7:],name)
        else:
            result = account(book,action,auth[7:],data.get("confirm",""))
    except PermissionError:
        return send(403,{})
    except (ValueError, RecursionError, TypeError, KeyError, OverflowError):
        return send(400,{})
    return send(200,result)
