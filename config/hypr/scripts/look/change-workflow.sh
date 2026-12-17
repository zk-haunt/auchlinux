#!/usr/bin/env bash
# change-workflow.sh: pick a workflow preset (Super+Ctrl+W) and apply it live:
# one `hyprctl eval` into hyprland/workflows.lua, which holds the presets.
# The choice is kept (workflows.lua applies it again on every reload).

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
STATE_FILE="$STATE_DIR/workflow"

# Nerd Font md icons; each label is the menu row and the lookup both
ICON_DEFAULT=$'\U000F062E'     # nf-md-tune
ICON_GAMING=$'\U000F0E5F'      # nf-md-controller
ICON_POWERSAVER=$'\U000F032A'  # nf-md-leaf
ICON_SNAPPY=$'\U000F0241'      # nf-md-flash
ICON_EDITING=$'\U000F03EB'     # nf-md-pencil
ICON_COMPACT=$'\U000F0A5E'     # nf-md-arrow-collapse-all
ICON_CHUNKY=$'\U000F01A7'      # nf-md-cube

declare -A DESCRIPTIONS=(
  [default]="${ICON_DEFAULT}  Default: balanced gaps, blur, animations"
  [gaming]="${ICON_GAMING}  Gaming: no blur, no gaps, max FPS"
  [powersaver]="${ICON_POWERSAVER}  Powersaver: no animations, no blur, min power"
  [snappy]="${ICON_SNAPPY}  Snappy: fast animations, lightweight"
  [compact]="${ICON_COMPACT}  Compact: no gaps or corners, animations stay"
  [chunky]="${ICON_CHUNKY}  Chunky: a solid shadow under each window"
  [editing]="${ICON_EDITING}  Editing: wide layout, focused, calm"
)
ORDER=(default gaming powersaver snappy compact chunky editing)

CURRENT="$(cat "$STATE_FILE" 2>/dev/null || echo default)"

MENU=""
for key in "${ORDER[@]}"; do
    MENU+="${DESCRIPTIONS[$key]}"$'\n'
done

CHOICE="$(printf '%s' "$MENU" | rofi -dmenu -i -no-custom -p "Workflow  [$CURRENT]")"
[[ -z "$CHOICE" ]] && exit 0

KEY=""
for k in "${ORDER[@]}"; do
    [[ "${DESCRIPTIONS[$k]}" == "$CHOICE" ]] && { KEY="$k"; break; }
done
if [[ -z "$KEY" ]]; then
    notify-send -u critical "Workflow" "Unrecognised menu choice: $CHOICE"
    exit 1
fi

# the name goes into a Lua string
[[ "$KEY" =~ ^[a-z]+$ ]] || { notify-send -u critical "Workflow" "Bad preset name: $KEY"; exit 1; }

# game mode keeps its gaming look: the pick is saved and comes when it ends
LOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/gamemode.lck"
if [[ -e $LOCK ]]; then
    mkdir -p "$STATE_DIR"
    printf '%s\n' "$KEY" > "$STATE_FILE"
    notify-send -i preferences-system "Workflow" "$KEY: after game mode (Super+G)" -t 3000
    exit 0
fi

# loaded fresh, so an edit to workflows.lua counts at once; eval prints "ok",
# or "error: ..." when the preset raised
out="$(hyprctl eval "package.loaded['hyprland/workflows'] = nil; return require('hyprland/workflows').apply('$KEY')" 2>&1)"
rc=$?
if (( rc != 0 )) || [[ "$out" == *rror* || "$out" == *unknown\ workflow* ]]; then
    notify-send -u critical "Workflow: failed to apply $KEY" "${out:-hyprctl eval exited $rc}"
    exit 1
fi

mkdir -p "$STATE_DIR"
printf '%s\n' "$KEY" > "$STATE_FILE"
notify-send -i preferences-system "Workflow" "Active: $KEY" -t 2000
