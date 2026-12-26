#!/usr/bin/env bash
# screen-share.sh: screen-share picker (after vitrum-shell's idea, our own code). xdg-desktop-portal-hyprland runs it instead of
# hyprland-share-picker; it asks the shell to show capture/SharePicker.qml and prints the choice the portal expects.
# Without the shell, Hyprland's own picker comes up.
#
#   screen-share.sh install    point ~/.config/hypr/xdph.conf here, restart the portal
#   screen-share.sh remove     Hyprland's own picker again
#   screen-share.sh --status   "on" or "off"
#   screen-share.sh [--allow-token]   what the portal runs
#
# Input: XDPH_WINDOW_SHARING_LIST ("HANDLE[HC>]CLASS[HT>]TITLE[HE>]ADDRESS[HA>]") and
# XDPH_OUTPUT_SHARING_LIST ("LEN:NAME:X:Y:W:H;"). Answer: "[SELECTION]FLAGS/screen:NAME",
# ".../window:HANDLE" or ".../region:NAME@X,Y,W,H" (flag "r": may share again without asking).

set -uo pipefail

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/xdph.conf"
SELF=$(readlink -f -- "${BASH_SOURCE[0]}")

case ${1:-} in
    install)
        mkdir -p "${CONF%/*}"
        tmp=$(mktemp "$CONF.XXXXXX") || exit 1
        { grep -v 'custom_picker_binary' "$CONF" 2>/dev/null | sed '/^screencopy {$/,/^}$/d'
          printf 'screencopy {\n    custom_picker_binary = %s\n}\n' "$SELF"; } >"$tmp"
        mv -f "$tmp" "$CONF"
        systemctl --user restart xdg-desktop-portal-hyprland.service 2>/dev/null
        echo "on"
        exit 0 ;;
    remove)
        if [[ -f $CONF ]]; then
            tmp=$(mktemp "$CONF.XXXXXX") || exit 1
            sed '/^screencopy {$/,/^}$/d' "$CONF" >"$tmp" && mv -f "$tmp" "$CONF"
            [[ -s $CONF ]] || rm -f "$CONF"
        fi
        systemctl --user restart xdg-desktop-portal-hyprland.service 2>/dev/null
        echo "off"
        exit 0 ;;
    --status)
        grep -q "custom_picker_binary *= *$SELF" "$CONF" 2>/dev/null && echo on || echo off
        exit 0 ;;
esac

allow=0
[[ " $* " == *" --allow-token "* ]] && allow=1

dir="${XDG_RUNTIME_DIR:-/tmp}/auch-share"
mkdir -p -m 700 "$dir" || exec /usr/bin/hyprland-share-picker "$@"
req="$dir/req-$$.json"
ans="$dir/ans-$$"
: >"$ans"

# request for the shell: the portal's lists, and where the answer goes
python3 -I - "$req" "$ans" "$allow" <<'PY' || exec /usr/bin/hyprland-share-picker "$@"
import json, os, sys
req, ans, allow = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
windows = []
for e in os.environ.get("XDPH_WINDOW_SHARING_LIST", "").split("[HA>]"):
    if "[HC>]" not in e:
        continue
    handle, rest = e.split("[HC>]", 1)
    cls, rest = rest.split("[HT>]", 1) if "[HT>]" in rest else (rest, "")
    title, addr = rest.split("[HE>]", 1) if "[HE>]" in rest else (rest, "0")
    try:
        a = int(addr or 0)
    except ValueError:
        a = 0
    windows.append({"handle": handle, "class": cls, "title": title, "address": format(a, "x") if a else ""})
outputs = []
s = os.environ.get("XDPH_OUTPUT_SHARING_LIST", "")
i = 0
while i < len(s):
    colon = s.find(":", i)
    if colon < 0:
        break
    try:
        n = int(s[i:colon])
    except ValueError:
        break
    name = s[colon + 1:colon + 1 + n]
    end = s.find(";", colon + 1 + n)
    if end < 0:
        break
    parts = s[colon + 2 + n:end].split(":")
    try:
        x, y, w, h = (int(float(p)) for p in parts[:4])
        outputs.append({"name": name, "x": x, "y": y, "w": w, "h": h})
    except ValueError:
        pass
    i = end + 1
json.dump({"windows": windows, "outputs": outputs, "allowToken": allow, "answer": ans}, open(req, "w"))
PY

cleanup() { rm -f -- "$req" "$ans"; }
trap cleanup EXIT

# shell absent or silent: Hyprland's own picker
if ! timeout 5 qs ipc call bar sharePick "$req" >/dev/null 2>&1; then
    cleanup
    trap - EXIT
    exec /usr/bin/hyprland-share-picker "$@"
fi

# answer: a [SELECTION] line, "REGION FLAGS" (pick with slurp), or "CANCEL"; 3 min at most
for _ in $(seq 1800); do
    [[ -s $ans ]] && break
    sleep 0.1
done
out=$(head -n1 "$ans" 2>/dev/null)

if [[ $out == REGION* ]]; then
    flags=${out#REGION}
    flags=${flags// /}
    command -v slurp >/dev/null || exit 0
    # relative to that screen (origins are in the request)
    pick=$(slurp -f '%o %x %y %w %h' 2>/dev/null) || exit 0
    read -r name x y w h <<<"$pick"
    origin=$(python3 -I -c 'import json,sys; o=[o for o in json.load(open(sys.argv[1]))["outputs"] if o["name"]==sys.argv[2]]; print("%d %d" % (o[0]["x"], o[0]["y"]) if o else "0 0")' "$req" "$name")
    read -r ox oy <<<"$origin"
    ((w > 0 && h > 0)) || exit 0
    printf '[SELECTION]%s/region:%s@%d,%d,%d,%d\n' "$flags" "$name" $((x - ox)) $((y - oy)) "$w" "$h"
    exit 0
fi

[[ $out == "[SELECTION]"* ]] && printf '%s\n' "$out"
exit 0
