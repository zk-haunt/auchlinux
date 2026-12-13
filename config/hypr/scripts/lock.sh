#!/usr/bin/env bash
# Lock the screen: the one way in for Super+L, hypridle and the power menu.
# The shell's lock first; if it doesn't answer, the shell is restarted and
# asked again; then hyprlock (the fallback); a lock never just doesn't happen.
# In the eclipse style (lock look auto or Eclipse), eclipse's lock comes first.

# no -e: bound to keys (see menu-shim.sh)
set -uo pipefail

shell_lock() { [[ $(timeout 3 qs -c auch ipc call lock lock 2>/dev/null) == locked ]]; }
eclipse_lock() {
    local look
    look=$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/auch/lock-style" 2>/dev/null)
    [[ ${look:-auto} == auto || $look == eclipse ]] || return 1
    [[ $(cat "${XDG_STATE_HOME:-$HOME/.local/state}/auch/style" 2>/dev/null) == eclipse ]] &&
        systemctl --user is-active --quiet eclipse.service &&
        [[ $(timeout 3 qs -p "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/eclipse" ipc call lockScreen lock 2>/dev/null) == locked ]]
}

# locked: KeePassXC locks its databases too (this lock bypasses logind, which
# it listens to; loginctl here would loop)
locked() {
    timeout 2 dbus-send --session --type=method_call --dest=org.keepassxc.KeePassXC.MainWindow \
        /keepassxc org.keepassxc.KeePassXC.MainWindow.lockAllDatabases 2>/dev/null
    exit 0
}

eclipse_lock && locked
shell_lock && locked

# not answering: (re)start the shell, clearing a "failed" state, and try again
systemctl --user reset-failed quickshell.service 2>/dev/null
systemctl --user restart quickshell.service
for _ in $(seq 1 25); do
    sleep 0.2
    qs -c auch ipc show 2>/dev/null | grep -q '^target lock' && shell_lock && locked
done

# still not: hyprlock, which locks on its own until the password
if command -v hyprlock >/dev/null 2>&1; then
    setsid -f hyprlock >/dev/null 2>&1
    for _ in $(seq 1 10); do
        sleep 0.2
        if pgrep -u "$USER" -x hyprlock >/dev/null; then
            hyprctl notify 1 15000 0 "Locked with the fallback lock: the shell's lock screen isn't answering (journalctl --user -u quickshell)" >/dev/null 2>&1
            locked
        fi
    done
fi

hyprctl notify 0 15000 0 "The screen did NOT lock: the shell's lock screen isn't answering, and no fallback (sudo pacman -S hyprlock)" >/dev/null 2>&1
exit 1
