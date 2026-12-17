-- Screens.

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1",
})
-- each screen's scale, mode, position, off or mirror from Settings → Display
-- (NAME=VALUE files in ~/.local/state/auch/monitor-*)
do
    local dir = (os.getenv("HOME") or "") .. "/.local/state/auch/"
    local mons = {}
    local function read(file, key, pattern)
        local f = io.open(dir .. file, "r")
        if not f then return end
        for line in f:lines() do
            local name, value = line:match("^([%w%-_%.]+)=(.+)$")
            if name and value:match(pattern) then
                mons[name] = mons[name] or {}
                mons[name][key] = value
            end
        end
        f:close()
    end
    read("monitor-scales", "scale", "^[%d%.]+$")
    read("monitor-modes", "mode", "^%d+x%d+@[%d%.]+$")
    read("monitor-positions", "position", "^%-?%d+x%-?%d+$")
    read("monitor-off", "off", "^1$")
    read("monitor-mirror", "mirror", "^[%w%-_%.]+$")
    -- never every screen off
    local plugged = hl.get_monitors({ all = true }) or {}
    local lit = 0
    for _, m in ipairs(plugged) do
        if not (mons[m.name] and mons[m.name].off) then lit = lit + 1 end
    end
    local offOk = #plugged == 0 or lit > 0
    for name, m in pairs(mons) do
        if m.off and offOk then
            hl.monitor({ output = name, disabled = true })
        else
            hl.monitor({
                output   = name,
                mode     = m.mode or "preferred",
                position = m.position or "auto",
                scale    = m.scale or "1",
                mirror   = m.mirror,
            })
        end
    end
end

-- a screen plugged in or out: the arrangement used last with these screens
hl.on("monitor.added", function() hl.exec_cmd("~/.config/hypr/scripts/system/display.sh auto") end)
hl.on("monitor.removed", function() hl.exec_cmd("~/.config/hypr/scripts/system/display.sh auto") end)
