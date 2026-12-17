# SPDX-License-Identifier: MPL-2.0
"""Private mail aliases for a local MTA pipe. Never execute attachments or store source mail."""
import argparse
from contextlib import contextmanager
from email import policy
from email.parser import BytesParser
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import sys
import time

LIMIT = 5_000_000
RETENTION = 30 * 86400


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


@contextmanager
def database(path):
    con = sqlite3.connect(path)
    try:
        con.execute("PRAGMA secure_delete=ON")
        con.execute("BEGIN IMMEDIATE")
        con.execute("CREATE TABLE IF NOT EXISTS aliases(address TEXT PRIMARY KEY, owner TEXT UNIQUE)")
        con.execute("""CREATE TABLE IF NOT EXISTS drafts(
                    address TEXT, uid TEXT, created REAL, draft TEXT, PRIMARY KEY(address,uid))""")
        con.execute("DELETE FROM drafts WHERE created < ?", (time.time()-RETENTION,))
        yield con
        con.commit()
    finally:
        con.close()


def register(con, domain):
    if not re.fullmatch(r"[a-z0-9.-]+", domain):
        raise ValueError("Dominio incorrecto")
    address = secrets.token_hex(18)+"@"+domain
    owner = secrets.token_urlsafe(32)
    con.execute("INSERT INTO aliases VALUES(?,?)", (digest(address), digest(owner)))
    return address, owner


def receive(con, address, raw):
    account = digest(address.strip().lower())
    if not con.execute("SELECT 1 FROM aliases WHERE address=?", (account,)).fetchone():
        raise ValueError("Dirección no disponible")
    if len(raw) > LIMIT:
        raise ValueError("Mensaje demasiado grande")
    msg = BytesParser(policy=policy.default).parsebytes(raw)
    uid = digest(str(msg.get("Message-ID") or hashlib.sha256(raw).hexdigest()).strip())
    if con.execute("SELECT 1 FROM drafts WHERE address=? AND uid=?", (account,uid)).fetchone():
        return False
    subject = str(msg.get("Subject", ""))[:500]
    items, attachments = [], []
    for index, part in enumerate(msg.walk()):
        if index >= 100:
            raise ValueError("Demasiadas partes MIME")
        if part.is_multipart():
            continue
        name = part.get_filename() or ""
        kind = part.get_content_type()
        if kind == "text/calendar" or name.lower().endswith(".ics"):
            ics = (part.get_payload(decode=True) or b"").decode("utf-8", "replace")
            if "BEGIN:VCALENDAR" in ics and "END:VCALENDAR" in ics:
                items.append(dict(kind="ics", text=ics))
        elif name or part.get_content_disposition() == "attachment":
            attachments.append(dict(name=name[:200], type=kind))
        elif kind == "text/plain":
            text = (part.get_payload(decode=True) or b"").decode("utf-8", "replace")
            for line in text.splitlines()[:100]:
                line = line.strip()
                if not line or line.startswith(">"):
                    continue
                if re.match(r"(?i)^(tarea|todo|task)\b|^- \[ \]", line):
                    items.append(dict(kind="task", text=line[:500]))
                elif re.search(r"(?i)\b(hoy|mañana|tomorrow|today|\d{1,2}:\d{2}|\d{4}-\d{2}-\d{2})\b", line):
                    items.append(dict(kind="event", text=line[:500]))
    if not items:
        items.append(dict(kind="review", text=subject))
    draft = json.dumps(dict(subject=subject, items=items, attachments=attachments))
    con.execute("INSERT INTO drafts VALUES(?,?,?,?)", (account,uid,time.time(),draft))
    return True


def manage(con, owner, action, uid=None):
    row = con.execute("SELECT address FROM aliases WHERE owner=?", (digest(owner),)).fetchone()
    if not row:
        raise ValueError("Clave no válida")
    if action == "review":
        return [dict(id=key, **json.loads(body)) for key,body in con.execute(
            "SELECT uid,draft FROM drafts WHERE address=? ORDER BY created", row)]
    if action == "discard":
        con.execute("DELETE FROM drafts WHERE address=? AND uid=?", (*row,uid))
    elif action == "revoke":
        con.execute("DELETE FROM drafts WHERE address=?", row)
        con.execute("DELETE FROM aliases WHERE address=?", row)


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["register","receive","review","discard","revoke","purge"])
    parser.add_argument("--db", default="inbound.sqlite")
    parser.add_argument("--domain", default="")
    parser.add_argument("--id")
    args = parser.parse_args()
    with database(Path(args.db)) as db:
        if args.action == "register":
            print(*register(db,args.domain))
        elif args.action == "receive":
            receive(db,os.environ["RECIPIENT"],sys.stdin.buffer.read(LIMIT+1))
        elif args.action != "purge":
            result = manage(db,os.environ["OWNCAL_MAIL_KEY"],args.action,args.id)
            if result is not None:
                print(json.dumps(result,indent=2))
