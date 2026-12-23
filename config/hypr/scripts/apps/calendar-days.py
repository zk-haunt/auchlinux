#!/usr/bin/env python3
"""Days the month views mark: holidays and your .ics calendars.

    calendar-days.py [--holidays ID] [--observances] [--feed URL|FILE]...

  --holidays ID   Google's public holiday calendar id (en.indian, en.usa…)
  --observances   also non-holiday observances
  --feed X        an .ics link or file; repeatable

Prints {"days": {"YYYY-MM-DD": [{title, kind, time}]}, "errors": []}. Links
are cached a day ($XDG_CACHE_HOME/auch/calendar), not fetched offline. RRULE
(daily, weekly, monthly, yearly; INTERVAL, COUNT, UNTIL), EXDATE and
RECURRENCE-ID are handled, from last year to next.
"""
import datetime
import hashlib
import json
import os
import re
import sys
import time
import urllib.request

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "auch", "calendar")
OFFLINE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "auch", "offline")
DAY = 86400
MAX_BYTES = 8 * 1024 * 1024


def holiday_url(cid):
    return "https://calendar.google.com/calendar/ical/" + cid.replace("#", "") + "%23holiday%40group.v.calendar.google.com/public/basic.ics"


def read_feed(src, errors):
    """The .ics text of a link (cached a day) or a file."""
    if not re.match(r"^https?://", src):
        try:
            with open(os.path.expanduser(src), encoding="utf-8", errors="replace") as f:
                return f.read(MAX_BYTES)
        except OSError as e:
            errors.append(f"{src}: {e.strerror}")
            return ""
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, hashlib.sha1(src.encode()).hexdigest()[:16] + ".ics")
    fresh = os.path.exists(path) and time.time() - os.path.getmtime(path) < DAY
    if not fresh and not os.path.exists(OFFLINE):
        try:
            req = urllib.request.Request(src, headers={"User-Agent": "auch-calendar/1"})
            with urllib.request.urlopen(req, timeout=20) as r:
                data = r.read(MAX_BYTES)
            if b"BEGIN:VCALENDAR" in data[:4096]:
                tmp = path + ".tmp"
                with open(tmp, "wb") as f:
                    f.write(data)
                os.replace(tmp, path)
            else:
                errors.append(f"{src}: not a calendar")
        except Exception as e:  # network errors of every kind: keep the old copy
            errors.append(f"{src}: {e}")
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def events(text):
    """Each VEVENT as {key: (params, value)}, lines unfolded."""
    lines = re.sub(r"\r?\n[ \t]", "", text).splitlines()
    ev = None
    for line in lines:
        if line == "BEGIN:VEVENT":
            ev = {}
        elif line == "END:VEVENT":
            if ev is not None:
                yield ev
            ev = None
        elif ev is not None and ":" in line:
            head, value = line.split(":", 1)
            name, *params = head.split(";")
            name = name.upper()
            if name == "EXDATE":   # may come many times, each a list
                ev.setdefault("EXDATE", []).extend((params, v) for v in value.split(","))
            else:
                ev.setdefault(name, (params, value))


def unescape(s):
    return s.replace("\\n", " ").replace("\\N", " ").replace("\\,", ",").replace("\\;", ";").replace("\\\\", "\\").strip()


def when(params, value):
    """(date, "HH:MM" or "") in local time."""
    value = value.strip()
    if "VALUE=DATE" in params or re.fullmatch(r"\d{8}", value):
        return datetime.date(int(value[:4]), int(value[4:6]), int(value[6:8])), ""
    m = re.fullmatch(r"(\d{8})T(\d{2})(\d{2})(\d{2})(Z?)", value)
    if not m:
        return None, ""
    d = datetime.datetime.strptime(m.group(1) + m.group(2) + m.group(3), "%Y%m%d%H%M")
    if m.group(5):
        d = d.replace(tzinfo=datetime.timezone.utc).astimezone()
    else:
        tz = next((p[5:] for p in params if p.startswith("TZID=")), None)
        if tz:
            try:
                from zoneinfo import ZoneInfo
                d = d.replace(tzinfo=ZoneInfo(tz)).astimezone()
            except Exception:
                pass
    return d.date(), d.strftime("%H:%M")


WEEKDAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]


