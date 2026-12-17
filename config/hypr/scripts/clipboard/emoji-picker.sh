#!/usr/bin/env bash
# emoji-picker.sh: copy an emoji. The shell's own picker while it runs,
# else a rofi menu (recent first).

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

qs -c auch ipc call bar card emoji >/dev/null 2>&1 && exit 0

source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

# a second press closes the menu
if pgrep -u "$USER" -x rofi >/dev/null; then
  pkill -u "$USER" -x rofi
  exit 0
fi

db_file="$(dirname -- "${BASH_SOURCE[0]}")/data/emoji.db"
recent_file="$HOME/.cache/rofi_emoji_recent"

if [[ ! -f "$db_file" ]]; then
  notify-send -u low "Emoji Picker" "Database not found: $db_file"
  exit 1
fi

if [[ ! -f "$recent_file" ]]; then
  touch "$recent_file"
fi

selection=$( (cat "$recent_file"; cat "$db_file") | awk '!seen[$0]++' | rofi -dmenu -i -no-custom -p "🔎 Emoji")
[[ -z "$selection" ]] && exit 0

emoji=$(echo "$selection" | awk '{print $1}')

if [[ -n "$emoji" ]]; then
  echo "$emoji" | tr -d '\n' | wl-copy
  notify-send -a "Emoji Picker" -i "dialog-information" "Copied to Clipboard" "$emoji"

  # the 30 most recent
  (echo "$selection"; cat "$recent_file") | awk '!seen[$0]++' | head -n 30 > "${recent_file}.tmp"
  mv "${recent_file}.tmp" "$recent_file"
fi
