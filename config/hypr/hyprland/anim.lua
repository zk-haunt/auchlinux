-- Look and feel: gaps, borders, blur, and the animation preset.
local colors = require("hyprland/colors")

-- the blur's grain (Settings → Display → Grain), 0 to 0.3
local function grain()
    local f = io.open((os.getenv("HOME") or "") .. "/.local/state/auch/grain", "r")
    if not f then
        return 0.02
    end
    local v = tonumber(f:read("l") or "")
    f:close()
    if not v then
        return 0.02
    end
    return math.max(0, math.min(0.3, v))
end

-- the focused window's ring: accent into secondary, tertiary, accent or
-- "#rrggbb" (Settings → Display → Window ring)
local function ringSecond()
    local f = io.open((os.getenv("HOME") or "") .. "/.local/state/auch/ring-second", "r")
    local v = f and f:read("l") or ""
    if f then
        f:close()
    end
    if v == "tertiary" and colors.tertiary then
        return colors.tertiary
    elseif v == "accent" then
        return colors.primary
    elseif v:match("^#%x%x%x%x%x%x$") then
        return "rgba(" .. v:sub(2) .. "ee)"
    end
    return colors.secondary
end

hl.config({
    general = {
        gaps_in  = 5,
        gaps_out = 10,

        border_size = 2,

        col = {
            active_border   = { colors = {colors.primary, ringSecond()}, angle = 45 },
            inactive_border = colors.inactive,
        },

        resize_on_border = true,

        allow_tearing = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 10,
        rounding_power = 2,

        active_opacity   = 0.96,
        inactive_opacity = 0.88,

        shadow = {
            enabled      = true,
            range        = 10,
            render_power = 4,
            color        = 0x66000000,
        },

        blur = {
            enabled           = true,
            size              = 8,
            passes            = 3,
            ignore_opacity    = true,
            noise             = grain(),
            contrast          = 1.0,
            xray              = false,
            new_optimizations = true,
            vibrancy          = 0.2,
        },
    },

    animations = {
        enabled = true,
    },
})

-- the animation preset (Super + Ctrl + A), SmoothSnap by default; a broken
-- one never stops the rest of the config loading
do
    local ok, presets = pcall(require, "hyprland/animpresets")
    local applied, err = false, presets
    if ok then applied, err = presets.load_saved() end
    if not applied then
        pcall(hl.notification.create, { text = "Animations: " .. tostring(err), duration = 10000 })
    end
end

-- layouts
hl.config({
    dwindle = {
        preserve_split = true,
    },
})

hl.config({
    master = {
        new_status = "master",
    },
})

hl.config({
    scrolling = {
        fullscreen_on_one_column = true,
    },
})
