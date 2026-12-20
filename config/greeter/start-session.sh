#!/bin/sh
# The session greetd starts once you've signed in (Login.qml passes the
# session's command after this): run through your login shell, as SDDM did,
# so its profile (PATH with ~/.local/bin, the XDG folders, zsh's ZDOTDIR)
# reaches Hyprland and everything started from it. A script, not a
# `zsh -l -c "..."` command line: greetd joins the command's words with
# spaces into one shell line, which loses any quoting inside them.
shell=$(getent passwd "$(id -un)" | cut -d: -f7)
[ -x "$shell" ] || shell=/bin/sh
exec "$shell" -l -c 'exec "$0" "$@"' "$@"
