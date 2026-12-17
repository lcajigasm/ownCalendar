# SPDX-License-Identifier: MPL-2.0
"""Generate a portable calendar of confirmed bookings for one page."""
from datetime import datetime, timezone
from hashlib import sha256
import os
import sys


def stamp(epoch):
    return datetime.fromtimestamp(epoch, timezone.utc).strftime("%Y%m%dT%H%M%SZ")


def escape(value):
    return (value.replace("\\","\\\\").replace("\r","").replace("\n","\\n")
            .replace(",","\\,").replace(";","\\;"))


def fold(line):
    part = ""
    for char in line:
        if len((part + char).encode()) > 75:
            yield part
            part = " "
        part += char
    yield part


def export(book, admin):
    with book.transaction() as con:
        page = con.execute("SELECT * FROM pages WHERE admin=? AND active=1 AND kind='booking'",
                           (admin,)).fetchone()
        if not page:
            raise ValueError("Página no disponible")
        profile = book.settings(con,page["token"])
        rows = con.execute("""SELECT a.receipt,s.start,s.finish FROM answers a
            JOIN reviews r ON r.receipt=a.receipt JOIN choices c ON c.receipt=a.receipt
            JOIN slots s ON s.id=c.slot WHERE a.page=? AND a.seats>0 AND r.state='approved'
            ORDER BY s.start""",(page["token"],)).fetchall()
    lines = ["BEGIN:VCALENDAR","VERSION:2.0","PRODID:-//ownCalendar//Bookings//ES"]
    now = stamp(datetime.now(timezone.utc).timestamp())
    for row in rows:
        uid = sha256(row["receipt"].encode()).hexdigest()
        lines.extend(["BEGIN:VEVENT","UID:"+uid+"@owncalendar","DTSTAMP:"+now,
                      "DTSTART:"+stamp(row["start"]),"DTEND:"+stamp(row["finish"]),
                      "SUMMARY:"+escape(page["title"]),
                      "LOCATION:"+escape(profile.get("location","")),
                      "X-OWNCALENDAR-GROUP:"+escape(profile.get("destination","Personal")),
                      "END:VEVENT"])
    lines.append("END:VCALENDAR")
    return "\r\n".join(part for line in lines for part in fold(line))+"\r\n"


if __name__ == "__main__":
    from booking import Book
    sys.stdout.buffer.write(export(Book(os.environ.get("OWNCAL_DB","bookings.sqlite")),
                                   os.environ["OWNCAL_ADMIN"]).encode())
