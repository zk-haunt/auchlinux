#!/usr/bin/env bash
# Ten-band equalizer on PipeWire's filter-chain: an "Equalizer" speaker (unit
# auch-eq) in front of yours. State: ~/.local/state/auch/eq.
#   eq.sh on | off | toggle
#   eq.sh set G1 … G10    dB, -12 … 12 (31 Hz to 16 kHz)
#   eq.sh preset NAME     flat bass treble vocal loudness rock electronic
#                         acoustic classical voice
#   eq.sh auto on|off     a preset per song (the shell picks it)
#   eq.sh --status        one JSON line

# no -e (see menu-shim.sh)
set -uo pipefail

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch/eq"
CONF="${XDG_RUNTIME_DIR:-/tmp}/auch-eq.conf"
UNIT=auch-eq
FREQS=(31 62 125 250 500 1000 2000 4000 8000 16000)

declare -A PRESETS=(
    [flat]="0 0 0 0 0 0 0 0 0 0"
    [bass]="6 5 4 2 0 0 0 0 0 0"
    [treble]="0 0 0 0 0 0 2 4 5 6"
    [vocal]="-2 -2 -1 1 3 4 3 1 0 -1"
    [loudness]="5 4 2 0 -1 -1 0 2 4 5"
    [rock]="4 3 2 0 -1 -1 1 2 3 4"
    [electronic]="5 4 1 0 -2 1 0 1 4 5"
    [acoustic]="3 2 1 1 2 2 3 2 2 1"
    [classical]="3 2 1 0 0 0 -1 1 2 3"
    [voice]="-4 -3 -1 1 3 4 3 1 -2 -4"
)
ORDER=(flat bass treble vocal loudness rock electronic acoustic classical voice)

mkdir -p "${STATE%/*}"
GAINS="0 0 0 0 0 0 0 0 0 0"; PRESET=flat; AUTO=off; BACK=""
# shellcheck disable=SC1090
[[ -r $STATE ]] && source <(grep -E '^(GAINS|PRESET|AUTO|BACK)=' "$STATE")

save() { printf 'GAINS="%s"\nPRESET=%s\nAUTO=%s\nBACK="%s"\n' "$GAINS" "$PRESET" "$AUTO" "$BACK" >"$STATE"; }
running() { systemctl --user is-active --quiet "$UNIT"; }

# node id by name
node_id() {
    pw-dump 2>/dev/null | python3 -I -c '
import json, sys
for o in json.load(sys.stdin):
    if o.get("type") == "PipeWire:Interface:Node" and o.get("info", {}).get("props", {}).get("node.name") == sys.argv[1]:
        print(o["id"]); break' "$1"
}

