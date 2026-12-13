-- macOS-style title bars in the tahoe style. hyprbars.sh loads the plugin
-- for tahoe and unloads it for the others (build it once: hyprbars.sh build).
-- Close, minimise into the dock and zoom on the left; the title centred; the
-- bar in the wallpaper's background colour.

local bars = hl.plugin and hl.plugin.hyprbars
if not bars then
    return
end

local colors = require("hyprland/colors")
local home = os.getenv("HOME") or ""
local state = os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")

-- dark or light (wall-menu.sh mode), for the title's colour
local dark = true
local f = io.open(state .. "/auch/theme-mode", "r")
if f then
    dark = (f:read("l") or "dark") ~= "light"
    f:close()
end

-- matugen's background, opaque
local bg = (colors.background or "rgba(131318ee)"):gsub("^rgba%((%x%x%x%x%x%x)%x%x%)$", "rgba(%1ff)")

local ZOOM = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']]

hl.config({
    plugin = {
        hyprbars = {
            bar_height = 30,
            bar_color = bg,
            ["col.text"] = dark and "rgba(e6e1e9ff)" or "rgba(1c1b20ff)",
            bar_text_font = "Inter",
            bar_text_size = 11,
            bar_text_weight = 500,
            bar_text_align = "center",
            bar_buttons_alignment = "left",
            bar_padding = 13,
            bar_button_padding = 8,
            bar_part_of_window = true,
            bar_precedence_over_border = true,
            icon_on_hover = true,
            inactive_button_color = dark and "rgba(5a5a5eff)" or "rgba(c8c8ccff)",
            on_double_click = ZOOM,
        },
    },
})

-- left to right, as macOS has them
bars.add_button({
    bg_color = "rgb(ff5f57)",
    fg_color = "rgb(4d0000)",
    size = 12,
    icon = "×",
    action = "hyprctl dispatch 'hl.dsp.window.close()'",
})
bars.add_button({
    bg_color = "rgb(febc2e)",
    fg_color = "rgb(995700)",
    size = 12,
    icon = "−",
    action = "qs -c auch ipc call dock minimize",
})
bars.add_button({
    bg_color = "rgb(28c840)",
    fg_color = "rgb(006500)",
    size = 12,
    icon = "+",
    action = ZOOM,
})
