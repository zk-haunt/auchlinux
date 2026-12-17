#!/usr/bin/env bash
# The back end of Settings → Terminal → Fastfetch (PageTerminal.qml), after
# simple-fastfetch-theme-manager and Fastfetch-Designer. One JSON line each:
#   --json                   { current, desktop, own, looks: [{ name, mine }] }
#   --look NAME              what Settings shows of NAME (html: it in colour)
#   --pictures | --module-types | --resettable
#   --do OP NAME ARGS...     an edit (logo, logo-size, padding, colours,
#                            separator, remove, move, add, key, key-colour)
#   --use | --delete | --reset NAME, --own, --new FROM TO, --rename NAME TO,
#   --add-picture FILE
#   --export NAME            the look and its picture, one .tar.gz in Downloads
#   --import FILE            such a file as user-NAME, its "command" lines
#                            (shell run at every terminal) taken out
#
# An edit changes the look itself, keeping the one before as .bak (apply-config
# never overwrites a look; --reset brings the repo's back from its copies in
# ~/.local/share/auch/fastfetch-looks). Comments below the first brace go.

# no -e (see menu-shim.sh)
set -uo pipefail

DIR="${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch"
ASSETS="$DIR/assets"
SCRIPTS="$(cd -- "$(dirname -- "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
LOOK="$SCRIPTS/look/fastfetch-look.sh"

for t in fastfetch python3; do
    command -v "$t" >/dev/null || { echo "{\"ok\": false, \"error\": \"needs $t\"}"; exit 1; }
done

file() { printf '%s/config_%s.jsonc' "$DIR" "$1"; }
valid() { [[ $1 =~ ^[A-Za-z0-9_-]+$ ]]; }
mine() { [[ $1 == user-* ]]; }
current() { local t; t=$(readlink "$DIR/config.jsonc" 2>/dev/null) && { t=${t##*/config_}; echo "${t%.jsonc}"; }; }

# jsonc OP FILE ARGS...: the edits, in Python, each keeping FILE.bak.
jsonc() {
    python3 -I - "$@" <<'PY'
import json, os, re, shutil, sys

op, path, args = sys.argv[1], sys.argv[2], sys.argv[3:]

def strip(text):
    out, i, n, s = [], 0, len(text), False
    while i < n:
        c = text[i]
        if s:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1]); i += 2; continue
            if c == '"':
                s = False
        elif c == '"':
            s = True; out.append(c)
        elif text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
            continue
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            i = n if j < 0 else j + 2
            continue
        else:
            out.append(c)
        i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))

text = open(path).read()
head = text[:text.find("{")] if "{" in text else ""
d = json.loads(strip(text))

def save():
    shutil.copy2(path, path + ".bak")
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(head + json.dumps(d, indent=2, ensure_ascii=False) + "\n")
    os.replace(tmp, path)

mods = d.setdefault("modules", [])
name = lambda m: m if isinstance(m, str) else m.get("type", "?")

if op == "logo":                      # logo KIND [VALUE]: image FILE | distro NAME | dots | small | none
    kind = args[0]
    logo = d.get("logo") if isinstance(d.get("logo"), dict) else {}
    for k in ("source", "type"):
        logo.pop(k, None)
    if kind == "image":
        logo["source"] = args[1]
        logo.setdefault("height", 18)
    elif kind == "distro":
        logo["source"] = args[1]
        logo.pop("height", None); logo.pop("width", None)
    elif kind == "dots":
        # the wallpaper in braille dots (braille-art.py --look draws it)
        logo["type"] = "file"
        logo["source"] = "~/.config/fastfetch/assets/dots.txt"
        logo.pop("height", None); logo.pop("width", None)
        dots = os.path.expanduser(logo["source"])
        if not os.path.isfile(dots):
            import subprocess
            subprocess.run(["python3", os.path.expanduser("~/.config/hypr/scripts/look/braille-art.py"), "--look"], capture_output=True)
    elif kind in ("small", "none"):
        logo["type"] = kind
        logo.pop("height", None); logo.pop("width", None)
    d["logo"] = logo
    save()
elif op == "logo-size":               # logo-size HEIGHT [WIDTH]
    logo = d.get("logo") if isinstance(d.get("logo"), dict) else {}
    logo["height"] = int(args[0])
    if len(args) > 1 and args[1]:
        logo["width"] = int(args[1])
    else:
        logo.pop("width", None)
    d["logo"] = logo
    save()
elif op == "logo-show":
    print(json.dumps(d.get("logo", "(fastfetch's default)")))
elif op == "modules":                 # one line each: index<TAB>type
    for i, m in enumerate(mods):
        print(f"{i}\t{name(m)}")
elif op == "remove":
    del mods[int(args[0])]
    save()
elif op == "move":                    # move INDEX up|down
    i = int(args[0]); j = i - 1 if args[1] == "up" else i + 1
    if 0 <= j < len(mods):
        mods[i], mods[j] = mods[j], mods[i]
        save()
elif op == "colours":                 # colours KEYS TITLE OUTPUT SEPARATOR ("" = the terminal's)
    disp = d.setdefault("display", {})
    col = disp.get("color") if isinstance(disp.get("color"), dict) else {}
    for k, v in zip(("keys", "title", "output", "separator"), args):
        if v:
            col[k] = v
        else:
            col.pop(k, None)
    if col:
        disp["color"] = col
    else:
        disp.pop("color", None)
    save()
elif op == "separator":               # separator TEXT
    d.setdefault("display", {})["separator"] = args[0]
    save()
elif op == "padding":                 # padding TOP LEFT RIGHT (the space around the logo)
    logo = d.get("logo") if isinstance(d.get("logo"), dict) else {}
    pad = {k: int(v) for k, v in zip(("top", "left", "right"), args) if v.isdigit()}
    if pad:
        logo["padding"] = pad
    else:
        logo.pop("padding", None)
    d["logo"] = logo
    save()
elif op == "style-show":
    disp = d.get("display", {})
    print(json.dumps({"colours": disp.get("color", "the terminal's"), "separator": disp.get("separator", " "), "logo padding": (d.get("logo") or {}).get("padding", "default") if isinstance(d.get("logo"), dict) else "default"}, ensure_ascii=False))
elif op in ("key", "key-colour"):    # key INDEX TEXT / key-colour INDEX COLOUR ("" = the look's own)
    i = int(args[0])
    v = args[1] if len(args) > 1 else ""
    if not 0 <= i < len(mods):
        sys.exit(1)
    m = {"type": mods[i]} if isinstance(mods[i], str) else dict(mods[i])
    # lines without a key of their own
    if m.get("type", "").lower() in ("title", "separator", "break", "colors", "custom"):
        sys.exit(1)
    if op == "key":
        k, v = "key", v.replace("\n", " ")[:40]
    else:
        k = "keyColor"
        if v and not re.fullmatch(r"#[0-9a-fA-F]{6}|(bright_)?(black|red|green|yellow|blue|magenta|cyan|white)", v):
            sys.exit(1)
    if v:
        m[k] = v
    else:
        m.pop(k, None)
    # nothing but its type left: the plain name again, as fastfetch writes it
    mods[i] = m if len(m) > 1 else m["type"]
    save()
elif op == "add":                     # add TYPE [AFTER-INDEX]
    at = int(args[1]) + 1 if len(args) > 1 and args[1] != "" else len(mods)
    mods.insert(at, args[0])
    save()
PY
}

