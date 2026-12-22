#!/usr/bin/env python3
"""A bar item (Settings → Appearance → Your own items): Claude Code's token
use from its own logs (~/.claude/projects/*.jsonl): the current 5-hour
block and its time left, today, and the last 7 days. Sends nothing.

  claude-usage.py            the above
  claude-usage.py --limits   also the plan's session and week usage and
                             resets (after impasto's claude_usage.py,
                             GPL-3.0), asked with Claude Code's login at most
                             every 5 minutes; the token is never kept or
                             renewed (renewing would sign Claude Code out)

Logs are read on from where the last run stopped (~/.cache/auch/claude-usage.json).
"""
import datetime
import json
import os
import sys
import time
import urllib.request

BLOCK_H = 5
HOME = os.path.expanduser("~")
CLAUDE = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(HOME, ".claude")
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "auch")
CACHE = os.path.join(CACHE_DIR, "claude-usage.json")
LIMITS_CACHE = os.path.join(CACHE_DIR, "claude-limits.json")
ICON = "󱚝"

now = time.time()


def load(path, empty):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, type(empty)) else empty
    except (OSError, ValueError):
        return empty


def save(path, data):
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(data, f)
        os.replace(tmp, path)
    except OSError:
        pass


def stamp(text):
    try:
        return datetime.datetime.fromisoformat(str(text).replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def scan(path, entry):
    """The new lines of one log into hourly buckets: hour → [in, out,
    cache write, cache read, answers]. An answer with several parts is
    written as several lines with the same ids and usage: counted once."""
    size = os.path.getsize(path)
    offset = entry.get("offset", 0)
    hours = entry.get("hours", {})
    recent = entry.get("recent", [])
    if size < offset:  # replaced, not grown: from the start
        offset, hours, recent = 0, {}, []
    with open(path, "rb") as f:
        f.seek(offset)
        for raw in f:
            if not raw.endswith(b"\n"):
                break  # half written: next time
            offset += len(raw)
            if b'"usage"' not in raw:
                continue
            try:
                o = json.loads(raw)
            except ValueError:
                continue
            m = o.get("message") or {}
            u = m.get("usage") if isinstance(m, dict) else None
            if not isinstance(u, dict):
                continue
            key = f"{m.get('id')}|{o.get('requestId')}"
            if key in recent:
                continue
            recent = (recent + [key])[-40:]
            t = stamp(o.get("timestamp", ""))
            if t is None:
                continue
            b = hours.setdefault(str(int(t // 3600)), [0, 0, 0, 0, 0])
            b[0] += u.get("input_tokens", 0) or 0
            b[1] += u.get("output_tokens", 0) or 0
            b[2] += u.get("cache_creation_input_tokens", 0) or 0
            b[3] += u.get("cache_read_input_tokens", 0) or 0
            b[4] += 1
    # a week and a day is all anything here looks at
    keep = str(int(now // 3600) - 8 * 24)
    hours = {h: v for h, v in hours.items() if int(h) >= int(keep)}
    return {"offset": offset, "mtime": os.path.getmtime(path), "hours": hours, "recent": recent}


def local():
    cache = load(CACHE, {})
    files = cache.get("files", {}) if cache.get("v") == 2 else {}
    total = {}
    seen = set()
    root = os.path.join(CLAUDE, "projects")
    for dirpath, _, names in os.walk(root):
        for n in names:
            if not n.endswith(".jsonl"):
                continue
            path = os.path.join(dirpath, n)
            seen.add(path)
            try:
                mtime = os.path.getmtime(path)
            except OSError:
                continue
            if now - mtime > 8 * 86400:
                files.pop(path, None)
                continue
            entry = files.get(path, {})
            if entry.get("mtime") != mtime or entry.get("offset", 0) != os.path.getsize(path):
                try:
                    entry = scan(path, entry)
                except OSError:
                    continue
                files[path] = entry
            for h, v in entry.get("hours", {}).items():
                t = total.setdefault(int(h), [0, 0, 0, 0, 0])
                for i in range(5):
                    t[i] += v[i]
    files = {p: e for p, e in files.items() if p in seen}
    save(CACHE, {"v": 2, "files": files})
    return total


def tokens(hours, first, last):
    s = [0, 0, 0, 0, 0]
    for h in range(first, last + 1):
        v = hours.get(h)
        if v:
            for i in range(5):
                s[i] += v[i]
    return s


def short(n):
    return f"{n / 1e6:.1f}M" if n >= 1e6 else f"{n / 1e3:.0f}k" if n >= 1e3 else str(n)


def when(t):
    d = datetime.datetime.fromtimestamp(t)
    today = datetime.date.today()
    if d.date() == today:
        return d.strftime("%H:%M")
    return d.strftime("%a %H:%M")


def limits():
    """The plan's figures: {session, week, models: [...]}, or None."""
    kept = load(LIMITS_CACHE, {})
    if kept.get("report") and now - kept.get("at", 0) < 300:
        return kept["report"]
    # asked recently and it didn't answer: not again for 5 minutes
    if kept.get("failed") and now - kept.get("at", 0) < 300:
        return kept.get("report")
    try:
        with open(os.path.join(CLAUDE, ".credentials.json"), encoding="utf-8") as f:
            oauth = json.load(f)["claudeAiOauth"]
        token = oauth["accessToken"]
        expires = oauth.get("expiresAt") or 0
    except (OSError, ValueError, KeyError, TypeError):
        return None
    if expires and expires / 1000 < now:
        return kept.get("report")  # Claude Code renews it when it next runs
    req = urllib.request.Request("https://api.anthropic.com/api/oauth/usage", headers={
        "Authorization": "Bearer " + token,
        "anthropic-beta": "oauth-2025-04-20",
        "User-Agent": "auch-bar",
    })
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            d = json.load(r)
    except Exception:
        save(LIMITS_CACHE, {"at": now, "failed": True, "report": kept.get("report")})
        return kept.get("report")

    def reading(pct, resets):
        try:
            return {"used": float(pct), "resets": stamp(resets or "") or 0}
        except (TypeError, ValueError):
            return None

    report = {"session": None, "week": None, "models": []}
    # one shape: a list of limits, each with its kind
    for e in d.get("limits") or []:
        if not isinstance(e, dict):
            continue
        r = reading(e.get("percent", e.get("utilization")), e.get("resets_at"))
        kind = e.get("kind")
        if kind == "session":
            report["session"] = r
        elif kind == "weekly_all":
            report["week"] = r
        elif r:
            model = ((e.get("scope") or {}).get("model") or {})
            name = model.get("display_name") or model.get("id")
            if name:
                report["models"].append({"name": name, **r})
    # the other: five_hour, seven_day, seven_day_<model>
    for k, v in d.items():
        if not isinstance(v, dict) or "utilization" not in v:
            continue
        r = reading(v.get("utilization"), v.get("resets_at"))
        if k == "five_hour":
            report["session"] = report["session"] or r
        elif k == "seven_day":
            report["week"] = report["week"] or r
        elif k.startswith("seven_day_") and r:
            report["models"].append({"name": k[10:].replace("_", " ").title(), **r})
    if not report["session"] and not report["week"]:
        save(LIMITS_CACHE, {"at": now, "failed": True, "report": kept.get("report")})
        return kept.get("report")
    save(LIMITS_CACHE, {"at": now, "report": report})
    return report


hours = local()
this_hour = int(now // 3600)

# the blocks: each starts on the hour of its first message and lasts five
# hours; a message after it ends starts the next
start = None
for h in sorted(hours):
    if h > this_hour:
        break
    if start is None or h >= start + BLOCK_H:
        start = h
running = start is not None and this_hour < start + BLOCK_H

midnight = int(datetime.datetime.combine(datetime.date.today(), datetime.time()).timestamp() // 3600)
day = tokens(hours, midnight, this_hour)
week = tokens(hours, this_hour - 7 * 24 + 1, this_hour)
lim = limits() if "--limits" in sys.argv[1:] else None


def total(s):
    # what counts against the plan, roughly: what's read fresh and written;
    # the cache's re-reads are cheap and would dwarf the rest
    return s[0] + s[1] + s[2]


lines = []
out = {"icon": ICON}
if running:
    blk = tokens(hours, start, this_hour)
    left = int((start + BLOCK_H) * 3600 - now)
    h, m = left // 3600, left % 3600 // 60
    out["text"] = f"{short(total(blk))} · {h}h{m:02d}"
    lines.append(f"This 5-hour block: {short(blk[0] + blk[2])} in, {short(blk[1])} out, {blk[4]} answers; "
                 f"it ends at {when((start + BLOCK_H) * 3600)} (in {h} h {m} min). Read again from the cache: {short(blk[3])}.")
else:
    out["text"] = "idle"
    lines.append("No 5-hour block running.")
lines.append(f"Today: {short(total(day))} tokens, {day[4]} answers. The last 7 days: {short(total(week))}, {week[4]} answers.")

if lim:
    s, w = lim.get("session"), lim.get("week")
    if s:
        out["text"] = f"{s['used']:.0f}%" + (f" · {out['text'].split(' · ')[1]}" if running else "")
        out["level"] = max(0, min(100, round(s["used"])))
        out["alert"] = s["used"] >= 90
        lines.insert(0, f"Plan, this session: {s['used']:.0f}% used" + (f", resets {when(s['resets'])}" if s.get("resets") else ""))
    if w:
        lines.insert(1 if s else 0, f"Plan, this week: {w['used']:.0f}% used" + (f", resets {when(w['resets'])}" if w.get("resets") else ""))
        if w["used"] >= 90:
            out["alert"] = True
    for mdl in lim.get("models", []):
        lines.insert(2, f"{mdl['name']}, this week: {mdl['used']:.0f}%")

out["tooltip"] = "Claude Code\n" + "\n".join(lines)
print(json.dumps(out, ensure_ascii=False))
