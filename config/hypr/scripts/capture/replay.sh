#!/usr/bin/env bash
# Instant replay, an idea from Noctalia's screen-recorder plugin:
# gpu-screen-recorder keeps the last seconds of the screen and its sound in
# memory, encoded on the GPU, and writes them out only when asked.
#
#   replay.sh               on if off, off if on (the Replay tile)
#   replay.sh on [SECONDS]  start keeping the last SECONDS (default 60)
#   replay.sh off           stop; nothing is written
#   replay.sh save          write the last SECONDS to ~/Videos/Replays (Super+Ctrl+R)
#   replay.sh --status      one JSON line for the Tools card and its tile:
#                           { text, class, summary, on, seconds }
#
# Needs gpu-screen-recorder. It captures the whole screen (KMS, through its
# own privileged helper) with the speakers' sound. Nothing is written until a
# save; the buffer costs some GPU time and memory, so it starts off.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

DIR="${XDG_VIDEOS_DIR:-$HOME/Videos}/Replays"
STATE="${XDG_RUNTIME_DIR:-/tmp}/auch-replay"     # "PID SECONDS" while on
notify() { notify-send -a "Replay" -i media-record "${1}" "${2:-}" 2>/dev/null || true; }

running() {   # true while our gpu-screen-recorder runs
    local pid
    [[ -s $STATE ]] || return 1
    read -r pid _ <"$STATE" || return 1
    [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null && [[ $(cat "/proc/$pid/comm" 2>/dev/null) == gpu-screen-reco* ]]
}

on() {   # [SECONDS]
    local secs=${1:-60} pid
    [[ $secs =~ ^[0-9]+$ ]] && (( secs >= 5 && secs <= 600 )) || secs=60
    running && return 0
    command -v gpu-screen-recorder >/dev/null || { notify "gpu-screen-recorder isn't installed" "sudo pacman -S gpu-screen-recorder"; return 1; }
    mkdir -p "$DIR"
    # in a scope of its own, so restarting the shell that started it doesn't
    # end it
    systemd-run --user --scope --quiet --collect -- \
        gpu-screen-recorder -w screen -f 60 -a default_output -c mp4 -r "$secs" -o "$DIR" \
        >/dev/null 2>"${XDG_RUNTIME_DIR:-/tmp}/auch-replay.log" &
    # the recorder's own pid, not the scope's
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.2
        pid=$(pgrep -nu "$USER" -x gpu-screen-reco) && break
    done
    if [[ -z ${pid:-} ]]; then
        notify "Replay didn't start" "$(tail -n 2 "${XDG_RUNTIME_DIR:-/tmp}/auch-replay.log" 2>/dev/null)"
        return 1
    fi
    printf '%s %s\n' "$pid" "$secs" >"$STATE"
    notify "Replay on" "The last $secs s are kept; Super+Ctrl+R saves them."
}

off() {
    local pid
    if running; then
        read -r pid _ <"$STATE"
        kill -INT "$pid" 2>/dev/null
    fi
    rm -f "$STATE"
}

save() {
    local pid secs
    running || { notify "Replay is off" "Turn it on first (the Replay tile)."; return 1; }
    read -r pid secs <"$STATE"
    kill -USR1 "$pid" && notify "Replay saved" "The last ${secs:-60} s, in ${DIR/#$HOME/\~}"
}

case ${1:-} in
    on) on "${2:-}" ;;
    off) off ;;
    save) save ;;
    --status)
        if running; then
            read -r _ secs <"$STATE"
            printf '{"text":"\U000F044A","class":"active","summary":"Keeping the last %s s · Super+Ctrl+R saves","on":true,"seconds":%s}\n' "${secs:-60}" "${secs:-60}"
        elif command -v gpu-screen-recorder >/dev/null; then
            printf '{"text":"\U000F044A","class":"none","summary":"Off · a click keeps the last 60 s","on":false,"seconds":0}\n'
        else
            printf '{"text":"\U000F044A","class":"none","summary":"Needs gpu-screen-recorder","on":false,"seconds":0}\n'
        fi ;;
    "") if running; then off; notify "Replay off"; else on; fi ;;
    *) sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
