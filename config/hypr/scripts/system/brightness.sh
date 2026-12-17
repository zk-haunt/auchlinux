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
# BRIGHTNESS_BACKEND=brightnessctl|ddcutil forces one.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

step="${BRIGHTNESS_STEP:-5}"
notify_id="${BRIGHTNESS_NOTIFY_ID:-91192}"
forced="${BRIGHTNESS_BACKEND:-${ECLIPSE_BRIGHTNESS_BACKEND:-}}"

cache="${XDG_RUNTIME_DIR:-/tmp/auch-$(id -u)}/auch"
buses_file="$cache/brightness-ddc"      # "TIME OUTPUTS BUS:MAX..." (no BUS: none answered)
value_file="$cache/brightness-value"    # "TIME PERCENT", the last DDC level
BUSES_TTL=300                           # monitors found: checked again every 5 min
NONE_TTL=30                             # none answered: again after 30 s
VALUE_TTL=2
[[ -d $cache ]] || mkdir -p "$cache" 2>/dev/null

have() { command -v "$1" >/dev/null 2>&1; }

# ── the laptop panel ─────────────────────────────────────────
# brightnessctl -m prints "amdgpu_bl1,backlight,1234,11%,65535": the level
panel_level() {
    local IFS=, dev class cur pct max
    read -r dev class cur pct max <<<"$1"
    pct=${pct%\%}
    [[ $pct =~ ^[0-9]+$ ]] && level=$pct
}

panel_get() {
    [[ $forced != ddcutil ]] && have brightnessctl || return 1
    local out
    out=$(brightnessctl -c backlight -m 2>/dev/null) && panel_level "$out"
}

panel_set() {   # 40%, 5%+ or 5%-, and the level after
    [[ $forced != ddcutil ]] && have brightnessctl || return 1
    local out
    # -n2: 0 % keeps the backlight just on
    out=$(brightnessctl -c backlight -m -n2 set "$1" 2>/dev/null) && panel_level "$out"
}

