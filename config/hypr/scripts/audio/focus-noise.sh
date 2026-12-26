#!/usr/bin/env bash
# focus-noise.sh: a loop to work to during a pomodoro focus (played by quickshell/timer/TimerState.qml; Settings → Wellbeing → Focus sound).
#
#   focus-noise.sh play KIND [VOLUME]   loop it until stopped (mpv); KIND is
#                                       rain, cafe or brown; VOLUME 0-100
#   focus-noise.sh fetch                get the sounds now
#   focus-noise.sh --status             which are here
#
# Rain and café: Blanket recordings (rafaelmardojai/blanket, pinned commit, SHA-256 checked):
# "Rain" by alex36917, Freesound (CC BY, edited by Porrumentzio, freesound.org/people/alex36917/sounds/524605);
# "Restaurant Ambiance" by stephan, SoundBible (public domain). Brown noise: made by ffmpeg.
# Kept in ~/.local/share/auch/noise; fetched on first play, never offline.
set -uo pipefail

DIR="${XDG_DATA_HOME:-$HOME/.local/share}/auch/noise"
BLANKET=2eaca9ba5a1b624adf90b6ccee1008efc46f0273
declare -A URL=(
    [rain]="https://raw.githubusercontent.com/rafaelmardojai/blanket/$BLANKET/data/resources/sounds/rain.ogg"
    [cafe]="https://raw.githubusercontent.com/rafaelmardojai/blanket/$BLANKET/data/resources/sounds/coffee-shop.ogg"
)
declare -A SUM=(
    [rain]=b84c1daf259a24283be40b7663656d17676df4eb60c1e0332820570db891848a
    [cafe]=397b5d95f06df69ba2989147cf9c37a417b2dc5950c1a16fbe6be6fa372d25ef
)

offline() {
    local f="${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline"
    [[ -f $f ]]
}

# the file for KIND, made or fetched when missing; its path on stdout
have() {
    local kind=$1 file="$DIR/$1.ogg"
    if [[ -s $file ]]; then
        printf '%s\n' "$file"
        return 0
    fi
    mkdir -p "$DIR" || return 1
    local tmp
    tmp=$(mktemp "$DIR/.$kind.XXXXXX") || return 1
    if [[ $kind == brown ]]; then
        # 5 min, lowpassed, short fades at each end so the loop doesn't click
        if ! ffmpeg -nostdin -loglevel error -y -f lavfi -i "anoisesrc=color=brown:amplitude=0.6:sample_rate=44100:duration=300" \
            -af "lowpass=f=900,afade=t=in:d=0.05,afade=t=out:st=299.95:d=0.05" -ac 2 -c:a libvorbis -q:a 3 -f ogg "$tmp"; then
            rm -f -- "$tmp"
            return 1
        fi
    else
        [[ -n ${URL[$kind]:-} ]] || { rm -f -- "$tmp"; return 1; }
        offline && { rm -f -- "$tmp"; echo "offline mode: not fetched" >&2; return 1; }
        if ! curl -fsSL --proto '=https' --tlsv1.2 --max-time 120 -o "$tmp" "${URL[$kind]}" ||
            ! echo "${SUM[$kind]}  $tmp" | sha256sum --check --quiet --strict; then
            rm -f -- "$tmp"
            echo "$kind: download failed or didn't match" >&2
            return 1
        fi
    fi
    mv -f -- "$tmp" "$file"
    printf '%s\n' "$file"
}

case ${1:-} in
    play)
        kind=${2:-rain}
        vol=${3:-40}
        [[ $vol =~ ^[0-9]+$ ]] || vol=40
        file=$(have "$kind") || exit 1
        # one at a time: stop an older one (left by a shell reload); keep our pid (mpv's after exec)
        pidfile="${XDG_RUNTIME_DIR:-/run/user/$UID}/auch-focus-noise.pid"
        if old=$(cat "$pidfile" 2>/dev/null) && [[ $old =~ ^[0-9]+$ && $old != "$$" ]] \
            && grep -qa "Focus sound" "/proc/$old/cmdline" 2>/dev/null; then
            kill "$old" 2>/dev/null
        fi
        echo $$ >"$pidfile"
        exec mpv --no-video --no-terminal --really-quiet --loop-file=inf --volume="$vol" \
            --title="Focus sound" --audio-client-name="Focus sound" -- "$file"
        ;;
    fetch)
        for k in rain cafe brown; do have "$k" >/dev/null && echo "$k: ready"; done
        ;;
    --status)
        out=()
        for k in rain cafe brown; do [[ -s $DIR/$k.ogg ]] && out+=("$k"); done
        echo "${out[*]:-none}"
        ;;
    *)
        sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
        exit 2
        ;;
esac
