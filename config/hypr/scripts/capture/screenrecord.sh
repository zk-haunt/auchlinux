#!/usr/bin/env bash
# screenrecord.sh: record the screen with wf-recorder; run again to stop.
#   screenrecord.sh                 a menu: area or fullscreen, with which audio, scale
#   screenrecord.sh --area | --fullscreen [--audio-sys|--audio-mic|--audio-both] [--scale]
#   screenrecord.sh --geometry "X,Y WxH"   that area (the shell's screen picker)

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

# running: stop it (its watcher below cleans up and says where it went)
if pgrep -x "wf-recorder" > /dev/null; then
    pkill -INT -x "wf-recorder"
    exit 0
fi

source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

# Settings → Services → Save paths (recordingDir), else ~/Videos/Recordings
SAVE_DIR=$(jq -r '.recordingDir // empty' "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json 2>/dev/null | head -n1 || true)
SAVE_DIR="${SAVE_DIR:-${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings}"
mkdir -p "$SAVE_DIR"
FILE_PATH="$SAVE_DIR/recording_$(date +'%Y-%m-%d_%H-%M-%S').mp4"

AUDIO_MODE="none" # none, sys, mic, both
GIVEN_GEOM=""
FULLSCREEN=false
SCALE=false
MENU=false

# the menu's scale choice, kept
SCALE_CACHE="$HOME/.cache/screenrecord_scale"
current_scale="100%"
if [[ -f "$SCALE_CACHE" ]]; then
    current_scale=$(cat "$SCALE_CACHE")
fi
if [[ "$current_scale" == "50%" ]]; then
    SCALE=true
fi

if [[ $# -eq 0 ]]; then
    MENU=true
fi

while [[ $# -gt 0 ]]; do
    case "${1:-}" in
        --menu|-m)
            MENU=true
            shift
            ;;
        --audio-sys|-as)
            AUDIO_MODE="sys"
            shift
            ;;
        --audio-mic|-am)
            AUDIO_MODE="mic"
            shift
            ;;
        --audio-both|-ab)
            AUDIO_MODE="both"
            shift
            ;;
        --audio|-a)
            AUDIO_MODE="mic" # default to mic
            shift
            ;;
        --fullscreen|-f)
            FULLSCREEN=true
            shift
            ;;
        --area|-g)
            FULLSCREEN=false
            shift
            ;;
        --geometry|-G)
            FULLSCREEN=false
            GIVEN_GEOM="${2:-}"
            shift 2 || shift
            ;;
        --scale|-s)
            SCALE=true
            shift
            ;;
        *)
            # an old caller's bare "f": fullscreen
            if [[ "${1:-}" == "f" ]]; then
                FULLSCREEN=true
            fi
            shift
            ;;
    esac
done

if [[ -n "$GIVEN_GEOM" && ! "$GIVEN_GEOM" =~ ^-?[0-9]+,-?[0-9]+\ [0-9]+x[0-9]+$ ]]; then
    notify-send -a "Screen Recorder" -i "dialog-error" "Recording Cancelled" "That area isn't one (X,Y WxH)."
    exit 1
fi

if [[ "$MENU" = true ]]; then
    choice="$(printf '󰻂  Area (No Audio)\n󰻂  Area + System Audio\n󰻂  Area + Microphone\n󰻂  Area + System + Mic\n󰵟  Fullscreen (No Audio)\n󰵟  Fullscreen + System Audio\n󰵟  Fullscreen + Microphone\n󰵟  Fullscreen + System + Mic\n󰍉  Scale Resolution: %s' "$current_scale" | rofi -dmenu -i -no-custom -p "Record")"

    [[ -z "$choice" ]] && exit 0

    if [[ "$choice" == *"Scale Resolution"* ]]; then
        if [[ "$current_scale" == "100%" ]]; then
            echo "50%" > "$SCALE_CACHE"
        else
            echo "100%" > "$SCALE_CACHE"
        fi
        exec "$0" "$@"
    fi

    case "$choice" in
        *Area\ \(No\ Audio\)*)
            FULLSCREEN=false; AUDIO_MODE="none" ;;
        *Area\ \+\ System\ Audio*)
            FULLSCREEN=false; AUDIO_MODE="sys" ;;
        *Area\ \+\ Microphone*)
            FULLSCREEN=false; AUDIO_MODE="mic" ;;
        *Area\ \+\ System\ \+\ Mic*)
            FULLSCREEN=false; AUDIO_MODE="both" ;;
        *Fullscreen\ \(No\ Audio\)*)
            FULLSCREEN=true; AUDIO_MODE="none" ;;
        *Fullscreen\ \+\ System\ Audio*)
            FULLSCREEN=true; AUDIO_MODE="sys" ;;
        *Fullscreen\ \+\ Microphone*)
            FULLSCREEN=true; AUDIO_MODE="mic" ;;
        *Fullscreen\ \+\ System\ \+\ Mic*)
            FULLSCREEN=true; AUDIO_MODE="both" ;;
    esac
fi

# standard H.264 that plays everywhere: 4:2:0, TV range, bt709 (the
# default is full-range yuvj420p, which browsers and phones show washed out)
ARGS=(-c libx264 -x yuv420p -p color_range=tv -p color_primaries=bt709 -p color_trc=bt709 -p colorspace=bt709)

