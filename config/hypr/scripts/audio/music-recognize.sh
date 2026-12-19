#!/usr/bin/env bash
# music-recognize.sh: say what song is playing, with songrec (an unofficial
# Shazam client). It listens to what the speakers play (or the microphone) and
# the first match comes back as a notification with the cover.
#
#   music-recognize.sh            listen, then say what it heard
#   music-recognize.sh --status   one JSON line for the tools card (the last song)
#   music-recognize.sh --last     the last match, as JSON
#   music-recognize.sh --json     everything the Tools card's Recognise page shows
#   music-recognize.sh listen     the same listening, started detached (the page)
#   music-recognize.sh stop       end the listening in progress
#   music-recognize.sh forget N   drop match N of the history (0 is the newest);
#                                 "forget all" empties it
#   music-recognize.sh install    songrec's install command, in a terminal
#
# While it listens, and after, the run writes music-recognize.state in
# $XDG_RUNTIME_DIR: {state: listening|found|nomatch|failed, started, secs,
# source, msg, pid, at}. A run from the keybind shows on the page the same way.
#
# Settings → Services → Music recognition: musicSource (desktop: the sound the
# speakers play; mic) and musicSeconds (how long it listens before giving up),
# read from the shell's settings.json. songrec turns the sound into a
# fingerprint on this machine and only that goes to Shazam, never the audio.
# Matches are kept in ~/.local/state/auch/music-recognized.jsonl (the last 50),
# and what songrec said on its last run in music-recognize.log beside it, so a
# failure says why rather than only that nothing was heard.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
LOG="$STATE/music-recognized.jsonl"
ERRLOG="$STATE/music-recognize.log"
RUN="${XDG_RUNTIME_DIR:-/tmp}"
RUNSTATE="$RUN/music-recognize.state"
COVERS="${XDG_CACHE_HOME:-$HOME/.cache}/auch/music-covers"
INTERVAL=3   # seconds between songrec's questions to Shazam

