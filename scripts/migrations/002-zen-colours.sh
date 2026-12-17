#!/usr/bin/env bash
# 2026-11-13: matugen writes Zen Browser's colours too (zen-colors.css, for
# zen-theme.sh). Build the colour files once so it exists before the next
# wallpaper change.
set -uo pipefail
[[ -f ${XDG_STATE_HOME:-$HOME/.local/state}/auch/zen-colors.css ]] && exit 0
wm="$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh"
[[ -x $wm ]] || exit 0
"$wm" mode "$("$wm" mode 2> /dev/null || echo dark)" > /dev/null 2>&1 || true
