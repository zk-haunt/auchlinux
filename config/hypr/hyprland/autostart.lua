-- What starts with the session.

hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP DISPLAY")

    -- the hyprpm plugins marked enabled
    hl.exec_cmd("hyprpm reload -n")
    -- title bars, only in the tahoe style
    hl.exec_cmd("~/.config/hypr/scripts/look/hyprbars.sh sync")

    -- the shell
    hl.exec_cmd("~/.config/hypr/scripts/shell/auch-shell.sh start")
    hl.exec_cmd("systemctl --user start hypridle")
    -- (the polkit password prompt is the shell's own)
    -- night light and CPU boost as they were left
    hl.exec_cmd("~/.config/hypr/scripts/system/nightlight.sh restore")
    hl.exec_cmd("~/.config/hypr/scripts/system/cpu-boost.sh restore")
    -- the power profile back, if a session ended in game mode
    hl.exec_cmd("~/.config/hypr/scripts/system/game-mode.sh restore")
    
    -- daemons
    hl.exec_cmd("pgrep -x xsettingsd >/dev/null || xsettingsd &")
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("pgrep -x nm-applet >/dev/null || nm-applet --indicator")
    hl.exec_cmd("pgrep -x blueman-applet >/dev/null || blueman-applet &")
    hl.exec_cmd("command -v easyeffects >/dev/null 2>&1 && { pgrep -x easyeffects >/dev/null || easyeffects --gapplication-service & }")
    hl.exec_cmd("~/.config/hypr/scripts/clipboard/clip-watch.sh")
    
    -- tray apps (Discord waits for the tray's watcher, or it shows no icon)
    hl.exec_cmd("for i in $(seq 1 50); do busctl --user status org.kde.StatusNotifierWatcher >/dev/null 2>&1 && break; sleep 0.2; done; pgrep -xi discord >/dev/null || discord --start-minimized &")
    hl.exec_cmd("pgrep -x keepassxc >/dev/null || keepassxc &")
    -- LocalSend: set it to start minimised in its settings first
    -- hl.exec_cmd("pgrep -x localsend_app >/dev/null || localsend_app &")
end)