have()   { command -v "$1" &>/dev/null; }
notify() { notify-send -a "Music recognition" "$@"; }
esc() { local t=${1//&/"&amp;"}; t=${t//</"&lt;"}; printf '%s' "${t//>/"&gt;"}"; }   # a body is markup
offline() { [[ -e ${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline ]]; }

setting() {   # KEY DEFAULT
    local v
    v=$(jq -r --arg k "$1" '.[$k] // empty' "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json 2>/dev/null | head -n1 || true)
    echo "${v:-$2}"
}

# The source to listen to: the speakers' monitor, or the microphone.
device() {   # desktop|mic
    local dev
    if [[ $1 == mic ]]; then
        dev=$(pactl get-default-source 2>/dev/null)
    else
        dev=$(pactl get-default-sink 2>/dev/null)
        [[ -n $dev ]] && dev=$dev.monitor
    fi
    echo "$dev"
}

status() {
    local last icon=$'\U000F147D' text cls
    if ! have songrec; then
        text="Needs songrec: sudo pacman -S songrec"; cls=missing
    elif last=$(tail -n 1 "$LOG" 2>/dev/null) && [[ -n $last ]]; then
        text="Last: $(jq -r '[.artist, .title] | map(select(. != "")) | join(" - ")' <<<"$last")"; cls=some
    else
        text="Say what's playing"; cls=none
    fi
    jq -cn --arg text "$icon $text" --arg class "$cls" --arg summary "$text" \
        '{text: $text, class: $class, alt: $class, tooltip: "Recognise music", summary: $summary}'
}

# The run's state for the page: written whole, then moved into place.
setstate() {   # STATE MSG
    jq -cn --arg state "$1" --arg msg "${2:-}" --argjson started "${started:-0}" --argjson secs "${secs:-0}" \
        --arg source "${source_kind:-}" --argjson pid "$$" --argjson at "$(date +%s)" \
        '{state: $state, started: $started, secs: $secs, source: $source, msg: $msg, pid: $pid, at: $at}' \
        >"$RUNSTATE.new" 2>/dev/null && mv "$RUNSTATE.new" "$RUNSTATE"
}

# Is a run listening now? The state file can outlive one that was killed, so
# the lock has the last word.
listening() { ! flock -n "$RUN/music-recognize.lock" true 2>/dev/null; }

reply() { jq -cn --argjson ok "$1" --arg msg "${2:-}" '{ok: $ok, msg: $msg}'; }

# The history as JSON, newest first, each with its cover's cached file if any.
history_json() {
    local lines=() line i=0 file n=0 out="[]" cover
    mapfile -t lines < <(tail -n 50 "$LOG" 2>/dev/null | tac)
    for line in "${lines[@]}"; do
        [[ -n $line ]] || continue
        file=""
        if [[ -d $COVERS ]]; then
            cover=$(jq -r '.cover // ""' <<<"$line" 2>/dev/null)
            if [[ $cover == https://* ]]; then
                file="$COVERS/$(printf '%s' "$cover" | sha1sum | cut -c1-16).jpg"
                [[ -s $file ]] || file=""
            fi
        fi
        out+=$'\n'$(jq -cn --argjson m "$line" --argjson i "$i" --arg file "$file" '$m + {index: $i, file: $file}' 2>/dev/null)
        i=$((i + 1))
    done
    # the first "[]" and one object a line: join them
    jq -cs '.[0] + .[1:]' <<<"$out"
}

page_json() {
    local run="null" sink src srcs sdev=false mdev=false why=""
    if [[ -s $RUNSTATE ]]; then
        run=$(jq -c . "$RUNSTATE" 2>/dev/null || echo null)
        # a "listening" no run is behind any more was cut off
        if [[ $(jq -r '.state // ""' <<<"$run") == listening ]] && ! listening; then
            run=$(jq -c '.state = "failed" | .msg = "The run ended without an answer"' <<<"$run")
        fi
    fi
    sink=$(pactl get-default-sink 2>/dev/null); src=$(pactl get-default-source 2>/dev/null)
    srcs=$(pactl list short sources 2>/dev/null | cut -f2)
    [[ -n $sink ]] && grep -qxF "$sink.monitor" <<<"$srcs" && sdev=true
    [[ -n $src ]] && grep -qxF "$src" <<<"$srcs" && mdev=true
    why=$(grep -v ' INFO ' "$ERRLOG" 2>/dev/null | tail -n 1 | sed 's/^\[[^]]*\] *//' | cut -c1-200)
    secs=$(setting musicSeconds 25)
    [[ $secs =~ ^[0-9]+$ ]] && (( secs >= 5 && secs <= 60 )) || secs=25
    jq -cn --argjson songrec "$(have songrec && echo true || echo false)" --argjson pactl "$(have pactl && echo true || echo false)" \
        --arg source "$(setting musicSource desktop)" --argjson secs "$secs" \
        --argjson desktop "$sdev" --argjson mic "$mdev" --arg sink "$sink" --arg src "$src" \
        --argjson run "$run" --argjson history "$(history_json)" --arg why "$why" --arg log "$ERRLOG" \
        '{songrec: $songrec, pactl: $pactl, source: $source, secs: $secs,
          devices: {desktop: {ok: $desktop, name: $sink}, mic: {ok: $mic, name: $src}},
          run: $run, history: $history, error: $why, log: $log}'
}

forget() {   # INDEX|all
    local total n
    if [[ $1 == all ]]; then
        : >"$LOG" 2>/dev/null
        reply true "History cleared"
    elif [[ $1 =~ ^[0-9]{1,3}$ ]]; then
        total=$(wc -l <"$LOG" 2>/dev/null || echo 0)
        n=$((total - 10#$1))
        (( n >= 1 && n <= total )) || { reply false "No such match"; return; }
        awk -v n="$n" 'NR != n' "$LOG" >"$LOG.new" && mv "$LOG.new" "$LOG"
        reply true "Taken out"
    else
        reply false "No such match"
    fi
}

quiet=0
case ${1:-} in
    --status) status; exit 0 ;;
    --last)   tail -n 1 "$LOG" 2>/dev/null; exit 0 ;;
    --json)   page_json; exit 0 ;;
    listen)
        have songrec || { reply false "songrec isn't installed"; exit 0; }
        offline && { reply false "Offline mode is on: nothing goes to Shazam"; exit 0; }
        have pactl   || { reply false "pactl is missing"; exit 0; }
        listening && { reply false "Already listening"; exit 0; }
        setsid -f "$(readlink -f "${BASH_SOURCE[0]}")" --quiet >/dev/null 2>&1
        reply true "Listening"; exit 0 ;;
    stop)
        if listening && [[ -s $RUNSTATE ]]; then
            pid=$(jq -r '.pid // 0' "$RUNSTATE" 2>/dev/null)
            # only ever this script's own run
            if [[ $pid =~ ^[0-9]+$ ]] && (( pid > 1 )) && cat "/proc/$pid/cmdline" 2>/dev/null | tr '\0' ' ' | grep -q 'music-recognize'; then
                kill -TERM "$pid" 2>/dev/null
                reply true "Stopped"; exit 0
            fi
        fi
        reply false "Not listening"; exit 0 ;;
    forget)   forget "${2:-}"; exit 0 ;;
    install)  setsid -f kitty --title "Install songrec" bash -c "sudo pacman -S --needed songrec; echo; read -rp 'Done: press Enter to close. '" >/dev/null 2>&1
              reply true; exit 0 ;;
    --quiet)  quiet=1 ;;   # the page started this run: no "Listening" notice
    "") ;;
    *) echo "usage: $(basename "$0") [--status|--last|--json|listen|stop|forget N|forget all|install]"; exit 1 ;;
esac

have songrec || { notify -u critical -i dialog-error "songrec isn't installed" "sudo pacman -S songrec"; exit 1; }
have pactl   || { notify -u critical -i dialog-error "pactl is missing" "It comes with pipewire-pulse."; exit 1; }
offline && { notify -i dialog-information "Offline mode is on" "Nothing goes to Shazam while it's on."; exit 0; }

