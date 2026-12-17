#!/usr/bin/env lua

local home = os.getenv("HOME") or os.getenv("USERPROFILE") or "/root"
local mode_file = home .. "/.config/zsh/zsh_theme_mode"
local starship_dir = home .. "/.config/starship"
local fastfetch_dir = home .. "/.config/fastfetch"
local kitty_dir = home .. "/.config/kitty"

-- zsh-theme.lua: the terminal's prompt style (starship and kitty), and with
-- --for-style DESKTOP the prompt and fastfetch look that desktop style brings.
-- The prompt styles:
local cycle = {"onmeds", "eclipse", "prompt", "dash", "cypher"}
local labels = {
    onmeds = "onmeds  → pipes and powerline arrows (the default) + fastfetch",
    eclipse = "eclipse → two lines, rounded pills + fastfetch",
    prompt = "prompt  → one line, no boxes + fastfetch",
    dash = "dash    → everything on the first line + fastfetch",
    cypher = "cypher  → brackets, red and cyan + fastfetch"
}

-- Each desktop style's prompt (change-style.sh runs --for-style), unless one
-- was picked while on it (kept in ~/.local/state/auch/prompt-by-style).
local state_dir = (os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")) .. "/auch"
local by_style_file = state_dir .. "/prompt-by-style"
local for_desktop = {
    onmeds = "onmeds", pacman = "onmeds",
    cypher = "cypher",
    aluminium = "dash", spyms = "dash",
    eclipse = "eclipse",
    tahoe = "prompt",
}

local function read_by_style()
    local map = {}
    local fh = io.open(by_style_file, "r")
    if fh then
        for line in fh:lines() do
            local d, p = line:match("^([%w_-]+)=([%w_-]+)$")
            if d then map[d] = p end
        end
        fh:close()
    end
    return map
end

local function desktop_style()
    local fh = io.open(state_dir .. "/style", "r")
    if not fh then return nil end
    local s = (fh:read("*l") or ""):match("^%s*([%w_-]+)")
    fh:close()
    return s
end

-- the prompt style in use
local current = "onmeds"
local f = io.open(mode_file, "r")
if f then
    current = f:read("*l") or "onmeds"
    f:close()
end

-- Each desktop style's fastfetch look, unless one was picked while on it
-- (fastfetch-look.sh keeps those in fastfetch-by-style). Changing only the
-- prompt leaves the look alone.
local desktop_looks = {
    onmeds = "onmeds", eclipse = "lol", pacman = "dots", cypher = "cypher",
    spyms = "spyms", aluminium = "aluminium", tahoe = "tahoe",
}

local function desktop_look(d)
    local look = desktop_looks[d]
    local fh = io.open(state_dir .. "/fastfetch-by-style", "r")
    if fh then
        for line in fh:lines() do
            local s, l = line:match("^([%w_-]+)=([%w_-]+)$")
            if s == d then look = l end
        end
        fh:close()
    end
    if not look then return end
    local cfg = io.open(fastfetch_dir .. "/config_" .. look .. ".jsonc", "r")
    if not cfg then return end
    cfg:close()
    -- the dots look's picture drawn from the wallpaper first
    if look == "dots" then
        os.execute("python3 '" .. home .. "/.config/hypr/scripts/look/braille-art.py' --look >/dev/null 2>&1")
    end
    os.execute("ln -sf '" .. fastfetch_dir .. "/config_" .. look .. ".jsonc' '" .. fastfetch_dir .. "/config.jsonc' 2>/dev/null")
end

local input = arg[1]
-- `--look-for STYLE`: the look that desktop style has of its own
if input == "--look-for" then
    print(desktop_looks[arg[2] or ""] or "")
    os.exit(0)
end
local from_desktop = false
if input == "--for-style" then
    local d = arg[2] or ""
    desktop_look(d)
    local picked = read_by_style()[d] or for_desktop[d]
    if not picked or picked == current then os.exit(0) end
    input = picked
    from_desktop = true
end

-- no argument: the help
if not input then
    print("🎨 Zsh Theme Switcher Help")
    print("--------------------------")
    print("Current active theme: " .. current)
    print("")
    print("Available themes:")
    
    for _, theme in ipairs(cycle) do
        local lbl = labels[theme]
        local indicator = "  "
        if theme == current then
            indicator = "* "
            print(string.format("%s%s (active)", indicator, lbl))
        else
            print(string.format("%s%s", indicator, lbl))
        end
    end
    print("\nUsage:")
    print("  zsh-theme <name>  ➔  Switch to specific theme (e.g. zsh-theme prompt)")
    print("  zsh-theme cycle   ➔  Cycle to the next theme")
    print("  zsh-theme status  ➔  Show the current active theme")
    os.exit(0)
elseif input == "status" then
    print("Current theme: " .. current)
    os.exit(0)
end

-- the style to switch to
local target = nil
if input == "cycle" then
    local current_idx = 1
    for i, theme in ipairs(cycle) do
        if theme == current then
            current_idx = i
            break
        end
    end
    local next_idx = (current_idx % #cycle) + 1
    target = cycle[next_idx]
else
    for _, theme in ipairs(cycle) do
        if theme == input then
            target = theme
            break
        end
    end
    if not target then
        print("Unknown theme '" .. input .. "'. Available: " .. table.concat(cycle, ", "))
        os.exit(1)
    end
end

-- switch
local f_mode = io.open(mode_file, "w")
if f_mode then
    f_mode:write(target)
    f_mode:close()
end

-- picked by hand: kept for the desktop style in use
if not from_desktop then
    local d = desktop_style()
    if d then
        local map = read_by_style()
        map[d] = target
        os.execute("mkdir -p '" .. state_dir .. "'")
        local out = io.open(by_style_file .. ".new", "w")
        if out then
            for k, v in pairs(map) do out:write(k .. "=" .. v .. "\n") end
            out:close()
            os.rename(by_style_file .. ".new", by_style_file)
        end
    end
end

-- starship's config, kitty's look, a notification
os.execute("ln -sf '" .. starship_dir .. "/starship_" .. target .. ".toml' '" .. starship_dir .. "/starship.toml' 2>/dev/null")

local kitty_src = kitty_dir .. "/kitty_" .. target .. ".conf"
local kitty_dst = kitty_dir .. "/kitty_theme.conf"
local kitty_fallback = kitty_dir .. "/kitty_onmeds.conf"
os.execute("cp '" .. kitty_src .. "' '" .. kitty_dst .. "' 2>/dev/null || cp '" .. kitty_fallback .. "' '" .. kitty_dst .. "' 2>/dev/null")
os.execute("pkill -USR1 kitty 2>/dev/null")

os.execute("notify-send -a 'Zsh Theme' -i 'dialog-information' 'Zsh Theme Switcher' 'Switched to " .. target .. "' 2>/dev/null")

print("✓ Switched to: " .. target)
print("  Open a new terminal to apply the theme.")
print("")
print("  Themes:")
for _, theme in ipairs(cycle) do
    print("    " .. labels[theme])
end