rows() {
    local now n f
    now=$(current)
    # in fastfetch-look.sh's order
    while IFS= read -r n; do
        [[ -f $(file "$n") ]] || continue
        printf '%s\t%s\n' "$n" "$( [[ $n == "$now" ]] && echo '● in use' || { mine "$n" && echo 'yours' || echo 'from the repo'; })"
    done < <("$LOOK" --list 2>/dev/null)
}

# The look to change: the one asked for (edits are in place).
editable() {   # NAME -> prints the name to edit
    echo "$1"
}

# One JSON object on stdout.
out() { python3 -I -c 'import json,sys; print(json.dumps(json.loads(sys.stdin.read()), ensure_ascii=False))'; }

# look_json NAME: what Settings shows of a look.
look_json() {
    local f; f=$(file "$1")
    [[ -f $f ]] || { echo '{"ok": false}'; return; }
    local raw; raw=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/ffm.XXXXXX") || return 1
    # a picture logo is drawn by Settings: the text without it
    fastfetch -c "$f" --pipe false $(grep -qE '"source"[[:space:]]*:[[:space:]]*"[^"]*\.(png|jpe?g|webp|gif|svg|bmp)"' "$f" && echo --logo none) 2>&1 | head -n 60 >"$raw"
    FFM_RAW="$raw" python3 -I - "$f" "$1" "$(mine "$1" && echo 1 || echo 0)" "${XDG_CONFIG_HOME:-$HOME/.config}/kitty/color.conf" <<'PY'
import html, json, os, re, sys
path, name, mine, kitty = sys.argv[1:5]
text = open(path).read()

def strip(t):
    out, i, n, s = [], 0, len(t), False
    while i < n:
        c = t[i]
        if s:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(t[i + 1]); i += 2; continue
            if c == '"': s = False
        elif c == '"': s = True; out.append(c)
        elif t.startswith("//", i):
            while i < n and t[i] != "\n": i += 1
            continue
        elif t.startswith("/*", i):
            j = t.find("*/", i + 2); i = n if j < 0 else j + 2; continue
        else: out.append(c)
        i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))

