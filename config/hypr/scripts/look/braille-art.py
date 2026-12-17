#!/usr/bin/env python3
"""braille-art.py: a picture in braille dots, as text, for fastfetch's "dots"
look (after 1amSimp1e's dotted neofetch picture; our own code). Each
character is 2 x 4 dots; the picture is dithered by ImageMagick and kept to
every other dot (a dotted screen).

  braille-art.py PICTURE [COLS] [ROWS]   to stdout; 32 x 16 by default
  braille-art.py --look                  the dots look's picture, 20 x 10, from
                                         the wallpaper (or the pinned one) into
                                         ~/.config/fastfetch/assets/dots.txt
  braille-art.py --pin FILE              keep one picture: a braille .txt, or
                                         a picture drawn once
  braille-art.py --unpin                 back to the wallpaper

A wallpaper too dark or too flat to draw becomes fastfetch/assets/ryuzaki.png
(or pngs/arch.png). Options: --invert, --threshold (no dithering), --solid
(every dot).
"""
import os
import subprocess
import sys

# the dots look's picture: as tall as the 10 lines beside it, square
LOOK_LINES = 10
LOOK_COLS = 2 * LOOK_LINES

# each dot's bit, by (x, y) in its 2 x 4 block (Unicode's order)
BIT = {(0, 0): 0x01, (0, 1): 0x02, (0, 2): 0x04, (1, 0): 0x08,
       (1, 1): 0x10, (1, 2): 0x20, (0, 3): 0x40, (1, 3): 0x80}


def pbm(picture, w, h, invert, threshold, solid=False):
    """The picture cropped square to its middle, w x h, as rows of 0/1."""
    cmd = ["magick", picture + "[0]", "-auto-orient",
           "-gravity", "center", "-resize", f"{w}x{h}^", "-extent", f"{w}x{h}",
           "-colorspace", "Gray", "-auto-gamma", "-auto-level"]
    if invert:
        cmd.append("-negate")
    cmd += ["-threshold", "55%"] if threshold else ["-dither", "FloydSteinberg", "-monochrome"]
    # PBM's 1 is black: negated, a lit dot is a bright pixel
    cmd += ["-negate", "-compress", "none", "pbm:-"]
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=30).stdout.split()
    if len(out) < 3 or out[0] != "P1":
        raise SystemExit(f"Couldn't read {picture}")
    bits = [int(c) for c in "".join(out[3:])]
    rows = [bits[r * w:(r + 1) * w] for r in range(h)]
    if not solid:
        rows = [[b if (x + y) % 2 == 0 else 0 for x, b in enumerate(row)] for y, row in enumerate(rows)]
    return rows


def lit(rows):
    """How much of the picture is dots, of what the dotted screen allows."""
    n = sum(map(sum, rows))
    return n / max(1, sum(len(r) for r in rows) / 2)


def braille(rows, cols, lines):
    out = []
    for cy in range(lines):
        line = []
        for cx in range(cols):
            v = 0
            for (dx, dy), bit in BIT.items():
                if rows[cy * 4 + dy][cx * 2 + dx]:
                    v |= bit
            line.append(chr(0x2800 + v))
        out.append("".join(line))
    return "\n".join(out)


def unbraille(art):
    """Braille text back to rows of 0/1 dots."""
    lines = art.splitlines()
    cols = max((len(l) for l in lines), default=0)
    rows = [[0] * (cols * 2) for _ in range(len(lines) * 4)]
    for cy, line in enumerate(lines):
        for cx, ch in enumerate(line):
            v = ord(ch) - 0x2800
            if not 0 <= v <= 0xFF:
                continue
            for (dx, dy), bit in BIT.items():
                if v & bit:
                    rows[cy * 4 + dy][cx * 2 + dx] = 1
    return rows


