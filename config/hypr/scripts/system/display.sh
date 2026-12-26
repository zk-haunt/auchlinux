#!/usr/bin/env bash
# Per-monitor scale, mode and position: run by Settings → Display.
#
#   display.sh scales             one JSON line, {"eDP-1":"1.25"}, the saved ones
#   display.sh scale NAME SCALE   NAME at SCALE (1, 1.2, 1.25, 1.5, 2 …), at once
#   display.sh scale NAME auto    forget NAME's scale: back to monitor.lua's rule
#   display.sh modes              {"eDP-1":"1920x1080@60.01"}, the saved modes
#   display.sh mode NAME WxH@HZ   NAME at that resolution and refresh ("auto": its preferred)
#   display.sh positions          {"HDMI-A-1":"1920x0"}, the saved places
#   display.sh position NAME XxY  NAME's top left corner there ("auto": beside the others)
#
# Arrangements (Screens card, Super+Ctrl+D or the display key; Settings → Display → Monitors):
#   display.sh arrangements       JSON: screens here, saved arrangements, the one in use
#   display.sh use WHAT           laptop, external, extend, mirror, or a saved name
#   display.sh save NAME          the screens as they are now, as NAME
#   display.sh forget NAME
#   display.sh auto               run by monitor.lua when a screen comes or goes:
#                                 last arrangement for these screens, a saved one, or all on
#
# State in ~/.local/state/auch/monitor-{scales,modes,positions,off,mirror}, read by
# monitor.lua on every reload (changes reload Hyprland); arrangements in
# monitor-arrangements.json, keyed by screen description so port changes don't matter.
# Hyprland rounds a scale that doesn't divide the screen evenly.

# no -e: run from the shell, which reads the answer
set -uo pipefail
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
SCALES="$STATE_DIR/monitor-scales"
MODES="$STATE_DIR/monitor-modes"
POSITIONS="$STATE_DIR/monitor-positions"

# saved FILE PATTERN: NAME=VALUE lines whose value matches, as JSON
saved() {
    local first=1 name value
    printf '{'
    while IFS='=' read -r name value; do
        [[ $name =~ ^[A-Za-z0-9._-]+$ && $value =~ $2 ]] || continue
        (( first )) || printf ','
        printf '"%s":"%s"' "$name" "$value"; first=0
    done < <(cat "$1" 2>/dev/null)
    printf '}\n'
}
scales() { saved "$SCALES" '^[0-9.]+$'; }

# keep FILE NAME VALUE: NAME's line set to VALUE, or gone for "auto"
keep() {
    mkdir -p "$STATE_DIR"
    { grep -v "^$2=" "$1" 2>/dev/null; [[ $3 == auto ]] || echo "$2=$3"; } >"$1.tmp" && mv -f "$1.tmp" "$1"
}

# arrange COMMAND [ARG]: arrangement commands (Python, below); exit 3 = can't (says why), 4 = files changed, reload
arrange() {
    python3 -I - "$@" <<'PY'
import json, os, re, subprocess, sys

state = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "auch")
store = os.path.join(state, "monitor-arrangements.json")
QUICK = {"laptop", "external", "extend", "mirror"}
NAME_OK = re.compile(r"^[A-Za-z0-9._-]+$")


def load():
    try:
        with open(store) as f:
            d = json.load(f)
        if isinstance(d, dict):
            d.setdefault("saved", {})
            d.setdefault("remembered", {})
            d.setdefault("current", "")
            return d
    except (OSError, ValueError):
        pass
    return {"saved": {}, "remembered": {}, "current": ""}


def dump(d):
    os.makedirs(state, exist_ok=True)
    with open(store + ".tmp", "w") as f:
        json.dump(d, f, indent=1)
    os.replace(store + ".tmp", store)


def screens():
    """The screens plugged in, off ones too, in Hyprland's order."""
    out = subprocess.run(["hyprctl", "monitors", "all", "-j"], capture_output=True, text=True).stdout
    try:
        mons = json.loads(out)
    except ValueError:
        return []
    return [m for m in mons if m.get("name") != "FALLBACK" and NAME_OK.match(m.get("name", ""))]


def internal(m):
    return re.match(r"^(eDP|LVDS|DSI)", m["name"]) is not None


def main_of(mons):
    """The laptop's own screen, or else the first."""
    return next((m for m in mons if internal(m)), mons[0] if mons else None)


def key_of(mons):
    """These screens, whichever ports: their descriptions, sorted."""
    return "|".join(sorted((m.get("description") or m["name"]) for m in mons))


def mode_of(m):
    return "%dx%d@%.2f" % (m["width"], m["height"], m["refreshRate"])