try:
    d = json.loads(strip(text))
except Exception:
    d = {}
logo = d.get("logo")
src = logo.get("source", "") if isinstance(logo, dict) else (logo if isinstance(logo, str) else "")
img = os.path.expanduser(src) if src else ""
image = img if img and os.path.isfile(img) and re.search(r"\.(png|jpe?g|webp|gif|svg|bmp)$", img, re.I) else ""

# the terminal's 16 colours, from kitty's (wallpaper-coloured) palette
pal = ["#45475a", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#bac2de",
       "#585b70", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#a6adc8"]
fg = "#cdd6f4"
try:
    for line in open(kitty):
        m = re.match(r"\s*color(\d+)\s+(#[0-9a-fA-F]{6})", line)
        if m and int(m.group(1)) < 16: pal[int(m.group(1))] = m.group(2)
        m = re.match(r"\s*foreground\s+(#[0-9a-fA-F]{6})", line)
        if m: fg = m.group(1)
except OSError:
    pass

raw = open(os.environ["FFM_RAW"], "rb").read().decode("utf-8", "replace")
raw = re.sub(r"\x1b_G[^\x1b]*\x1b\\\\", "", raw)          # kitty pictures
raw = re.sub(r"\x1b\[[0-9;]*[ABCDGHJKf]", "", raw)               # cursor moves
out, colour, bold = [], None, False
for part in re.split(r"(\x1b\[[0-9;]*m)", raw):
    m = re.fullmatch(r"\x1b\[([0-9;]*)m", part)
    if m:
        codes = [int(c) if c else 0 for c in m.group(1).split(";")] if m.group(1) else [0]
        i = 0
        while i < len(codes):
            c = codes[i]
            if c == 0: colour, bold = None, False
            elif c == 1: bold = True
            elif c == 22: bold = False
            elif 30 <= c <= 37: colour = pal[c - 30]
            elif 90 <= c <= 97: colour = pal[c - 90 + 8]
            elif c == 39: colour = None
            elif c == 38 and i + 4 < len(codes) and codes[i + 1] == 2:
                colour = "#%02x%02x%02x" % tuple(codes[i + 2:i + 5]); i += 4
            elif c == 38 and i + 2 < len(codes) and codes[i + 1] == 5:
                n = codes[i + 2]; colour = pal[n] if n < 16 else colour; i += 2
            i += 1
        continue
    part = re.sub(r"\x1b\[[^a-zA-Z]*[a-zA-Z]", "", part)
    if not part: continue
    t = html.escape(part).replace(" ", "&nbsp;").replace("\n", "<br>")
    style = f'color:{colour or fg};' + ("font-weight:bold;" if bold else "")
    out.append(f'<span style="{style}">{t}</span>')

disp = d.get("display", {}) if isinstance(d.get("display"), dict) else {}
mods = [m if isinstance(m, str) else m.get("type", "?") for m in d.get("modules", [])]
# what each line says besides its type: its key, or a custom line's text
def label(m):
    if isinstance(m, str): return ""
    t = (m.get("key") or (m.get("format") if m.get("type") == "custom" else "") or "").strip()
    return t if len(t) <= 40 else t[:39] + "…"
labels = [label(m) for m in d.get("modules", [])]
# each line's own key and key colour, as in the file ("" for none)
keys = ["" if isinstance(m, str) else str(m.get("key", "")) for m in d.get("modules", [])]
keycols = ["" if isinstance(m, str) else str(m.get("keyColor", "")) for m in d.get("modules", [])]
print(json.dumps({
    "ok": True, "name": name, "mine": mine == "1",
    "logo": logo if logo is not None else {}, "image": image,
    "colours": disp.get("color", {}) if isinstance(disp.get("color"), dict) else {},
    "separator": disp.get("separator", " "),
    "modules": mods, "labels": labels, "keys": keys, "keyColours": keycols, "html": "".join(out),
}, ensure_ascii=False))
PY
    rm -f -- "$raw"
}

