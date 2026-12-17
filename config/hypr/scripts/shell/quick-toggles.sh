#!/usr/bin/env bash
# quick-toggles.sh: the control centre's buttons (cards/Controls.qml).
#
#   quick-toggles.sh                   every toggle's state, as one JSON object
#                                      (plus caffeineUntil, nightTemp, nightGamma)
#   quick-toggles.sh <toggle>          flip it
#   quick-toggles.sh <toggle> on|off   set it
#   quick-toggles.sh <toggle> status   print true / false
#   quick-toggles.sh caffeine MINUTES  stay awake that long, then let go
#   quick-toggles.sh <action>          run it (the panel has closed itself first)
#
#   toggles: wifi bluetooth airplane nightlight caffeine record dark flashbang
#            greyscale invert paper offline
#   actions: screenshot picker
#
# Every state is read back from the system, never remembered, so a change made
# elsewhere shows the next time the panel opens. Volume, the mic and the power
# profile aren't here: the shell has them itself.

# no -e: bound to buttons (see menu-shim.sh)
set -uo pipefail

SCRIPTS="${BASH_SOURCE[0]%/*}/.."
CAFFEINE_UNIT=auch-caffeine.service
# When a timed caffeine ends (seconds since 1970); 0 = until turned off. In the
# runtime dir, so it goes with the lock at logout.
CAFFEINE_UNTIL="${XDG_RUNTIME_DIR:-/tmp}/auch-caffeine-until"
TOGGLES=(wifi bluetooth airplane nightlight caffeine record dark flashbang greyscale invert paper offline)
# Offline mode: while this file exists the shell and its scripts send nothing
# out (weather, update checks, lyrics, Shazam, Google Lens, the public IP, the
# Anime tab); what they had stays. The network itself stays up.
OFFLINE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline"
# Anti-flashbang (dims while most of the screen is bright), greyscale, invert
# and paper are screen shaders: one at a time, each replacing the others and
# shader-picker.sh's. The night light is hyprsunset, so it goes with any.
FLASHBANG_SHADER="$HOME/.config/hypr/shaders/anti-flashbang.frag"
GREYSCALE_SHADER="$HOME/.config/hypr/shaders/grayscale.frag"
INVERT_SHADER="$HOME/.config/hypr/shaders/invert.frag"
PAPER_SHADER="$HOME/.config/hypr/shaders/paper.frag"

# quickshell.service is a systemd user service, and anything it starts lives
# in its cgroup: restarting it would kill a recording or a lock screen started
# from the panel. A scope of its own outlives the restart; a transient
# *service* would not do, because systemd stops it (wf-recorder included) as
# soon as screenrecord.sh's main process exits.
launch() {
    if command -v systemd-run > /dev/null 2>&1; then
        systemd-run --user --scope --quiet -- "$@" > /dev/null 2>&1 &
    else
        setsid -f "$@" > /dev/null 2>&1
    fi
}

# ── State ─────────────────────────────────────────────────────
# NetworkManager and bluetoothd notice an rfkill block a beat late, so the
# block itself is checked first.
soft_blocked() { rfkill -n -o SOFT list "$1" 2> /dev/null | grep -qx blocked; }

is_wifi()       { ! soft_blocked wlan && [[ $(nmcli radio wifi 2> /dev/null) == enabled ]]; }
is_bluetooth()  { ! soft_blocked bluetooth && timeout 2 bluetoothctl show 2> /dev/null | grep -q 'Powered: yes'; }
is_nightlight() { "$SCRIPTS/system/nightlight.sh" is-on; }
is_caffeine()   { systemctl --user is-active --quiet "$CAFFEINE_UNIT"; }
is_record()     { pgrep -x wf-recorder > /dev/null; }
# dark unless wall-menu.sh's mode file says light (read here, not by running it)
is_dark()       { local m=""; read -r m 2> /dev/null < "${XDG_STATE_HOME:-$HOME/.local/state}/auch/theme-mode"; [[ $m != light ]]; }
is_offline()    { [[ -e $OFFLINE ]]; }
screen_shader() { hyprctl getoption decoration:screen_shader -j 2> /dev/null | jq -r '.str // empty' 2> /dev/null; }
# the state asks four times: read once per run
shader_is()     { [[ -v shader_now ]] || shader_now=$(screen_shader); [[ $shader_now == "$1" ]]; }
is_flashbang()  { shader_is "$FLASHBANG_SHADER"; }
is_greyscale()  { shader_is "$GREYSCALE_SHADER"; }
is_invert()     { shader_is "$INVERT_SHADER"; }
is_paper()      { shader_is "$PAPER_SHADER"; }

# Airplane = every radio soft-blocked. No radios at all is not airplane mode.
is_airplane() {
    local soft
    soft="$(rfkill -n -o SOFT list 2> /dev/null)"
    [[ -n $soft ]] && ! grep -qx unblocked <<< "$soft"
}

# ── Actions ($1 = wanted state, true/false) ───────────────────
set_wifi() {
    if [[ $1 == true ]]; then
        rfkill unblock wlan   # airplane mode blocks below NetworkManager
        nmcli radio wifi on
    else
        nmcli radio wifi off
    fi
}