# ── external monitors (DDC/CI) ───────────────────────────────
# what's plugged in besides the panel (eDP, LVDS and DSI have no DDC), as
# "card1-HDMI-A-1,...": read from sysfs, no process
externals() {
    local f s n
    ext=""
    for f in /sys/class/drm/card*-*/status; do
        n=${f%/status}; n=${n##*/}
        [[ $n == *-eDP-* || $n == *-LVDS-* || $n == *-DSI-* ]] && continue
        read -r s <"$f" 2>/dev/null && [[ $s == connected ]] && ext+="${ext:+,}$n"
    done
}

# DDC in play at all: ddcutil there, and a monitor plugged in (or it forced)
ddc_possible() {
    [[ $forced != brightnessctl ]] && have ddcutil || return 1
    [[ -v ext ]] || externals
    [[ -n $ext || $forced == ddcutil ]]
}

ddc_read() {   # BUS: its level (pct, a percent) and its maximum (max)
    local out
    out=$(timeout 5 ddcutil --bus "$1" --brief getvcp 10 2>/dev/null) || return 1
    set -- $out   # "VCP 10 C <current> <maximum>"
    [[ ${1:-} == VCP && ${2:-} == 10 && ${4:-} =~ ^[0-9]+$ ]] || return 1
    max=${5:-100}
    [[ $max =~ ^[0-9]+$ ]] && ((max > 0)) || max=100
    pct=$(( (10#$4 * 100 + max / 2) / max ))
}

# the monitors that answer, as "BUS:MAX ...", from the cache while it's fresh
# and the same outputs are plugged in
ddc_buses() {
    buses=""
    ddc_possible || return 1
    local ts seen list b pct max
    if read -r ts seen list 2>/dev/null <"$buses_file" && [[ $ts =~ ^[0-9]+$ && $seen == "${ext:--}" ]] &&
        ((EPOCHSECONDS - ts < (${#list} ? BUSES_TTL : NONE_TTL))); then
        buses=$list
        [[ -n $buses ]]; return
    fi
    local found
    # 20 s: a slow bus still fits; a hung one counts as none for a while
    found=$(timeout 20 ddcutil detect --brief 2>/dev/null)
    list=""
    for b in $(sed -n 's|.*/dev/i2c-\([0-9]*\).*|\1|p' <<<"$found" | sort -un); do
        ddc_read "$b" && list+="${list:+ }$b:$max"
    done
    printf '%s %s %s\n' "$EPOCHSECONDS" "${ext:--}" "$list" >"$buses_file.tmp" && mv -f "$buses_file.tmp" "$buses_file"
    buses=$list
    [[ -n $buses ]]
}

ddc_get() {   # the first monitor's level
    local ts v pct max
    if read -r ts v 2>/dev/null <"$value_file" && [[ $ts =~ ^[0-9]+$ && $v =~ ^[0-9]+$ ]] &&
        ((EPOCHSECONDS - ts <= VALUE_TTL)); then
        level=$v; return 0
    fi
    ddc_buses || return 1
    ddc_read "${buses%%:*}" || { rm -f "$buses_file"; return 1; }
    level=$pct
    printf '%s %s\n' "$EPOCHSECONDS" "$level" >"$value_file"
}

ddc_set() {   # PERCENT: every monitor, on its own scale; fine when one takes it
    local ok=0 b
    ddc_buses || return 1
    for b in $buses; do
        timeout 5 ddcutil --bus "${b%%:*}" setvcp 10 $(( ($1 * ${b##*:} + 50) / 100 )) >/dev/null 2>&1 && ok=1
    done
    ((ok)) || { rm -f "$buses_file"; return 1; }
    printf '%s %s\n' "$EPOCHSECONDS" "$1" >"$value_file"
}

# ── both ─────────────────────────────────────────────────────
get() { panel_get || ddc_get; }

set_to() {   # PERCENT, on the panel and every monitor
    local rc=1
    panel_set "$1%" && rc=0
    ddc_set "$1" && { rc=0; [[ -n ${level:-} ]] || level=$1; }
    return $rc
}

step_by() {   # +N or -N: the panel moves itself, the monitors follow it
    if panel_set "${1:1}%${1:0:1}"; then
        ddc_set "$level"
        return 0
    fi
    ddc_get || return 1
    local now=$((level $1))
    ((now < 0)) && now=0
    ((now > 100)) && now=100
    ddc_set "$now" && level=$now
}

osd() {
    have notify-send && [[ -n ${level:-} ]] || return 0
    notify-send -a "Brightness" -r "$notify_id" -u low -t 900 -e \
        -h "int:value:$level" \
        -h "string:x-canonical-private-synchronous:brightness" \
        "󰃠  Brightness" "$level%"
}

# one at a time while DDC is in play: a detection takes seconds and must not
# overlap a change. A held key's press that can't get in within a second is
# dropped, so it doesn't queue up.
if ddc_possible && have flock && { exec 9>"$cache/brightness.lock"; } 2>/dev/null; then
    case ${1:-get} in
        up|down) flock -w 1 9 || exit 0 ;;   # the keys that repeat
        *)       flock 9 ;;
    esac
fi

case "${1:-get}" in
    up)      step_by "+$step" && osd ;;
    down)    step_by "-$step" && osd ;;
    min)     set_to 2 && osd ;;
    max)     set_to 100 && osd ;;
    dim)     [[ $forced != ddcutil ]] && raw=$(brightnessctl -c backlight get 2>/dev/null) && [[ $raw =~ ^[0-9]+$ ]] &&
                 brightnessctl -c backlight -q -s -n2 set $((raw * 3 / 10)) ;;
    get)     get && echo "$level" ;;
    set)     [[ ${2:-} =~ ^[0-9]{1,3}$ ]] || { echo "brightness.sh: set needs a number, 0-100" >&2; exit 2; }
             v=$((10#$2)); ((v > 100)) && v=100; set_to "$v" ;;
    backend) if panel_get; then echo brightnessctl; elif ddc_buses; then echo ddcutil; else echo none; fi ;;
    *)       echo "usage: ${0##*/} up|down|min|max|dim|get|set PERCENT|backend" >&2; exit 2 ;;
esac