case ${1:-} in
    --own) "$LOOK" own; exit 0 ;;
    --json)
        own=$("$LOOK" --own 2>/dev/null)
        { printf '{"current": "%s", "desktop": "%s", "own": "%s", "looks": [' "$(current)" \
              "$(jq -r '.desktop // ""' <<<"$own" 2>/dev/null)" "$(jq -r '.own // ""' <<<"$own" 2>/dev/null)"; sep=""
          while IFS=$'\t' read -r n _; do printf '%s{"name": "%s", "mine": %s}' "$sep" "$n" "$(mine "$n" && echo true || echo false)"; sep=","; done < <(rows)
          printf ']}'; } | out; exit 0 ;;
    --look) valid "${2:-}" && look_json "$2" || echo '{"ok": false}'; exit 0 ;;
    --pictures)
        { printf '{"pictures": ['; sep=""
          # (pictures only, not the dots drawings)
          for p in "$DIR"/pngs/* "$ASSETS"/*; do [[ -f $p && ${p,,} =~ \.(png|jpe?g|webp|gif|svg|bmp)$ ]] && { printf '%s"%s"' "$sep" "${p//\"/}"; sep=","; }; done
          printf ']}'; } | out; exit 0 ;;
    --module-types)
        fastfetch --list-modules 2>/dev/null | sed -nE 's/^[0-9]+\)[[:space:]]+([A-Za-z0-9]+)[[:space:]]*:[[:space:]]*(.*)/\1\t\2/p' \
            | python3 -I -c 'import json,sys; print(json.dumps({"types": [{"type": l.split("\t")[0].lower(), "about": l.split("\t",1)[1].strip()} for l in sys.stdin if "\t" in l]}))'
        exit 0 ;;
    --do)
        op=${2:-}; n=${3:-}; shift 3 2>/dev/null || exit 2
        valid "$n" && [[ -f $(file "$n") ]] || { echo '{"ok": false, "error": "no such look"}'; exit 0; }
        [[ $op =~ ^(logo|logo-size|padding|colours|separator|remove|move|add|key|key-colour)$ ]] || { echo '{"ok": false, "error": "no such edit"}'; exit 0; }
        to=$(editable "$n" 2>/dev/null) || { echo '{"ok": false}'; exit 0; }
        if jsonc "$op" "$(file "$to")" "$@" >/dev/null 2>&1; then printf '{"ok": true, "name": "%s"}\n' "$to"; else printf '{"ok": false, "name": "%s"}\n' "$to"; fi
        exit 0 ;;
    --use) valid "${2:-}" && "$LOOK" set "$2"; exit 0 ;;
    --new)
        to="user-${3#user-}"
        if valid "${2:-}" && valid "$to" && [[ -f $(file "$2") && ! -f $(file "$to") ]]; then cp -- "$(file "$2")" "$(file "$to")" && printf '{"ok": true, "name": "%s"}\n' "$to"
        else echo '{"ok": false}'; fi; exit 0 ;;
    --rename)
        to="user-${3#user-}"
        if mine "${2:-}" && valid "$2" && valid "$to" && [[ -f $(file "$2") && ! -f $(file "$to") ]]; then
            mv -- "$(file "$2")" "$(file "$to")"; [[ -f $(file "$2").bak ]] && mv -- "$(file "$2").bak" "$(file "$to").bak"
            [[ $(current) == "$2" ]] && "$LOOK" set "$to" >/dev/null
            printf '{"ok": true, "name": "%s"}\n' "$to"
        else echo '{"ok": false}'; fi; exit 0 ;;
    --reset)   # NAME: the repo's copy back (apply-config.sh keeps them); the one before as .bak
        orig="${XDG_DATA_HOME:-$HOME/.local/share}/auch/fastfetch-looks/config_${2:-}.jsonc"
        if valid "${2:-}" && [[ -f $orig ]]; then
            [[ -f $(file "$2") ]] && cp -f -- "$(file "$2")" "$(file "$2").bak"
            cp -f -- "$orig" "$(file "$2")"; echo '{"ok": true}'
        else echo '{"ok": false, "error": "no repo copy of that look"}'; fi; exit 0 ;;
    --resettable)   # the looks that have a repo copy, one JSON list
        d="${XDG_DATA_HOME:-$HOME/.local/share}/auch/fastfetch-looks"
        { printf '{"looks": ['; sep=""; for f in "$d"/config_*.jsonc; do [[ -f $f ]] || continue; n=${f##*/config_}; n=${n%.jsonc}; printf '%s"%s"' "$sep" "$n"; sep=","; done; printf ']}'; } | out; exit 0 ;;
    --delete)
        if mine "${2:-}" && valid "$2" && [[ $(current) != "$2" ]]; then rm -f -- "$(file "$2")" "$(file "$2").bak"; echo '{"ok": true}'
        else echo '{"ok": false}'; fi; exit 0 ;;
    --add-picture)
        src=${2:-}; src=${src/#\~/$HOME}
        if [[ -f $src && $src =~ \.(png|jpe?g|webp|gif|svg|bmp)$ ]]; then mkdir -p "$ASSETS" && cp -- "$src" "$ASSETS/" && printf '{"ok": true, "path": "%s"}\n' "$ASSETS/${src##*/}"
        else echo '{"ok": false}'; fi; exit 0 ;;
    --export)
        valid "${2:-}" && [[ -f $(file "$2") ]] || { echo '{"ok": false}'; exit 0; }
        out_dir="$(xdg-user-dir DOWNLOAD 2>/dev/null || true)"; [[ -d $out_dir ]] || out_dir="$HOME/Downloads"
        mkdir -p "$out_dir"
        python3 -I - "$(file "$2")" "$2" "$out_dir" <<'PY'
