-- Hyprland's config: the modules in hyprland/, then the rules below.
--
-- Your own changes (after impasto's custom/): a file in ~/.config/hypr/custom/
-- named like a module (programnkeys.lua, input.lua...) runs right after it,
-- so it wins; deploys never touch it. `hyprctl reload` after editing. E.g.
-- custom/programnkeys.lua:
--   hl.bind("SUPER + D", hl.dsp.exec_cmd("drawio"), { description = "draw.io" })
local custom_dir = (os.getenv("HOME") or "") .. "/.config/hypr/custom/"
-- true while programnkeys.lua runs: only its binds can move in Settings → Keys
local recording = false
local function module(name)
    recording = name == "programnkeys"
    require("hyprland/" .. name)
    recording = false
    local file = custom_dir .. (name:gsub("^.*/", "")) .. ".lua"
    local chunk, err = loadfile(file)
    if not chunk then
        -- no file is the usual case; one that doesn't parse is reported
        local f = io.open(file, "r")
        if f then
            f:close()
            pcall(hl.notification.create, { text = "custom: " .. tostring(err), duration = 10000 })
        end
        return
    end
    local ok, e = pcall(chunk)
    if not ok then
        pcall(hl.notification.create, { text = "custom: " .. tostring(e), duration = 10000 })
    end
end

-- Your own keys (Settings → Keys, ~/.config/hypr/user/keys.lua): binds moved
-- to other keys or switched off. hl.bind is wrapped while the modules load to
-- note programnkeys.lua's binds, then those are rebound. Keys compare in one
-- spelling (as keybindings-hint.py): SUPER, CTRL, ALT, SHIFT, then the key in
-- lower case ("SUPER + SHIFT + q").
local MOD_ALIAS = { CONTROL = "CTRL", WIN = "SUPER", LOGO = "SUPER", MOD4 = "SUPER", MOD1 = "ALT" }
local MOD_RANK = { SUPER = 1, CTRL = 2, ALT = 3, SHIFT = 4 }
local function keyname(keys)
    local parts = {}
    for piece in tostring(keys):gmatch("[^+]+") do
        local p = piece:match("^%s*(.-)%s*$")
        if p ~= "" then parts[#parts + 1] = p end
    end
    if #parts == 0 then return "" end
    local key = table.remove(parts):lower()
    local mods, seen = {}, {}
    for _, part in ipairs(parts) do
        local m = part:upper()
        m = MOD_ALIAS[m] or m
        if not seen[m] then
            seen[m] = true
            mods[#mods + 1] = m
        end
    end
    table.sort(mods, function(a, b)
        local ra, rb = MOD_RANK[a] or 9, MOD_RANK[b] or 9
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    mods[#mods + 1] = key
    return table.concat(mods, " + ")
end

-- (the real hl.bind kept, so a half-finished load never wraps the wrapper)
hl.__auch_bind = hl.__auch_bind or hl.bind
local bind = hl.__auch_bind
local made = {}
hl.bind = function(keys, action, opts)
    local b = bind(keys, action, opts)
    if recording and type(keys) == "string" then
        made[#made + 1] = { keys = keys, action = action, opts = opts, bind = b }
    end
    return b
end

module("monitor")
module("autostart")
module("input")
module("env_var")
module("luascript/luafunctions")
module("programnkeys")
module("anim")

-- the moves: all off their old keys first, so two can swap (none in a submap)
hl.bind = bind
do
    local chunk = loadfile((os.getenv("HOME") or "") .. "/.config/hypr/user/keys.lua")
    local ok, moves = false, nil
    if chunk then ok, moves = pcall(chunk) end
    if ok and type(moves) == "table" and next(moves) then
        local want = {}
        for from, to in pairs(moves) do
            if type(from) == "string" and type(to) == "string" then
                want[keyname(from)] = to
            end
        end
        local moving = {}
        for _, m in ipairs(made) do
            local to = want[keyname(m.keys)]
            local okSub, sub = pcall(function() return m.bind and m.bind.submap end)
            if to and (not okSub or sub == nil or sub == "") then
                pcall(function() m.bind:remove() end)
                if to ~= "" then moving[#moving + 1] = { to = to, m = m } end
            end
        end
        for _, mv in ipairs(moving) do
            local okBind, err = pcall(bind, mv.to, mv.m.action, mv.m.opts)
            if not okBind then
                pcall(hl.notification.create, { text = "keys: " .. mv.to .. ": " .. tostring(err), duration = 10000 })
            end
        end
    end
end

-- ── Permissions (off; a change needs a Hyprland restart) ───────

-- hl.config({
--   ecosystem = {
--     enforce_permissions = true,
--   },
-- })

-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")

-- ── Misc ───────────────────────────────────────────────────────
-- no donation screen after updates (the update news still shows)
hl.config({
    ecosystem = {
        no_donation_nag = true,
    },
})

hl.config({
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
        -- a crashed lock can be replaced: the shell locks again as it restarts
        -- (stuck: Ctrl+Alt+F3, then systemctl --user restart quickshell)
        allow_session_lock_restore = true,
        -- a screen that's off wakes at any key or mouse move
        key_press_enables_dpms   = true,
        mouse_move_enables_dpms  = true,
        -- 15 missed pings (not 5) before "not responding": slow isn't stuck
        anr_missed_pings = 15,
    },
    binds = {
        -- Super + the workspace you're on goes back to the one before
        workspace_back_and_forth = true,
    },
})


-- ── Window and layer rules ─────────────────────────────────────

local suppressMaximizeRule = hl.window_rule({
    -- apps can't maximise themselves
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})
-- suppressMaximizeRule:set_enabled(false)

hl.window_rule({
    -- XWayland drag fix
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

-- the shell's see-through layers ("auch-*") blurred; ignore_alpha keeps the
-- blur to what's drawn (not the bar's empty space). No blur_popups: it makes
-- Hyprland ignore ignore_alpha and blur whole windows.
hl.layer_rule({
    name         = "quickshell-glass",
    match        = { namespace = "^auch-" },
    blur         = true,
    blur_popups  = false,
    ignore_alpha = 0.2,
})

-- the wallpaper picker's fainter glass: a lower cut-off (after the rule above)
hl.layer_rule({
    name         = "quickshell-glass-wallpaper",
    match        = { namespace = "^auch-wallpaper$" },
    ignore_alpha = 0.05,
})

-- wallpaper transitions: there and gone at once (a fade shows the new one early)
hl.layer_rule({
    name    = "wallpaper-fx",
    match   = { namespace = "^wallpaper-fx$" },
    no_anim = true,
})

-- slurp's and hyprpicker's overlays go at once, or a fading one ends up in the shot
hl.layer_rule({
    name    = "screen-pickers",
    match   = { namespace = "^(selection|hyprpicker)$" },
    no_anim = true,
})

-- notifications, clipboard history and the password prompt: black in screen
-- shares, recordings and screenshots
hl.layer_rule({
    name            = "private-no-share",
    match           = { namespace = "^auch-(notifications|clipboard|polkit)$" },
    no_screen_share = true,
})

-- local overlayLayerRule = hl.layer_rule({
--     name  = "no-anim-overlay",
--     match = { namespace = "^my-overlay$" },
--     no_anim = true,
-- })
-- overlayLayerRule:set_enabled(false)

-- hyprland-run: floating, bottom left (Lua moves take a table, not a string)
hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },
    move  = { 20, "monitor_h - 120" },
    float = true,
})


-- pavucontrol
hl.window_rule({
    name   = "pavucontrol-float",
    match  = { class = "^(org.pulseaudio.pavucontrol|pavucontrol-qt)$" },
    float  = true,
    center = true,
    size   = "625 454",
})

-- the magic pen's popup and installed web apps (Brave or Chromium --app windows)
hl.window_rule({
    name   = "auch-magicpen-popup",
    match  = { class = "^(brave|chrome)-.+__.*-Default$" },
    float  = true,
    center = true,
    size   = "960 760",
})

-- the shell's Settings
hl.window_rule({
    name   = "auch-settings",
    match  = { class = "^org\\.quickshell$", title = "^Settings$" },
    float  = true,
    center = true,
})

-- the scripts' file choosers
hl.window_rule({
    name   = "auch-chooser",
    match  = { class = "^auch-chooser$" },
    float  = true,
    size   = { "monitor_w * 0.6", "monitor_h * 0.65" },
    center = true,
})

-- satty: 80 % of the screen, so the bar stays in sight
hl.window_rule({
    name   = "satty-float",
    match  = { class = "^(com.gabm.satty)$" },
    float  = true,
    size   = { "monitor_w * 0.8", "monitor_h * 0.8" },
    center = true,
})

-- Blueman
hl.window_rule({
    name  = "blueman-manager-float",
    match = { class = "blueman-manager" },
    float = true,
})

-- dropdown terminal (Super+T): the special workspace "term" starts its own
-- kitty when it opens empty, floating across the top
hl.on("workspace.created", function(ws)
    if ws and ws.is_empty and (ws.name == "special:term" or ws.addressable_name == "special:term") then
        hl.exec_cmd("kitty --class console-dropdown")
    end
end)
hl.window_rule({
    name  = "dropdown-terminal",
    match = { class = "console-dropdown" },
    workspace = "special:term",
    float = true,
    size  = { "monitor_w * 0.75", "monitor_h * 0.6" },
    move  = { "monitor_w * 0.125", 60 },
})

-- system monitor windows (btop, fastfetch previews)
hl.window_rule({
    name  = "sysmon-float",
    match = { class = "sysmon-float" },
    float = true,
    size  = "1100 820",   -- btop needs 80 x 33 cells at the terminal font
    center = true,
})

-- ── Autostarted apps on their workspaces, quietly ──────────────
-- KeePassXC → 9 (both its Wayland and XWayland names), Discord → 10
hl.window_rule({
    name      = "keepassxc-ws9",
    match     = { class = "^(org\\.keepassxc\\.KeePassXC|keepassxc|KeePassXC)$" },
    workspace = "9 silent",
})
hl.window_rule({
    name      = "discord-ws10",
    match     = { class = "^(discord|vesktop|WebCord)$" },
    workspace = "10 silent",
})

-- ── Per-app opacity ────────────────────────────────────────────
hl.window_rule({ name = "opacity-browser",   match = { class = "^(firefox|brave-browser|chromium|zen)$" }, opacity = "0.92 0.85" })
hl.window_rule({ name = "opacity-kitty",     match = { class = "^kitty$" },                                opacity = "0.88 0.80" })
hl.window_rule({ name = "opacity-code",      match = { class = "^(code-oss|[Cc]ode)$" },                  opacity = "0.88 0.80" })
hl.window_rule({ name = "opacity-dolphin",   match = { class = "^org.kde.dolphin$" },                     opacity = "0.90 0.82" })

-- ── Picture-in-Picture ─────────────────────────────────────────
-- floats, pinned, bottom right
hl.window_rule({
    name             = "picture-in-picture",
    match            = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float            = true,
    keep_aspect_ratio = true,
    pin              = true,
    -- 20 px in (constants: the window isn't this size yet when move runs)
    move             = { "monitor_w - 660", "monitor_h - 380" },
    size             = "640 360",
})

-- ── Sticky notes ───────────────────────────────────────────────
-- notes pinned from the notes menu: small floating kittys on every workspace,
-- three slots down the right edge so they don't overlap
hl.window_rule({
    name    = "sticky-note",
    match   = { class = "^sticky-note-[0-9]+$" },
    float   = true,
    pin     = true,
    size    = "380 240",
    opacity = "0.95 0.90",
})
hl.window_rule({ name = "sticky-note-1", match = { class = "^sticky-note-1$" }, move = { "monitor_w - 400", 70 } })
hl.window_rule({ name = "sticky-note-2", match = { class = "^sticky-note-2$" }, move = { "monitor_w - 400", 330 } })
hl.window_rule({ name = "sticky-note-3", match = { class = "^sticky-note-3$" }, move = { "monitor_w - 400", 590 } })

-- ── Phone mirror / camera preview (scrcpy) ──────────────────────
-- floating, so scrcpy fits the phone's picture ("Phone · tiled" tiles instead)
hl.window_rule({
    name  = "scrcpy-float",
    match = { class = "^scrcpy$", title = "^(Phone|Webcam)$" },
    float = true,
})

-- tahoe's title bars (nothing in the other styles)
require("hyprland/hyprbars")

-- your own layout (Settings → Layouts, ~/.config/hypr/user/layout.lua)
do
    local chunk = loadfile((os.getenv("HOME") or "") .. "/.config/hypr/user/layout.lua")
    if chunk then
        local ok, t = pcall(chunk)
        if ok and type(t) == "table" then
            pcall(hl.config, t)
        end
    end
end

-- your own window rules (Settings → Keyboard & mouse), after the repo's so they win
do
    local chunk = loadfile((os.getenv("HOME") or "") .. "/.config/hypr/user/rules.lua")
    if chunk then
        local ok, fn = pcall(chunk)
        if ok and type(fn) == "function" then
            pcall(fn)
        end
    end
end

-- the workflow preset (Super + Ctrl + W) again, last, so its rules come after
-- the per-app ones; a broken one never stops the config
do
    local ok, workflows = pcall(require, "hyprland/workflows")
    local applied, err = false, workflows
    if ok then applied, err = workflows.load_saved() end
    if not applied then
        pcall(hl.notification.create, { text = "Workflow: " .. tostring(err), duration = 10000 })
    end
end
