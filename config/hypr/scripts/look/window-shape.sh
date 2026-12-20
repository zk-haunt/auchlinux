#!/usr/bin/env bash
# Sets the windows' shape in the onmeds style, following the bar's corners:
# square (no rounding, a 1 px border) for Rect, round for the rest.
# Bar.qml runs this when Settings → Appearance → Corners changes. The shape is
# kept in $XDG_STATE_HOME/auch/window-shape (default ~/.local/state/auch/),
# which hyprland/workflows.lua reads for onmeds' look, so it holds over
# reloads and workflow switches. The workflow in use is then applied again.
#
#   window-shape.sh square|round
set -uo pipefail

case ${1:-} in
    square | round) want=$1 ;;
    *) echo "usage: window-shape.sh square|round" >&2; exit 2 ;;
esac

state="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
have=$(cat "$state/window-shape" 2>/dev/null)
[[ ${have:-round} == "$want" ]] && exit 0
mkdir -p "$state"
printf '%s\n' "$want" >"$state/window-shape"

# only onmeds' look reads it: nothing to redo in another style
[[ $(cat "$state/style" 2>/dev/null) == onmeds ]] || exit 0
out=$(hyprctl eval "package.loaded['hyprland/workflows'] = nil; local w = require('hyprland/workflows'); return w.apply(w.active())" 2>&1) || {
    echo "window-shape: $out" >&2
    exit 1
}
[[ $out == *rror* ]] && { echo "window-shape: $out" >&2; exit 1; }
exit 0