import io, json, os, re, sys, tarfile, time
path, name, out_dir = sys.argv[1:4]

def strip(t):
    out, i, n, s = [], 0, len(t), False
    while i < n:
        c = t[i]
        if s:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(t[i + 1]); i += 2; continue
            if c == '"': s = False
        elif c == '"': s = True; out.append(c)
        elif t.startswith("//", i):
            while i < n and t[i] != "\n": i += 1
            continue
        elif t.startswith("/*", i):
            j = t.find("*/", i + 2); i = n if j < 0 else j + 2; continue
        else: out.append(c)
        i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))

d = json.loads(strip(open(path).read()))
pic = None
logo = d.get("logo")
if isinstance(logo, dict) and isinstance(logo.get("source"), str):
    src = os.path.expanduser(logo["source"])
    m = re.search(r"\.(png|jpe?g|webp|gif|svg|bmp)$", src, re.I)
    if m and os.path.isfile(src):
        pic = (src, "picture." + m.group(1).lower())
        logo["source"] = pic[1]
base = os.path.join(out_dir, "fastfetch-look-%s.tar.gz" % name.removeprefix("user-"))
dest, n = base, 1
while os.path.exists(dest):
    n += 1
    dest = base.replace(".tar.gz", "-%d.tar.gz" % n)
with tarfile.open(dest, "w:gz") as tar:
    data = (json.dumps(d, indent=2, ensure_ascii=False) + "\n").encode()
    info = tarfile.TarInfo("look.jsonc"); info.size = len(data); info.mtime = int(time.time()); info.mode = 0o644
    tar.addfile(info, io.BytesIO(data))
    if pic:
        tar.add(pic[0], arcname=pic[1], recursive=False)