MIX_SINK=""
MIX_LOOP_MIC=""
MIX_LOOP_SYS=""

cleanup_audio() {
    [[ -n "${MIX_LOOP_MIC:-}" ]] && pactl unload-module "$MIX_LOOP_MIC" 2>/dev/null || true
    [[ -n "${MIX_LOOP_SYS:-}" ]] && pactl unload-module "$MIX_LOOP_SYS" 2>/dev/null || true
    [[ -n "${MIX_SINK:-}" ]] && pactl unload-module "$MIX_SINK" 2>/dev/null || true
}

setup_audio() {
    case "$AUDIO_MODE" in
        mic)
            if command -v pactl >/dev/null 2>&1; then
                local mic
                mic=$(pactl get-default-source 2>/dev/null)
                if [[ -n "$mic" ]]; then
                    ARGS+=("-a" "$mic")
                else
                    ARGS+=("-a")
                fi
            else
                ARGS+=("-a")
            fi
            ;;
        sys)
            if command -v pactl >/dev/null 2>&1; then
                local sys
                sys=$(pactl get-default-sink 2>/dev/null)
                if [[ -n "$sys" ]]; then
                    ARGS+=("-a" "$sys.monitor")
                else
                    ARGS+=("-a")
                fi
            else
                ARGS+=("-a")
            fi
            ;;
        both)
            if command -v pactl >/dev/null 2>&1; then
                # a null sink with the mic and the system sound looped into it
                MIX_SINK=$(pactl load-module module-null-sink sink_name=screenrecord_mix sink_properties=device.description="Screenrecord_Mix" 2>/dev/null || echo "")
                local mic sys
                mic=$(pactl get-default-source 2>/dev/null || echo "")
                sys=$(pactl get-default-sink 2>/dev/null || echo "")
                if [[ -n "$MIX_SINK" && -n "$mic" && -n "$sys" ]]; then
                    MIX_LOOP_MIC=$(pactl load-module module-loopback source="$mic" sink=screenrecord_mix latency_msec=1 2>/dev/null || echo "")
                    MIX_LOOP_SYS=$(pactl load-module module-loopback source="${sys}.monitor" sink=screenrecord_mix latency_msec=1 2>/dev/null || echo "")
                    ARGS+=("-a" "screenrecord_mix.monitor")
                else
                    cleanup_audio
                    ARGS+=("-a")
                fi
            else
                ARGS+=("-a")
            fi
            ;;
    esac
}

setup_audio

if [ "$SCALE" = true ]; then
    ARGS+=("-F" "scale=iw/2:ih/2")
fi

case "$AUDIO_MODE" in
    none) audio_desc="No Audio" ;;
    mic) audio_desc="Microphone" ;;
    sys) audio_desc="System Audio" ;;
    both) audio_desc="System + Mic" ;;
esac

scale_desc=""
if [ "$SCALE" = true ]; then
    scale_desc=" (50% scale)"
fi

if [ "$FULLSCREEN" = true ]; then
    notify-send -a "Screen Recorder" -i "video-x-generic" "Recording Started" "Recording full screen ($audio_desc)$scale_desc. Press shortcut again to stop."
    # the monitor you're on: with two, wf-recorder would ask which, unseen
    mon=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused) | .name' 2>/dev/null)
    wf-recorder "${ARGS[@]}" ${mon:+-o "$mon"} -f "$FILE_PATH" >/dev/null 2>&1 </dev/null &
    REC_PID=$!
else
    if [[ -n "$GIVEN_GEOM" ]]; then
        GEOM=$GIVEN_GEOM
    else
        notify-send -a "Screen Recorder" -i "video-x-generic" "Select Area" "Drag a box to start recording, or press Escape to cancel."
        GEOM=$(slurp)
    fi

    if [ -z "$GEOM" ]; then
        cleanup_audio
        notify-send -a "Screen Recorder" -i "dialog-error" "Recording Cancelled" "No area was selected."
        exit 1
    fi

    notify-send -a "Screen Recorder" -i "video-x-generic" "Recording Started" "Recording selected area ($audio_desc)$scale_desc. Press shortcut again to stop."

    wf-recorder "${ARGS[@]}" -g "$GEOM" -f "$FILE_PATH" >/dev/null 2>&1 </dev/null &
    REC_PID=$!
fi

# the bar's recording dot, at once
sleep 0.2
"$HOME/.config/hypr/scripts/shell/auch-shell.sh" refresh screenrecord >/dev/null 2>&1 || true

# when it ends: the audio modules unloaded, and where it went
(
    tail --pid="$REC_PID" -f /dev/null
    cleanup_audio
    if [[ -s $FILE_PATH ]]; then
        notify-send -a "Screen Recorder" -i "video-x-generic" "Recording Stopped" "Video saved to $SAVE_DIR"
    else
        rm -f -- "$FILE_PATH"
        notify-send -a "Screen Recorder" -i "dialog-error" "Recording failed" "wf-recorder stopped without a video."
    fi
    "$HOME/.config/hypr/scripts/shell/auch-shell.sh" refresh screenrecord >/dev/null 2>&1 || true
) &
