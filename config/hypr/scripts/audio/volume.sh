#!/usr/bin/env bash
# volume.sh up|down|mute|mic-mute|status: the volume keys, with the shell's OSD.
# The keys repeat while held, so a press is two or three wpctl calls and one
# notify-send.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

step="${VOLUME_STEP:-5%}"
sink="${VOLUME_SINK:-@DEFAULT_AUDIO_SINK@}"
source="${VOLUME_SOURCE:-@DEFAULT_AUDIO_SOURCE@}"
notify_id="${VOLUME_NOTIFY_ID:-91190}"
mic_notify_id="${MIC_NOTIFY_ID:-91191}"

command -v wpctl >/dev/null || {
  printf 'volume.sh: wpctl is required\n' >&2
  exit 1
}

# the most it goes up to, as "1.50": 150 %, or with ear protection on
# (Settings → General) its limit, 100 % until set
volume_limit() {
  limit=${VOLUME_LIMIT:-}
  [[ -n $limit ]] && return
  local f json pct=100
  for f in "${XDG_STATE_HOME:-$HOME/.local/state}"/quickshell/by-shell/*/settings.json; do
    [[ -r $f ]] || continue
    read -r -d '' json <"$f"
    if [[ $json =~ \"earbang\":[[:space:]]*false ]]; then
      pct=150
    elif [[ $json =~ \"volumeLimit\":[[:space:]]*([0-9]+) ]]; then
      pct=${BASH_REMATCH[1]}
    fi
    break
  done
  (( pct > 150 )) && pct=150
  printf -v limit '%d.%02d' $((pct / 100)) $((pct % 100))
}

# "Volume: 0.45" or "Volume: 1.00 [MUTED]" as vol (percent) and muted
read_volume() {
  local out frac
  out=$(wpctl get-volume "$1") || return 1
  [[ $out =~ ([0-9]+)\.([0-9]+) ]] || return 1
  frac=${BASH_REMATCH[2]}00
  vol=$((10#${BASH_REMATCH[1]} * 100 + 10#${frac:0:2}))
  [[ $out == *MUTED* ]] && muted=1 || muted=0
}

notify_volume() {
  command -v notify-send >/dev/null || return 0

  local icon message="${vol}%"

  if (( muted )); then
    icon="󰝟"
    message="Muted"
  elif (( vol == 0 )); then
    icon=""
  elif (( vol < 50 )); then
    icon=""
  elif (( vol > 100 )); then
    icon=""
    message="${vol}% ⚠ Overdrive"
  else
    icon=""
  fi

  notify-send \
    -a "Volume" \
    -r "$notify_id" \
    -u low \
    -t 900 \
    -e \
    -h "int:value:${vol}" \
    -h "string:x-canonical-private-synchronous:volume" \
    -h "string:x-dunst-stack-tag:volume" \
    "$icon  Volume" "$message"
}

# ── status: one JSON line ────────────────────────────────────
status_json() {
  read_volume "$sink" || exit 1

  local icon tooltip class

  if (( muted )); then
    icon=""
    tooltip="Muted"
    class="muted"
  elif (( vol == 0 )); then
    icon=""
    tooltip="${vol}%"
    class="zero"
  elif (( vol < 50 )); then
    icon=""
    tooltip="${vol}%"
    class="low"
  elif (( vol <= 100 )); then
    icon=""
    tooltip="${vol}%"
    class="normal"
  else
    icon=""
    tooltip="${vol}%: Overdrive active"
    class="overdrive"
  fi

  printf '{"text":"%s %d%%","tooltip":"%s","class":"%s"}\n' \
    "$icon" "$vol" "$tooltip" "$class"
}

case "${1:-}" in
  up)
    volume_limit
    wpctl set-mute "$sink" 0
    wpctl set-volume -l "$limit" "$sink" "${2:-$step}+"
    ;;
  down)
    wpctl set-volume "$sink" "${2:-$step}-"
    ;;
  mute)
    wpctl set-mute "$sink" toggle
    ;;
  mic-mute)
    wpctl set-mute "$source" toggle
    read_volume "$source" || exit 1
    if (( muted )); then
      state="Muted";   mic_icon="󰍭"
    else
      state="Unmuted"; mic_icon="󰍬"
    fi
    command -v notify-send >/dev/null || exit 0
    notify-send \
      -a "Microphone" \
      -r "$mic_notify_id" \
      -u low \
      -t 900 \
      -e \
      -h "string:x-canonical-private-synchronous:microphone" \
      -h "string:x-dunst-stack-tag:microphone" \
      "$mic_icon  Microphone" "$state"
    exit 0
    ;;
  status)
    status_json
    exit 0
    ;;
  *)
    printf 'Usage: %s {up|down|mute|mic-mute|status}\n' "$0" >&2
    exit 1
    ;;
esac

read_volume "$sink" && notify_volume