print(json.dumps({"ok": True, "file": dest}))
PY
        exit 0 ;;
    --import)
        src=${2:-}; src=${src/#\~/$HOME}
        [[ -f $src ]] || { echo '{"ok": false, "error": "no such file"}'; exit 0; }
        mkdir -p "$ASSETS"
        python3 -I - "$src" "$DIR" "$ASSETS" <<'PY'
import json, os, re, sys, tarfile, time
src, cfg, assets = sys.argv[1:4]

def strip(t):
    out, i, n, s = [], 0, len(t), False
    while i < n:
        c = t[i]
        if s:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(t[i + 1]); i += 2; continue
            if c == '"': s = False
        elif c == '"': s = True; out.append(c)
        elif t.startswith("//", i):
            while i < n and t[i] != "\n": i += 1
            continue
        elif t.startswith("/*", i):
            j = t.find("*/", i + 2); i = n if j < 0 else j + 2; continue
        else: out.append(c)
        i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))

def fail(msg):
    print(json.dumps({"ok": False, "error": msg})); sys.exit(0)

# read in memory, two kinds of member only, never extracted by its own paths
look, pic = None, None
try:
    with tarfile.open(src, "r:gz") as tar:
        for m in tar.getmembers():
            if not m.isfile():
                continue
            if m.name == "look.jsonc" and m.size <= 256 * 1024:
                look = tar.extractfile(m).read().decode("utf-8")
            elif re.fullmatch(r"picture\.(png|jpe?g|webp|gif|svg|bmp)", m.name) and m.size <= 20 * 1024 * 1024:
                pic = (m.name, tar.extractfile(m).read())
except (tarfile.TarError, OSError, UnicodeDecodeError, EOFError):
    fail("not a fastfetch look file")
if look is None:
    fail("no look.jsonc in it")
try:
    d = json.loads(strip(look))
except ValueError:
    fail("its look.jsonc isn't JSON")
if not isinstance(d, dict) or not isinstance(d.get("modules", []), list):
    fail("its look.jsonc isn't a fastfetch config")

# nothing that runs a command: "command" lines run shell code at every
# terminal, a command-raw logo too
removed = 0
mods = []
for m in d.get("modules", []):
    t = (m if isinstance(m, str) else str(m.get("type", ""))).lower()
    if t.startswith("command"):
        removed += 1
        continue
    mods.append(m)
d["modules"] = mods
logo = d.get("logo")
if isinstance(logo, dict) and str(logo.get("type", "")).lower().startswith("command"):
    logo.pop("type", None); logo.pop("source", None); removed += 1

# its own name, user-NAME, never over one there
stem = os.path.basename(src)
stem = re.sub(r"\.tar\.gz$|\.tgz$", "", stem)
stem = re.sub(r"^fastfetch-look-", "", stem)
base = "user-" + (re.sub(r"[^A-Za-z0-9_-]+", "-", stem).strip("-").removeprefix("user-") or "imported")
name, n = base, 1
while os.path.exists(os.path.join(cfg, "config_%s.jsonc" % name)):
    n += 1
    name = "%s-%d" % (base, n)

if pic and isinstance(logo, dict) and logo.get("source") == pic[0]:
    to = os.path.join(assets, "%s.%s" % (name, pic[0].split(".")[-1]))
    with open(to, "wb") as f:
        f.write(pic[1])
    logo["source"] = to
elif isinstance(logo, dict) and isinstance(logo.get("source"), str) and re.search(r"\.(png|jpe?g|webp|gif|svg|bmp)$", logo["source"], re.I):
    # a picture it names but doesn't carry: fastfetch's own logo instead
    logo.pop("source", None)

head = "// imported from %s on %s%s\n" % (os.path.basename(src), time.strftime("%Y-%m-%d"),
                                         " (%d command line(s) taken out)" % removed if removed else "")
with open(os.path.join(cfg, "config_%s.jsonc" % name), "w") as f:
    f.write(head + json.dumps(d, indent=2, ensure_ascii=False) + "\n")
print(json.dumps({"ok": True, "name": name, "removed": removed}))
PY
        exit 0 ;;
    *) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
esac

