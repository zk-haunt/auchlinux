#!/usr/bin/env bash
# pin-picture.sh: a picture to pin (services/PinnedPicture.qml). Prints its
# path, or fails with a line saying why.
#   clip     the clipboard's picture (or copied file), saved to
#            ~/.cache/auch/pinned/ (newest ten kept)
#   choose   a file chooser (GTK, through the portal)
set -uo pipefail

dir="${XDG_CACHE_HOME:-$HOME/.cache}/auch/pinned"

case ${1:-} in
    clip)
        types=$(wl-paste --list-types 2>/dev/null) || { echo "The clipboard is empty" >&2; exit 1; }
        mkdir -p "$dir"
        # a picture itself: PNG first, else any other picture type it offers
        type=$(grep -m1 -x 'image/png' <<<"$types" || grep -m1 '^image/' <<<"$types" || true)
        if [[ -n $type ]]; then
            ext=${type#image/}; ext=${ext%%+*}; [[ $ext == jpeg ]] && ext=jpg
            out="$dir/pin-$(date +%s).$ext"
            wl-paste --type "$type" >"$out" 2>/dev/null && [[ -s $out ]] || { rm -f "$out"; echo "Couldn't read the clipboard's picture" >&2; exit 1; }
        elif grep -qx 'text/uri-list' <<<"$types"; then
            # a picture file copied in a file manager
            out=$(wl-paste --type text/uri-list 2>/dev/null | tr -d '\r' | grep -m1 '^file://' | sed 's|^file://||')
            out=$(printf '%b' "${out//%/\\x}")
            [[ -f $out ]] && file -b --mime-type "$out" | grep -q '^image/' || { echo "The copied file isn't a picture" >&2; exit 1; }
        else
            echo "There's no picture on the clipboard: copy one first (a screenshot, an image from the browser)" >&2
            exit 1
        fi
        # the newest ten saved ones stay
        ls -1t "$dir"/pin-* 2>/dev/null | tail -n +11 | xargs -r rm -f --
        printf '%s\n' "$out"
        ;;
    choose)
        # (its own warnings kept out: a line on stderr says why it failed)
        python3 - 2>/dev/null <<'PY'
import sys
import gi
from gi.repository import GLib
# its window's class, for Hyprland's rule (floating in the middle)
GLib.set_prgname("auch-chooser")
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk

dialog = Gtk.FileChooserNative.new("A picture to pin", None, Gtk.FileChooserAction.OPEN, "Pin", "Cancel")
pictures = Gtk.FileFilter()
pictures.set_name("Pictures")
pictures.add_mime_type("image/*")
dialog.add_filter(pictures)
if dialog.run() == Gtk.ResponseType.ACCEPT and dialog.get_filename():
    print(dialog.get_filename())
else:
    sys.exit(1)
PY
        ;;
    *)
        sed -n '2,/^set /s/^# \{0,1\}//p' "$0" | sed '$d' >&2
        exit 2
        ;;
esac
