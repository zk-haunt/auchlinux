#!/usr/bin/env bash
# clip-watch.sh: the clipboard history's watchers.
#   clip-watch.sh          start them (at login, and when the clipboard opens),
#                          once: one for text, one for images
#   clip-watch.sh text     what the watchers run on each copy: `cliphist store`,
#   clip-watch.sh image    minus copies marked sensitive (a password manager's,
#                          `wl-copy --sensitive`). Images: only the newest
#                          AUCH_CLIPHIST_KEEP_IMAGES (7) are kept; text keeps
#                          cliphist's own limit (config/cliphist/config).

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

SELF="$HOME/.config/hypr/scripts/clipboard/clip-watch.sh"
KEEP="${AUCH_CLIPHIST_KEEP_IMAGES:-7}"

store() {
    # wl-paste sets CLIPBOARD_STATE=sensitive for the copy it hands over; read
    # it anyway, so wl-paste sees no broken pipe
    if [[ ${CLIPBOARD_STATE:-} == sensitive ]]; then
        cat >/dev/null
        exit 0
    fi

    [[ $1 == image ]] || exec cliphist store

    cliphist store || exit $?

    # newest first; image lines look like  704<TAB>[[ binary data 243 KiB png 721x821 ]]
    cliphist list \
        | grep -E $'^[0-9]+\t\\[\\[ binary data .*(png|jpe?g|bmp|gif|webp)' \
        | tail -n +"$((KEEP + 1))" \
        | cliphist delete
}

case ${1:-} in
    text|image) store "$1" ;;
    "")
        for type in text image; do
            if ! pgrep -u "$USER" -f "wl-paste.*--type $type.*clip-watch.sh $type" >/dev/null; then
                # a plain `cliphist store` watcher would keep what this one leaves out
                pkill -u "$USER" -f "wl-paste.*--type $type.*cliphist[ -]store" 2>/dev/null
                wl-paste --type "$type" --watch "$SELF" "$type" >/dev/null 2>&1 &
            fi
        done ;;
    *) sed -n '2,9p' "$0" >&2; exit 2 ;;
esac
