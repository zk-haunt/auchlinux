#!/usr/bin/env python3
"""Offline Japanese dictionary for the launcher (`j ` + kanji, kana, romaji or
English; after iNiR's lookup, our own code).

  jdict.py setup     download JMdict (sha256-pinned) and build the database
  jdict.py lookup Q  best matches as JSON
  jdict.py status | remove

Data: JMdict by EDRDG, CC BY-SA 4.0 (https://www.edrdg.org/edrdg/licence.html),
via scriptin/jmdict-simplified, built into ~/.local/share/auch/jmdict.sqlite.
"""

import json
import os
import re
import sqlite3
import sys

RELEASE = "3.6.2+20261026175559"
NAME = f"jmdict-eng-{RELEASE}.json.zip"
URL = ("https://github.com/scriptin/jmdict-simplified/releases/download/"
       + RELEASE.replace("+", "%2B") + "/" + NAME.replace("+", "%2B"))
SHA256 = "c25f1594482fcb55d02f66609584367a04136af9e4cfaa15c207eb41500bc0d3"
SIZE = 11536789

DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "auch")
DB = os.path.join(DATA, "jmdict.sqlite")
LIMIT = 15


# ── romaji to kana ──────────────────────────────────────────────────────────

def _table():
    t = {"a": "あ", "i": "い", "u": "う", "e": "え", "o": "お"}
    rows = {
        "k": "かきくけこ", "g": "がぎぐげご", "s": "さしすせそ", "z": "ざじずぜぞ",
        "t": "たちつてと", "d": "だぢづでど", "n": "なにぬねの", "h": "はひふへほ",
        "b": "ばびぶべぼ", "p": "ぱぴぷぺぽ", "m": "まみむめも", "r": "らりるれろ",
    }
    for c, kana in rows.items():
        for v, k in zip("aiueo", kana):
            t[c + v] = k
    t.update({"ya": "や", "yu": "ゆ", "yo": "よ", "wa": "わ", "wo": "を",
              "shi": "し", "chi": "ち", "tsu": "つ", "fu": "ふ", "ji": "じ",
              "dzu": "づ", "la": "ぁ", "li": "ぃ", "lu": "ぅ", "le": "ぇ", "lo": "ぉ",
              "xa": "ぁ", "xi": "ぃ", "xu": "ぅ", "xe": "ぇ", "xo": "ぉ",
              "ltu": "っ", "xtu": "っ", "lya": "ゃ", "lyu": "ゅ", "lyo": "ょ",
              "-": "ー"})
    small = {"a": "ゃ", "u": "ゅ", "o": "ょ"}
    for c, i in {"k": "き", "g": "ぎ", "n": "に", "h": "ひ", "b": "び", "p": "ぴ",
                 "m": "み", "r": "り", "d": "ぢ"}.items():
        for v, s in small.items():
            t[c + "y" + v] = i + s
    for lead, i in (("sh", "し"), ("sy", "し"), ("ch", "ち"), ("ty", "ち"), ("cy", "ち"),
                    ("j", "じ"), ("zy", "じ"), ("jy", "じ")):
        for v, s in small.items():
            t[lead + v] = i + s
        t[lead + "e"] = i + "ぇ"
    for v, s in {"a": "ぁ", "i": "ぃ", "e": "ぇ", "o": "ぉ"}.items():
        t["f" + v] = "ふ" + s
    return t


ROMAJI = _table()
VOWELS = set("aiueo")


