#!/usr/bin/env bash
# Super+Ctrl+A, how Hyprland animates: pick a preset and it applies at once,
# then the menu comes back on it, so you can try the next one; Esc keeps what
# is applied. The choice is remembered (and loaded again by anim.lua on every
# reload or login).
#
#   change-animation.sh          the menu
#   change-animation.sh NAME     apply that preset without the menu
#
# Presets: config/hypr/animations/NAME.lua (title, description, order and the
# curves), applied by hyprland/animpresets.lua through `hyprctl eval`.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

ANIM_DIR="$HOME/.config/hypr/animations"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/hypr/animation"
FALLBACK=smoothsnap

notify() { notify-send -a "Animations" -u "${2:-low}" "Animations" "$1"; }

# name<TAB>title<TAB>description, in the presets' own order: each file's
# top-level `title = "…",` `description = "…",` `order = N,`, read in bash
presets() {
    local f line name key val title desc order
    for f in "$ANIM_DIR"/*.lua; do
        [[ -f $f ]] || continue
        name=${f##*/}; name=${name%.lua}
        title=$name desc="" order=999
        while IFS= read -r line; do
            [[ $line =~ ^\ {4}(title|description|order)\ =\ \"?([^\"]*)\"?,$ ]] || continue
            key=${BASH_REMATCH[1]} val=${BASH_REMATCH[2]}
            case $key in title) title=$val ;; description) desc=$val ;; order) order=$val ;; esac
        done <"$f"
        printf '%s\t%s\t%s\t%s\n' "$order" "$name" "$title" "$desc"
    done | sort -n | cut -f2-
}

current() { local c; c=$(cat "$STATE_FILE" 2>/dev/null); echo "${c:-$FALLBACK}"; }

apply() {   # NAME: 0 once Hyprland has it
    local name=$1 out
    [[ $name =~ ^[A-Za-z0-9_-]+$ && -f $ANIM_DIR/$name.lua ]] || { notify "No preset called $name" critical; return 1; }
    out=$(hyprctl eval "package.loaded['hyprland/animpresets'] = nil; require('hyprland/animpresets').apply('$name')" 2>&1)
    if [[ $out != ok ]]; then
        notify "Couldn't apply $name: ${out#error: }" critical
        return 1
    fi
    mkdir -p "${STATE_FILE%/*}"
    printf '%s\n' "$name" >"$STATE_FILE"
}

if [[ -n ${1:-} ]]; then
    apply "$1"
    exit
fi

mapfile -t ROWS < <(presets)
(( ${#ROWS[@]} )) || { notify "No presets in $ANIM_DIR" critical; exit 1; }

while :; do
    now=$(current); sel=0; lines=()
    for i in "${!ROWS[@]}"; do
        IFS=$'\t' read -r name title desc <<<"${ROWS[i]}"
        mark=""
        [[ $name == "$now" ]] && { sel=$i; mark="  · now"; }
        lines+=("${title}${mark}: ${desc}")
    done
    i=$(printf '%s\n' "${lines[@]}" | rofi -dmenu -i -no-custom -format i -selected-row "$sel" \
            -p "Animations" -mesg "Pick one to try it: it applies at once and this comes back. Esc keeps it.") || exit 0
    [[ $i =~ ^[0-9]+$ ]] || exit 0
    IFS=$'\t' read -r name title _ <<<"${ROWS[i]}"
    apply "$name" && notify "$title"
done
