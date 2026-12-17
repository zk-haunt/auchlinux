#!/usr/bin/env bash
# The fastfetch look: which config_<name>.jsonc config.jsonc links to.
#
#   fastfetch-look.sh            the menu; a pick opens it in a window
#   fastfetch-look.sh NAME       switch to NAME
#   fastfetch-look.sh set NAME   the same, {ok, look} as JSON
#   fastfetch-look.sh show       the current look in a window
#   fastfetch-look.sh --status   one JSON line for the tools card
#   fastfetch-look.sh --json     what the card's page shows
#   fastfetch-look.sh --list     every look, in the order lists show
#   fastfetch-look.sh own        back to the desktop style's own look, JSON
#   fastfetch-look.sh --own      the desktop style and its own look, JSON
#
# Each desktop style brings its look (zsh-theme.lua's desktop_looks); a pick
# here is kept for the desktop style in use and wins. onmeds and aluminium
# are written by matugen in the wallpaper's colours.

# no -e: bound to clicks (menu-shim.sh draws the menus with Quickshell)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

DIR="$HOME/.config/fastfetch"
LINK="$DIR/config.jsonc"
# the look picked for each desktop style (style=look)
STYLE_LOOKS="${XDG_STATE_HOME:-$HOME/.local/state}/auch/fastfetch-by-style"

declare -A DESC=(
    [onmeds]="Seven lines at a glance, in the wallpaper's colours"
    [lol]="Ryuzaki beside the details, with Hyprland's splash line"
    [neko]="Emilia (Re:Zero) beside you, the system and the hardware"
    [dots]="Your wallpaper drawn in dots beside six short lines (after 1amSimp1e's)"
    [cypher]="Section 9's picture beside a bracketed console, red and cyan"
    [spyms]="Sections for system, desktop and hardware beside the Windows logo"
    [aluminium]="Seven lines in the wallpaper's colours beside the ChromeOS logo"
    [tahoe]="Compact, text only, beside the macOS logo"
)
# the order every list shows (the menu, Settings, via --list)
ORDER=(onmeds dots lol neko cypher spyms aluminium tahoe)

notify() { notify-send -a "Fastfetch" -u "${2:-low}" "Fastfetch" "$1"; }

