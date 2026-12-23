#!/usr/bin/env bash
# Idle times for Settings → Idle: dim, lock, screen off, suspend.
#   idle.sh get                        one JSON line
#   idle.sh set KEY SECONDS [battery]  KEY: dim lock screen suspend; 0 never
#   idle.sh unset KEY|all battery
#   idle.sh power                      after a charger change
#   idle.sh lockplaying on|off         lock even while something plays
#   idle.sh reset | generate
# hypridle.conf is the template (blocks tagged `# auch:KEY`); your times
# (~/.local/state/auch/idle) go into a copy that a drop-in makes hypridle run.

# no -e: a failed restart must still answer
set -uo pipefail
TEMPLATE="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hypridle.conf"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
TIMES="$STATE_DIR/idle"
OUT="$STATE_DIR/hypridle.conf"
DROPIN_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/hypridle.service.d"
DROPIN="$DROPIN_DIR/auch-idle.conf"
KEYS=(dim lock screen suspend)

# the template's time for a tag (suspend: 0)
default() {
    [[ $1 == suspend ]] && { echo 0; return; }
    awk -v tag="auch:$1" '
        /^[[:space:]]*listener[[:space:]]*\{/ { inb = index($0, tag) > 0; next }
        inb && /^[[:space:]]*timeout[[:space:]]*=/ { sub(/.*=[[:space:]]*/, ""); sub(/[^0-9].*/, ""); print; exit }
    ' "$TEMPLATE"
}

# 1 on battery
on_battery() {
    local s ac="" bat=""
    for s in /sys/class/power_supply/*; do
        case $(cat "$s/type" 2>/dev/null) in
            Mains) [[ $(cat "$s/online" 2>/dev/null) == 1 ]] && ac=1 ;;
            Battery) bat=1 ;;
        esac
    done
    [[ -n $bat && -z $ac ]] && echo 1 || echo 0
}

value() {   # KEY: the saved time (the battery's while on it, if set), else the template's
    local v=""
    (( $(on_battery) )) && v=$(sed -n "s/^bat\.$1=\([0-9]\+\)$/\1/p" "$TIMES" 2>/dev/null | tail -n1)
    [[ -n $v ]] || v=$(sed -n "s/^$1=\([0-9]\+\)$/\1/p" "$TIMES" 2>/dev/null | tail -n1)
    [[ -n $v ]] && echo "$v" || default "$1"
}

# the charger's set, for `get`
plain() {
    local v
    v=$(sed -n "s/^$1=\([0-9]\+\)$/\1/p" "$TIMES" 2>/dev/null | tail -n1)
    [[ -n $v ]] && echo "$v" || default "$1"
}

# 1 to lock while something plays
lock_playing() {
    [[ $(sed -n 's/^lockplaying=\([01]\)$/\1/p' "$TIMES" 2>/dev/null | tail -n1) == 1 ]] && echo 1 || echo 0
}

get() {
    local bat="" k v
    for k in "${KEYS[@]}"; do
        v=$(sed -n "s/^bat\.$k=\([0-9]\+\)$/\1/p" "$TIMES" 2>/dev/null | tail -n1)
        [[ -n $v ]] && bat+="${bat:+,}\"$k\":$v"
    done
    printf '{"dim":%s,"lock":%s,"screen":%s,"suspend":%s,"lockPlaying":%s,"battery":{%s},"onBattery":%s}\n' \
        "$(plain dim)" "$(plain lock)" "$(plain screen)" "$(plain suspend)" \
        "$( (( $(lock_playing) )) && echo true || echo false)" "$bat" \
        "$( (( $(on_battery) )) && echo true || echo false)"
}

generate() {
    local tmp suspend
    [[ -f $TEMPLATE ]] || return 1
    mkdir -p "$STATE_DIR"
    tmp=$(mktemp "$STATE_DIR/.hypridle.XXXXXX") || return 1
    awk -v dim="$(value dim)" -v lock="$(value lock)" -v screen="$(value screen)" -v lockplaying="$(lock_playing)" '
        BEGIN { t["auch:dim"] = dim; t["auch:lock"] = lock; t["auch:screen"] = screen }
        # tagged blocks: new timeout, or commented out at 0
        /^[[:space:]]*listener[[:space:]]*\{/ && match($0, /auch:[a-z]+/) {
            tag = substr($0, RSTART, RLENGTH); n = 0; held = 1
        }
        held {
            line = $0
            if (line ~ /^[[:space:]]*timeout[[:space:]]*=/) sub(/=[[:space:]]*[0-9]+/, "= " t[tag], line)
            # lock without asking playerctl
            if (tag == "auch:lock" && lockplaying == 1 && line ~ /^[[:space:]]*on-timeout[[:space:]]*=.*loginctl lock-session/)
                line = "    on-timeout = loginctl lock-session   # Settings → Idle: locks even while something plays"
            buf[++n] = line
            if ($0 ~ /^[[:space:]]*\}/) {
                for (i = 1; i <= n; i++) print (t[tag] + 0 == 0 ? "# (off) " : "") buf[i]
                held = 0
            }
            next
        }
        { print }
    ' "$TEMPLATE" >"$tmp" || { rm -f "$tmp"; return 1; }
    suspend=$(value suspend)
    if (( suspend > 0 )); then
        cat >>"$tmp" <<EOF

# ── Suspend (set in Settings → Idle) ──────────────────────────
# Media inhibition: won't suspend if something is playing
listener {
    timeout = $suspend
    on-timeout = playerctl status 2>/dev/null | grep -q Playing || systemctl suspend
}
EOF
    fi
    mv -f "$tmp" "$OUT"
}

# the drop-in: run the copy, or the template if it's missing
install_dropin() {
    [[ -f $DROPIN ]] && return 1
    mkdir -p "$DROPIN_DIR"
    cat >"$DROPIN" <<'EOF'
# Written by ~/.config/hypr/scripts/system/idle.sh: the Settings app's idle times.
# hypridle runs a copy of hypridle.conf with those times; without the copy,
# the plain hypridle.conf, so the screen always still locks.
[Service]
ExecStartPre=-%h/.config/hypr/scripts/system/idle.sh generate
ExecStart=
ExecStart=/bin/sh -c 'c="$HOME/.local/state/auch/hypridle.conf"; [ -s "$c" ] && exec /usr/bin/hypridle -c "$c"; exec /usr/bin/hypridle'
EOF
    return 0
}

apply() {
    generate || echo "idle.sh: couldn't write $OUT" >&2
    install_dropin && systemctl --user daemon-reload
    systemctl --user restart hypridle.service
}

case ${1:-} in
    get) get ;;
    set)
        [[ " ${KEYS[*]} " == *" ${2:-} "* && ${3:-} =~ ^[0-9]+$ && ( -z ${4:-} || ${4:-} == battery ) ]] ||
            { echo "usage: idle.sh set dim|lock|screen|suspend SECONDS [battery]" >&2; exit 2; }
        # at least a minute
        v=$3; (( v > 0 && v < 60 )) && v=60
        key=$2; [[ ${4:-} == battery ]] && key="bat.$2"
        mkdir -p "$STATE_DIR"
        { grep -v "^${key//./\\.}=" "$TIMES" 2>/dev/null; echo "$key=$v"; } >"$TIMES.tmp" && mv -f "$TIMES.tmp" "$TIMES"
        apply
        get ;;
    unset)
        [[ ( " ${KEYS[*]} " == *" ${2:-} "* || ${2:-} == all ) && ${3:-} == battery ]] || { echo "usage: idle.sh unset KEY|all battery" >&2; exit 2; }
        mkdir -p "$STATE_DIR"
        if [[ $2 == all ]]; then pat='^bat\.'; else pat="^bat\.$2="; fi
        { grep -v "$pat" "$TIMES" 2>/dev/null; } >"$TIMES.tmp"; mv -f "$TIMES.tmp" "$TIMES"
        apply
        get ;;
    power)
        # nothing while the plain template runs; else only on a change
        [[ -f $DROPIN ]] || exit 0
        old=$(cat "$OUT" 2>/dev/null)
        generate || exit 0
        [[ $(cat "$OUT" 2>/dev/null) == "$old" ]] || systemctl --user restart hypridle.service
        exit 0 ;;
    lockplaying)
        [[ ${2:-} == on || ${2:-} == off ]] || { echo "usage: idle.sh lockplaying on|off" >&2; exit 2; }
        mkdir -p "$STATE_DIR"
        { grep -v '^lockplaying=' "$TIMES" 2>/dev/null; [[ $2 == on ]] && echo lockplaying=1 || echo lockplaying=0; } >"$TIMES.tmp" && mv -f "$TIMES.tmp" "$TIMES"
        apply
        get ;;
    reset)
        mkdir -p "$STATE_DIR" && : >"$TIMES"
        apply
        get ;;
    generate) generate ;;
    *) sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
