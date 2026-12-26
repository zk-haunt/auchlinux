#!/usr/bin/env python3
"""Make KvAuchPacman, the Kvantum theme Qt apps get in the pacman style.

    python3 scripts/extras/make-pacman-kvantum.py

Reads config/Kvantum/KvAuchDark/ (the dark theme the wallpaper recolours) and
writes config/Kvantum/KvAuchPacman/: the same shapes in Nothing's colours.
app-style.sh hands it to Dolphin while the desktop style is pacman (Kvantum's
[Applications] list), so nothing else changes.

  greys      every colour turned neutral and pushed darker, so the windows are
             black and the frames the near-blacks of styles/pacman/nd.js
  the blue   (Arc's accent: checked boxes, sliders, progress, focus) becomes
             Nothing's red, #D71921, in its own lighter and darker shades
  selection  the item views' blue (a picked file) becomes a raised grey
             instead, so the white folders and white names stay readable
  purple     (visited links) a darker red
Run again after changing KvAuchDark.
"""
import colorsys
import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]   # scripts/extras/ -> the repo
SRC = REPO / "config/Kvantum/KvAuchDark"
OUT = REPO / "config/Kvantum/KvAuchPacman"

RED = (0xD7, 0x19, 0x21)
SELECTION = "#2e2e2e"

# Nothing's palette for the window, the views and the controls
# (styles/pacman/nd.js: bg, surface, raised, line, text, muted).
GENERAL = {
    "window.color": "#000000",
    "base.color": "#000000",
    "alt.base.color": "#080808",
    "button.color": "#1c1c1c",
    "light.color": "#2a2a2a",
    "mid.light.color": "#141414",
    "dark.color": "#000000",
    "mid.color": "#0e0e0e",
    "highlight.color": SELECTION,
    "inactive.highlight.color": "#262626",
    "text.color": "#ffffff",
    "window.text.color": "#ffffff",
    "button.text.color": "#ffffff",
    "disabled.text.color": "#ffffff59",
    "tooltip.text.color": "#ffffff",
    "highlight.text.color": "#ffffff",
    "link.color": "#d71921",
    "link.visited.color": "#a0141a",
    "progress.indicator.text.color": "#ffffff",
}


def hexrgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def tohex(rgb):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(c))) for c in rgb)


def remap(h, selection=False):
    """One #rrggbb (no #) in Nothing's colours."""
    r, g, b = hexrgb(h)
    hue, light, sat = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    deg = hue * 360
    if sat > 0.35 and light > 0.2 and 190 <= deg <= 225:
        # the accent blues
        if selection:
            return SELECTION
        # Arc's own blue (#5294e2) is the red itself; its lighter and darker
        # blues stay lighter and darker
        k = 1 + (light - 0.604) * 1.2
        return tohex(c * max(0.6, min(1.25, k)) for c in RED)
    if sat > 0.35 and light > 0.2 and (deg >= 260 or deg <= 20):
        # purple and red: red
        return tohex(RED)
    # neutral: a grey of the same lightness, the dark end pushed to black
    grey = max(0.0, min(1.0, (light - 0.10) * 1.2)) if light < 0.85 else light
    return tohex((grey * 255,) * 3)


def recolour(text, selection=False):
    return re.sub(r"#([0-9a-fA-F]{6})(?![0-9a-fA-F])", lambda m: remap(m.group(1), selection), text)


def main():
    OUT.mkdir(exist_ok=True)
    svg = (SRC / "KvAuchDark.svg").read_text()
    # tag by tag: the item views' elements (a selected file) take the grey,
    # the rest red. Some get their colour from the group around them, so a
    # <g> whose next tag is an item view's counts as one too.
    tags = list(re.finditer(r"<[^>]+>", svg))
    out, last = [], 0
    for i, m in enumerate(tags):
        tag = m.group(0)
        sel = ' id="itemview-' in tag or (tag.startswith("<g") and i + 1 < len(tags) and ' id="itemview-' in tags[i + 1].group(0))
        out.append(svg[last:m.start()])
        out.append(recolour(tag, sel))
        last = m.end()
    out.append(svg[last:])
    svg = "".join(out)
    (OUT / "KvAuchPacman.svg").write_text(svg)

    conf = (SRC / "KvAuchDark.kvconfig").read_text()
    conf = recolour(conf)
    # a white with Arc's transparency keeps it; only the General colours are set,
    # and the folder tree loses its dotted branch lines (Nothing is flat)
    lines, section = [], ""
    for line in conf.splitlines():
        m = re.match(r"\[(.+)\]", line)
        if m:
            section = m.group(1)
        key = line.split("=", 1)[0]
        if section == "GeneralColors" and key in GENERAL:
            line = f"{key}={GENERAL[key]}"
        elif key == "comment":
            line = "comment=Nothing OS colours on KvAuchDark's shapes (scripts/extras/make-pacman-kvantum.py)"
        elif key == "tree_branch_line":
            line = "tree_branch_line=false"
        lines.append(line)
    (OUT / "KvAuchPacman.kvconfig").write_text("\n".join(lines) + "\n")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
