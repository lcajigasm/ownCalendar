# SPDX-License-Identifier: MPL-2.0
"""Read only free/busy periods from a dedicated CalDAV calendar collection."""
import argparse
from base64 import b64encode
from datetime import datetime, timezone
from http.client import HTTPConnection, HTTPSConnection
import os
import re
import sqlite3
from urllib.parse import urlsplit

import resources

FORMAT = "%Y%m%dT%H%M%SZ"


def stamp(seconds):
    return datetime.fromtimestamp(seconds, timezone.utc).strftime(FORMAT)


def timestamp(value):
    if not re.fullmatch(r"[0-9]{8}T[0-9]{6}Z", value):
        raise ValueError("Se necesita una fecha UTC")
    return int(datetime.strptime(value, FORMAT).replace(tzinfo=timezone.utc).timestamp())


def intervals(data, start, end):
    lines = re.sub(r"\r?\n[ \t]", "", data.decode("utf-8")).splitlines()
    if (lines[:1] != ["BEGIN:VCALENDAR"] or lines[-2:] != ["END:VFREEBUSY","END:VCALENDAR"]
            or [s for s in lines if s.startswith(("BEGIN:", "END:"))] !=
            ["BEGIN:VCALENDAR", "BEGIN:VFREEBUSY", "END:VFREEBUSY", "END:VCALENDAR"]):
        raise ValueError("Respuesta de disponibilidad incorrecta")
    header = lines[1:lines.index("BEGIN:VFREEBUSY")]
    if (header.count("VERSION:2.0") != 1
            or any(not item.startswith(("VERSION:","PRODID:","CALSCALE:")) for item in header)):
        raise ValueError("Cabecera de calendario no compatible")
    bounds = {}
    busy = []
    for line in lines[lines.index("BEGIN:VFREEBUSY")+1:-2]:
        params, sep, value = line.partition(":")
        field, *attributes = params.upper().split(";")
        if not sep or not value:
            raise ValueError("Propiedad incompleta")
        if field in ("DTSTART","DTEND"):
            if field in bounds or attributes:
                raise ValueError("Cobertura ambigua")
            bounds[field] = timestamp(value)
        elif field == "FREEBUSY":
            if (len({a.split("=")[0] for a in attributes}) != len(attributes)
                    or set(attributes) - {"VALUE=PERIOD","FBTYPE=FREE","FBTYPE=BUSY",
                                          "FBTYPE=BUSY-TENTATIVE","FBTYPE=BUSY-UNAVAILABLE"}):
                raise ValueError("Tipo de ocupación desconocido")
            for period in value.split(","):
                left, right = period.split("/")
                a = timestamp(left)
                if right.startswith("P"):
                    duration = re.fullmatch(r"P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", right)
                    if not duration or right.endswith("T"):
                        raise ValueError("Duración incorrecta")
                    d,h,m,s = (int(i or 0) for i in duration.groups())
                    b = a + ((d*24 + h)*60 + m)*60 + s
                else:
                    b = timestamp(right)
                if a >= b or a >= end or b <= start or len(busy) >= 5000:
                    raise ValueError("Intervalo incorrecto")
                if "FBTYPE=FREE" not in attributes:
                    busy.append([max(a,start), min(b,end)])
        elif field not in {"UID","DTSTAMP","ORGANIZER","ATTENDEE","COMMENT","CONTACT","URL"}:
            raise ValueError("Propiedad de disponibilidad no compatible")
    if bounds != {"DTSTART":start, "DTEND":end}:
        raise ValueError("Cobertura incompleta")
    return busy


def query(url, user, password, start, end):
    if not url or not user or not password or ":" in user:
        raise ValueError("Falta la colección o el acceso")
    target = urlsplit(url)
    local = target.scheme == "http" and target.hostname in {"127.0.0.1","::1"}
    if (not target.hostname or target.username is not None or target.query or target.fragment
            or not target.path.endswith("/") or (not local and target.scheme != "https")):
        raise ValueError("Se necesita la URL HTTPS de la colección")
    connection = (HTTPConnection if local else HTTPSConnection)(target.hostname, target.port, timeout=10)
    body = ('<C:free-busy-query xmlns:C="urn:ietf:params:xml:ns:caldav">'
            f'<C:time-range start="{stamp(start)}" end="{stamp(end)}"/>'
            '</C:free-busy-query>')
    auth = b64encode((user + ":" + password).encode()).decode("ascii")
    try:
        connection.request("REPORT", target.path, body.encode(), headers={
            "Depth":"1", "Content-Type":"application/xml", "Accept":"text/calendar",
            "Authorization":"Basic " + auth})
        response = connection.getresponse()
        # Xandikos serves its iCalendar REPORT as binary. Validate the full envelope in either case.
        if response.status != 200 or response.headers.get_content_type() not in (
                "text/calendar", "application/octet-stream"):
            raise ValueError("Consulta de disponibilidad rechazada")
        data = response.read(1_000_001)
        if len(data) > 1_000_000:
            raise ValueError("Respuesta demasiado grande")
        return intervals(data, start, end)
    finally:
        connection.close()


def refresh(book, secret, url, user, password, ttl=300):
    return resources.refresh_calendar(book, secret,
        lambda start,end: query(url, user, password, start, end), ttl)


if __name__ == "__main__":
    from booking import Book
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default="bookings.sqlite")
    parser.add_argument("--ttl", type=int, default=300)
    args = parser.parse_args()
    os.umask(0o077)
    try:
        result = refresh(Book(args.db), os.environ["OWNCAL_RESOURCE"], os.getenv("OWNCAL_DAV_URL"),
                         os.getenv("OWNCAL_DAV_USER"), os.getenv("OWNCAL_DAV_PASSWORD"), args.ttl)
    except (ValueError, PermissionError, KeyError, OSError, sqlite3.Error):
        parser.exit(1, "No se pudo actualizar la disponibilidad de CalDAV.\n")
    print("Ocupación actualizada hasta", datetime.fromtimestamp(result["expires"], timezone.utc))
