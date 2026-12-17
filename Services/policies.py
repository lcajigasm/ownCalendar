# SPDX-License-Identifier: MPL-2.0
"""Scheduling policy for imported local availability snapshots."""
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo


def candidate_slots(settings, now):
    zone = ZoneInfo(settings["zone"])
    today = datetime.fromtimestamp(now,zone).date()
    horizon = int(settings.get("days", 14))
    step = int(settings.get("step", 15))
    length = int(settings.get("duration", 30))
    lead = int(settings.get("lead", 0))
    buffer = int(settings.get("margin", 0))
    if not (1 <= horizon <= 366 and 5 <= step <= 1440 and 5 <= length <= 1440
            and min(lead,buffer) >= 0):
        raise ValueError("Intervalos no válidos")
    busy = [(a-buffer*60,b+buffer*60) for a,b in settings.get("busy",[])]
    slots = set()
    for delta in range(horizon):
        day = today+timedelta(days=delta)
        if any(a <= day.isoformat() <= b for a,b in settings.get("vacations",[])):
            continue
        schedule = settings["week"].get(str(day.isoweekday()),[])
        for first,last in settings.get("exceptions",{}).get(day.isoformat(),schedule):
            if not 0 <= first < last <= 1440:
                raise ValueError("Franja no válida")
            midnight = datetime.combine(day,datetime.min.time(),zone)
            for minute in range(first,last-length+1,step):
                start = midnight+timedelta(minutes=minute)
                a = int(start.timestamp())
                b = a+length*60
                if datetime.fromtimestamp(a,zone) != start or a < now+lead*60:
                    continue
                if datetime.fromtimestamp(b,zone) > midnight+timedelta(minutes=last):
                    continue
                if not any(x < b and y > a for x,y in busy):
                    slots.add((a,b))
    return sorted(slots)


def day_bounds(stamp, zone):
    dt = datetime.fromtimestamp(stamp,ZoneInfo(zone))
    start = dt.replace(hour=0,minute=0,second=0,microsecond=0)
    return int(start.timestamp()),int((start+timedelta(days=1)).timestamp())
