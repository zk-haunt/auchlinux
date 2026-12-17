#!/usr/bin/env bash
# glyph-picker.sh: copy a glyph. The shell's own picker while it runs,
# else a rofi menu (recent first).

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

qs -c auch ipc call bar card glyph >/dev/null 2>&1 && exit 0

source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/menu-shim.sh"

# a second press closes the menu
if pgrep -u "$USER" -x rofi >/dev/null; then
  pkill -u "$USER" -x rofi
  exit 0
fi

db_file="$(dirname -- "${BASH_SOURCE[0]}")/data/glyph.db"
recent_file="$HOME/.cache/rofi_glyph_recent"

if [[ ! -f "$db_file" ]]; then
  notify-send -u low "Glyph Picker" "Database not found: $db_file"
  exit 1
fi

if [[ ! -f "$recent_file" ]]; then
  touch "$recent_file"
fi

selection=$( (cat "$recent_file"; cat "$db_file") | awk '!seen[$0]++' | rofi -dmenu -i -no-custom -p " Glyph")
[[ -z "$selection" ]] && exit 0

glyph=$(echo "$selection" | cut -f1)

if [[ -n "$glyph" ]]; then
  echo "$glyph" | tr -d '\n' | wl-copy
  notify-send -a "Glyph Picker" -i "dialog-information" "Copied to Clipboard" "$glyph"

  # the 30 most recent
  (echo "$selection"; cat "$recent_file") | awk '!seen[$0]++' | head -n 30 > "${recent_file}.tmp"
  mv "${recent_file}.tmp" "$recent_file"
fi
