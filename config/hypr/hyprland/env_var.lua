-- Environment for everything Hyprland starts.

-- cursor: Bibata at 24 px, or the theme and size picked in gtk-theme-picker.sh
-- (~/.config/hypr/user/cursor and cursor-size)
local function user_file(name)
    local f = io.open((os.getenv("HOME") or "") .. "/.config/hypr/user/" .. name, "r")
    local line = f and f:read("l")
    if f then f:close() end
    return line
end
local cursor = "Bibata-Modern-Ice"
local name = user_file("cursor")
if name and name:match("^[%w%._%- ]+$") then cursor = name end
local size = tonumber(user_file("cursor-size") or "")
size = (size and size >= 8 and size <= 128) and tostring(math.floor(size)) or "24"
hl.env("XCURSOR_SIZE", size)
hl.env("HYPRCURSOR_SIZE", size)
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
