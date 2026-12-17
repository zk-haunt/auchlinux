-- Functions the keys call.

local M = {}

-- cursor zoom (Super+Alt+scroll)
local ZOOM_MIN, ZOOM_MAX = 1.0, 16.0

local function set_zoom(factor)
    -- 1 to a sane maximum
    if factor < ZOOM_MIN then factor = ZOOM_MIN end
    if factor > ZOOM_MAX then factor = ZOOM_MAX end
    hl.config({ cursor = { zoom_factor = factor } })
end

local function current_zoom()
    local z = tonumber(hl.get_config("cursor.zoom_factor")) or ZOOM_MIN
    if z < ZOOM_MIN then z = ZOOM_MIN end
    return z
end

function M.zoom_in()
    set_zoom(current_zoom() * 2.0)
end

function M.zoom_out()
    set_zoom(current_zoom() / 2.0)
end

function M.zoom_reset()
    set_zoom(ZOOM_MIN)
end

-- game mode (Super+G): the gaming workflow preset, and back
-- game mode on (true), off (false) or the other way (nil): Super+G, and
-- game-mode.sh on|off|toggle (both shells)
function M.set_gamemode(want)
    local scripts = (os.getenv("HOME") or "") .. "/.config/hypr/scripts/"

    package.loaded["hyprland/workflows"] = nil
    local workflows = require("hyprland/workflows")
    -- the lock file keeps game mode through a reload
    local lock = workflows.gamemode_lock

    local f = io.open(lock, "r")
    local is_on = f ~= nil
    if f then f:close() end
    if want == nil then want = not is_on end
    if want == is_on then return end

    local ok, err, text
    if want then
        -- the look first: if that fails, nothing has changed
        workflows.apply("gaming")
        local w = io.open(lock, "w")
        if w then w:close() end
        text = "Performance Mode On (no effects, performance profile, do not disturb)"
    else
        -- off: back to the preset picked last; the rest goes back even if that fails
        os.remove(lock)
        local back = workflows.saved()
        ok, err = pcall(workflows.apply, back)
        text = "Back to the " .. back .. " preset"
    end
    -- the power profile and the shell's game bar go by the lock file
    hl.exec_cmd(scripts .. "system/game-mode.sh sync")
    hl.exec_cmd("notify-send -a 'Game Mode' -i 'dialog-information' -u low 'Game Mode' '" .. text .. "'")
    if ok == false then error(err, 0) end
end

function M.toggle_gamemode2()
    M.set_gamemode(nil)
end

-- mute the window in front (Super+Ctrl+M), the work in the background
function M.mute_active_window()
    local w = hl.get_active_window()
    local function q(v) return "'" .. tostring(v or ""):gsub("'", "'\\''") .. "'" end
    local home = os.getenv("HOME") or ""
    if not w then
        hl.exec_cmd(home .. "/.config/hypr/scripts/audio/mute-window.sh")
        return
    end
    hl.exec_cmd(home .. "/.config/hypr/scripts/audio/mute-window.sh " .. q(w.pid) .. " " .. q(w.class) .. " " .. q(w.title))
end

-- the next prompt style (Super+Alt+T)
function M.toggle_zsh_theme()
    hl.exec_cmd("lua " .. (os.getenv("HOME") or "") .. "/.config/hypr/scripts/look/zsh-theme.lua cycle")
end

-- move the window (Super+Shift+Ctrl+arrows): floating nudges 30 px, tiled
-- moves in the layout
function M.smart_move(dir)
    local step = 30
    local dx = (dir == "left" and -step) or (dir == "right" and step) or 0
    local dy = (dir == "up" and -step) or (dir == "down" and step) or 0
    return function()
        local w = hl.get_active_window()
        if not w then return end
        if w.floating then
            if type(w.at) ~= "table" then return end
            hl.dispatch(hl.dsp.window.move({ x = w.at.x + dx, y = w.at.y + dy }))
        else
            hl.dispatch(hl.dsp.window.move({ direction = dir }))
        end
    end
end

-- pin the window to every workspace (Super+Shift+P), floating it first
function M.pin_window()
    local w = hl.get_active_window()
    if not w then return end
    if not w.pinned and not w.floating then
        hl.dispatch(hl.dsp.window.float())
    end
    hl.dispatch(hl.dsp.window.pin())
end

-- fullscreen (0) or maximise (1)
function M.fullscreen(mode)
    return function()
        hl.dispatch(hl.dsp.window.fullscreen({ mode = mode }))
    end
end

-- the same keys, the useful thing in each layout:
--   Super + J        dwindle: turn the split; master: swap with the master;
--                    scrolling: the column to the middle
--   Super + [ / ]    master: the master area smaller / bigger; scrolling: the
--                    column to the next narrower / wider width
local function current_layout()
    return hl.get_config("general.layout") or "dwindle"
end

function M.layout_main()
    local l = current_layout()
    if l == "dwindle" then
        hl.dispatch(hl.dsp.layout("togglesplit"))
    elseif l == "master" then
        hl.dispatch(hl.dsp.layout("swapwithmaster"))
    elseif l == "scrolling" then
        hl.dispatch(hl.dsp.layout("center"))
    end
end

function M.layout_size(by)
    return function()
        local l = current_layout()
        if l == "master" then
            hl.dispatch(hl.dsp.layout(by > 0 and "mfact +0.05" or "mfact -0.05"))
        elseif l == "scrolling" then
            hl.dispatch(hl.dsp.layout(by > 0 and "colresize +conf" or "colresize -conf"))
        end
    end
end

-- for the other modules
_G.luafunctions = M

return M