def occurrences(start, rule, first, last, limit=1500):
    """The days a repeating event falls on, from START, within FIRST..LAST."""
    parts = dict(p.split("=", 1) for p in rule.split(";") if "=" in p)
    freq = parts.get("FREQ", "")
    try:
        step = max(1, int(parts.get("INTERVAL", "1")))
    except ValueError:
        step = 1
    count = int(parts["COUNT"]) if parts.get("COUNT", "").isdigit() else None
    until = None
    if "UNTIL" in parts:
        u = parts["UNTIL"]
        try:
            until = datetime.date(int(u[:4]), int(u[4:6]), int(u[6:8]))
        except ValueError:
            until = None
    byday = [d for d in parts.get("BYDAY", "").split(",") if d]
    bymonthday = [int(d) for d in parts.get("BYMONTHDAY", "").split(",") if re.fullmatch(r"-?\d+", d)]
    end = min(last, until) if until else last
    out, n = [], 0

    def take(d):
        nonlocal n
        if d < start or d > end or (count is not None and n >= count):
            return False
        n += 1
        if d >= first:
            out.append(d)
        return True

    def month_days(y, m):
        nxt = datetime.date(y + (m == 12), m % 12 + 1, 1)
        total = (nxt - datetime.date(y, m, 1)).days
        days = []
        for spec in byday:
            mm = re.fullmatch(r"([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)", spec)
            if not mm:
                continue
            wd = WEEKDAYS.index(mm.group(2))
            all_wd = [datetime.date(y, m, d) for d in range(1, total + 1) if datetime.date(y, m, d).weekday() == wd]
            if mm.group(1):
                k = int(mm.group(1))
                if -len(all_wd) <= k <= len(all_wd) and k != 0:
                    days.append(all_wd[k - 1] if k > 0 else all_wd[k])
            else:
                days += all_wd
        for md in bymonthday:
            d = md if md > 0 else total + md + 1
            if 1 <= d <= total:
                days.append(datetime.date(y, m, d))
        if not days and start.day <= total:
            days.append(datetime.date(y, m, start.day))
        return sorted(set(days))

    if freq == "DAILY":
        d = start
        while d <= end and len(out) < limit:
            if not take(d) and count is not None and n >= count:
                break
            d += datetime.timedelta(days=step)
    elif freq == "WEEKLY":
        wds = [WEEKDAYS.index(x[-2:]) for x in byday if x[-2:] in WEEKDAYS] or [start.weekday()]
        week = start - datetime.timedelta(days=start.weekday())
        while week <= end and len(out) < limit:
            for wd in sorted(set(wds)):
                take(week + datetime.timedelta(days=wd))
            if count is not None and n >= count:
                break
            week += datetime.timedelta(weeks=step)
    elif freq == "MONTHLY":
        y, m = start.year, start.month
        while datetime.date(y, m, 1) <= end and len(out) < limit:
            for d in month_days(y, m):
                take(d)
            if count is not None and n >= count:
                break
            m += step
            y, m = y + (m - 1) // 12, (m - 1) % 12 + 1
    elif freq == "YEARLY":
        y = start.year
        while y <= end.year and len(out) < limit:
            try:
                d = start.replace(year=y)
            except ValueError:  # 29 February
                d = datetime.date(y, 2, 28)
            take(d)
            if count is not None and n >= count:
                break
            y += step
    else:
        return [start] if first <= start <= last else []
    return out


def main():
    args = sys.argv[1:]
    if "-h" in args or "--help" in args:
        print(__doc__.strip())
        return
    feeds, observances = [], "--observances" in args
    i = 0
    while i < len(args):
        if args[i] == "--holidays" and i + 1 < len(args):
            if re.fullmatch(r"[a-z]{2}\.[a-z_]+", args[i + 1]):
                feeds.append(("holiday", holiday_url(args[i + 1])))
            i += 2
        elif args[i] == "--feed" and i + 1 < len(args):
            feeds.append(("event", args[i + 1]))
            i += 2
        else:
            i += 1

    today = datetime.date.today()
    first, last = datetime.date(today.year - 1, 1, 1), datetime.date(today.year + 1, 12, 31)
    days, errors = {}, []

    def add(day, title, kind, at):
        if first <= day <= last and title:
            entry = {"title": title[:80], "kind": kind, "time": at}
            day_list = days.setdefault(day.isoformat(), [])
            if entry not in day_list:
                day_list.append(entry)

    for kind, src in feeds:
        evs = list(events(read_feed(src, errors)))
        # moved or changed single occurrences replace the series' day
        moved = {}
        for ev in evs:
            if "RECURRENCE-ID" in ev and "UID" in ev:
                d, _ = when(*ev["RECURRENCE-ID"])
                if d:
                    moved.setdefault(ev["UID"][1], set()).add(d)
        for ev in evs:
            if "DTSTART" not in ev:
                continue
            if (ev.get("STATUS", ([], ""))[1].upper()) == "CANCELLED":
                continue
            start, at = when(*ev["DTSTART"])
            if not start:
                continue
            title = unescape(ev.get("SUMMARY", ([], ""))[1])
            k = kind
            if kind == "holiday":
                desc = unescape(ev.get("DESCRIPTION", ([], ""))[1]).lower()
                if desc.startswith("observance") or "observance" in desc.split(" ")[:1]:
                    if not observances:
                        continue
                    k = "observance"
            # multi-day all-day events: each day (14 at most)
            span = 1
            if not at and "DTEND" in ev:
                end, _ = when(*ev["DTEND"])
                if end and end > start:
                    span = min(14, (end - start).days)
            rule = ev.get("RRULE", ([], ""))[1].upper()
            starts = [start]
            if rule and "RECURRENCE-ID" not in ev:
                skip = {when(*x)[0] for x in ev.get("EXDATE", [])}
                skip |= moved.get(ev.get("UID", ([], ""))[1], set())
                starts = [d for d in occurrences(start, rule, first, last) if d not in skip]
            for s in starts:
                for n in range(span):
                    add(s + datetime.timedelta(days=n), title, k, at)

    print(json.dumps({"days": days, "errors": errors[:5]}, ensure_ascii=False))


if __name__ == "__main__":
    main()