def to_hiragana(text):
    """romaji as hiragana, or None when it isn't romaji throughout"""
    s = text.lower().strip()
    if not s or not re.fullmatch(r"[a-z'\-]+", s):
        return None
    out, i = [], 0
    while i < len(s):
        c = s[i]
        nxt = s[i + 1] if i + 1 < len(s) else ""
        if c == "n" and nxt not in VOWELS and nxt != "y":
            # ん before a consonant, at the end, "n'" and "nn"
            after = s[i + 2] if i + 2 < len(s) else ""
            out.append("ん")
            if nxt == "'":
                i += 2
            elif nxt == "n" and not (after in VOWELS or after == "y"):
                i += 2
            else:
                i += 1
            continue
        if c == "m" and nxt and nxt in "bpm":
            out.append("ん")   # Hepburn's m before b, p, m: shimbun
            i += 1
            continue
        if c == nxt and c not in VOWELS and c != "n" and c.isalpha():
            out.append("っ")   # a doubled consonant: the small tsu
            i += 1
            continue
        for n in (3, 2, 1):
            piece = s[i:i + n]
            if piece in ROMAJI:
                out.append(ROMAJI[piece])
                i += n
                break
        else:
            return None
    return "".join(out)


def to_katakana(hira):
    return "".join(chr(ord(ch) + 0x60) if "ぁ" <= ch <= "ゖ" else ch for ch in hira)


def is_japanese(text):
    return any("぀" <= ch <= "ヿ" or "㐀" <= ch <= "鿿" or ch == "々" for ch in text)


# ── setup ───────────────────────────────────────────────────────────────────

def words(stream):
    """the entries of jmdict-simplified's "words" array, one at a time"""
    dec = json.JSONDecoder()
    buf, pos = "", 0

    def more():
        nonlocal buf, pos
        chunk = stream.read(1 << 20)
        if not chunk:
            return False
        buf = buf[pos:] + chunk
        pos = 0
        return True

    while True:
        m = re.search(r'"words"\s*:\s*\[', buf)
        if m:
            pos = m.end()
            break
        # keep a tail: the key may be split across reads
        tail = buf[-32:]
        chunk = stream.read(1 << 20)
        if not chunk:
            raise ValueError("no word list in the file")
        buf, pos = tail + chunk, 0
    while True:
        while True:
            while pos < len(buf) and buf[pos] in " \t\r\n,":
                pos += 1
            if pos < len(buf):
                break
            if not more():
                return
        if buf[pos] == "]":
            return
        try:
            obj, end = dec.raw_decode(buf, pos)
        except json.JSONDecodeError:
            if not more():
                raise
            continue
        pos = end
        yield obj


def bare(gloss):
    """a gloss as a lookup matches it: "to eat" → "eat", "cat (esp. the
    domestic cat)" → "cat", lower case"""
    g = re.sub(r"\s*\([^)]*\)", "", gloss.lower()).strip()
    return g.removeprefix("to ").strip()


def entry_row(w):
    kanji = [k["text"] for k in w.get("kanji", [])]
    kana = [k["text"] for k in w.get("kana", [])]
    common = any(k.get("common") for k in w.get("kanji", []) + w.get("kana", []))
    # headword: a common kanji form, else the first, else kana
    first = next((k["text"] for k in w.get("kanji", []) if k.get("common")), kanji[0] if kanji else "")
    word = first or (kana[0] if kana else "")
    reading = ""
    if first:
        for k in w.get("kana", []):
            applies = k.get("appliesToKanji", ["*"])
            if "*" in applies or first in applies:
                reading = k["text"]
                break
    senses, glosses = [], []
    for sense in w.get("sense", []):
        g = [x["text"] for x in sense.get("gloss", []) if x.get("lang", "eng") == "eng"]
        if not g:
            continue
        glosses.extend(g)
        if len(senses) < 3:
            senses.append("; ".join(g[:4]))
    if len(senses) > 1:
        meaning = "  ".join(f"{i}. {s}" for i, s in enumerate(senses, 1))
    else:
        meaning = senses[0] if senses else ""
    return (int(w["id"]), word, reading, meaning, int(common),
            "|".join(x.lower() for x in glosses)), kanji, kana