def fit(art, cols, lines, solid=False):
    """Braille ART redrawn at COLS x LINES (a pinned drawing resized)."""
    rows = unbraille(art)
    h, w = len(rows), len(rows[0]) if rows else 0
    if not w or (w == cols * 2 and h == lines * 4):
        return art
    # a dotted drawing stays dotted (a quarter lit is a full patch there), a
    # solid one solid
    dotted = not any(rows[y][x] for y in range(h) for x in range(w) if (x + y) % 2)
    solid = solid or not dotted
    need = 0.25 if dotted else 0.5
    tw, th = cols * 2, lines * 4
    out = []
    for y in range(th):
        y0, y1 = y * h // th, max(y * h // th + 1, (y + 1) * h // th)
        row = []
        for x in range(tw):
            x0, x1 = x * w // tw, max(x * w // tw + 1, (x + 1) * w // tw)
            cell = [rows[yy][xx] for yy in range(y0, y1) for xx in range(x0, x1)]
            on = sum(cell) / len(cell) >= need
            row.append(1 if on and (solid or (x + y) % 2 == 0) else 0)
        out.append(row)
    return braille(out, cols, lines)


def wallpaper():
    """The wallpaper in use: wall-menu.sh's record, else awww's answer."""
    try:
        p = open(os.path.expanduser("~/.cache/current_wallpaper")).read().strip()
        if os.path.isfile(p) and not p.lower().endswith((".mp4", ".webm", ".mkv", ".mov", ".gif")):
            return p
    except OSError:
        pass
    try:
        q = subprocess.run(["awww", "query"], capture_output=True, text=True, timeout=5).stdout
        for part in q.split():
            if os.path.isfile(part):
                return part
        for line in q.splitlines():
            if "image:" in line:
                p = line.split("image:", 1)[1].strip()
                if os.path.isfile(p):
                    return p
    except (OSError, subprocess.SubprocessError):
        pass
    return None


def save(conf, art):
    """ART as the dots look's picture, written whole at once."""
    dest = os.path.join(conf, "assets")
    os.makedirs(dest, exist_ok=True)
    tmp = os.path.join(dest, ".dots.txt.tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(art + "\n")
    os.replace(tmp, os.path.join(dest, "dots.txt"))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    invert = "--invert" in sys.argv
    threshold = "--threshold" in sys.argv
    solid = "--solid" in sys.argv
    conf = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "fastfetch")
    pinned = os.path.join(conf, "assets", "dots-pinned.txt")
    if "--unpin" in sys.argv:
        if os.path.exists(pinned):
            os.remove(pinned)
        sys.argv.append("--look")
    if "--pin" in sys.argv:
        if not args:
            raise SystemExit("--pin FILE: a braille .txt or a picture")
        os.makedirs(os.path.dirname(pinned), exist_ok=True)
        if args[0].endswith(".txt"):
            art = open(args[0], encoding="utf-8").read().rstrip("\n")
        else:
            art = braille(pbm(args[0], 64, 64, invert, threshold, solid), 32, 16)
        with open(pinned, "w", encoding="utf-8") as f:
            f.write(art + "\n")
        args = []
        sys.argv.append("--look")
    if "--look" in sys.argv and os.path.isfile(pinned):
        with open(pinned, encoding="utf-8") as src:
            save(conf, fit(src.read().rstrip("\n"), LOOK_COLS, LOOK_LINES, solid))
        return
    if "--look" in sys.argv:
        fallback = os.path.join(conf, "assets", "ryuzaki.png")
        if not os.path.isfile(fallback):
            fallback = os.path.join(conf, "pngs", "arch.png")
        pic = (args[0] if args else None) or wallpaper() or fallback
        rows = pbm(pic, LOOK_COLS * 2, LOOK_LINES * 4, invert, threshold, solid)
        if not 0.12 <= lit(rows) <= 0.85 and pic != fallback and os.path.isfile(fallback):
            rows = pbm(fallback, LOOK_COLS * 2, LOOK_LINES * 4, invert, threshold, solid)
        save(conf, braille(rows, LOOK_COLS, LOOK_LINES))
        return
    if not args:
        print(__doc__)
        sys.exit(2)
    cols = int(args[1]) if len(args) > 1 else 32
    lines = int(args[2]) if len(args) > 2 else cols // 2
    print(braille(pbm(args[0], cols * 2, lines * 4, invert, threshold, solid), cols, lines))


if __name__ == "__main__":
    main()
