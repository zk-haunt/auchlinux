-- Animation presets (Super + Ctrl + A): config/hypr/animations/<name>.lua,
-- each { title, description, order, curves, animations }. anim.lua applies
-- the saved one at every load; change-animation.sh applies one live with
--   hyprctl eval "require('hyprland/animpresets').apply('<name>')"
--
-- Every leaf is written, not just the preset's: a leaf set once keeps its
-- values until set again, so switching would depend on the order tried. A
-- preset is resolved like Hyprland's own tree (0.56.2's AnimationTree.cpp)
-- and checked first, since hl.animation drops a bad call silently.
-- Springs ignore speed (still required, so 1); a bezier lasts speed x 100 ms.

local M = {}

local HOME = os.getenv("HOME") or ""
M.dir = HOME .. "/.config/hypr/animations"
M.state = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/hypr/animation"
M.fallback = "smoothsnap"

-- leaf, parent: parents before children.
local TREE = {
    { "global" },
    { "windows", "global" }, { "windowsIn", "windows" }, { "windowsOut", "windows" }, { "windowsMove", "windows" },
    { "layers", "global" }, { "layersIn", "layers" }, { "layersOut", "layers" },
    { "fade", "global" },
    { "fadeIn", "fade" }, { "fadeOut", "fade" }, { "fadeSwitch", "fade" }, { "fadeShadow", "fade" },
    { "fadeGlow", "fade" }, { "fadeDim", "fade" }, { "fadeDpms", "fade" },
    { "fadeLayers", "fade" }, { "fadeLayersIn", "fadeLayers" }, { "fadeLayersOut", "fadeLayers" },
    { "fadePopups", "fade" }, { "fadePopupsIn", "fadePopups" }, { "fadePopupsOut", "fadePopups" },
    { "border", "global" },
    { "borderangle", "global" }, { "shadowangle", "global" }, { "glowangle", "global" },
    { "workspaces", "global" }, { "workspacesIn", "workspaces" }, { "workspacesOut", "workspaces" },
    { "specialWorkspace", "workspaces" }, { "specialWorkspaceIn", "specialWorkspace" }, { "specialWorkspaceOut", "specialWorkspace" },
    { "zoomFactor", "global" },
    { "monitorAdded", "global" },
}
local KNOWN = {}
for _, n in ipairs(TREE) do KNOWN[n[1]] = true end

-- Hyprland's starting values; the looping gradient angles off
local START = { enabled = true, speed = 8, bezier = "default", style = "" }
local OFF = { enabled = false, speed = 1, bezier = "default", style = "" }
local OFF_BY_DEFAULT = { borderangle = true, shadowangle = true, glowangle = true }

-- Curves every preset may use without defining them.
local BUILTIN_BEZIER = { default = true, linear = true }
local BUILTIN_SPRING = { default = true }

