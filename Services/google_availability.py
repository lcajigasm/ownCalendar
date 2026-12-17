# SPDX-License-Identifier: MPL-2.0
"""Refresh a dedicated booking resource from Google Calendar free/busy."""
import argparse
from datetime import datetime, timezone
from http.client import HTTPSConnection
import json
import math
import os
import sqlite3

import resources


def timestamp(value):
    if not isinstance(value, str) or "T" not in value:
        raise ValueError("Fecha incorrecta")
    point = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if point.tzinfo is None:
        raise ValueError("Falta zona horaria")
    return point.timestamp()


def query(token, calendar, start, end):
    if not token or not token.isascii() or not all(32 < ord(c) < 127 for c in token):
        raise ValueError("Token incorrecto")
    def utc(t):
        return datetime.fromtimestamp(t, timezone.utc).isoformat()
    payload = {"timeMin": utc(start), "timeMax": utc(end), "items": [{"id": calendar}]}
    connection = HTTPSConnection("www.googleapis.com", timeout=10)
    try:
        connection.request("POST", "/calendar/v3/freeBusy", body=json.dumps(payload).encode(),
                           headers={"Authorization": "Bearer " + token,
                                    "Content-Type": "application/json"})
        response = connection.getresponse()
        if response.status != 200:
            raise ValueError("Disponibilidad no confirmada")
        data = response.read(1_000_001)
        if len(data) > 1_000_000:
            raise ValueError("Respuesta demasiado grande")
        return json.loads(data)
    finally:
        connection.close()


def intervals(reply, calendar, start, end):
    if (not isinstance(reply, dict) or reply.get("kind") != "calendar#freeBusy"
            or reply.get("error") or reply.get("groups")
            or timestamp(reply["timeMin"]) != start or timestamp(reply["timeMax"]) != end
            or not isinstance(reply["calendars"], dict)):
        raise ValueError("Cobertura incompleta")
    source = reply["calendars"][calendar]
    if (not isinstance(source, dict) or source.get("errors") or not isinstance(source["busy"], list)
            or len(source["busy"]) > 5000):
        raise ValueError("Calendario no disponible")
    result = []
    for entry in source["busy"]:
        a, b = timestamp(entry["start"]), timestamp(entry["end"])
        if a >= b or a >= end or b <= start:
            raise ValueError("Intervalo incorrecto")
        result.append([max(start, math.floor(a)), min(end, math.ceil(b))])
    return result


def refresh(book, secret, token, calendar, ttl=300):
    def fetch(start, end):
        if not calendar or calendar.strip() != calendar:
            raise ValueError("Calendario incorrecto")
        return intervals(query(token, calendar, start, end), calendar, start, end)
    return resources.refresh_calendar(book, secret, fetch, ttl)


def main():
    from booking import Book
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default="bookings.sqlite")
    parser.add_argument("--ttl", type=int, default=300)
    args = parser.parse_args()
    os.umask(0o077)
    try:
        result = refresh(Book(args.db), os.environ["OWNCAL_RESOURCE"],
                         os.environ.get("OWNCAL_GOOGLE_TOKEN"), os.environ.get("OWNCAL_GOOGLE_CALENDAR"),
                         args.ttl)
    except (ValueError, PermissionError, KeyError, OSError, sqlite3.Error):
        parser.exit(1, "No se pudo actualizar la disponibilidad de Google.\n")
    print("Ocupación actualizada hasta", datetime.fromtimestamp(result["expires"], timezone.utc))


if __name__ == "__main__":
    main()