def setup():
    # imported here so lookups start fast
    import hashlib
    import io
    import shutil
    import tempfile
    import urllib.request
    import zipfile

    if os.path.exists(DB) and "--again" not in sys.argv:
        print(f"Already set up ({DB}). `jdict.py setup --again` builds it afresh.")
        return 0
    os.makedirs(DATA, exist_ok=True)
    work = tempfile.mkdtemp(prefix="jdict-", dir=DATA)
    try:
        zpath = os.path.join(work, NAME)
        print(f"Downloading {NAME} ({SIZE / 1e6:.1f} MB) from GitHub…", flush=True)
        req = urllib.request.Request(URL, headers={"User-Agent": "auch-jdict"})
        h = hashlib.sha256()
        got = 0
        with urllib.request.urlopen(req, timeout=60) as r, open(zpath, "wb") as f:
            while True:
                chunk = r.read(1 << 16)
                if not chunk:
                    break
                got += len(chunk)
                if got > SIZE * 2:
                    raise SystemExit("The download is far bigger than it should be: stopped.")
                h.update(chunk)
                f.write(chunk)
        if h.hexdigest() != SHA256:
            raise SystemExit("The download's sha256 doesn't match: nothing was built.")
        print("Checked (sha256). Building the dictionary…", flush=True)
        tmpdb = os.path.join(work, "jmdict.sqlite")
        con = sqlite3.connect(tmpdb)
        con.executescript("""
            PRAGMA journal_mode = OFF;
            PRAGMA synchronous = OFF;
            CREATE TABLE info(key TEXT PRIMARY KEY, value TEXT);
            CREATE TABLE entry(id INTEGER PRIMARY KEY, word TEXT, reading TEXT,
                               meaning TEXT, common INTEGER, glosses TEXT);
            CREATE TABLE form(form TEXT, eid INTEGER);
            CREATE TABLE gloss(g TEXT, eid INTEGER, pos INTEGER, verb INTEGER);
            CREATE VIRTUAL TABLE gl USING fts5(g, content='', tokenize='porter unicode61');
        """)
        n = 0
        with zipfile.ZipFile(zpath) as z:
            member = next(i for i in z.infolist() if i.filename.endswith(".json") and "/" not in i.filename)
            if member.file_size > 400 << 20:
                raise SystemExit("The dictionary in the download is too big: stopped.")
            with z.open(member) as raw:
                text = io.TextIOWrapper(raw, encoding="utf-8")
                rows, forms, gl, exact = [], [], [], []
                for w in words(text):
                    row, kanji, kana = entry_row(w)
                    rows.append(row)
                    forms.extend((x, row[0]) for x in dict.fromkeys(kanji + kana))
                    gl.append((row[0], row[5].replace("|", " ")))
                    seen = {}
                    for k, g in enumerate(row[5].split("|")):
                        seen.setdefault(bare(g), (k, int(g.startswith("to "))))
                    exact.extend((g, row[0], k, v) for g, (k, v) in seen.items() if g)
                    n += 1
                    if len(rows) >= 5000:
                        con.executemany("INSERT INTO entry VALUES (?,?,?,?,?,?)", rows)
                        con.executemany("INSERT INTO form VALUES (?,?)", forms)
                        con.executemany("INSERT INTO gl(rowid, g) VALUES (?,?)", gl)
                        con.executemany("INSERT INTO gloss VALUES (?,?,?,?)", exact)
                        rows, forms, gl, exact = [], [], [], []
                        print(f"\r  {n} words", end="", flush=True)
                con.executemany("INSERT INTO entry VALUES (?,?,?,?,?,?)", rows)
                con.executemany("INSERT INTO form VALUES (?,?)", forms)
                con.executemany("INSERT INTO gl(rowid, g) VALUES (?,?)", gl)
                con.executemany("INSERT INTO gloss VALUES (?,?,?,?)", exact)
        con.execute("CREATE INDEX form_i ON form(form)")
        con.execute("CREATE INDEX gloss_i ON gloss(g)")
        con.execute("INSERT INTO info VALUES ('release', ?)", (RELEASE,))
        con.execute("INSERT INTO gl(gl) VALUES ('optimize')")
        con.commit()
        con.execute("VACUUM")
        con.close()
        os.replace(tmpdb, DB)
        print(f"\r  {n} words. Ready: type `j ` and a word in the launcher.")
        print("JMdict: EDRDG, CC BY-SA 4.0 (https://www.edrdg.org/edrdg/licence.html)")
        return 0
    finally:
        shutil.rmtree(work, ignore_errors=True)


