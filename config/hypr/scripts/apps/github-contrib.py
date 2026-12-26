#!/usr/bin/env python3
"""github-contrib.py USER: a GitHub user's public contributions calendar
(the grid their profile shows), for the desktop's GitHub widget
(quickshell/desktop/GithubFace.qml). Prints [[date, level 0-4, count], ...]
as JSON, oldest first. Kept in ~/.cache/auch/github-USER.json and asked again
after six hours; never asked in offline mode (the cached copy then). No key:
github.com/users/USER/contributions is the page the profile loads.
"""
import json
import os
import re
import sys
import time
import urllib.request
from html.parser import HTMLParser


class Calendar(HTMLParser):
    def __init__(self):
        super().__init__()
        self.days = {}          # id -> [date, level, count]
        self.tip_for = None
        self.counts = {}        # id -> count

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "td" and "data-date" in a and "data-level" in a:
            self.days[a.get("id", a["data-date"])] = [a["data-date"], int(a["data-level"]), 0]
        elif tag == "tool-tip":
            self.tip_for = a.get("for")

    def handle_data(self, data):
        if self.tip_for:
            m = re.match(r"\s*(\d+)", data)
            self.counts[self.tip_for] = int(m.group(1)) if m else 0

    def handle_endtag(self, tag):
        if tag == "tool-tip":
            self.tip_for = None


def main():
    user = sys.argv[1] if len(sys.argv) > 1 else ""
    if not re.fullmatch(r"[A-Za-z0-9-]{1,39}", user):
        sys.exit("github-contrib.py USER (a GitHub user name)")
    cache_dir = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "auch")
    cache = os.path.join(cache_dir, f"github-{user}.json")
    offline = os.path.exists(os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "auch/offline"))
    fresh = os.path.exists(cache) and time.time() - os.path.getmtime(cache) < 6 * 3600
    if not fresh and not offline:
        try:
            req = urllib.request.Request(f"https://github.com/users/{user}/contributions", headers={"User-Agent": "auchlinux"})
            html = urllib.request.urlopen(req, timeout=20).read().decode("utf-8", "replace")
            cal = Calendar()
            cal.feed(html)
            for k, v in cal.days.items():
                v[2] = cal.counts.get(k, 0)
            out = sorted(cal.days.values())
            if out:
                os.makedirs(cache_dir, exist_ok=True)
                with open(cache + ".tmp", "w") as f:
                    json.dump(out, f)
                os.replace(cache + ".tmp", cache)
        except Exception:
            pass
    if os.path.exists(cache):
        with open(cache) as f:
            print(f.read())


if __name__ == "__main__":
    main()
