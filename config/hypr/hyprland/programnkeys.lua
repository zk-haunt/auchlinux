-- Programs and keybinds. A bind's trailing comment is its name in the
-- keybinds sheet (keybindings-hint.py).

local terminal    = "kitty"
local fileManager = "dolphin"
-- the shell's launcher
local menu        = "~/.config/hypr/scripts/auch-shell.sh card launcher"
local TerminalEmulator = "kitty"

-- ── Keybinds ───────────────────────────────────────────────────

local mainMod = "SUPER"

hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(terminal))
local closeWindowBind = hl.bind(mainMod .. " + SHIFT + q", hl.dsp.window.close())
-- hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || (command -v uwsm >/dev/null 2>&1 && uwsm check is-active && uwsm stop || hyprctl dispatch 'hl.dsp.exit()')"))
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("qs -c auch ipc call dock minimize")) -- tahoe: the window into the dock
hl.bind(mainMod .. " + CTRL + Escape", hl.dsp.exec_cmd("test \"$(qs -c auch ipc call lock status 2>/dev/null)\" = locked || ~/.config/hypr/scripts/auch-shell.sh restart"))   -- restart the shell (never while locked)
hl.bind("CTRL + Escape", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh toggle"))
hl.bind(mainMod .. " + Backspace", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card power"))   -- the shell's power menu
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + ALT + E", hl.dsp.exec_cmd(terminal .. " --class yazi -e yazi"))  -- terminal file manager
hl.bind(mainMod .. " + K", hl.dsp.exec_cmd("keepassxc"))
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card calc"))   -- the shell's calculator (qalc)
hl.bind(mainMod .. " + Y", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card games"))  -- the games (impasto's eleven; Super+G is game mode)
hl.bind(mainMod .. " + F", luafunctions.fullscreen(0))
hl.bind(mainMod .. " + CTRL + F", luafunctions.fullscreen(1))
hl.bind(mainMod .. " + W", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card clipboard"))        -- the shell's clipboard history
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + J", luafunctions.layout_main)             -- dwindle: turn the split; master: swap with master; scrolling: centre the column
hl.bind(mainMod .. " + bracketleft", luafunctions.layout_size(-1))  -- master area / column narrower
hl.bind(mainMod .. " + bracketright", luafunctions.layout_size(1))  -- master area / column wider

-- nightlight
hl.bind(mainMod .. " + N",             hl.dsp.exec_cmd("~/.config/hypr/scripts/nightlight.sh toggle"))
hl.bind(mainMod .. " + SHIFT + N",     hl.dsp.exec_cmd("~/.config/hypr/scripts/nightlight.sh warmer"))
hl.bind(mainMod .. " + ALT + N",       hl.dsp.exec_cmd("~/.config/hypr/scripts/nightlight.sh cooler"))
hl.bind(mainMod .. " + SHIFT + G",       hl.dsp.exec_cmd("~/.config/hypr/scripts/nightlight.sh gamma-down"))
hl.bind(mainMod .. " + ALT + G",     hl.dsp.exec_cmd("~/.config/hypr/scripts/nightlight.sh gamma-up"))

hl.bind(mainMod .. " + CTRL + N",      hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh todo"))  -- add a to-do (the clock card, To Do tab)
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("~/.config/hypr/scripts/lock.sh"))   -- the shell's lock screen (lock.sh)
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card wallpaper"))  -- wallpaper picker
hl.bind(mainMod .. " + T", hl.dsp.workspace.toggle_special("term")) -- dropdown terminal (the special workspace "term")
hl.bind(mainMod .. " + SHIFT + P", luafunctions.pin_window)   -- pin/unpin: on every workspace
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card colorpicker || hyprpicker -a -f hex"))  -- colour picker (hyprpicker without the shell)
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card kill"))  -- kill mode: click a window, then again
hl.bind(mainMod .. " + ALT + C", hl.dsp.exec_cmd("~/.config/hypr/scripts/camera-menu.sh"))  -- camera menu
hl.bind(mainMod .. " + ALT + A", hl.dsp.exec_cmd("~/.config/hypr/scripts/mirror.sh"))   -- phone screen mirror (scrcpy)
hl.bind(mainMod .. " + ALT + L", hl.dsp.exec_cmd("~/.config/hypr/scripts/localsend.sh"))  -- LocalSend
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("kitty --class sysmon-float -o remember_window_size=no -o initial_window_width=1024 -o initial_window_height=768 -e btop"))
hl.bind(mainMod .. " + ALT + T", luafunctions.toggle_zsh_theme)  -- next prompt style

-- Hypr3D (hyprpm plugin): walk around the workspace in 3D, on/off  (SUPER + ALT + 3)
-- Inside 3D: mouse looks, WASD moves, Space/Shift up/down, Super + Left Alt switches
-- between moving and typing into windows. Press it again to go back to 2D.
-- hl.bind(mainMod .. " + ALT + 3", luafunctions.toggle_hypr3d)
-- Hypr3D world picker  : a menu of worlds, loads the pick live (SUPER + H, or SUPER + CTRL + 3)
-- hl.bind(mainMod .. " + H", hl.dsp.exec_cmd("~/.config/hypr/scripts/hypr3d-world.sh"))
-- hl.bind(mainMod .. " + CTRL + 3", hl.dsp.exec_cmd("~/.config/hypr/scripts/hypr3d-world.sh"))

hl.bind(mainMod .. " + ALT + 3", hl.dsp.exec_cmd("~/.config/hypr/scripts/hyprwalk.sh toggle")) -- hyprwalk: your windows in a 3D world (WASD walks, Esc leaves)
hl.bind(mainMod .. " + SHIFT + H", hl.dsp.exec_cmd("~/.config/hypr/scripts/hyprwalk.sh map")) -- hyprwalk's world
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("~/.config/hypr/scripts/gtk-theme-picker.sh")) -- GTK, icon and cursor theme, and font

-- app groups
hl.bind(mainMod .. " + ALT + W", hl.dsp.exec_cmd("~/.config/hypr/scripts/workflow-manager.sh"))

-- screen shaders
hl.bind(mainMod .. " + ALT + S", hl.dsp.exec_cmd("~/.config/hypr/scripts/shader-picker.sh"))

-- magic pen: pick anything on screen, search its words or picture
hl.bind(mainMod .. " + CTRL + S", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh region search"))
hl.bind(mainMod .. " + ALT + SHIFT + T", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh region translate"))   -- translate the screen: pick an area, its words in your language
hl.bind(mainMod .. " + ALT + K", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh keys"))   -- keypress display: the keys you press, on screen (showmethekey)

-- music
hl.bind(mainMod .. " + ALT + M", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card media"))
-- the readers (anime, manga, novels): kept out of the repo
-- hl.bind(mainMod .. " + SHIFT + M", hl.dsp.exec_cmd("~/.config/readers/readers.sh"))
-- recognise the music playing (songrec)
hl.bind(mainMod .. " + ALT + SHIFT + M", hl.dsp.exec_cmd("~/.config/hypr/scripts/music-recognize.sh"))

-- quick apps
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card apps"))
-- pie menu (your rings in ~/.config/auch/pie.json)
hl.bind(mainMod .. " + mouse:274", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card pie"))

hl.bind(mainMod .. " + grave", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card gamebar")) -- game bar via "super `"

hl.bind(mainMod .. " + CTRL + K", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh osk"))  -- on-screen keyboard

-- drop shelf
hl.bind(mainMod .. " + ALT + Z", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card shelf"))

hl.bind(mainMod .. " + CTRL + T", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card themes"))  -- colour schemes

-- screens: laptop only, duplicate, extend, other only, saved
hl.bind(mainMod .. " + CTRL + D", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card screens"))   -- screens: laptop only, duplicate, extend, saved arrangements

-- a picture pinned over everything
hl.bind(mainMod .. " + ALT + I", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh pin toggle"))   -- pinned picture: show or hide (pins the clipboard's picture if none)
hl.bind(mainMod .. " + ALT + SHIFT + I", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh pin through"))   -- pinned picture: clicks pass through it, or not

-- bottom hub
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh bottom"))

-- desktop widgets
hl.bind(mainMod .. " + SHIFT + D", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh widgets"))

-- passthrough (Super+Escape, again to leave): every key goes to the app in
-- front (VMs, remote desktops, games). The bar shows a pill while it's on.
-- Stuck: hyprctl dispatch 'hl.dsp.submap("reset")'
hl.bind(mainMod .. " + Escape", hl.dsp.submap("passthrough"))
hl.define_submap("passthrough", function()
    hl.bind(mainMod .. " + Escape", hl.dsp.submap("reset"), { dont_inhibit = true })
end)

-- settings
hl.bind(mainMod .. " + S", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh settings"))
-- snippets: texts and links to copy again
hl.bind(mainMod .. " + I", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card snippets"))
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh snippet"))   -- the text selected anywhere, as a new snippet
-- window info
hl.bind(mainMod .. " + CTRL + I", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card windowinfo"))
-- file finder
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card files"))
hl.bind(mainMod .. " + ALT + D", hl.dsp.exec_cmd("~/.config/hypr/scripts/rofi-web-search.sh"))
-- game mode
hl.bind(mainMod .. " + G", luafunctions.toggle_gamemode2)
hl.bind(mainMod .. " + comma", hl.dsp.exec_cmd("~/.config/hypr/scripts/glyph-picker.sh"))
hl.bind(mainMod .. " + period", hl.dsp.exec_cmd("~/.config/hypr/scripts/emoji-picker.sh"))
-- notifications and controls
hl.bind(mainMod .. " + Z", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card notifications"))
hl.bind(mainMod .. " + SHIFT + Z", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card controls"))
-- the keybinds sheet
hl.bind(mainMod .. " + slash", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card keybinds || python3 ~/.config/hypr/scripts/keybindings-hint.py"))

-- ── Screenshots ────────────────────────────────────────────────
-- grim + slurp, marked up in satty (none work on the lock screen)
hl.bind(mainMod .. " + CTRL + P", hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot_lol.sh sf"))  -- snip an area / click a window, screen frozen first
hl.bind("Print",                  hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot_lol.sh m"))   -- this monitor
hl.bind(mainMod .. " + Print",    hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot_lol.sh p"))   -- all monitors
hl.bind("ALT + Print",            hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot_lol.sh w"))   -- the window in focus, no clicking (as Windows' Alt+PrtSc)
hl.bind(mainMod .. " + O",        hl.dsp.exec_cmd("~/.config/hypr/scripts/screenshot_lol.sh sc"))  -- OCR: pick a region, copy its TEXT to clipboard
hl.bind(mainMod .. " + Q",        hl.dsp.exec_cmd("~/.config/hypr/scripts/qr-menu.sh"))  -- QR: scan one on the screen, or make one from text or a link
-- the shell's screen picker: a box, a loop or a window, then Lens, Text,
-- QR, Copy, Edit or Record (slurp without the shell)
hl.bind(mainMod .. " + CTRL + SHIFT + P", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh region edit || ~/.config/hypr/scripts/screenshot_lol.sh s"))  -- the picker, on Edit (its bar has the rest)
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh region copy || ~/.config/hypr/scripts/screenshot_lol.sh sf"))  -- snip, as Windows' Win+Shift+S: pick an area, it goes to the clipboard
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh region record || ~/.config/hypr/scripts/screenrecord.sh --area"))  -- record: pick an area (end-4's key)
hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh region lens || ~/.config/hypr/scripts/screenshot_lol.sh lens"))  -- Google Lens: pick a region, confirm, see what it finds (end-4's key)
hl.bind(mainMod .. " + ALT + R", hl.dsp.exec_cmd("~/.config/hypr/scripts/screenrecord.sh"))
hl.bind(mainMod .. " + ALT + SHIFT + R", hl.dsp.exec_cmd("~/.config/hypr/scripts/screenrecord.sh --fullscreen"))
-- dictation (offline): hold and talk, or tap twice (`dictate.sh setup` once)
hl.bind(mainMod .. " + ALT + V", hl.dsp.exec_cmd("~/.config/hypr/scripts/dictate.sh toggle"))  -- dictation: hold and talk, let go to type it
hl.bind(mainMod .. " + ALT + V", hl.dsp.exec_cmd("~/.config/hypr/scripts/dictate.sh release"), { release = true })
-- save the last minute
hl.bind(mainMod .. " + CTRL + R", hl.dsp.exec_cmd("~/.config/hypr/scripts/replay.sh save"))

-- zoom
hl.bind(mainMod .. " + ALT + mouse_down", luafunctions.zoom_in)
hl.bind(mainMod .. " + ALT + mouse_up",   luafunctions.zoom_out)
hl.bind(mainMod .. " + ALT + 0",          luafunctions.zoom_reset)

-- focus
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- move the window: floating nudges 30 px, tiled moves in the layout
hl.bind(mainMod .. " + SHIFT + CONTROL + left",  luafunctions.smart_move("left"))
hl.bind(mainMod .. " + SHIFT + CONTROL + right", luafunctions.smart_move("right"))
hl.bind(mainMod .. " + SHIFT + CONTROL + up",    luafunctions.smart_move("up"))
hl.bind(mainMod .. " + SHIFT + CONTROL + down",  luafunctions.smart_move("down"))

-- workspaces 1-10, and moving the window there
for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key,             hl.dsp.focus({ workspace = i}))
    hl.bind(mainMod .. " + SHIFT + " .. key,     hl.dsp.window.move({ workspace = i }))
end

-- the scratchpad: show it, or send the window there
hl.bind(mainMod .. " + minus",         hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + minus", hl.dsp.window.move({ workspace = "special:magic" }))

-- ── Overview & switcher ────────────────────────────────────────
-- the shell's overview: live workspaces, drag a window to move it
hl.bind(mainMod .. " + Tab",   hl.dsp.global("quickshell:overview"))
-- left sidebar: AI chat and a booru
hl.bind(mainMod .. " + A",     hl.dsp.exec_cmd("~/.config/hypr/scripts/auch-shell.sh card ai"))
-- Alt-Tab (global shortcuts, so letting go of Alt is never missed)
hl.bind("ALT + Tab",           hl.dsp.global("quickshell:alttab"))
hl.bind("ALT + SHIFT + Tab",   hl.dsp.global("quickshell:alttab-back"))

-- updates
hl.bind(mainMod .. " + U", hl.dsp.exec_cmd("~/.config/hypr/scripts/update-checker.sh"))

-- scroll through workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- drag and resize windows
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- volume and brightness keys
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("~/.config/hypr/scripts/volume.sh up"),       { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("~/.config/hypr/scripts/volume.sh down"),     { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("~/.config/hypr/scripts/volume.sh mute"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("~/.config/hypr/scripts/volume.sh mic-mute"), { locked = true, repeating = true })
hl.bind(mainMod .. " + CTRL + M", luafunctions.mute_active_window)
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("~/.config/hypr/scripts/brightness.sh up"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("~/.config/hypr/scripts/brightness.sh down"), { locked = true, repeating = true })
hl.bind(mainMod .. " + SHIFT + F1", hl.dsp.exec_cmd("~/.config/hypr/scripts/brightness.sh min"), { locked = true })
hl.bind(mainMod .. " + SHIFT + F2", hl.dsp.exec_cmd("~/.config/hypr/scripts/brightness.sh max"), { locked = true })

-- media keys
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("~/.config/hypr/scripts/media.sh next"),       { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("~/.config/hypr/scripts/media.sh play-pause"), { locked = true })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("~/.config/hypr/scripts/media.sh play-pause"), { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("~/.config/hypr/scripts/media.sh previous"),   { locked = true })

-- ── Pickers ────────────────────────────────────────────────────
-- animation preset
hl.bind(mainMod .. " + CTRL + A",      hl.dsp.exec_cmd("~/.config/hypr/scripts/change-animation.sh"))
-- lock screen look (a 5 s test lock)
hl.bind(mainMod .. " + SHIFT + L",     hl.dsp.exec_cmd("~/.config/hypr/scripts/change-lockscreen.sh"))
-- workflow preset
hl.bind(mainMod .. " + CTRL + W",      hl.dsp.exec_cmd("~/.config/hypr/scripts/change-workflow.sh"))
-- desktop style
hl.bind("CTRL + ALT + W",              hl.dsp.exec_cmd("~/.config/hypr/scripts/change-style.sh"))
-- Steam games
hl.bind(mainMod .. " + CTRL + G",      hl.dsp.exec_cmd("~/.config/hypr/scripts/rofi-steam-launcher.sh"))


