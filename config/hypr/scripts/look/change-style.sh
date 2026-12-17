#!/usr/bin/env bash
# change-style.sh: the desktop style (Ctrl+Alt+W): the shell's look and
# Hyprland's together, live. The workflow preset and game mode stay on top.
#
#   change-style.sh            the menu
#   change-style.sh NAME       straight to NAME (onmeds, cypher, eclipse...)
#   change-style.sh next       the next one
#
# Hyprland takes the style first, then ~/.local/state/auch/style is written
# (the shell watches it). Switching to or from eclipse restarts the shell, so
# that switch runs in its own unit (started from the shell, it'd be killed).

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/style"

notify() {   # TEXT [URGENCY]
    notify-send -a "Desktop style" -u "${2:-normal}" "Desktop style" "$1" 2>/dev/null || true
}

declare -A LABEL=(
    [onmeds]=$'\U000F0402  onmeds: custom unified desktop style'
    [spyms]=$'\U000F05AF  Spyms: Windows 11\'s taskbar at the bottom, Start, Action Centre'
    [aluminium]=$'\U000F0322  Aluminium: Googlebook\'s status bar on top, the taskbar below'
    [tahoe]=$'\U000F0633  Tahoe: macOS 26\'s menu bar on top, a glass dock below'
    [pacman]=$'\U000F0765  Pacman: black and white, dot-matrix type, a floating dock'
    [cypher]=$'\U000F061A  Cypher: a code breaker\'s HUD over the wallpaper, game bars, the deck'
    [eclipse]=$'\U000F0D72  Eclipse: a curved frame or floating islands'
)

# the styles the shell says are ready (an error comes back on stdout, exit 0,
# so the reply must be lower-case names only)
reply=$(timeout 3 qs -c auch ipc call style list 2>/dev/null)
if ! [[ $reply =~ ^[a-z]+( [a-z]+)*$ ]]; then
    notify "The shell isn't answering, so there's nothing to switch." critical
    exit 1
fi
read -ra READY <<<"$reply"

# eclipse only once its shell is deployed
ECLIPSE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/eclipse"
if [[ ! -f $ECLIPSE_DIR/shell.qml ]]; then
    for i in "${!READY[@]}"; do [[ ${READY[i]} == eclipse ]] && unset 'READY[i]'; done
    READY=("${READY[@]}")
fi

current=$(cat "$STATE" 2>/dev/null)
current=${current:-material}
printf '%s\n' "${READY[@]}" | grep -qxF -- "$current" || current=material

# style_motion STYLE: the style's own animation preset while it's on (tahoe,
# eclipse, spyms); yours comes back for a style without one
declare -A MOTION=([tahoe]=tahoe [eclipse]=eclipse [spyms]=spyms)
style_motion() {
    local keep="${STATE%/*}/animation-before-style" old="${STATE%/*}/animation-before-tahoe"
    local anim="${XDG_STATE_HOME:-$HOME/.local/state}/hypr/animation" now want
    local switch; switch="$(dirname -- "${BASH_SOURCE[0]}")/change-animation.sh"
    [[ -s $old && ! -e $keep ]] && mv -f -- "$old" "$keep"
    now=$(cat "$anim" 2>/dev/null)
    want=${MOTION[$1]:-}
    if [[ -n $want ]]; then
        # keep yours, not another style's
        printf '%s\n' "${MOTION[@]}" | grep -qxF -- "${now:-}" || printf '%s\n' "${now:-smoothsnap}" >"$keep"
        [[ $now == "$want" ]] || "$switch" "$want" >/dev/null 2>&1
    elif printf '%s\n' "${MOTION[@]}" | grep -qxF -- "${now:-}" && [[ -s $keep ]]; then
        "$switch" "$(cat "$keep")" >/dev/null 2>&1
        rm -f -- "$keep"
    fi
}

# in_own_unit NAME: run this switch again as a transient unit (see the top)
in_own_unit() {
    [[ -n ${AUCH_STYLE_SWITCH:-} ]] && return 1
    command -v systemd-run >/dev/null || return 1
    local -a env=(--setenv=AUCH_STYLE_SWITCH=1)
    local v
    for v in HOME PATH XDG_RUNTIME_DIR XDG_STATE_HOME XDG_CONFIG_HOME WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS; do
        [[ -n ${!v:-} ]] && env+=("--setenv=$v=${!v}")
    done
    systemd-run --user --quiet --collect --property=KillMode=process --unit="auch-style-switch-$$" "${env[@]}" -- "$(realpath -- "$0")" "$1"
}

# locked_now: a lock screen is up, so no shell restarts
locked_now() {
    [[ $(timeout 2 qs -c auch ipc call lock status 2>/dev/null) == locked ]] ||
        [[ $(timeout 2 qs -p "$ECLIPSE_DIR" ipc call lockScreen status 2>/dev/null) == locked ]]
}

