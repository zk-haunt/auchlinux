#!/usr/bin/env bash
# hyprwalk.sh: your desktop as a place you walk around in (Marcus-Arcadius/hyprwalk,
# a Hyprland plugin): the windows hang on a wall in 3D, an avatar if you want one,
# maps. Super+Alt+3 goes in and out, Super+Shift+H picks the map.
#
# hyprwalk has no licence, so none of it is in this repo: its source and the
# port to this Hyprland (0.57, a branch of its own) live in ~/.local/src/hyprwalk,
# built here into ~/.local/lib/hyprwalk. A plugin runs inside Hyprland and must
# be built for that exact Hyprland: after a Hyprland update `toggle` refuses the
# old build (it could take the session down) until `build` has run again.
# Inside 3D: Esc leaves, Tab is its Action Menu; lip sync (the microphone) stays
# off unless you turn it on there.
#
#   hyprwalk.sh toggle      load the plugin if it isn't, then in or out of 3D
#   hyprwalk.sh map         pick the map (a menu), kept for next time
#   hyprwalk.sh build       build and install the plugin for the running Hyprland
#   hyprwalk.sh status      what's built, for which Hyprland, and loaded or not
#   hyprwalk.sh unload      out of Hyprland (3D first, if it's on)

set -euo pipefail

SRC=${HYPRWALK_SRC:-$HOME/.local/src/hyprwalk}
LIB=$HOME/.local/lib/hyprwalk
SO=$LIB/hyprwalk.so
STAMP=$LIB/built-for            # the Hyprland ABI it was built against (hyprctl version's abiHash)
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/auch/hyprwalk-map
MAP_DIRS=("$HOME/.local/share/hyprwalk/maps" "$HOME/Documents/3D Worlds")

MENU_APP="hyprwalk"
MENU_ICON=$'\U000F0583'   # walk
source "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/../lib/menu-lib.sh"

# The plugin ABI: Hyprland's commit and the minor versions of the libraries it was
# built with. A rebuild of the same Hyprland against a newer library (say
# hyprgraphics 0.7 to 0.8) changes it, and Hyprland then refuses the plugin.
running_hash() { hyprctl version -j 2>/dev/null | jq -r '.abiHash // empty'; }
# the same, for the Hyprland installed now (its headers): what a build is for
header_hash() {
    local f=/usr/include/hyprland/src/version.h
    [[ -r $f ]] || return 1
    def() { sed -n "s/^#define $1 *\"\(.*\)\"/\1/p" "$f" | head -n 1; }
    minor() { if [[ $1 == *.* ]]; then echo "${1%.*}"; else echo "$1"; fi; }
    printf '%s_aq_%s_hu_%s_hg_%s_hc_%s_hlg_%s\n' "$(def GIT_COMMIT_HASH)" "$(minor "$(def AQUAMARINE_VERSION)")" \
        "$(minor "$(def HYPRUTILS_VERSION)")" "$(minor "$(def HYPRGRAPHICS_VERSION)")" "$(minor "$(def HYPRCURSOR_VERSION)")" \
        "$(minor "$(def HYPRLANG_VERSION)")"
}
loaded()         { grep -q "^Plugin hyprwalk " <<<"$(hyprctl plugin list 2>/dev/null)"; }
locked()         { [[ $(qs ipc call lock status 2>/dev/null) == locked ]]; }

build() {
    [[ -f $SRC/Makefile ]] || { echo "No hyprwalk source in $SRC (the 0.57 port lives there, branch auch-0.57)." >&2; exit 1; }
    local headers want
    headers=$(pkg-config --modversion hyprland 2>/dev/null || true)
    want=$(header_hash) || { echo "No Hyprland headers (/usr/include/hyprland)." >&2; exit 1; }
    echo "Building hyprwalk for Hyprland ${headers:-?} ($(git -C "$SRC" branch --show-current 2>/dev/null))…"
    make -C "$SRC" -j"$(nproc)"
    mkdir -p "$LIB"
    # a new file, not one written over: a loaded plugin keeps its old copy mapped
    install -m 755 "$SRC/hyprwalk.so" "$SO.new"
    mv -f "$SO.new" "$SO"
    printf '%s\n' "$want" >"$STAMP"
    if [[ $want == "$(running_hash)" ]]; then
        echo "Installed $SO. Super+Alt+3 goes into 3D."
    else
        echo "Installed $SO, for the Hyprland installed now. The one running is older (updated since"
        echo "you logged in): log out and back in, then Super+Alt+3."
    fi
}

