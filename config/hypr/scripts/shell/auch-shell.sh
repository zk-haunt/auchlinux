#!/usr/bin/env bash
# auch-shell.sh: the auch shell (Quickshell) from outside, for autostart and
# other scripts. Most keys skip it: hl.dsp.global("quickshell:card-launcher")
# runs the same IPC call inside the shell (shell.qml), with no process.
#
#   auch-shell.sh start          start it (Hyprland autostart); with the eclipse
#                         style, eclipse's shell too (eclipse.service)
#   auch-shell.sh restart        restart it
#   auch-shell.sh toggle         hide / show the bar (Ctrl+Escape)
#   auch-shell.sh card NAME      open or close a card: launcher hub system media
#                         calendar notifications controls wallpaper calc
#                         clipboard pins snippets windows alttab alttab-back power
#                         overview files apps mixer timer draw wifi
#                         bluetooth capture kill
#   auch-shell.sh region [WHAT]  the screen picker (Super+Shift+A): drag a box, draw a
#                         loop or click a window, and it becomes WHAT: lens
#                         (Google Lens, the default) search translate text qr
#                         copy edit record recordsound
#   auch-shell.sh bottom [TAB]   open or close the bottom hub (Super+B), on TAB:
#                         wallpaper system media notifications
#   auch-shell.sh settings [PAGE] open or close the Settings app (Super+S), on PAGE:
#                         welcome display theme bar launcher osd
#                         notifications wellbeing idle about
#   auch-shell.sh widgets        open or close the desktop widget editor (Super+Shift+D)
#   auch-shell.sh osk            show or hide the on-screen keyboard (Super+Ctrl+K)
#   auch-shell.sh todo [TEXT]    add TEXT to the to-do list, or with none open the clock
#                         card on its To Do tab, ready to type (Super+Ctrl+N)
#   auch-shell.sh refresh NAME   re-read a status now: sec updates caffeine
#   auch-shell.sh game on|off    the lightweight bar while game mode is on
#   auch-shell.sh pin [WHAT]     the pinned picture over everything: toggle (show or
#                         hide it, or pin the clipboard's; Super+Alt+I), clip,
#                         choose, through (clicks pass it; Super+Alt+Shift+I),
#                         off, or a picture's path
#   auch-shell.sh keys [WHAT]    the keypress display (Super+Alt+K): toggle, on, off
#   auch-shell.sh snippet        the text selected anywhere as a new snippet
#                         (Super+Shift+I; the snippets card opens on it)
#
# start and restart also stop any old bar or notification daemon (waybar,
# mako, dunst, swaync) that would hold the notification name.

# no -e: bound to keys and called by other scripts
set -uo pipefail

running() { systemctl --user is-active --quiet quickshell.service; }
ipc()     { qs -c auch ipc call bar "$@" > /dev/null 2>&1; }
# the eclipse style runs eclipse's own shell beside this one
eclipse_wanted() {
    [[ $(cat "${XDG_STATE_HOME:-$HOME/.local/state}/auch/style" 2>/dev/null) == eclipse &&
        -f ${XDG_CONFIG_HOME:-$HOME/.config}/eclipse/shell.qml ]]
}

others_off() {
    local p
    for p in waybar mako dunst swaync; do
        pkill -x "$p" 2> /dev/null && echo "auch-shell.sh: stopped $p (the shell is the bar and the notifications)" >&2
    done
    return 0
}

case ${1:-} in
    start)
        if systemctl --user cat swaync.service > /dev/null 2>&1 &&
            [[ $(systemctl --user is-enabled swaync.service 2> /dev/null) != masked ]]; then
            systemctl --user stop swaync.service 2> /dev/null
            systemctl --user mask swaync.service > /dev/null 2>&1
        fi
        others_off
        systemctl --user start quickshell.service
        eclipse_wanted && systemctl --user start eclipse.service
        ;;
    restart)
        others_off
        systemctl --user reset-failed quickshell.service 2> /dev/null
        systemctl --user restart quickshell.service
        eclipse_wanted && systemctl --user start eclipse.service
        ;;
    toggle)
        ipc toggle
        ;;
    card)
        ipc card "${2:-}"   # fails when the shell isn't running: callers can fall back
        ;;
    osk)
        ipc osk
        ;;
    todo)
        ipc todo "${2:-}"
        ;;
    region)
        ipc region "${2:-lens}"   # fails when the shell isn't running: callers can fall back
        ;;
    bottom)
        ipc bottom "${2:-}"
        ;;
    settings)
        ipc settings "${2:-}"
        ;;
    widgets)
        ipc widgets
        ;;
    refresh)
        [[ -n ${2:-} ]] && running && ipc refresh "$2"
        exit 0
        ;;
    game)
        if [[ ${2:-} == on ]]; then ipc minimal true; else ipc minimal false; fi
        ;;
    keys)
        ipc keys "${2:-toggle}"   # the keypress display, this session (Super+Alt+K)
        ;;
    snippet)
        ipc snippet
        ;;
    pin)
        what=${2:-toggle}
        # a path: the whole one, made absolute
        [[ -f $what ]] && what=$(realpath -- "$what")
        ipc pinPicture "$what"
        ;;
    *)
        sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2
        exit 2
        ;;
esac
