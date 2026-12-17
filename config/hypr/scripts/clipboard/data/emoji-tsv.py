#!/usr/bin/env python3
"""Build emoji.tsv, the emoji picker's list (config/quickshell/auch/clipboard/SymbolView.qml).

    curl -fsSLO https://unicode.org/Public/17.0.0/emoji/emoji-test.txt
    python3 emoji-tsv.py emoji-test.txt > emoji.tsv

Unicode's emoji-test.txt gives every emoji in keyboard order with its group and
name; emoji.db (beside this file, also read by emoji-picker.sh's fallback menu)
adds search words. One line per emoji, tab-separated:

    emoji  group  name  words  tones

group is smileys, people, nature, food, travel, activities, objects, symbols or
flags; tones is empty, or the five skin-tone forms (light to dark), comma-
separated. Skin-tone forms and the Component group (bare tones, hair) aren't
lines of their own.

Unicode data: (c) Unicode, Inc., Unicode License v3 (unicode.org/license.txt).
"""
import os
import re
import sys

GROUPS = {
    "Smileys & Emotion": "smileys",
    "People & Body": "people",
    "Animals & Nature": "nature",
    "Food & Drink": "food",
    "Travel & Places": "travel",
    "Activities": "activities",
    "Objects": "objects",
    "Symbols": "symbols",
    "Flags": "flags",
}
TONES = ["light skin tone", "medium-light skin tone", "medium skin tone",
         "medium-dark skin tone", "dark skin tone"]
LINE = re.compile(r"^([0-9A-F ]+?)\s*;\s*fully-qualified\s*#\s*(\S+)\s+E\d+\.\d+\s+(.+)$")


def bare(s):
    return s.replace("️", "")


def main(path):
    words = {}
    db = os.path.join(os.path.dirname(os.path.abspath(__file__)), "emoji.db")
    with open(db, encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split(" ", 1)
            if len(parts) == 2:
                words[bare(parts[0])] = parts[1]

    group = None
    order, info, tones = [], {}, {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("# group:"):
                group = GROUPS.get(line.split(":", 1)[1].strip())
                continue
            m = LINE.match(line)
            if not m or group is None:
                continue
            emoji, name = m.group(2), m.group(3).strip()
            base, _, tone = name.rpartition(": ")
            if "skin tone" in tone:
                # one tone for the whole emoji: light, ..., dark
                if tone in TONES:
                    tones.setdefault(base, {})[TONES.index(tone)] = emoji
                continue
            order.append(name)
            info[name] = (emoji, group)

    out = sys.stdout
    for name in order:
        emoji, group = info[name]
        t = tones.get(name, {})
        five = ",".join(t[i] for i in range(5)) if len(t) == 5 else ""
        # the name again, minus what the words already say
        extra = words.get(bare(emoji), "")
        extra = extra[len(name):].strip() if extra.lower().startswith(name.lower()) else extra
        clean = lambda s: s.replace("\t", " ").replace("\n", " ")
        out.write("\t".join([emoji, group, clean(name), clean(extra), five]) + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
