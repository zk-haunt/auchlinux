#!/usr/bin/env bash
# symbol-picker.sh: copy an emoji or a Nerd Font glyph. The shell's own picker
# while it runs, else a rofi menu (recent first).
#
#   symbol-picker.sh emoji   Super + .
#   symbol-picker.sh glyph   Super + ,

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

kind=${1:-}
case $kind in
  emoji) title="Emoji Picker"; prompt="🔎 Emoji" ;;
  glyph) title="Glyph Picker"; prompt=" Glyph" ;;
  *) echo "usage: symbol-picker.sh emoji|glyph" >&2; exit 2 ;;
esac

qs ipc call bar card "$kind" >/dev/null 2>&1 && exit 0

source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

# a second press closes the menu
if pgrep -u "$USER" -x rofi >/dev/null; then
  pkill -u "$USER" -x rofi
  exit 0
fi

db_file="$(dirname -- "${BASH_SOURCE[0]}")/data/$kind.db"
recent_file="$HOME/.cache/rofi_${kind}_recent"

if [[ ! -f "$db_file" ]]; then
  notify-send -u low "$title" "Database not found: $db_file"
  exit 1
fi

if [[ ! -f "$recent_file" ]]; then
  touch "$recent_file"
fi

selection=$( (cat "$recent_file"; cat "$db_file") | awk '!seen[$0]++' | rofi -dmenu -i -no-custom -p "$prompt")
[[ -z "$selection" ]] && exit 0

# emoji.db: the emoji, a space, its words; glyph.db: tab-separated
if [[ $kind == emoji ]]; then
  symbol=$(echo "$selection" | awk '{print $1}')
else
  symbol=$(echo "$selection" | cut -f1)
fi

if [[ -n "$symbol" ]]; then
  echo "$symbol" | tr -d '\n' | wl-copy
  notify-send -a "$title" -i "dialog-information" "Copied to Clipboard" "$symbol"

  # the 30 most recent
  (echo "$selection"; cat "$recent_file") | awk '!seen[$0]++' | head -n 30 > "${recent_file}.tmp"
  mv "${recent_file}.tmp" "$recent_file"
fi
