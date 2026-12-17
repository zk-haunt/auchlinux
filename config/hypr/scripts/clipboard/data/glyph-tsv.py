#!/usr/bin/env python3
"""Build glyph.tsv, the glyph picker's list (config/quickshell/auch/clipboard/SymbolView.qml).

    python3 glyph-tsv.py "$(fc-match -f '%{file}' 'JetBrainsMono Nerd Font Mono')" > glyph.tsv

Reads the Nerd Font itself, so the list is exactly what the installed font
draws: every private-use glyph with a set-name ("md-github") gets a line.
glyph.db (beside this file, also read by glyph-picker.sh's fallback menu)
adds the other names a glyph goes by. One line per glyph, tab-separated:

    glyph  set  name  other-names

set is md, fa, dev, cod, oct, weather, seti, linux, power or other, in
codepoint order within each set. Run again after a Nerd Fonts update.
"""
import os
import re
import struct
import sys

SETS = {"md": "md", "fa": "fa", "fae": "fa", "dev": "dev", "cod": "cod", "oct": "oct",
        "weather": "weather", "seti": "seti", "linux": "linux", "pl": "power", "ple": "power"}
ORDER = ["md", "fa", "dev", "cod", "oct", "weather", "seti", "linux", "power", "other"]


def font_names(path):
    """codepoint -> glyph name, from the font's cmap (format 12) and post (format 2)."""
    d = open(path, "rb").read()
    u16 = lambda o: struct.unpack(">H", d[o:o + 2])[0]
    u32 = lambda o: struct.unpack(">I", d[o:o + 4])[0]
    tables = {}
    for i in range(u16(4)):
        tag, _, off, length = struct.unpack(">4sIII", d[12 + 16 * i:28 + 16 * i])
        tables[tag.decode()] = (off, length)
    off, length = tables["post"]
    if u32(off) != 0x20000:
        sys.exit("this font keeps no glyph names (post table format 2 needed)")
    count = u16(off + 32)
    index = struct.unpack(">%dH" % count, d[off + 34:off + 34 + 2 * count])
    p, extra = off + 34 + 2 * count, []
    while p < off + length:
        n = d[p]
        extra.append(d[p + 1:p + 1 + n].decode("latin1"))
        p += 1 + n
    names = [extra[i - 258] if i >= 258 else "" for i in index]
    out = {}
    cmap = tables["cmap"][0]
    for i in range(u16(cmap + 2)):
        s = cmap + u32(cmap + 4 + 8 * i + 4)
        if u16(s) != 12:
            continue
        for k in range(u32(s + 12)):
            a, b, g = struct.unpack(">III", d[s + 16 + 12 * k:s + 28 + 12 * k])
            for c in range(a, b + 1):
                name = names[g + c - a] if g + c - a < len(names) else ""
                if c >= 0xE000 and re.match(r"^[a-z]+-[\w-]+$", name):
                    out.setdefault(c, name)
    return out


def main(path):
    aliases = {}
    db = os.path.join(os.path.dirname(os.path.abspath(__file__)), "glyph.db")
    with open(db, encoding="utf-8") as f:
        for line in f:
            glyph, _, name = line.rstrip("\n").partition("\t")
            if glyph and name:
                aliases.setdefault(ord(glyph[0]), []).append(name)
    names = font_names(path)
    rows = []
    for c, name in names.items():
        group = SETS.get(name.split("-")[0], "other")
        other = " ".join(a for a in aliases.get(c, []) if a != name)
        rows.append((ORDER.index(group), c, group, name, other))
    rows.sort()
    for _, c, group, name, other in rows:
        sys.stdout.write("\t".join([chr(c), group, name, other]) + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