default_sink() { wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/.*node\.name = "\(.*\)"/\1/p' | head -n1; }

write_conf() {   # TARGET: the speaker the equalizer plays into
    local i label nodes="" links="" g=($GAINS)
    for i in "${!FREQS[@]}"; do
        label=bq_peaking; (( i == 0 )) && label=bq_lowshelf; (( i == 9 )) && label=bq_highshelf
        nodes+="                { type = builtin name = eq_band_$((i + 1)) label = $label control = { \"Freq\" = ${FREQS[i]}.0 \"Q\" = 1.0 \"Gain\" = ${g[i]:-0}.0 } }"$'\n'
        (( i > 0 )) && links+="                { output = \"eq_band_$i:Out\" input = \"eq_band_$((i + 1)):In\" }"$'\n'
    done
    cat >"$CONF" <<EOF
context.properties = { log.level = 0 }
context.spa-libs = {
    audio.convert.* = audioconvert/libspa-audioconvert
    support.*       = support/libspa-support
}
context.modules = [
    { name = libpipewire-module-rt args = { } flags = [ ifexists nofail ] }
    { name = libpipewire-module-protocol-native }
    { name = libpipewire-module-client-node }
    { name = libpipewire-module-adapter }
    { name = libpipewire-module-filter-chain
        args = {
            node.description = "Equalizer"
            media.name       = "Equalizer"
            filter.graph = {
                nodes = [
$nodes                ]
                links = [
$links                ]
            }
            audio.channels = 2
            audio.position = [ FL FR ]
            capture.props = { node.name = "auch_eq" media.class = Audio/Sink }
            playback.props = { node.name = "auch_eq.out" node.passive = true target.object = "$1" }
        }
    }
]
EOF
}

# push the gains to the running filter
push() {
    local id g=($GAINS) i params=""
    id=$(node_id auch_eq) || return 0
    [[ -n $id ]] || return 0
    for i in "${!g[@]}"; do params+="\"eq_band_$((i + 1)):Gain\" ${g[i]}.0 "; done
    pw-cli set-param "$id" Props "{ params = [ $params] }" >/dev/null 2>&1
}

on() {
    running && return 0
    local cur id
    cur=$(default_sink)
    [[ -n $cur && $cur != auch_eq ]] && BACK=$cur
    [[ -n $BACK ]] || { echo "No speaker to play into" >&2; return 1; }
    write_conf "$BACK"
    systemd-run --user --quiet --collect --unit="$UNIT" pipewire -c "$CONF" || return 1
    for _ in $(seq 30); do id=$(node_id auch_eq); [[ -n $id ]] && break; sleep 0.2; done
    [[ -n ${id:-} ]] || { systemctl --user stop "$UNIT" 2>/dev/null; echo "The equalizer didn't start" >&2; return 1; }
    wpctl set-default "$id"
    save
}

off() {
    local id
    if [[ -n $BACK ]]; then
        id=$(node_id "$BACK")
        [[ -n $id ]] && wpctl set-default "$id"
    fi
    systemctl --user stop "$UNIT" 2>/dev/null
    save
}

status() {
    local on=false p list="" sep=""
    running && on=true
    for p in "${ORDER[@]}"; do list+="$sep\"$p\""; sep=","; done
    local g=($GAINS) arr="" s=""
    for x in "${g[@]}"; do arr+="$s$x"; s=","; done
    printf '{"on": %s, "gains": [%s], "preset": "%s", "auto": %s, "presets": [%s], "text": "%s", "summary": "%s"}\n' \
        "$on" "$arr" "$PRESET" "$( [[ $AUTO == on ]] && echo true || echo false )" "$list" \
        "$( $on && echo 󰽺 || echo '' )" "$( $on && echo "On: ${PRESET^}" || echo Off )"
}

valid_gain() { [[ $1 =~ ^-?[0-9]{1,2}$ ]] && (( $1 >= -12 && $1 <= 12 )); }

case ${1:-} in
    on) on ;;
    off) off ;;
    toggle) if running; then off; else on; fi ;;
    set)
        shift
        (( $# == 10 )) || { echo "usage: eq.sh set G1 … G10" >&2; exit 2; }
        for x in "$@"; do valid_gain "$x" || { echo "gains: whole dB, -12 … 12" >&2; exit 2; }; done
        GAINS="$*"; PRESET=custom
        for p in "${ORDER[@]}"; do [[ ${PRESETS[$p]} == "$GAINS" ]] && PRESET=$p; done
        save; running && push ;;
    preset)
        p=${2:-}
        [[ -n ${PRESETS[$p]:-} ]] || { echo "presets: ${ORDER[*]}" >&2; exit 2; }
        GAINS=${PRESETS[$p]}; PRESET=$p
        save; running && push ;;
    auto)
        [[ ${2:-} == on || ${2:-} == off ]] || { echo "usage: eq.sh auto on|off" >&2; exit 2; }
        AUTO=$2; save ;;
    --status) ;;
    --print-conf) write_conf "${2:-speaker}"; cat "$CONF"; exit 0 ;;
    *) sed -n '/^#   eq.sh on/,/^#   eq.sh --status/p' "$0" >&2; exit 2 ;;
esac
status
