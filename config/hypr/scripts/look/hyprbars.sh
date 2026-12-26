#!/usr/bin/env bash
# hyprbars.sh: title bars on windows (hyprbars plugin), loaded only in the tahoe desktop style (Ctrl+Alt+W); look: hyprland/hyprbars.lua.
#
#   hyprbars.sh build        build for the installed Hyprland into ~/.local/lib/hyprbars/hyprbars.so
#                            (redo after Hyprland updates: a plugin for another version won't load).
#                            Source: $HYPRBARS_SRC, else ../hyprland-plugins beside the repo,
#                            else hyprwm/hyprland-plugins cloned into ~/.local/share/auch/src/hyprland-plugins
#   hyprbars.sh sync [STYLE] load for tahoe, unload for the rest (saved style if no STYLE);
#                            change-style.sh and login run this
#   hyprbars.sh on | off     load or unload now
#   hyprbars.sh --status     loaded, built, or missing
#
# The `hyprbars` zsh command runs this. Turning on rebuilds by itself if the plugin no longer loads.
# Arch ships Hyprland headers in /usr/include/hyprland, so no hyprpm or sudo is needed.
# -u and pipefail, but NOT -e: run from the style switcher; see menu-shim.sh.
set -uo pipefail

SO="$HOME/.local/lib/hyprbars/hyprbars.so"
REPO_DIR=$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/../../../.." 2>/dev/null && pwd)
if [[ -n ${HYPRBARS_SRC:-} ]]; then
    SRC=$HYPRBARS_SRC
elif [[ -d $REPO_DIR/../hyprland-plugins/hyprbars ]]; then
    SRC=$(cd "$REPO_DIR/../hyprland-plugins" && pwd)
elif [[ -d $HOME/auch/hyprland-plugins/hyprbars ]]; then
    SRC=$HOME/auch/hyprland-plugins
else
    SRC="${XDG_DATA_HOME:-$HOME/.local/share}/auch/src/hyprland-plugins"
fi
STYLE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/style"

loaded() { hyprctl plugin list 2>/dev/null | grep -q "^Plugin hyprbars "; }

notify() { notify-send -a "Title bars" "Title bars" "$1" 2>/dev/null || true; }

on() {
    loaded && return 0
    # loading it reloads the config, which gives it hyprbars.lua's look
    [[ -f $SO ]] && hyprctl plugin load "$SO" >/dev/null 2>&1
    loaded && return 0
    # missing, or built for an older Hyprland or library: build it again, once
    notify "Building them for this Hyprland (a minute)…"
    if build >/dev/null 2>&1 && hyprctl plugin load "$SO" >/dev/null 2>&1 && loaded; then
        notify "Built and on."
    else
        notify "Couldn't build them: run hyprbars build in a terminal to see why."
        return 1
    fi
}

off() {
    loaded || return 0
    hyprctl plugin unload "$SO" >/dev/null 2>&1
}

build() {
    if [[ ! -d $SRC/hyprbars ]]; then
        echo "Getting hyprland-plugins into $SRC…"
        mkdir -p "${SRC%/*}" && git clone --depth 1 https://github.com/hyprwm/hyprland-plugins "$SRC" >/dev/null 2>&1 \
            || { echo "Couldn't clone hyprwm/hyprland-plugins into $SRC" >&2; return 1; }
    fi
    [[ -f /usr/include/hyprland/src/plugins/PluginAPI.hpp ]] || { echo "No Hyprland headers in /usr/include/hyprland" >&2; return 1; }
    # build outside the source: its CMakeLists globs every .cpp below it
    local out="${XDG_CACHE_HOME:-$HOME/.cache}/auch/hyprbars-build"
    rm -rf -- "${out:?}"
    cmake -S "$SRC/hyprbars" -B "$out" -DCMAKE_BUILD_TYPE=Release >/dev/null || return 1
    cmake --build "$out" -j"$(nproc)" || return 1
    mkdir -p "${SO%/*}"
    # copy, then rename: writing into a loaded .so in place crashes Hyprland
    cp "$out/libhyprbars.so" "$SO.new" 2>/dev/null || cp "$out/hyprbars.so" "$SO.new" || return 1
    mv -f "$SO.new" "$SO"
    echo "Built $SO for Hyprland $(sed -n 's/^#define GIT_TAG *"\(.*\)"/\1/p' /usr/include/hyprland/src/version.h)"
    # a new build is only picked up after an unload
    if loaded; then off; sync; fi
}

sync() {
    local style=${1:-$(cat "$STYLE_FILE" 2>/dev/null)}
    if [[ $style == tahoe ]]; then on; else off; fi
}

case ${1:-} in
    build)    build ;;
    sync)     sync "${2:-}" ;;
    on)       on ;;
    off)      off ;;
    --status) if loaded; then echo loaded; elif [[ -f $SO ]]; then echo built; else echo missing; fi ;;
    *)        sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
