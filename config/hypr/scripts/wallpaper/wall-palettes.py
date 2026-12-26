#!/usr/bin/env python3
"""wall-palettes.py: each wallpaper's colours, for the picker (Super+Shift+W).

Reads the picker's thumbnails (~/.cache/auch/wall-thumbs/<md5 of path>.jpg, from
wall-menu.sh thumbs) and writes ~/.cache/auch/wall-palettes.tsv, a line each:

    <md5>  <TAB>  #rrggbb #rrggbb #rrggbb  <TAB>  <sort key>

the three main colours, and a key ordering the set as a spectrum (hue of the
liveliest colour; 300 and up: greys, dark to light). Only new thumbnails are read.
Needs python-pillow; without it nothing is written and the picker sorts by name.
"""
import colorsys
import os
import sys

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "auch")
THUMBS = os.path.join(CACHE, "wall-thumbs")
OUT = os.path.join(CACHE, "wall-palettes.tsv")

try:
    from PIL import Image
except ImportError:
    sys.exit(0)


def palette(path):
    im = Image.open(path).convert("RGB")
    im.thumbnail((96, 54))
    q = im.quantize(colors=6, method=Image.Quantize.MEDIANCUT)
    pal = q.getpalette()
    counts = sorted(q.getcolors() or [], reverse=True)
    total = sum(c for c, _ in counts) or 1
    cols = []
    for count, i in counts:
        r, g, b = pal[i * 3:i * 3 + 3]
        cols.append((count / total, r, g, b))
    hexes = ["#%02x%02x%02x" % (r, g, b) for _, r, g, b in cols[:3]]
    # liveliest colour with a fair share of the picture
    best, score = None, -1.0
    for share, r, g, b in cols[:5]:
        h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
        sc = s * (1 - abs(l - 0.5) * 1.4) * share ** 0.5
        if sc > score:
            best, score = (h, l, s), sc
    h, l, s = best
    # greys after the spectrum, dark to light
    key = 300 + l * 60 if s < 0.16 or score < 0.05 else h * 300 + l * 0.9
    return hexes, key


def main():
    known = {}
    if os.path.exists(OUT):
        for line in open(OUT, encoding="utf-8"):
            parts = line.rstrip("\n").split("\t")
            if len(parts) == 3:
                known[parts[0]] = line if line.endswith("\n") else line + "\n"
    try:
        names = [f for f in os.listdir(THUMBS) if f.endswith(".jpg") and len(f) == 36]
    except FileNotFoundError:
        return
    have = {f[:32] for f in names}
    # drop entries whose thumbnail is gone
    known = {k: v for k, v in known.items() if k in have}
    added = 0
    for f in names:
        k = f[:32]
        if k in known:
            continue
        try:
            hexes, key = palette(os.path.join(THUMBS, f))
        except Exception:
            continue
        known[k] = "%s\t%s\t%.2f\n" % (k, " ".join(hexes), key)
        added += 1
    tmp = OUT + ".new"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.writelines(known.values())
    os.replace(tmp, OUT)
    print("%d palettes, %d new" % (len(known), added))


if __name__ == "__main__":
    main()