# one listening at a time: a second press while it listens does nothing
exec 9>"$RUN/music-recognize.lock"
flock -n 9 || { notify -i audio-input-microphone "Already listening"; exit 0; }

source_kind=$(setting musicSource desktop)
# songrec needs some seconds of sound before its first question to Shazam,
# so a short listen can end before it has asked at all.
secs=$(setting musicSeconds 25)
[[ $secs =~ ^[0-9]+$ ]] && (( secs >= 5 && secs <= 60 )) || secs=25
dev=$(device "$source_kind")
if [[ -z $dev ]] || ! pactl list short sources 2>/dev/null | cut -f2 | grep -qxF "$dev"; then
    started=$(date +%s)
    setstate failed "There's no $([[ $source_kind == mic ]] && echo microphone || echo "audio output") to listen to."
    notify -u critical -i dialog-error "No sound to listen to" "There's no $([[ $source_kind == mic ]] && echo microphone || echo "audio output") to listen to."
    exit 1
fi

tmp=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/music-recognize.XXXXXX")
pid=""
cleanup() { [[ -n $pid ]] && kill "$pid" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT

started=$(date +%s)
stopped=0
trap 'stopped=1' TERM
mkdir -p "$STATE"
setstate listening ""
id=""
if (( ! quiet )); then
    id=$(notify -p -i audio-input-microphone -t $((secs * 1000)) "Listening…" \
        "$([[ $source_kind == mic ]] && echo "To the microphone" || echo "To what's playing"), up to $secs s. Only a fingerprint of the sound goes to Shazam.")
fi

# songrec listens and prints each match; stop at the first one (or the time)
mkdir -p "$STATE"
songrec listen --audio-device "$dev" --request-interval "$INTERVAL" --json --disable-mpris >"$tmp/out" 2>"$ERRLOG" &
pid=$!
match=""
end=$((SECONDS + secs))
while (( SECONDS < end && ! stopped )) && kill -0 "$pid" 2>/dev/null; do
    sleep 0.4
    match=$(jq -c -M 'select(((.matches // []) | length > 0) and (.track.title // "") != "")' "$tmp/out" 2>/dev/null | head -n1)
    [[ -n $match ]] && break
done
# songrec gone before the time was up, with nothing found: it failed
died=0
(( SECONDS < end && ! stopped )) && [[ -z $match ]] && ! kill -0 "$pid" 2>/dev/null && died=1
kill "$pid" 2>/dev/null; pid=""

if [[ -z $match ]]; then
    if (( stopped )); then
        setstate nomatch "Stopped"
        [[ -n $id ]] && notify -r "$id" -i dialog-question "Stopped listening"
    elif (( died )); then
        why=$(grep -v ' INFO ' "$ERRLOG" 2>/dev/null | tail -n 1 | sed 's/^\[[^]]*\] *//' | cut -c1-200)
        setstate failed "${why:-songrec stopped early.}"
        notify ${id:+-r "$id"} -u critical -i dialog-error "Music recognition failed" "$(esc "${why:-songrec stopped early.} (log: $ERRLOG)")"
    else
        setstate nomatch "Listened for $secs s and Shazam knew nothing it heard."
        notify ${id:+-r "$id"} -i dialog-question "Couldn't tell what's playing" "Listened for $secs s and Shazam knew nothing it heard. Talk and very quiet sound don't match; play some music louder, or switch the source in Settings → Services."
    fi
    exit 0
fi

song=$(jq -c -M --arg time "$(date -Iseconds)" '{
        title: (.track.title // ""),
        artist: (.track.subtitle // ""),
        album: ([.track.sections[]? | select(.type == "SONG") | .metadata[]? | select(.title == "Album") | .text] | first // ""),
        url: (.track.url // ""),
        cover: (.track.images.coverart // ""),
        time: $time
    }' <<<"$match")

mkdir -p "$STATE"
{ tail -n 49 "$LOG" 2>/dev/null; echo "$song"; } > "$LOG.new" && mv "$LOG.new" "$LOG"

# the cover, kept in the cache: the notification and its history read it later
icon=audio-x-generic
cover=$(jq -r '.cover' <<<"$song")
if [[ $cover == https://* ]]; then
    covers=$COVERS
    file="$covers/$(printf '%s' "$cover" | sha1sum | cut -c1-16).jpg"
    mkdir -p "$covers"
    if [[ -s $file ]] || curl -fsS --max-time 6 -o "$file" "$cover" 2>/dev/null; then
        icon=$file
        ls -t "$covers" | tail -n +31 | while read -r old; do rm -f "$covers/$old"; done   # the newest 30
    else
        rm -f "$file"
    fi
fi
# the page reads the cover from the cache, so it hears of the match only now
setstate found "$(jq -r '.title' <<<"$song")"
body=$(jq -r '[.artist, .album] | map(select(. != "")) | join(" · ")' <<<"$song")
notify ${id:+-r "$id"} -i "$icon" -- "$(jq -r '.title' <<<"$song")" "$(esc "$body")"
echo "$song"
