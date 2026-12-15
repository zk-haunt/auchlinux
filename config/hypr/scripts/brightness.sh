#!/usr/bin/env bash
# brightness.sh: the screen's brightness, for the keys, the idle dim and the
# shells' sliders. The laptop panel through brightnessctl; external monitors
# over DDC/CI (ddcutil) too, found once and cached so polling stays cheap.
#
#   brightness.sh up | down       a step (BRIGHTNESS_STEP, 5 %), with the OSD
#   brightness.sh min | max       2 % / 100 %, with the OSD
#   brightness.sh dim             the idle dim: 30 % of now, saved (no OSD;
#                                 hypridle's brightnessctl -r brings it back)
#   brightness.sh get             the level now, 0-100
#   brightness.sh set PERCENT     0-100, no OSD (the sliders)
#   brightness.sh backend         brightnessctl, ddcutil or none
#
# BRIGHTNESS_BACKEND=brightnessctl|ddcutil forces one (as eclipse's helper did).

set -uo pipefail

step="${BRIGHTNESS_STEP:-5}"
notify_id="${BRIGHTNESS_NOTIFY_ID:-91192}"
forced="${BRIGHTNESS_BACKEND:-${ECLIPSE_BRIGHTNESS_BACKEND:-}}"

cache="${XDG_RUNTIME_DIR:-/tmp/auch-$(id -u)}/auch"
buses_file="$cache/brightness-ddc"      # "TIMESTAMP BUS..." (empty list: none)
value_file="$cache/brightness-value"    # "TIMESTAMP PERCENT", the last DDC level
BUSES_TTL=300                           # monitors found: re-checked every 5 min
NONE_TTL=30                             # none found: re-checked every 30 s
VALUE_TTL=2
mkdir -p "$cache" 2>/dev/null || true

have() { command -v "$1" >/dev/null 2>&1; }

# ── the laptop panel ─────────────────────────────────────────
panel() { have brightnessctl && brightnessctl -m >/dev/null 2>&1; }
panel_get() {
    local p
    p=$(brightnessctl -m 2>/dev/null | awk -F, 'NR == 1 { gsub(/%/, "", $4); print $4 }')
    [[ $p =~ ^[0-9]+$ ]] && echo "$p"
}

# ── external monitors (DDC/CI) ───────────────────────────────
ddc_get_bus() {   # BUS -> percent
    local out cur max
    out=$(ddcutil --bus "$1" --brief getvcp 10 2>/dev/null) || return 1
    set -- $out   # "VCP 10 C <current> <maximum>"
    [[ ${1:-} == VCP && ${2:-} == 10 && ${4:-} =~ ^[0-9]+$ ]] || return 1
    cur=$4 max=${5:-100}
    [[ $max =~ ^[0-9]+$ ]] && ((max > 0 && max != 100)) && cur=$(((cur * 100 + max / 2) / max))
    echo "$cur"
}

# the monitors that answer for brightness, from the cache while it's fresh
ddc_buses() {
    have ddcutil || return 1
    local now ts list
    now=$(date +%s)
    if read -r ts list <"$buses_file" 2>/dev/null && [[ $ts =~ ^[0-9]+$ ]]; then
        if [[ -n $list ]] && ((now - ts < BUSES_TTL)); then echo "$list"; return 0; fi
        if [[ -z $list ]] && ((now - ts < NONE_TTL)); then return 1; fi
    fi
    list=""
    for b in $(ddcutil detect --brief 2>/dev/null | sed -n 's|.*/dev/i2c-\([0-9]*\).*|\1|p' | sort -un); do
        ddc_get_bus "$b" >/dev/null && list="$list $b"
    done
    list=${list# }
    printf '%s %s\n' "$now" "$list" >"$buses_file.tmp" && mv -f "$buses_file.tmp" "$buses_file"
    [[ -n $list ]] && echo "$list"
}

ddc_get() {
    local ts v buses
    if read -r ts v <"$value_file" 2>/dev/null && [[ $ts =~ ^[0-9]+$ && $v =~ ^[0-9]+$ ]] &&
        (($(date +%s) - ts <= VALUE_TTL)); then
        echo "$v"; return 0
    fi
    buses=$(ddc_buses) || return 1
    v=$(ddc_get_bus "${buses%% *}") || { rm -f "$buses_file"; return 1; }
    printf '%s %s\n' "$(date +%s)" "$v" >"$value_file"
    echo "$v"
}

ddc_set() {   # PERCENT: every monitor; fine when at least one takes it
    local buses ok=0 b
    buses=$(ddc_buses) || return 1
    for b in $buses; do ddcutil --bus "$b" setvcp 10 "$1" >/dev/null 2>&1 && ok=1; done
    ((ok)) || { rm -f "$buses_file"; return 1; }
    printf '%s %s\n' "$(date +%s)" "$1" >"$value_file"
}

# ── which to use ─────────────────────────────────────────────
use_panel() { [[ $forced != ddcutil ]] && panel; }
use_ddc() { [[ $forced != brightnessctl ]] && ddc_buses >/dev/null; }

get() {
    if use_panel; then panel_get; elif use_ddc; then ddc_get; else return 1; fi
}

set_to() {   # PERCENT, on the panel and every monitor
    local done=1
    use_panel && brightnessctl -q -n2 set "$1%" && done=0   # -n2: 0 % keeps the backlight just on
    use_ddc && ddc_set "$1" && done=0
    return $done
}

step_by() {   # +N or -N
    local now
    now=$(get) || return 1
    now=$((now $1))
    ((now < 0)) && now=0
    ((now > 100)) && now=100
    set_to "$now"
}

osd() {
    have notify-send || return 0
    local level
    level=$(get) || return 0
    notify-send -a "Brightness" -r "$notify_id" -u low -t 900 -e \
        -h "int:value:$level" \
        -h "string:x-canonical-private-synchronous:brightness" \
        "󰃠  Brightness" "$level%"
}

# one at a time: a DDC detection takes seconds and must not overlap a change
if have flock && { exec 9>"$cache/brightness.lock"; } 2>/dev/null; then flock 9; fi

case "${1:-get}" in
    up)      step_by "+$step"; osd ;;
    down)    step_by "-$step"; osd ;;
    min)     set_to 2; osd ;;
    max)     set_to 100; osd ;;
    dim)     use_panel && brightnessctl -q -s -n2 set "$(($(brightnessctl get) * 3 / 10))" ;;
    get)     get ;;
    set)     [[ ${2:-} =~ ^[0-9]+$ ]] || { echo "brightness.sh: set needs a number" >&2; exit 2; }
             v=$2; ((v > 100)) && v=100; set_to "$v" ;;
    backend) if use_panel; then echo brightnessctl; elif use_ddc; then echo ddcutil; else echo none; fi ;;
    *)       echo "usage: ${0##*/} up|down|min|max|dim|get|set PERCENT|backend" >&2; exit 2 ;;
esac