-- nil if the style suits the leaf, else why not (Hyprland's styleValidInConfigVar)
local function style_problem(leaf, style)
    if style == nil or style == "" then return nil end
    local function popin_ok(s)
        if not s:find("%%") then return true end
        return s:match("^popin%s+%d+%%$") ~= nil
    end
    if leaf:sub(1, 6) == "window" then
        if style:sub(1, 5) == "slide" or style == "gnome" or style == "gnomed" then return nil end
        if style:sub(1, 5) == "popin" then
            if popin_ok(style) then return nil end
            return "bad popin %"
        end
        return "unknown window style"
    elseif leaf:sub(1, 10) == "workspaces" or leaf:sub(1, 16) == "specialWorkspace" then
        if style == "slide" or style == "slidevert" or style == "fade" then return nil end
        if style:sub(1, 5) == "slide" then
            if not style:find("%%") or style:match("^slide%a*%s+%d+%%$") then return nil end
            return "bad slide %"
        end
        return "unknown workspace style"
    elseif leaf:sub(-5) == "angle" then
        if style == "loop" or style == "once" then return nil end
        return "angles take loop or once"
    elseif leaf:sub(1, 6) == "layers" then
        if style == "fade" or style:sub(1, 5) == "slide" then return nil end
        if style:sub(1, 5) == "popin" then
            if popin_ok(style) then return nil end
            return "bad popin %"
        end
        return "unknown layer style"
    end
    return "this animation takes no style"
end

local function load(name)
    if type(name) ~= "string" or not name:match("^[%w_%-]+$") then
        return nil, "not a preset name: " .. tostring(name)
    end
    local chunk, err = loadfile(M.dir .. "/" .. name .. ".lua")
    if not chunk then return nil, err end
    local ok, p = pcall(chunk)
    if not ok then return nil, tostring(p) end
    if type(p) ~= "table" then return nil, "the file doesn't return a table" end
    return p
end

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

-- each preset's curves get their own names, so presets never collide
local function curve_names(name, p, problems)
    local prefix = "anim_" .. name:gsub("%-", "_") .. "_"
    local bez, spr = {}, {}
    for cn, spec in pairs(p.curves or {}) do
        if type(spec) ~= "table" then
            problems[#problems + 1] = "curve " .. cn .. ": not a table"
        elseif spec.type == "spring" then
            for _, f in ipairs({ "mass", "stiffness", "dampening" }) do
                if type(spec[f]) ~= "number" or spec[f] <= 0.5 then
                    problems[#problems + 1] = ("curve %s: %s must be a number above 0.5"):format(cn, f)
                end
            end
            spr[cn] = prefix .. cn
        else
            local pts = spec.points
            if type(pts) ~= "table" or #pts ~= 2 or type(pts[1]) ~= "table" or type(pts[2]) ~= "table" then
                problems[#problems + 1] = "curve " .. cn .. ": points must be two {x, y} pairs"
            end
            bez[cn] = prefix .. cn
        end
    end
    return bez, spr
end

-- one full value set per leaf: what the preset sets, else the parent's
local function resolve(p, bez, spr, problems)
    local set = {}
    for i, a in ipairs(p.animations or {}) do
        if type(a) ~= "table" or not KNOWN[a.leaf] then
            problems[#problems + 1] = ("animations[%d]: no such leaf %s"):format(i, tostring(type(a) == "table" and a.leaf))
        else
            set[a.leaf] = a   -- a later entry for a leaf wins, as in Hyprland
        end
    end

    local out = {}
    for _, node in ipairs(TREE) do
        local leaf, parent = node[1], node[2]
        local inherited = OFF_BY_DEFAULT[leaf] and OFF or (parent and out[parent] or START)
        local a = set[leaf]
        local v
        if not a then
            v = copy(inherited)
        elseif a.enabled == false then
            v = copy(OFF)
        else
            v = { enabled = true, speed = a.speed or 1, style = a.style or "" }
            if a.spring then
                v.spring = spr[a.spring] or (BUILTIN_SPRING[a.spring] and a.spring)
                if not v.spring then problems[#problems + 1] = leaf .. ": no such spring " .. tostring(a.spring) end
            elseif a.bezier then
                v.bezier = bez[a.bezier] or (BUILTIN_BEZIER[a.bezier] and a.bezier)
                if not v.bezier then problems[#problems + 1] = leaf .. ": no such curve " .. tostring(a.bezier) end
            else
                problems[#problems + 1] = leaf .. ": needs a bezier or a spring"
            end
            if not a.spring and (type(v.speed) ~= "number" or v.speed <= 0 or v.speed > 100) then
                problems[#problems + 1] = leaf .. ": speed must be above 0 and at most 100"
            end
            local why = style_problem(leaf, v.style)
            if why then problems[#problems + 1] = ("%s: style %q: %s"):format(leaf, v.style, why) end
        end
        out[leaf] = v
    end
    return out
end

-- apply a preset, or change nothing and list every problem
function M.apply(name)
    local p, err = load(name)
    if not p then error("animation preset " .. tostring(name) .. ": " .. err, 0) end

    local problems = {}
    local bez, spr = curve_names(name, p, problems)
    local values = resolve(p, bez, spr, problems)
    if #problems > 0 then
        error("animation preset " .. name .. ": " .. table.concat(problems, "; "), 0)
    end

    for cn, spec in pairs(p.curves or {}) do
        hl.curve(bez[cn] or spr[cn], spec)
    end
    for _, node in ipairs(TREE) do
        local leaf, v = node[1], values[node[1]]
        if v.enabled then
            hl.animation({ leaf = leaf, enabled = true, speed = v.spring and 1 or v.speed,
                           bezier = v.bezier, spring = v.spring, style = v.style })
        else
            hl.animation({ leaf = leaf, enabled = false, speed = 1, bezier = "default" })
        end
    end
    return true
end

-- the saved preset, falling back to SmoothSnap
function M.saved()
    local f = io.open(M.state, "r")
    local name = f and f:read("l")
    if f then f:close() end
    return (name and name ~= "") and name or M.fallback
end

function M.load_saved()
    local name = M.saved()
    local ok, err = pcall(M.apply, name)
    if not ok and name ~= M.fallback then
        pcall(M.apply, M.fallback)
    end
    return ok, err
end

return M
