#!/usr/bin/env bash
# media.sh next|previous|play-pause|play|pause|stop: the media keys. Runs it
# on the player in front (playerctl) and shows a short note of what plays.
# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

notify_id="${MEDIA_NOTIFY_ID:-91193}"

command -v playerctl >/dev/null || { echo "media.sh: needs playerctl" >&2; exit 1; }

case "${1:-}" in
    next|previous|play-pause|play|pause|stop) ;;
    *) echo "usage: media.sh {next|previous|play-pause|play|pause|stop}" >&2; exit 1 ;;
esac

now() { playerctl metadata --format $'{{status}}\x1f{{artist}}\x1f{{title}}' 2>/dev/null; }

before=$(now)
playerctl "$1" 2>/dev/null || exit 0
# the player takes a moment to report the new state or track
after=$before
for _ in 1 2 3 4 5 6; do
    sleep 0.05
    after=$(now)
    [[ $after != "$before" ]] && break
done
IFS=$'\x1f' read -r status artist title <<<"$after"

case "$status" in
    Playing) icon="" ;;
    Paused) icon="" ;;
    *) icon="" ;;
esac
if [[ -n $title && -n $artist ]]; then message="$artist - $title"
elif [[ -n $title ]]; then message=$title
else message=${status:-No active player}; fi
# titles come from whatever plays, web pages too; the body is markup
message=${message//&/"&amp;"}; message=${message//</"&lt;"}; message=${message//>/"&gt;"}

notify-send -a "Media" -r "$notify_id" -u low -t 1200 -e \
    -h "string:x-canonical-private-synchronous:media" \
    -h "string:x-dunst-stack-tag:media" \
    "$icon  Media" "$message" 2>/dev/null || true
