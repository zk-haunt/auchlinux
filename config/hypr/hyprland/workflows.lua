-- Workflow presets (Super + Ctrl + W) on top of the desktop style's look
-- (Ctrl + Alt + W), sent as one hl.config. hl.config can't unset, so every
-- look and preset states every field any of them touches, and switching in
-- any order lands on what was picked. A style's look may only set fields
-- onmeds' look states, so going back to onmeds always undoes it.

local M = {}

local HOME = os.getenv("HOME") or ""

-- layers the presets change ("auch-*" are the shell's)
local LAYERS = "^(rofi|notifications|logout_dialog|auch-.*)$"
local LAYERS_GAMING = "^(rofi|notifications|logout_dialog|auch-.*|.*www-daemon)$"

-- ── Looks ──────────────────────────────────────────────────────────────────
-- onmeds' look matches anim.lua (change both together); the other styles'
-- are config/hypr/styles/<name>.lua, read fresh each time
local MATERIAL = {
    general    = { gaps_in = 5, gaps_out = 10, border_size = 2 },
    decoration = {
        rounding = 10,
        -- stated so a style may change them and onmeds' puts them back
        rounding_power = 2,
        active_opacity = 0.96,
        inactive_opacity = 0.88,
        fullscreen_opacity = 1.0,
        -- (stated so the chunky preset's shadow can be undone)
        shadow = { enabled = true, range = 10, render_power = 4, offset = { 0, 0 }, color = 0x66000000 },
        -- (stated so eclipse's own can be undone)
        blur   = { enabled = true, xray = false, size = 8, passes = 3 },
    },
    animations = { enabled = true },
    -- (stated so gaming's direct scanout and VRR are undone)
    render = { direct_scanout = 0 },
    misc = { vrr = 0 },
}

M.styles_dir = HOME .. "/.config/hypr/styles"

-- onmeds with square corners (Settings → Appearance → Corners): square
-- windows, a thinner border (window-shape.sh writes it)
M.shape_state = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/auch/window-shape"
local SQUARE = {
    general    = { border_size = 1 },
    decoration = { rounding = 0 },
}

function M.window_shape()
    local f = io.open(M.shape_state, "r")
    local shape = f and f:read("l")
    if f then f:close() end
    return shape == "square" and "square" or "round"
end
-- written by change-style.sh once apply_style worked
M.style_state = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/auch/style"

-- a list (a gradient's colours) is replaced whole, not merged
local function is_list(t)
    return type(t) == "table" and t[1] ~= nil
end

-- over laid on t, as a new table
local function merged(t, over)
    local r = {}
    for k, v in pairs(t) do
        r[k] = type(v) == "table" and merged(v, nil) or v
    end
    for k, v in pairs(over or {}) do
        if type(v) == "table" and type(r[k]) == "table" and not is_list(v) then
            r[k] = merged(r[k], v)
        else
            r[k] = type(v) == "table" and merged(v, nil) or v
        end
    end
    return r
end

local extra_field

-- style `name`'s look over onmeds', or nil and why
local function load_look(name)
    if type(name) ~= "string" or not name:match("^[a-z]+$") then
        return nil, "not a style name: " .. tostring(name)
    end
    if name == "onmeds" then
        return merged(MATERIAL, M.window_shape() == "square" and SQUARE or nil)
    end
    local chunk, err = loadfile(M.styles_dir .. "/" .. name .. ".lua")
    if not chunk then return nil, err end
    local ok, look = pcall(chunk)
    if not ok then return nil, tostring(look) end
    if type(look) ~= "table" then return nil, name .. ".lua doesn't return a table" end
    local extra = extra_field(look, MATERIAL)
    if extra then
        return nil, name .. " sets " .. extra .. ", which onmeds' look doesn't state (or states differently), so going back couldn't undo it"
    end
    return merged(MATERIAL, look)
end

-- the first field of `look` that `base` lacks or shapes differently
function extra_field(look, base, prefix)
    for k, v in pairs(look) do
        local path = prefix and (prefix .. "." .. k) or tostring(k)
        local b = base and base[k]
        if b == nil then return path end
        if (type(v) == "table") ~= (type(b) == "table") then return path end
        if type(v) == "table" and not is_list(v) then
            local deeper = extra_field(v, b, path)
            if deeper then return deeper end
        end
    end
    return nil
end

-- the style picked last; onmeds if none, or if its look doesn't load
function M.current_style()
    local f = io.open(M.style_state, "r")
    local name = f and f:read("l")
    if f then f:close() end
    if name and load_look(name) then
        return name
    end
    return "onmeds"
end

-- ── Presets ────────────────────────────────────────────────────────────────
local FLAT = {
    general    = { gaps_in = 0, gaps_out = 0, border_size = 1 },
    decoration = {
        rounding = 0,
        active_opacity = 1,
        inactive_opacity = 1,
        fullscreen_opacity = 1,
        shadow = { enabled = false },
        blur   = { enabled = false, xray = true },
    },
    animations = { enabled = false },
}

M.presets = {
    default = {
        icon = "",
        description = "Balanced: the style as it is (gaps, blur, shadows, animations)",
        over = {},
        -- nil opacity: no forced-opaque rule
        opaque = false,
        layer  = { namespace = LAYERS, blur = true, no_anim = false },
    },

    gaming = {
        icon = "",
        description = "Performance: no blur, shadows, gaps or animations",
        -- and fullscreen games straight to the screen (direct scanout), with
        -- adaptive sync where the screen has it
        over = merged(FLAT, { render = { direct_scanout = 2 }, misc = { vrr = 2 } }),
        opaque = true,
        layer  = { namespace = LAYERS_GAMING, blur = false, no_anim = true },
    },

    powersaver = {
        icon = "",
        description = "Minimum power: all effects off, readability kept",
        over = FLAT,
        opaque = true,
        layer  = { namespace = LAYERS, blur = false, no_anim = true },
    },

    snappy = {
        icon = "\u{F04C5}",
        description = "Snappy: square corners, no gaps, no animations",
        -- blur, shadows and opacity stay the style's
        over = {
            general    = { gaps_in = 0, gaps_out = 0, border_size = 1 },
            decoration = { rounding = 0 },
            animations = { enabled = false },
        },
        opaque = false,
        layer  = { namespace = LAYERS, blur = true, no_anim = false },
    },

    compact = {
        icon = "\u{F0A5E}",
        description = "Compact: square corners, no gaps, a thin border; animations, blur and shadows stay",
        over = {
            general    = { gaps_in = 0, gaps_out = 0, border_size = 1 },
            decoration = { rounding = 0 },
        },
        opaque = false,
        layer  = { namespace = LAYERS, blur = true, no_anim = false },
    },

    chunky = {
        icon = "\u{F01A7}",
        description = "Chunky: a solid shadow under each window, like a raised tile",
        -- a hard shadow under a thick border: windows like keys
        over = {
            general    = { border_size = 3 },
            decoration = { shadow = { enabled = true, range = 0, render_power = 1, offset = { 0, 7 }, color = 0xe0101010 } },
        },
        opaque = false,
        layer  = { namespace = LAYERS, blur = true, no_anim = false },
    },

    editing = {
        icon = "",
        description = "Writing/editing: blur on, fully opaque for true colour",
        -- opaque, for accurate colours
        over = {
            decoration = { active_opacity = 1, inactive_opacity = 1, fullscreen_opacity = 1 },
        },
        opaque = true,
        layer  = { namespace = LAYERS, blur = true, no_anim = false },
    },
}

-- rule names are reused, so applying again replaces rather than stacks
local OPAQUE_RULE = "workflow_opaque"
local LAYER_RULE  = "workflow_layer"

function M.list()
    -- `default` first: it's the reset
    return { "default", "gaming", "powersaver", "snappy", "compact", "chunky", "editing" }
end

-- Preset `name` over the look of `style` (the current style when nil).
function M.apply(name, style)
    local p = M.presets[name]
    if not p then
        -- error(), not return: only a raised error reaches `hyprctl eval`
        error("unknown workflow: " .. tostring(name), 0)
    end
    style = style or M.current_style()
    local look, why = load_look(style)
    if not look then
        error("style " .. tostring(style) .. ": " .. tostring(why), 0)
    end

    hl.config(merged(look, p.over))

    -- every window opaque: one rule, its value flipped (rules can't be deleted)
    hl.window_rule({
        name    = OPAQUE_RULE,
        match   = { class = "(.*)" },
        opaque  = p.opaque and true or false,
    })

    -- the blur's alpha cut-off must be on the last rule that turns blur on
    -- (else see-through shell windows blur whole); the wallpaper picker's
    -- fainter glass gets a lower one
    hl.layer_rule({
        name         = LAYER_RULE,
        match        = { namespace = p.layer.namespace },
        blur         = p.layer.blur,
        ignore_alpha = 0.2,
        no_anim      = p.layer.no_anim,
    })
    hl.layer_rule({
        name         = LAYER_RULE .. "_wallpaper",
        match        = { namespace = "^auch-wallpaper$" },
        blur         = p.layer.blur,
        ignore_alpha = 0.05,
    })
    -- the eclipse shell's layers (Quickshell's default namespace)
    hl.layer_rule({
        name         = LAYER_RULE .. "_eclipse",
        match        = { namespace = "^quickshell$" },
        blur         = p.layer.blur,
        ignore_alpha = 0.45,
        no_anim      = true,
    })
    -- Cypher's desktop HUD: never blurred (a whole-screen layer blur stutters)
    hl.layer_rule({
        name         = LAYER_RULE .. "_hud",
        match        = { namespace = "^auch-hud$" },
        blur         = false,
    })

    return string.format("%s: %s", name, p.description)
end

-- the workflow picked last, applied again on every reload
M.state = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/hypr/workflow"

-- the runtime folder ($XDG_RUNTIME_DIR, else /run/user/<uid>; never /tmp)
local function runtime_dir()
    local dir = os.getenv("XDG_RUNTIME_DIR")
    if dir and dir ~= "" then return dir end
    local uid
    local f = io.open("/proc/self/status", "r")
    if f then
        for line in f:lines() do
            uid = line:match("^Uid:%s+(%d+)")
            if uid then break end
        end
        f:close()
    end
    -- no uid: game mode just isn't kept
    return "/run/user/" .. (uid or "unknown")
end

-- game mode is on while this exists: kept through a reload, not a new start
local instance = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
M.gamemode_lock = runtime_dir() .. "/hypr/" .. ((instance and instance:match("^[%w_%-%.]+$")) and (instance .. "/") or "") .. "gamemode.lck"

-- the preset picked last, "default" if none
function M.saved()
    local f = io.open(M.state, "r")
    local name = f and f:read("l")
    if f then f:close() end
    if name and M.presets[name] then
        return name
    end
    return "default"
end

-- gaming while game mode is on, else the saved preset
function M.active()
    local f = io.open(M.gamemode_lock, "r")
    if f then
        f:close()
        return "gaming"
    end
    return M.saved()
end

-- style `name` with the active preset over it (Ctrl + Alt + W)
function M.apply_style(name)
    local look, why = load_look(name)
    if not look then
        error("style " .. tostring(name) .. ": " .. tostring(why), 0)
    end
    return M.apply(M.active(), name)
end

-- on every reload: the style and preset again (onmeds with default needs nothing)
function M.load_saved()
    local style = M.current_style()
    local name = M.active()
    -- (anim.lua already set onmeds' round look)
    if style == "onmeds" and name == "default" and M.window_shape() ~= "square" then
        return true
    end
    return pcall(M.apply, name, style)
end

return M
