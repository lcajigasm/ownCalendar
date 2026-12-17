# SPDX-License-Identifier: MPL-2.0
"""Synchronize one booking page to a private calendar file and optional EML outbox."""
import argparse
from hashlib import sha256
import sqlite3
import os
from pathlib import Path
import re
import tempfile
import time

from booking import Book
from calendar_export import export as calendar
from mailbox_export import export as drafts


def refresh(book, admin, folder):
    folder = Path(folder)/sha256(admin.encode()).hexdigest()
    folder.mkdir(mode=0o700,parents=True,exist_ok=True)
    target = folder/"confirmadas.ics"
    try:
        data = calendar(book,admin).encode()
    except ValueError:
        # A revoked or erased page must not leave the last snapshot live.
        target.unlink(missing_ok=True)
        raise
    def content(raw):
        return re.sub(rb"(?m)^DTSTAMP:[0-9TZ]+\r\n", b"", raw)
    if target.exists() and content(target.read_bytes()) == content(data):
        return False
    with tempfile.NamedTemporaryFile(dir=folder,delete=False) as tmp:
        try:
            tmp.write(data)
            tmp.flush()
            os.fsync(tmp.fileno())
            os.replace(tmp.name,target)
        finally:
            Path(tmp.name).unlink(missing_ok=True)
    return True


def run(book, admin, folder, interval, outbox=False):
    while True:
        try:
            refresh(book,admin,folder)
            if outbox:
                drafts(book,admin,Path(folder)/sha256(admin.encode()).hexdigest()/"correo")
        except (OSError, sqlite3.OperationalError):
            if not interval:
                raise
            print("No se pudo actualizar la carpeta. Se reintentará.",flush=True)
        if not interval:
            break
        time.sleep(interval)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("--db",default="bookings.sqlite")
    parser.add_argument("--interval",type=int,default=60)
    parser.add_argument("--outbox",action="store_true")
    args = parser.parse_args()
    if args.interval < 0:
        parser.error("Intervalo incorrecto")
    os.umask(0o077)
    run(Book(args.db),os.environ["OWNCAL_ADMIN"],args.folder,args.interval,args.outbox)
