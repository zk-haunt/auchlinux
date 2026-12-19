#!/usr/bin/env bash
# dictate.sh: talk, and the words are typed into the window in front (after
# Wispr Flow and hyprflow; our own script). Speech to text runs here, offline:
# whisper.cpp (MIT) with OpenAI's Whisper base.en model (MIT), nothing sent
# anywhere.
#
#   Super+Alt+V          hold it while you talk, let go: typed. Or tap it to
#                        start, tap again to stop (a minute at most).
#   dictate.sh setup     build whisper.cpp (a pinned release, checked) and fetch
#                        the model (60 MB, sha256 checked), once, about 3 min
#   dictate.sh start | release | stop | toggle | cancel
#   dictate.sh status    set up or not
#
# The island shows "Listening" then "Writing" (a live activity; bar IPC
# `dictation`). The recording is a 16 kHz WAV in $XDG_RUNTIME_DIR, deleted
# after. The text is typed with wtype and is on the clipboard too.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

WHISPER_TAG=v1.9.5
WHISPER_COMMIT=d1be6fde11ac6e0407606b4e42fe72d34add8037
MODEL=ggml-base.en-q5_1.bin
MODEL_SHA256=4baf70dd0d7c4247ba2b81fafd9c01005ac77c2f9ef064e00dcf195d0e2fdd2f
MODEL_URL="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$MODEL"

HOME_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/auch/whisper"
CLI="$HOME_DIR/whisper-cli"
RUN="${XDG_RUNTIME_DIR:-/tmp}/auch-dictate"
WAV="$RUN/talk.wav"
PIDF="$RUN/record.pid"
SINCE="$RUN/since"
# held this long (s) and let go: it stops; a quicker tap keeps listening
HOLD=0.6
MAX=60

say() { qs ipc call bar dictation "$1" > /dev/null 2>&1 || true; }
note() { notify-send -a Dictation -i audio-input-microphone "Dictation" "$1" 2> /dev/null || true; }
ready() { [[ -x $CLI && -f $HOME_DIR/$MODEL ]]; }
recording() { [[ -f $PIDF ]] && kill -0 "$(cat "$PIDF" 2> /dev/null)" 2> /dev/null; }

setup() {
    set -e
    for t in git cmake make c++ curl sha256sum; do
        command -v "$t" > /dev/null || { echo "Needs $t: sudo pacman -S --needed base-devel cmake git curl" >&2; exit 1; }
    done
    mkdir -p "$HOME_DIR"
    if [[ ! -x $CLI ]]; then
        src=$(mktemp -d "$HOME_DIR/src.XXXXXX")
        trap 'rm -rf "$src"' EXIT
        echo "Getting whisper.cpp $WHISPER_TAG…"
        git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$WHISPER_TAG" https://github.com/ggml-org/whisper.cpp "$src/w"
        got=$(git -C "$src/w" rev-parse HEAD)
        [[ $got == "$WHISPER_COMMIT" ]] || { echo "whisper.cpp $WHISPER_TAG isn't the commit pinned here ($got): stopped." >&2; exit 1; }
        echo "Building it (a few minutes)…"
        cmake -S "$src/w" -B "$src/b" -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
            -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_SERVER=OFF -DWHISPER_SDL2=OFF -DGGML_NATIVE=ON > "$src/cmake.log"
        cmake --build "$src/b" --config Release --target whisper-cli -j "$(nproc)" > "$src/build.log"
        install -m 755 "$src/b/bin/whisper-cli" "$CLI"
        rm -rf "$src"
        trap - EXIT
    fi
    if [[ ! -f $HOME_DIR/$MODEL ]]; then
        echo "Fetching the model ($MODEL, 60 MB)…"
        curl -fL --proto '=https' --max-filesize 100000000 -o "$HOME_DIR/$MODEL.part" "$MODEL_URL"
        echo "$MODEL_SHA256  $HOME_DIR/$MODEL.part" | sha256sum -c --status || { rm -f "$HOME_DIR/$MODEL.part"; echo "The model's sha256 doesn't match: removed." >&2; exit 1; }
        mv "$HOME_DIR/$MODEL.part" "$HOME_DIR/$MODEL"
    fi
    echo "Ready: hold Super+Alt+V and talk."
}

start() {
    if ! ready; then
        note "Not set up yet: run  ~/.config/hypr/scripts/audio/dictate.sh setup  in a terminal (once)."
        return 1
    fi
    recording && return 0
    if wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2> /dev/null | grep -q MUTED; then
        note "The microphone is muted: unmute it (the controls card, or the game bar's Sound) and try again."
        return 1
    fi
    mkdir -p "$RUN" && chmod 700 "$RUN"
    rm -f "$WAV"
    local id
    id=$(date +%s.%N)
    echo "$id" > "$SINCE"
    pw-record --rate 16000 --channels 1 --format s16 "$WAV" &
    echo $! > "$PIDF"
    say listening
    # a minute at most: this recording (not a later one) stops by itself
    (sleep "$MAX"; [[ $(cat "$SINCE" 2> /dev/null) == "$id" ]] && "$0" stop) > /dev/null 2>&1 &
    disown
}

stop() {
    recording || { say ""; return 0; }
    kill -INT "$(cat "$PIDF")" 2> /dev/null
    for _ in $(seq 1 20); do recording || break; sleep 0.05; done
    rm -f "$PIDF" "$SINCE"
    say writing
    local text
    text=$("$CLI" -m "$HOME_DIR/$MODEL" -f "$WAV" -l en -nt -np -t "$(nproc)" 2> /dev/null |
        tr '\n' ' ' | sed -E 's/\[[A-Z_ ]+\]//g; s/\([a-z ]+\)//g; s/ +/ /g; s/^ //; s/ $//')
    rm -f "$WAV"
    say ""
    [[ -z $text ]] && { note "Didn't catch anything."; return 0; }
    printf '%s' "$text" | wl-copy 2> /dev/null
    wtype -- "$text" 2> /dev/null || note "Copied (couldn't type it here): $text"
}

case ${1:-} in
    setup) setup ;;
    start) start ;;
    stop) stop ;;
    toggle) if recording; then stop; else start; fi ;;
    # the key let go: stop if it was held, keep listening after a tap
    release)
        if recording && [[ -f $SINCE ]]; then
            held=$(awk -v a="$(cat "$SINCE")" -v b="$(date +%s.%N)" 'BEGIN { print (b - a >= '"$HOLD"') ? 1 : 0 }')
            [[ $held == 1 ]] && stop
        fi
        ;;
    cancel)
        recording && kill -INT "$(cat "$PIDF")" 2> /dev/null
        rm -f "$PIDF" "$SINCE" "$WAV"
        say ""
        ;;
    status) if ready; then echo "Ready ($MODEL)"; else echo "Not set up: dictate.sh setup"; exit 1; fi ;;
    *) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
