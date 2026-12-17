# SPDX-License-Identifier: MPL-2.0
"""Calendar grants for authenticated accounts. No access to the owner's change history."""
import base64
import hashlib
import json
import secrets
from uuid import UUID, uuid4

SCHEMA = """
CREATE TABLE IF NOT EXISTS grants(
 id TEXT PRIMARY KEY, calendar TEXT NOT NULL REFERENCES accounts(id),
 issuer TEXT NOT NULL REFERENCES accounts(id), recipient TEXT REFERENCES accounts(id),
 role TEXT NOT NULL CHECK(role IN ('reader','editor','delegate')),
 parent TEXT REFERENCES grants(id) ON DELETE CASCADE,
 publication TEXT UNIQUE,
 CHECK((recipient IS NULL) != (publication IS NULL)),
 UNIQUE(calendar,recipient)
);
CREATE INDEX IF NOT EXISTS grants_parent ON grants(parent);
CREATE INDEX IF NOT EXISTS grants_recipient ON grants(recipient);
"""


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def visible(payload):
    if not payload:
        return None
    try:
        row = json.loads(base64.b64decode(payload,validate=True))
        if (isinstance(row,dict) and row.get("confidential") is False
                and row.get("hidden") is False and row.get("details") is None
                and row.get("attachments") is None and isinstance(row.get("title"),str)):
            return row
    except (ValueError,TypeError,RecursionError):
        pass
    return None


def shared(con, actor, body, deny):
    action = body["action"]
    if "id" in body:
        body = dict(body,id=str(UUID(body["id"])))
    if action == "list":
        # A publisher can see the grant tree. Delegates can see their direct grants only.
        return dict(grants=[dict(r) for r in con.execute("""
            SELECT id,calendar,issuer,recipient,role,parent FROM grants
            WHERE calendar=? OR issuer=? OR recipient=? ORDER BY rowid""",(actor,actor,actor))])
    if action == "revoke":
        if not con.execute("""DELETE FROM grants WHERE id=? AND
                (calendar=? OR issuer=? OR recipient=?)""",(body["id"],actor,actor,actor)).rowcount:
            raise deny(403)
        return {}
    if action == "subscribe":
        link = con.execute("SELECT * FROM grants WHERE publication=?",
                           (digest(body["code"]),)).fetchone()
        if not link:
            raise deny(403)
        return grant(con, link["calendar"],link["issuer"],actor,"reader",link["id"],deny)
    if action in ("grant","publish"):
        calendar = str(UUID(body["calendar"]))
        parent = None
        if actor != calendar:
            access = con.execute("SELECT id,role FROM grants WHERE calendar=? AND recipient=?",
                                 (calendar,actor)).fetchone()
            if not access or access["role"] != "delegate" or action == "publish":
                raise deny(403)
            parent = access["id"]
        if action == "publish":
            code = secrets.token_urlsafe(32)
            uid = str(uuid4())
            con.execute("""INSERT INTO grants VALUES(?,?,?,NULL,'reader',NULL,?)""",
                        (uid,calendar,actor,digest(code)))
            return dict(id=uid,code=code)
        role = body["role"]
        if role not in ("reader","editor","delegate") or (parent and role == "delegate"):
            raise deny(403)
        return grant(con,calendar,actor,str(UUID(body["recipient"])),role,parent,deny)
    access = con.execute("SELECT * FROM grants WHERE id=? AND recipient=?",
                         (body["id"],actor)).fetchone()
    if not access:
        raise deny(403)
    calendar = access["calendar"]
    if action == "read":
        cursor = body.get("cursor",0)
        if type(cursor) is not int or cursor < 0:
            raise deny(400)
        head = con.execute("SELECT seq FROM accounts WHERE id=?",(calendar,)).fetchone()[0]
        if head != body.get("revision",head):
            raise deny(409)
        # Filter *after* finding each current revision, including deletes and privacy changes.
        records = con.execute("""SELECT seq,object,payload FROM changes c WHERE account=? AND seq>?
            AND seq=(SELECT max(seq) FROM changes WHERE account=c.account AND object=c.object)
            ORDER BY seq LIMIT 51""",(calendar,cursor))
        result, size, more = [], 0, False
        for record in records:
            size += len(record["payload"] or "")
            if size > 2000000 or len(result) >= 50:
                more = True
                break
            cursor = record["seq"]
            if visible(record["payload"]) is not None:
                result.append(dict(record))
        # A page may contain only private records. Continue until the head is reached.
        return dict(items=result,revision=head,cursor=cursor,more=more or cursor<head)
    if action != "rename" or access["role"] not in ("editor","delegate"):
        raise deny(403)
    uid = str(UUID(body["object"]))
    current = con.execute("""SELECT seq,payload FROM changes WHERE account=? AND object=?
                           ORDER BY seq DESC LIMIT 1""",(calendar,uid)).fetchone()
    item = visible(current["payload"]) if current else None
    if item is None:
        raise deny(403)
    if body["expected"] != current["seq"]:
        raise deny(409)
    title = body["title"]
    if not isinstance(title,str) or not title.strip() or len(title)>500:
        raise deny(400)
    item["title"] = title.strip()
    payload = base64.b64encode(json.dumps(item,ensure_ascii=False,separators=(",",":")).encode()).decode()
    if len(payload)>512000:
        raise deny(413)
    seq = con.execute("UPDATE accounts SET seq=seq+1 WHERE id=? RETURNING seq",(calendar,)).fetchone()[0]
    con.execute("INSERT INTO changes VALUES(?,?,?,?,?,?)",
                (calendar,seq,uid,payload,str(uuid4()),digest(payload)))
    return dict(seq=seq)


def grant(con,calendar,issuer,recipient,role,parent,deny):
    if recipient == calendar or not con.execute("SELECT 1 FROM accounts WHERE id=?", (recipient,)).fetchone():
        raise deny(403)
    existing = con.execute("SELECT id,parent,role FROM grants WHERE calendar=? AND recipient=?",
                           (calendar,recipient)).fetchone()
    if existing:
        if parent == existing["parent"] and role == existing["role"]:
            return dict(id=existing["id"])
        raise deny(409)
    uid = str(uuid4())
    con.execute("INSERT INTO grants VALUES(?,?,?,?,?,?,NULL)",(uid,calendar,issuer,recipient,role,parent))
    return dict(id=uid)