def read_lines(path):
    out = {}
    try:
        with open(path) as f:
            for line in f:
                name, eq, value = line.rstrip("\n").partition("=")
                if eq and NAME_OK.match(name):
                    out[name] = value
    except OSError:
        pass
    return out


def write_lines(path, lines):
    os.makedirs(state, exist_ok=True)
    with open(path + ".tmp", "w") as f:
        for name, value in lines.items():
            f.write("%s=%s\n" % (name, value))
    os.replace(path + ".tmp", path)


def plan(what, mons, d):
    """What WHAT means for these screens: ({name: off}, {name: source},
    {name: (mode, position, scale)}), or a string saying why not."""
    main = main_of(mons)
    others = [m for m in mons if m is not main]
    if what in QUICK:
        if what == "external" and not others:
            return "There's no other screen plugged in"
        off = {m["name"]: True for m in others} if what == "laptop" else {main["name"]: True} if what == "external" else {}
        mirror = {m["name"]: main["name"] for m in others} if what == "mirror" else {}
        return off, mirror, {}
    saved = d["saved"].get(what)
    if not saved:
        return "No arrangement called " + what
    left = list(mons)
    by_desc = {}
    for s in saved.get("screens", []):
        m = next((m for m in left if (m.get("description") or m["name"]) == s.get("desc")), None)
        if m:
            left.remove(m)
            by_desc[s["desc"]] = (m, s)
    if not by_desc:
        return "None of " + what + "'s screens is plugged in"
    off, mirror, places = {}, {}, {}
    for desc, (m, s) in by_desc.items():
        if not s.get("on", True):
            off[m["name"]] = True
            continue
        src = by_desc.get(s.get("mirror") or "")
        if src:
            mirror[m["name"]] = src[0]["name"]
        places[m["name"]] = (s.get("mode") or "", s.get("position") or "", s.get("scale") or "")
    return off, mirror, places


def use(what, mons, d):
    p = plan(what, mons, d)
    if isinstance(p, str):
        return p
    off, mirror, places = p
    if all(off.get(m["name"]) for m in mons):
        return "That would leave no screen on"
    write_lines(os.path.join(state, "monitor-off"), {n: "1" for n in off})
    write_lines(os.path.join(state, "monitor-mirror"), mirror)
    for file, i, pattern in (("monitor-modes", 0, r"^\d+x\d+@[\d.]+$"), ("monitor-positions", 1, r"^-?\d+x-?\d+$"), ("monitor-scales", 2, r"^[\d.]+$")):
        lines = read_lines(os.path.join(state, file))
        for name, values in places.items():
            if re.match(pattern, values[i]):
                lines[name] = values[i]
        write_lines(os.path.join(state, file), lines)
    key = key_of(mons)
    d["remembered"][key] = what
    d["current"] = what + "\t" + key
    dump(d)
    return None


def listing(mons, d):
    key = key_of(mons)
    current = d["current"].split("\t")[0] if d["current"].endswith("\t" + key) else ""
    main = main_of(mons)
    ids = {str(m.get("id")): m["name"] for m in mons}
    saved = []
    for name, a in sorted(d["saved"].items(), key=lambda kv: kv[0].lower()):
        descs = sorted(s.get("desc", "") for s in a.get("screens", []))
        saved.append({"name": name, "screens": len(descs), "on": sum(1 for s in a.get("screens", []) if s.get("on", True)),
                      "here": "|".join(descs) == key})
    return {
        "screens": [{"name": m["name"], "description": m.get("description") or m["name"], "on": not m.get("disabled"),
                     "internal": internal(m), "main": m is main, "mirrors": ids.get(str(m.get("mirrorOf")), "")} for m in mons],
        "laptop": bool(main and internal(main)),
        "saved": saved,
        "current": current,
    }


cmd = sys.argv[1]
arg = sys.argv[2] if len(sys.argv) > 2 else ""
d = load()
mons = screens()
if not mons and cmd != "forget":
    print("Hyprland didn't answer", file=sys.stderr)
    sys.exit(3)

if cmd == "list":
    print(json.dumps(listing(mons, d)))
elif cmd == "use":
    why = use(arg, mons, d)
    if why:
        print(why, file=sys.stderr)
        sys.exit(3)
    sys.exit(4)