# The look config.jsonc points at; "custom" if it is a file of its own.
current() {
    local t
    if t=$(readlink "$LINK" 2>/dev/null); then
        t=${t##*/config_}
        echo "${t%.jsonc}"
    elif [[ -e $LINK ]]; then
        echo custom
    fi
}

# Every look: the known ones in order, then any other config_*.jsonc.
looks() {
    local n f
    for n in "${ORDER[@]}"; do [[ -f $DIR/config_$n.jsonc ]] && echo "$n"; done
    for f in "$DIR"/config_*.jsonc; do
        n=${f##*/config_}; n=${n%.jsonc}
        [[ -f $f && -z ${DESC[$n]:-} ]] && echo "$n"
    done
}

# Link NAME, drawing the dots picture first when it shows it.
link() {   # NAME
    grep -qF "assets/dots.txt" "$DIR/config_$1.jsonc" && python3 "${BASH_SOURCE[0]%/*}/braille-art.py" --look >/dev/null 2>&1
    ln -sf "$DIR/config_$1.jsonc" "$LINK"
}

apply() {   # NAME
    [[ $1 =~ ^[A-Za-z0-9_-]+$ && -f $DIR/config_$1.jsonc ]] || { notify "No look called $1" critical; return 1; }
    link "$1"
    remember "$1"
}

# Keep NAME as the look of the desktop style in use now.
remember() {   # NAME
    local style
    style=$(tr -d '[:space:]' < "${XDG_STATE_HOME:-$HOME/.local/state}/auch/style" 2>/dev/null)
    [[ $style =~ ^[A-Za-z0-9_-]+$ ]] || return 0
    mkdir -p "${STYLE_LOOKS%/*}"
    { grep -v "^$style=" "$STYLE_LOOKS" 2>/dev/null; echo "$style=$1"; } > "$STYLE_LOOKS.new" && mv "$STYLE_LOOKS.new" "$STYLE_LOOKS"
}

# The system facts and the current look as plain text, one JSON object
# (fastfetch asked only for the modules named, so it's quick).
page_json() {
    local cur name desc names=() looks_json="[]" facts preview
    cur=$(current)
    mapfile -t names < <(looks)
    for name in "${names[@]}"; do
        desc=${DESC[$name]:-config_$name.jsonc}
        looks_json=$(jq -c --arg n "$name" --arg d "$desc" '. + [{name: $n, desc: $d}]' <<< "$looks_json")
    done
    facts=$(fastfetch --format json -s OS:Host:Kernel:Uptime:Packages:Shell:WM:CPU:GPU:Memory:Disk 2>/dev/null)
    [[ -n $facts ]] || facts="[]"
    # the current look as text, no picture or colours
    preview=$(timeout 5 fastfetch --logo none --pipe 2>/dev/null | head -n 24)
    jq -cn --arg cur "${cur:-none}" --argjson looks "$looks_json" --argjson f "$facts" --arg preview "$preview" \
        --arg shell "$(basename -- "${SHELL:-}") $("${SHELL:-true}" --version 2>/dev/null | head -n1 | grep -oE '[0-9]+(\.[0-9]+)+' | head -n1)" \
        --arg style "$(tr -d '[:space:]' < "$HOME/.config/zsh/zsh_theme_mode" 2>/dev/null)" '
        def r(t): ([$f[] | select(.type == t) | .result] | first) // null;
        {current: $cur, style: $style, looks: $looks, preview: ($preview | split("\n")),
         os: (r("OS").prettyName // ""), host: (r("Host").name // ""),
         kernel: (r("Kernel").release // ""), arch: (r("Kernel").architecture // ""),
         uptime: ((r("Uptime").uptime // 0) / 1000 | floor),
         packages: {pacman: (r("Packages").pacman // 0), flatpak: ((r("Packages").flatpakUser // 0) + (r("Packages").flatpakSystem // 0)),
                    all: (r("Packages").all // 0)},
         shell: ($shell | gsub("^ +| +$"; "")),
         wm: ((r("WM").prettyName // "") + " " + (r("WM").version // "")),
         cpu: (r("CPU").cpu // ""), cores: (r("CPU").cores.logical // 0),
         gpu: (r("GPU") | if type == "array" and length > 0 then .[0].name else "" end),
         memTotal: (r("Memory").total // 0), memUsed: (r("Memory").used // 0),
         diskTotal: (r("Disk") | if type == "array" and length > 0 then .[0].bytes.total else 0 end),
         diskFree: (r("Disk") | if type == "array" and length > 0 then .[0].bytes.free else 0 end)}'
}

case ${1:-} in
    --json)
        page_json
        exit 0 ;;
    --list)
        looks
        exit 0 ;;
    own|--own)
        desk=$(tr -d '[:space:]' < "${XDG_STATE_HOME:-$HOME/.local/state}/auch/style" 2>/dev/null)
        mine=$(lua "${BASH_SOURCE[0]%/*}/zsh-theme.lua" --look-for "$desk" 2>/dev/null)
        if [[ $1 == own ]]; then
            [[ $desk =~ ^[A-Za-z0-9_-]+$ ]] && { grep -v "^$desk=" "$STYLE_LOOKS" 2>/dev/null > "$STYLE_LOOKS.new"; mv -f "$STYLE_LOOKS.new" "$STYLE_LOOKS"; }
            if [[ -n $mine && -f $DIR/config_$mine.jsonc ]]; then
                link "$mine"
                jq -cn --arg l "$mine" '{ok: true, look: $l}'
            else
                jq -cn '{ok: false}'
            fi
        else
            jq -cn --arg d "$desk" --arg l "$mine" '{desktop: $d, own: $l}'
        fi
        exit 0 ;;
    set)
        if apply "${2:-}"; then
            jq -cn --arg l "$2" '{ok: true, look: $l}'
        else
            jq -cn --arg l "${2:-}" '{ok: false, look: $l}'
        fi
        exit 0 ;;
    show)
        setsid -f kitty --class sysmon-float --title "fastfetch · $(current)" >/dev/null 2>&1
        jq -cn '{ok: true}'
        exit 0 ;;
    --status)
        cur=$(current)
        jq -cn --arg cur "${cur:-none}" --arg icon $'\U000F08C7' \
            '{text: ($icon + " " + $cur), class: "some", tooltip: "Fastfetch look", summary: ("Look: " + $cur)}'
        exit 0 ;;
    "") ;;
    *)  apply "$1"; exit ;;
esac

mapfile -t NAMES < <(looks)
(( ${#NAMES[@]} )) || { notify "No looks in $DIR" critical; exit 1; }
now=$(current)
rows=() sel=0
for i in "${!NAMES[@]}"; do
    n=${NAMES[i]}
    [[ $n == "$now" ]] && sel=$i
    rows+=("$n$([[ $n == "$now" ]] && echo "  · now"): ${DESC[$n]:-config_$n.jsonc}")
done

i=$(printf '%s\n' "${rows[@]}" | rofi -dmenu -i -no-custom -format i -selected-row "$sel" \
        -p "Fastfetch" -mesg "The look fastfetch shows: a pick opens it in a window") || exit 0
[[ $i =~ ^[0-9]+$ ]] || exit 0
name=${NAMES[i]}
apply "$name" || exit 1
# Shown in a floating kitty (sysmon-float): zsh runs fastfetch as it starts,
# so this is a new terminal as it looks (`--hold fastfetch` ran it twice).
setsid -f kitty --class sysmon-float --title "fastfetch · $name" >/dev/null 2>&1
