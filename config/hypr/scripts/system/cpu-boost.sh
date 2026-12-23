#!/usr/bin/env bash
# CPU boost per power profile (stats card's Boost row). On in Performance,
# off otherwise unless changed; always off on battery. Reapplied after each
# profile change (power-profiles-daemon sets its own).
#   cpu-boost.sh status              on | off | setup | unsupported [update]
#   cpu-boost.sh on | off | toggle   for the current profile
#   cpu-boost.sh reapply | restore   the profile's setting again
# Root via pkexec /usr/local/bin/auch-cpu-boost (scripts/install/
# cpu-boost-setup.sh). Settings: ~/.local/state/auch/cpu-boost.

# no -e (see menu-shim.sh)
set -uo pipefail

HELPER=/usr/local/bin/auch-cpu-boost
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/cpu-boost"
CPUFREQ=/sys/devices/system/cpu/cpufreq
INTEL=/sys/devices/system/cpu/intel_pstate/no_turbo

shopt -s nullglob
POLICIES=("$CPUFREQ"/policy*/boost)

# per core if available, else global, else Intel's
current() {
    local f
    if ((${#POLICIES[@]})); then
        for f in "${POLICIES[@]}"; do
            [[ $(<"$f") == 1 ]] || { echo off; return; }
        done
        echo on
    elif [[ -r $CPUFREQ/boost ]]; then
        [[ $(<"$CPUFREQ/boost") == 1 ]] && echo on || echo off
    elif [[ -r $INTEL ]]; then
        [[ $(<"$INTEL") == 0 ]] && echo on || echo off
    else
        echo unsupported
    fi
}

# the first helper only wrote the global switch, which blocks profiles
old_helper() {
    ((${#POLICIES[@]})) && ! grep -q 'per-core' "$HELPER" 2>/dev/null
}

notify() { notify-send -a "CPU boost" -u "${2:-low}" "CPU boost" "$1"; }

# "default" without power-profiles-daemon
profile() { powerprofilesctl get 2>/dev/null || echo default; }

# no AC adapter counts as plugged in
on_battery() {
    local s seen=0
    for s in /sys/class/power_supply/*; do
        [[ $(cat "$s/type" 2>/dev/null) == Mains ]] || continue
        seen=1
        [[ $(cat "$s/online" 2>/dev/null) == 1 ]] && return 1
    done
    ((seen))
}

# old one-word state file: start fresh
[[ -f $STATE ]] && ! grep -q = "$STATE" && rm -f "$STATE"

# yours, else on only in Performance
choice() {   # PROFILE
    local line
    if [[ -r $STATE ]]; then
        while IFS= read -r line; do
            [[ $line == "$1="* ]] && { echo "${line#*=}"; return; }
        done <"$STATE"
    fi
    case $1 in performance | default) echo on ;; *) echo off ;; esac
}

remember() {   # PROFILE on|off
    local p out=""
    for p in performance balanced power-saver default; do
        [[ $p == "$1" ]] && out+="$p=$2"$'\n' || out+="$p=$(choice "$p")"$'\n'
    done
    mkdir -p "${STATE%/*}"
    printf '%s' "$out" >"$STATE"
}

set_boost() {   # on | off
    if [[ ! -x $HELPER ]]; then
        notify "Not set up yet: run scripts/install/cpu-boost-setup.sh from the auchlinux repo once (install-pac-nsetup.sh does it on a new install)." critical
        return 1
    fi
    if [[ $1 == on ]] && on_battery; then
        notify "It stays off on battery. Plugged in, it's back the way you set it for this profile."
        return 1
    fi
    if [[ $1 == off ]] && old_helper; then
        notify "Turning it off needs a one-time update: run scripts/install/cpu-boost-setup.sh from the auchlinux repo again. The old way stops the power profiles from switching." critical
        return 1
    fi
    if ! pkexec "$HELPER" "$1"; then
        notify "Couldn't switch it $1 (pkexec refused or failed)." critical
        return 1
    fi
    remember "$(profile)" "$1"
}

case ${1:-status} in
    status)
        c=$(current)
        if [[ $c != unsupported && ! -x $HELPER ]]; then
            echo setup
        elif [[ $c != unsupported ]] && old_helper; then
            echo "$c update"
        else
            echo "$c"
        fi ;;
    on | off)
        set_boost "$1" ;;
    toggle)
        if [[ $(current) == on ]]; then set_boost off; else set_boost on; fi ;;
    reapply | restore)
        # quietly put the profile's setting back (off on battery)
        c=$(current) want=$(choice "$(profile)")
        on_battery && want=off
        if [[ -x $HELPER && ($c == on || $c == off) && $c != "$want" ]] && ! old_helper; then
            pkexec "$HELPER" "$want"
        fi
        exit 0 ;;
    *)
        echo "usage: cpu-boost.sh [status|on|off|toggle|reapply|restore]" >&2
        exit 2 ;;
esac