elif cmd == "save":
    if not arg or len(arg) > 32 or arg.lower() in QUICK or any(c in arg for c in "\t\n|"):
        print("A name of up to 32 characters, not laptop, external, extend or mirror", file=sys.stderr)
        sys.exit(3)
    # Hyprland reports what a screen mirrors as the other's id
    names = {str(m.get("id")): m.get("description") or m["name"] for m in mons}
    d["saved"][arg] = {"screens": [{
        "desc": m.get("description") or m["name"],
        "on": not m.get("disabled"),
        "mode": "" if m.get("disabled") else mode_of(m),
        "position": "" if m.get("disabled") else "%dx%d" % (m["x"], m["y"]),
        "scale": "" if m.get("disabled") else ("%.3f" % m["scale"]).rstrip("0").rstrip("."),
        "mirror": names.get(str(m.get("mirrorOf")), ""),
    } for m in mons]}
    key = key_of(mons)
    d["remembered"][key] = arg
    d["current"] = arg + "\t" + key
    dump(d)
    print(json.dumps(listing(mons, d)))
elif cmd == "forget":
    d["saved"].pop(arg, None)
    d["remembered"] = {k: v for k, v in d["remembered"].items() if v != arg}
    if d["current"].split("\t")[0] == arg:
        d["current"] = ""
    dump(d)
elif cmd == "auto":
    key = key_of(mons)
    want = d["remembered"].get(key)
    if want not in QUICK and want not in d["saved"]:
        want = next((n for n, a in d["saved"].items() if "|".join(sorted(s.get("desc", "") for s in a.get("screens", []))) == key), "extend")
    none_on = all(m.get("disabled") for m in mons)
    if d["current"] == want + "\t" + key and not none_on:
        sys.exit(0)
    if use(want, mons, d) and use("extend", mons, d):
        sys.exit(3)
    sys.exit(4)
PY
}

# arranged COMMAND [ARG]: arrange, reload if changed, then list
arranged() {
    local rc
    arrange "$@"; rc=$?
    (( rc == 3 )) && return 3
    (( rc == 4 )) && hyprctl reload >/dev/null && sleep 0.3
    [[ $1 == list || $1 == save ]] || arrange list
}

case ${1:-} in
    arrangements) arrange list ;;
    use)
        [[ -n ${2:-} ]] || { echo "usage: display.sh use laptop|external|extend|mirror|NAME" >&2; exit 2; }
        arranged use "$2" ;;
    save)
        [[ -n ${2:-} ]] || { echo "usage: display.sh save NAME" >&2; exit 2; }
        arranged save "$2" ;;
    forget)
        [[ -n ${2:-} ]] || { echo "usage: display.sh forget NAME" >&2; exit 2; }
        arranged forget "$2" ;;
    auto)
        # one at a time, after the screens settle
        mkdir -p "$STATE_DIR"
        exec 9>"$STATE_DIR/.display.lock"
        flock -w 20 9 || exit 1
        sleep 1
        arrange auto; rc=$?
        (( rc == 4 )) && hyprctl reload >/dev/null
        exit 0 ;;
    scales) scales ;;
    scale)
        name=${2:-}; scale=${3:-}
        [[ $name =~ ^[A-Za-z0-9._-]+$ ]] && { [[ $scale == auto ]] || awk -v s="$scale" 'BEGIN { exit !(s ~ /^[0-9]+(\.[0-9]+)?$/ && s >= 0.5 && s <= 3) }'; } ||
            { echo "usage: display.sh scale NAME SCALE|auto  (SCALE 0.5-3)" >&2; exit 2; }
        keep "$SCALES" "$name" "$scale"
        hyprctl reload >/dev/null
        scales ;;
    modes) saved "$MODES" '^[0-9]+x[0-9]+@[0-9.]+$' ;;
    mode)
        name=${2:-}; mode=${3:-}
        [[ $name =~ ^[A-Za-z0-9._-]+$ && ( $mode == auto || $mode =~ ^[0-9]{3,5}x[0-9]{3,5}@[0-9]{2,3}(\.[0-9]+)?$ ) ]] ||
            { echo "usage: display.sh mode NAME WIDTHxHEIGHT@HZ|auto" >&2; exit 2; }
        keep "$MODES" "$name" "$mode"
        hyprctl reload >/dev/null
        saved "$MODES" '^[0-9]+x[0-9]+@[0-9.]+$' ;;
    positions) saved "$POSITIONS" '^-?[0-9]+x-?[0-9]+$' ;;
    position)
        name=${2:-}; pos=${3:-}
        [[ $name =~ ^[A-Za-z0-9._-]+$ && ( $pos == auto || $pos =~ ^-?[0-9]{1,5}x-?[0-9]{1,5}$ ) ]] ||
            { echo "usage: display.sh position NAME XxY|auto" >&2; exit 2; }
        keep "$POSITIONS" "$name" "$pos"
        hyprctl reload >/dev/null
        saved "$POSITIONS" '^-?[0-9]+x-?[0-9]+$' ;;
    *) sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