apply() {   # NAME
    local name=$1 out rc tmp reload=false
    # the name goes into Lua below: one lower-case word the shell listed
    if ! [[ $name =~ ^[a-z]+$ ]] || ! printf '%s\n' "${READY[@]}" | grep -qxF -- "$name"; then
        notify "Not a style that's ready: $name" critical
        return 1
    fi
    local was=$current swap=false
    [[ $name != "$was" && ($name == eclipse || $was == eclipse) ]] && swap=true
    if $swap; then
        if locked_now; then
            notify "Not while the screen is locked." critical
            return 1
        fi
        in_own_unit "$name" && return 0
    fi
    # hyprctl eval says "ok", or "error: ..." for an error() in apply_style
    out=$(hyprctl eval "package.loaded['hyprland/workflows'] = nil; require('hyprland/workflows').apply_style('$name')" 2>&1)
    rc=$?
    if [[ $out == *"Couldn't connect"* ]]; then
        # no control socket: save the style and let a config reload apply it
        reload=true
    elif (( rc != 0 )) || [[ $out == *rror* ]]; then
        notify "Couldn't apply $name: ${out:-hyprctl eval failed}" critical
        return 1
    fi
    # leaving eclipse: its shell goes first
    [[ $swap == true && $name != eclipse ]] && systemctl --user stop eclipse.service 2>/dev/null
    # written whole (the shell watches it)
    mkdir -p "${STATE%/*}"
    tmp=$(mktemp "$STATE.XXXXXX") || return 1
    printf '%s\n' "$name" >"$tmp" && mv -f -- "$tmp" "$STATE"
    $reload && touch -- "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"
    # the lock look follows the style again
    tmp=$(mktemp "${STATE%/*}/lock-style.XXXXXX") &&
        printf 'auto\n' >"$tmp" && mv -f -- "$tmp" "${STATE%/*}/lock-style"
    # the apps' look follows (app-style.sh)
    "$(dirname -- "${BASH_SOURCE[0]}")/app-style.sh" "$name" >/dev/null 2>&1 &
    # title bars for tahoe only
    "$(dirname -- "${BASH_SOURCE[0]}")/hyprbars.sh" sync "$name" >/dev/null 2>&1 &
    # windows minimised into tahoe's dock come back: no other style has a dock
    if [[ $name != tahoe ]]; then
        local ws addr
        ws=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty')
        if [[ $ws =~ ^[0-9]+$ ]]; then
            hyprctl clients -j 2>/dev/null | jq -r '.[] | select(.workspace.name == "special:minimized") | .address' |
                while read -r addr; do
                    [[ $addr =~ ^0x[0-9a-f]+$ ]] &&
                        hyprctl dispatch "hl.dsp.window.move({ window = \"address:$addr\", workspace = $ws, follow = false })" >/dev/null
                done
        fi
    fi
    style_motion "$name"
    # the terminal prompt and fastfetch look that go with it
    lua "$(dirname -- "${BASH_SOURCE[0]}")/zsh-theme.lua" --for-style "$name" >/dev/null 2>&1 &
    # to or from eclipse: this shell restarts, then eclipse's starts
    if $swap; then
        systemctl --user reset-failed quickshell.service 2>/dev/null
        systemctl --user restart quickshell.service
        if [[ $name == eclipse ]]; then
            systemctl --user reset-failed eclipse.service 2>/dev/null
            systemctl --user start eclipse.service ||
                notify "Eclipse's shell didn't start: journalctl --user -u eclipse" critical
        fi
    fi
}

case ${1:-} in
    "") ;;
    next)
        for i in "${!READY[@]}"; do
            if [[ ${READY[i]} == "$current" ]]; then
                apply "${READY[(i + 1) % ${#READY[@]}]}"
                exit
            fi
        done
        apply "${READY[0]}"
        exit
        ;;
    *)
        apply "$1"
        exit
        ;;
esac

# with a picture of every style (style-preview.sh), the menu is a grid
SHOTS="${XDG_CACHE_HOME:-$HOME/.cache}/auch/style-check"
declare -A NAME=([onmeds]=onmeds [spyms]=Spyms [aluminium]=Aluminium [tahoe]=Tahoe [pacman]=Pacman [cypher]=Cypher [eclipse]=Eclipse)
pictures=true
for s in "${READY[@]}"; do [[ -f $SHOTS/$s-bars.png ]] || pictures=false; done

# the style that's on gets a red dot; each row is its plain label plus the
# markup shown (printf writes the \0)
esc() { local t=${1//&/"&amp;"}; t=${t//</"&lt;"}; printf '%s' "${t//>/"&gt;"}"; }
DOT='  <span foreground="#f23f43">●</span>'
plain=() shown=()
for s in "${READY[@]}"; do
    dot=$([[ $s == "$current" ]] && printf '%s' "$DOT")
    plain+=("${LABEL[$s]:-$s}")
    if $pictures; then
        shown+=("$(esc "${NAME[$s]:-$s}")$dot"$'\x1f'"icon"$'\x1f'"$SHOTS/$s-bars.png")
    else
        shown+=("$(esc "${LABEL[$s]:-$s}")$dot")
    fi
done
mesg="Now: ${NAME[$current]:-$current}"
(( ${#READY[@]} < ${#LABEL[@]} )) && mesg+=" · the other styles are still being built"

i=$(for j in "${!plain[@]}"; do printf '%s\0display\x1f%s\n' "${plain[j]}" "${shown[j]}"; done |
    rofi -dmenu -i -no-custom -show-icons -format i -p "Desktop style" -mesg "$mesg") || exit 0
[[ $i =~ ^[0-9]+$ ]] && (( i < ${#READY[@]} )) || exit 0
[[ ${READY[i]} == "$current" ]] && exit 0
apply "${READY[i]}"