set_bluetooth() {
    if [[ $1 == true ]]; then
        rfkill unblock bluetooth
        # bluetoothd takes a moment to see the controller after the unblock,
        # and refuses power-on until it has.
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            timeout 2 bluetoothctl power on > /dev/null 2>&1 && return 0
            sleep 0.3
        done
        return 1
    else
        timeout 2 bluetoothctl power off > /dev/null 2>&1
    fi
}

# Leaving airplane mode brings Wi-Fi back but leaves Bluetooth off: it is off
# by default on this machine, and an unblock-all would quietly turn it on.
set_airplane() {
    if [[ $1 == true ]]; then
        rfkill block all
    else
        set_wifi true
    fi
}

set_nightlight() {
    if [[ $1 == true ]]; then "$SCRIPTS/system/nightlight.sh" on; else "$SCRIPTS/system/nightlight.sh" off; fi
}

# An idle lock held by a transient unit: hypridle honours systemd idle
# inhibitors, and the unit outlives a shell restart. With MINUTES the unit's
# sleep simply ends and the lock goes with it; a new length replaces the old.
set_caffeine() {   # true|false [MINUTES]
    systemctl --user stop "$CAFFEINE_UNIT" 2> /dev/null
    rm -f "$CAFFEINE_UNTIL"
    if [[ $1 == true ]]; then
        local length=infinity until=0
        if [[ ${2:-} =~ ^[0-9]+$ ]] && (( $2 > 0 )); then
            length=$(( $2 * 60 ))
            until=$(( $(date +%s) + length ))
        fi
        systemd-run --user --quiet --collect --unit="$CAFFEINE_UNIT" -- \
            systemd-inhibit --what=idle --who=Caffeine --why="Kept awake from the bar" \
            sleep "$length"
        echo "$until" > "$CAFFEINE_UNTIL"
    fi
    "$SCRIPTS/shell/auch-shell.sh" refresh caffeine > /dev/null 2>&1 || true
}

# screenrecord.sh is itself a toggle: with no arguments it opens its rofi menu,
# and while wf-recorder runs it stops the recording instead.
set_record() {
    local now=false
    is_record && now=true
    [[ $1 == "$now" ]] && return 0
    launch "$SCRIPTS/capture/screenrecord.sh"
}

set_dark() {
    "$SCRIPTS/wallpaper/wall-menu.sh" mode "$([[ $1 == true ]] && echo dark || echo light)"
}

# hyprctl eval, as shader-picker.sh does: `keyword` doesn't work with a Lua config.
# Turning one off only clears the screen shader while it is that one.
set_shader() {
    local path='[[EMPTY]]'
    if [[ $1 == true ]]; then
        path="$2"
    elif [[ $(screen_shader) != "$2" ]]; then
        return 0
    fi
    hyprctl eval "hl.config({ decoration = { screen_shader = \"$path\" } })" > /dev/null
}
set_flashbang() { set_shader "$1" "$FLASHBANG_SHADER"; }
set_greyscale() { set_shader "$1" "$GREYSCALE_SHADER"; }
set_invert()    { set_shader "$1" "$INVERT_SHADER"; }
set_paper()     { set_shader "$1" "$PAPER_SHADER"; }

set_offline() {
    if [[ $1 == true ]]; then mkdir -p "${OFFLINE%/*}" && : >"$OFFLINE"; else rm -f -- "$OFFLINE"; fi
}

state_json() {
    local t v until=0 temp gamma
    printf '{'
    for t in "${TOGGLES[@]}"; do
        "is_$t" && v=true || v=false
        printf '"%s":%s,' "$t" "$v"
    done
    is_caffeine && until=$(cat "$CAFFEINE_UNTIL" 2> /dev/null)
    temp=$(cat "$HOME/.cache/nightlight_temp" 2> /dev/null)
    gamma=$(cat "$HOME/.cache/nightlight_gamma" 2> /dev/null)
    printf '"caffeineUntil":%s,"nightTemp":%s,"nightGamma":%s}\n' \
        "${until:-0}" "${temp:-4000}" "${gamma:-80}"
}

# ── Dispatch ──────────────────────────────────────────────────
name="${1:-}"

case "$name" in
    "")
        state_json
        ;;
    wifi | bluetooth | airplane | nightlight | caffeine | record | dark | flashbang | greyscale | invert | paper | offline)
        case "${2:-}" in
            status) "is_$name" && echo true || echo false; exit 0 ;;
            on)     want=true ;;
            off)    want=false ;;
            "")     "is_$name" && want=false || want=true ;;
            [0-9]*) [[ $name == caffeine ]] || { echo "quick-toggles.sh: only caffeine takes minutes" >&2; exit 2; }
                    set_caffeine true "$2"; exit 0 ;;
            *)      echo "quick-toggles.sh: $name takes on, off or status" >&2; exit 2 ;;
        esac
        "set_$name" "$want"
        ;;
    screenshot)
        sleep 0.3   # let the panel's close animation finish, or it's in the shot
        launch "$SCRIPTS/capture/screenshot.sh" s
        ;;
    picker)
        # the shell's colour picker, as Super+Shift+C (hyprpicker without the shell)
        sleep 0.3
        "$SCRIPTS/shell/auch-shell.sh" card colorpicker || launch hyprpicker -a -f hex
        ;;
    *)
        sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2
        exit 2
        ;;
esac