# a build for this Hyprland, or a notification and false
fits() {
    if [[ ! -f $SO ]]; then
        notify "Not built yet: hyprwalk.sh build"
        return 1
    fi
    local built running
    built=$(cat "$STAMP" 2>/dev/null || true)
    running=$(running_hash)
    if [[ $built != "$running" ]]; then
        if [[ $built == "$(header_hash)" ]]; then
            notify "Hyprland was updated since you logged in: log out and back in, then Super+Alt+3."
        else
            notify "Hyprland was updated: run hyprwalk.sh build first (the old build would be refused)."
        fi
        return 1
    fi
}

apply_map() {
    local map
    map=$(cat "$STATE" 2>/dev/null || true)
    [[ -n $map && -f $map ]] && hyprctl hyprwalk map "$map" >/dev/null
    return 0
}

toggle() {
    locked && exit 0
    if ! loaded; then
        fits || exit 1
        hyprctl plugin load "$SO" >/dev/null || { notify "Couldn't load the plugin."; exit 1; }
        apply_map
    fi
    hyprctl hyprwalk toggle >/dev/null
}

# the maps there are: "name<TAB>path", the courtyard first
maps() {
    printf 'Courtyard (built in)\tnone\n'
    local d f
    for d in "${MAP_DIRS[@]}"; do
        [[ -d $d ]] || continue
        while IFS= read -r -d '' f; do
            printf '%s\t%s\n' "$(basename "${f%.*}")" "$f"
        done < <(find "$d" -maxdepth 2 -type f \( -iname '*.glb' -o -iname '*.gltf' \) -print0 | sort -z)
    done
}

map() {
    local list names paths current i
    list=$(maps)
    mapfile -t names < <(cut -f1 <<<"$list")
    mapfile -t paths < <(cut -f2 <<<"$list")
    current=$(cat "$STATE" 2>/dev/null || echo none)
    for i in "${!paths[@]}"; do
        [[ ${paths[$i]} == "${current:-none}" ]] && names[i]="${names[$i]}  ·  now"
    done
    i=$(printf '%s\n' "${names[@]}" | pick "Map" "Where hyprwalk puts you: maps from ~/.local/share/hyprwalk/maps and ~/Documents/3D Worlds") || exit 0
    [[ -n $i ]] || exit 0
    mkdir -p "${STATE%/*}"
    if [[ ${paths[$i]} == none ]]; then
        rm -f -- "$STATE"
    else
        printf '%s\n' "${paths[$i]}" >"$STATE"
    fi
    if loaded; then
        hyprctl hyprwalk map "${paths[$i]}" >/dev/null
    fi
    notify "Map: ${names[$i]%  ·  now}"
}

status() {
    if [[ -f $SO ]]; then
        echo "built:   $SO"
        if [[ $(cat "$STAMP" 2>/dev/null) == "$(running_hash)" ]]; then
            echo "         for the Hyprland running"
        elif [[ $(cat "$STAMP" 2>/dev/null) == "$(header_hash)" ]]; then
            echo "         for the Hyprland installed, newer than the one running: log out and back in"
        else
            echo "         for another Hyprland: hyprwalk.sh build"
        fi
    else
        echo "built:   no (hyprwalk.sh build)"
    fi
    echo "source:  $SRC ($(git -C "$SRC" log -1 --format='%h %s' 2>/dev/null | cut -c1-60 || echo none))"
    echo "map:     $(cat "$STATE" 2>/dev/null || echo 'the courtyard')"
    if loaded; then
        echo "loaded:  yes, $(hyprctl hyprwalk 2>/dev/null | jq -r '.mode') "
    else
        echo "loaded:  no"
    fi
}

unload() {
    loaded || exit 0
    hyprctl hyprwalk off now >/dev/null 2>&1 || true
    hyprctl plugin unload "$SO" >/dev/null
}

case ${1:-} in
    toggle) toggle ;;
    map) map ;;
    build) build ;;
    status) status ;;
    unload) unload ;;
    *) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