# ── lookup ──────────────────────────────────────────────────────────────────

def lookup(q):
    q = q.strip()
    if not os.path.exists(DB):
        print(json.dumps({"error": "nodb"}))
        return 0
    con = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
    if "verb" not in [c[1] for c in con.execute("PRAGMA table_info(gloss)")]:
        print(json.dumps({"error": "nodb"}))   # an older build: set up again
        return 0
    # scores: written as typed 110; exact English meaning 115 (first) down to
    # ~80, minus 8 on a verb mismatch; prefix 50; any meaning 30; common +25
    score = {}

    def give(eid, s):
        if s > score.get(eid, -1e9):
            score[eid] = s

    def by_form(forms):
        for f in forms:
            for (eid,) in con.execute("SELECT eid FROM form WHERE form = ?", (f,)):
                give(eid, 110)
            # prefix range: f to f + the last code point
            for (eid,) in con.execute("SELECT eid FROM form WHERE form > ? AND form < ? LIMIT 120",
                                      (f, f + "\U0010ffff")):
                give(eid, 50)

    if is_japanese(q):
        by_form([q])
    else:
        hira = to_hiragana(q)
        if hira:
            by_form([hira, to_katakana(hira)])
        verb = q.lower().startswith("to ")
        for eid, pos, v in con.execute("SELECT eid, pos, verb FROM gloss WHERE g = ? LIMIT 600", (bare(q),)):
            give(eid, (115 if pos == 0 else 100 - 2 * min(pos, 10)) - (0 if bool(v) == verb else 8))
        terms = re.findall(r"[a-z0-9]+", q.lower())
        if terms:
            match = " ".join('"' + t + '"' for t in terms)
            for k, (eid,) in enumerate(con.execute("SELECT rowid FROM gl WHERE gl MATCH ? ORDER BY rank LIMIT 300", (match,))):
                give(eid, 30 - k * 0.05)
    if not score:
        print("[]")
        return 0
    ids = list(score)
    rows = {}
    for start in range(0, len(ids), 900):
        part = ids[start:start + 900]
        marks = ",".join("?" * len(part))
        for r in con.execute(f"SELECT id, word, reading, meaning, common, glosses FROM entry WHERE id IN ({marks})", part):
            rows[r[0]] = r
    # ties: more meanings, then shorter
    best = sorted(rows, key=lambda i: (-(score[i] + 25 * rows[i][4]), -rows[i][5].count("|"), len(rows[i][1]), i))
    out = [{"id": r[0], "word": r[1], "reading": r[2], "meaning": r[3], "common": bool(r[4])}
           for r in (rows[i] for i in best[:LIMIT])]
    print(json.dumps(out, ensure_ascii=False))
    return 0


def status():
    if not os.path.exists(DB):
        print("Not set up: jdict.py setup")
        return 1
    con = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
    rel = con.execute("SELECT value FROM info WHERE key = 'release'").fetchone()
    n = con.execute("SELECT count(*) FROM entry").fetchone()[0]
    print(f"{n} words, JMdict {rel[0] if rel else '?'}, {os.path.getsize(DB) / 1e6:.0f} MB in {DB}")
    return 0


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "setup":
        return setup()
    if cmd == "lookup":
        return lookup(" ".join(sys.argv[2:]))
    if cmd == "status":
        return status()
    if cmd == "remove":
        if os.path.exists(DB):
            os.remove(DB)
        print("Removed.")
        return 0
    print(__doc__.strip())
    return 1


if __name__ == "__main__":
    sys.exit(main())
