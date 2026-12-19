-- eclipse: the windows as eclipse draws them (32 px corners, no border, small
-- gaps, opaque, a soft shadow in its theme's colour, no blur). eclipse's own
-- Settings write ~/.local/state/auch/eclipse/userprefs.lua and its colours to
-- hypr-colors.lua; without them, its shipped defaults.
-- Only fields onmeds' look states may be set (workflows.lua loads it fresh each time).
local HOME = os.getenv("HOME") or ""
local STATE = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/auch/eclipse"
local DEFAULTS = HOME .. "/.config/quickshell/styles/eclipse/Core/Services/scripts/userprefs.default.lua"

-- a data file run in an empty environment, or nil
local function run(path, env)
    local chunk = loadfile(path, "t", env)
    if not chunk then return nil end
    local ok, value = pcall(chunk)
    return ok and value or nil
end

-- eclipse's theme colours, {} without
local colours = run(STATE .. "/hypr-colors.lua", {})
if type(colours) ~= "table" then colours = {} end

-- the table userprefs.lua hands hl.config: its Settings' file, else the defaults
local function prefs()
    for _, path in ipairs({ STATE .. "/userprefs.lua", DEFAULTS }) do
        local got
        run(path, {
            hl = { config = function(t) got = t end },
            require = function() return colours end,
        })
        if type(got) == "table" then return got end
    end
    return {}
end

local p = prefs()
local function tbl(t) return type(t) == "table" and t or {} end
local general, decoration, animations = tbl(p.general), tbl(p.decoration), tbl(p.animations)
local blur, shadow = tbl(decoration.blur), tbl(decoration.shadow)

local function num(v, default) return type(v) == "number" and v or default end
local function bool(v, default) if type(v) == "boolean" then return v end return default end
-- rgba(rrggbbaa), as the theme writes them
local function colour(v, default)
    return (type(v) == "string" and v:match("^rgba?%(%x+%)$")) and v or default
end

return {
    general = {
        gaps_in     = num(general.gaps_in, 4),
        gaps_out    = num(general.gaps_out, 8),
        border_size = num(general.border_size, 0),
    },
    decoration = {
        rounding         = num(decoration.rounding, 32),
        rounding_power   = num(decoration.rounding_power, 2),
        active_opacity   = num(decoration.active_opacity, 1.0),
        inactive_opacity = num(decoration.inactive_opacity, 1.0),
        shadow = {
            enabled      = bool(shadow.enabled, true),
            range        = num(shadow.range, 8),
            render_power = num(shadow.render_power, 3),
            color        = colour(colours.shadow, "rgba(00000073)"),
        },
        blur = {
            enabled = bool(blur.enabled, false),
            size    = num(blur.size, 6),
            passes  = num(blur.passes, 4),
        },
    },
    animations = { enabled = bool(animations.enabled, true) },
}
