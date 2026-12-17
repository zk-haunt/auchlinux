#!/usr/bin/env bash
# 2026-12-13: the desktop styles' ids became their shown names, files and
# folders too: material -> onmeds, windows -> spyms, googlebook -> aluminium,
# macos -> tahoe, nothing -> pacman, cyber -> cypher, minflair -> eclipse.
# Saved settings follow, so nothing resets. Safe to run twice.
set -uo pipefail
ST="${XDG_STATE_HOME:-$HOME/.local/state}"
CA="${XDG_CACHE_HOME:-$HOME/.cache}"
CF="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
declare -A MAP=([material]=onmeds [windows]=spyms [googlebook]=aluminium [macos]=tahoe
                [nothing]=pacman [cyber]=cypher [minflair]=eclipse)

# a file holding just a style id
map_file() {
    local f=$1 v
    [[ -f $f ]] || return 0
    v=$(<"$f")
    [[ -n ${MAP[$v]:-} ]] && printf '%s\n' "${MAP[$v]}" >"$f"
    return 0
}
map_file "$ST/auch/style"
map_file "$ST/auch/lock-style"
# the animation preset, when it's one of the styles' own
a="$ST/hypr/animation"
if [[ -f $a ]]; then
    case $(<"$a") in macos | windows | minflair) printf '%s\n' "${MAP[$(<"$a")]}" >"$a" ;; esac
fi

# the shell's saved settings: per-style quick tiles and widget layouts, and
# the widget faces named after a style
python3 -I - "$ST/quickshell" <<'EOF'
import json, pathlib, sys
MAP = {"material": "onmeds", "windows": "spyms", "googlebook": "aluminium", "macos": "tahoe",
       "nothing": "pacman", "cyber": "cypher", "minflair": "eclipse"}
for p in pathlib.Path(sys.argv[1]).rglob("*.json"):
    try:
        d = json.loads(p.read_text())
    except Exception:
        continue
    if not isinstance(d, dict):
        continue
    changed = False
    if p.name == "settings.json" and isinstance(d.get("quickTiles"), dict):
        q = d["quickTiles"]
        for old, new in MAP.items():
            if old in q and new not in q:
                q[new] = q.pop(old); changed = True
    if p.name in ("widgets.json", "widgets.prev.json"):
        for key in list(d):
            if key.startswith("@") and key[1:] in MAP and "@" + MAP[key[1:]] not in d:
                d["@" + MAP[key[1:]]] = d.pop(key); changed = True
        def faces(x):
            global changed
            if isinstance(x, dict):
                if x.get("style") in MAP:
                    x["style"] = MAP[x["style"]]; changed = True
                for v in x.values(): faces(v)
            elif isinstance(x, list):
                for v in x: faces(v)
        faces(d)
    if changed:
        p.write_text(json.dumps(d, indent=4))
EOF

# Eclipse's own state and cache
for d in "$ST/auch" "$CA/auch"; do
    [[ -d $d/minflair && ! -e $d/eclipse ]] && mv "$d/minflair" "$d/eclipse"
done
# its service: the old unit goes (apply-config.sh installs eclipse.service)
if [[ -f $CF/systemd/user/minflair.service ]]; then
    was=$(systemctl --user is-active minflair.service 2>/dev/null)
    systemctl --user disable --now minflair.service >/dev/null 2>&1
    rm -f -- "$CF/systemd/user/minflair.service"
    systemctl --user daemon-reload
    [[ $was == active ]] && systemctl --user start eclipse.service
fi

# the Pacman style's Kvantum theme and icon theme
[[ -f $CF/Kvantum/kvantum.kvconfig ]] && sed -i 's/^theme=KvAuchNothing$/theme=KvAuchPacman/' "$CF/Kvantum/kvantum.kvconfig"
if [[ -d $DATA/icons/AuchNothing && ! -e $DATA/icons/AuchPacman ]]; then
    mv "$DATA/icons/AuchNothing" "$DATA/icons/AuchPacman"
    sed -i 's/AuchNothing/AuchPacman/g' "$DATA/icons/AuchPacman/index.theme" 2>/dev/null
fi
for f in "$CF/gtk-3.0/settings.ini" "$CF/gtk-4.0/settings.ini" "$CF/kdeglobals" "$CF/xsettingsd/xsettingsd.conf"; do
    [[ -f $f ]] && sed -i 's/AuchNothing/AuchPacman/g' "$f"
done

# Cypher's drawn wallpapers (hypr/scripts/wallpaper/cypher-wall.py)
W="$HOME/Pictures/wallpapers"
if [[ -d $W/cyber && ! -e $W/cypher ]]; then
    mv "$W/cyber" "$W/cypher"
    for f in "$W/cypher"/cyber-*.png; do [[ -e $f ]] && mv "$f" "$W/cypher/cypher-${f##*/cyber-}"; done
fi

# the style previews' pictures (scripts/extras/style-preview.sh)
S="$CA/auch/style-check"
if [[ -d $S ]]; then
    for old in "${!MAP[@]}"; do
        for f in "$S/$old"-* "$S/$old".*; do
            [[ -e $f ]] && mv -f "$f" "$S/${MAP[$old]}${f#"$S/$old"}"
        done
    done
fi

# Hyprland: the style again, under its new name
[[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl reload >/dev/null 2>&1
exit 0
