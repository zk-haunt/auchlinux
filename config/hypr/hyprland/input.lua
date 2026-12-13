-- Keyboard, mouse, touchpad and gestures. Settings → Keyboard & mouse keeps
-- your changes in ~/.config/hypr/user/input.lua, read last.
hl.config({
    input = {
        kb_layout  = "us",
        kb_variant = "",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        follow_mouse = 1,

        sensitivity = 0, -- -1 to 1

        touchpad = {
            natural_scroll = true,
        },
    },
})

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace"
})

hl.gesture({
    fingers = 4,
    direction = "up",
    action = "cursor_zoom",
    zoom_level = 1.5,
    mode = "mult"
})

hl.gesture({
    fingers = 4,
    direction = "down",
    action = "cursor_zoom",
    zoom_level = -1.5,
    mode = "mult"
})

-- four fingers left: the magic pen
hl.gesture({
    fingers = 4,
    direction = "left",
    action = function() hl.exec_cmd("~/.config/hypr/scripts/auch-shell.sh region search") end
})

-- yours (loadfile: saving it reloads nothing, the shell applies it live)
do
    local chunk = loadfile((os.getenv("HOME") or "") .. "/.config/hypr/user/input.lua")
    if chunk then
        local ok, t = pcall(chunk)
        if ok and type(t) == "table" then
            pcall(hl.config, { input = t })
        end
    end
end
