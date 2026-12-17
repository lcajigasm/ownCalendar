# SPDX-License-Identifier: MPL-2.0
"""Generate local drafts. No network connection or outbound mail."""
from email.message import EmailMessage
from pathlib import Path
import argparse
import os
import tempfile
import time
from booking import Book


def write_draft(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as staging:
        try:
            staging.write(data)
            staging.flush()
            os.fsync(staging.fileno())
            try:
                os.link(staging.name,path)
            except FileExistsError:
                if path.is_symlink() or not path.is_file() or path.read_bytes()!=data:
                    raise
        finally:
            os.unlink(staging.name)


def export(book,admin,folder):
    folder=Path(folder)
    folder.mkdir(mode=0o700,parents=True,exist_ok=True)
    total=0
    with book.transaction() as con:
        book.expire(con)
        rows=con.execute("""
            SELECT m.*,a.page FROM mail m JOIN answers a ON a.receipt=m.receipt
            JOIN pages p ON p.token=a.page JOIN reviews r ON r.receipt=a.receipt
            WHERE p.admin=? AND p.active=1 AND m.due<=? AND
            ((m.subject='Recordatorio' AND r.state='approved' AND EXISTS(
             SELECT 1 FROM choices c JOIN slots s ON c.slot=s.id WHERE c.receipt=a.receipt AND s.start>?))
             OR (m.subject='Revisar reserva' AND r.state='pending')
             OR m.subject NOT IN ('Revisar reserva','Recordatorio'))
            """,(admin,time.time(),time.time())).fetchall()
        for row in rows:
            msg=EmailMessage()
            msg["To"]=row["destination"]
            msg["Subject"]=row["subject"]
            msg["X-Unsent"]="1"
            config=book.settings(con,row["page"])
            if config.get("replyTo"):
                msg["Reply-To"]=config["replyTo"]
            msg.set_content(row["body"])
            path=folder/(row["id"]+".eml")
            write_draft(path,msg.as_bytes())
            con.execute("DELETE FROM mail WHERE id=?",(row["id"],))
            total+=1
    return total


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("admin")
    parser.add_argument("folder")
    parser.add_argument("--db",default="bookings.sqlite")
    opts=parser.parse_args()
    print(export(Book(opts.db),opts.admin,opts.folder))
