-- The login screen's compositor: greetd runs it as the greeter user
-- (config.toml). It shows only the greeter (shell.qml beside this file),
-- which quits once you sign in; Hyprland exits with it, and greetd then
-- starts your session.
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1",
})

hl.config({
    misc = {
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
    },
    animations = { enabled = false },
    ecosystem = {
        no_update_news  = true,
        no_donation_nag = true,
    },
    input = { kb_layout = "us" },
})

-- The greeter gets greetd's socket from here (os.getenv reads Hyprland's own
-- environment, which greetd gave it), a home of its own (the greeter user's
-- is /), and its log in /tmp/auch-greeter.log, readable after a failed login.
local sock = os.getenv("GREETD_SOCK") or ""
hl.on("hyprland.start", function()
    hl.exec_cmd("sh -c 'export GREETD_SOCK=\"" .. sock .. "\" HOME=/var/cache/auch-greeter"
        .. " XDG_CACHE_HOME=/var/cache/auch-greeter/cache XDG_STATE_HOME=/var/cache/auch-greeter/state"
        .. " XDG_CONFIG_HOME=/var/cache/auch-greeter/config;"
        .. " qs -p /etc/greetd/auch >/tmp/auch-greeter.log 2>&1;"
        .. " hyprctl dispatch \"hl.dsp.exit()\"'")
end)
