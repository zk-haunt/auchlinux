-- Environment for everything Hyprland starts.

-- cursor: Bibata, or the one picked in gtk-theme-picker.sh (~/.config/hypr/user/cursor)
local cursor = "Bibata-Modern-Ice"
do
    local f = io.open((os.getenv("HOME") or "") .. "/.config/hypr/user/cursor", "r")
    local name = f and f:read("l")
    if f then f:close() end
    if name and name:match("^[%w%._%- ]+$") then cursor = name end
end
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", cursor)
hl.env("HYPRCURSOR_THEME", cursor)

-- toolkits on Wayland first
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("CLUTTER_BACKEND", "wayland")

-- session
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- Qt: no window decorations, the theme from qt6ct and Kvantum
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_STYLE_OVERRIDE", "kvantum")
