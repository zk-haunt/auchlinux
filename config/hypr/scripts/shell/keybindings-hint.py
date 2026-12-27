#!/usr/bin/env python3
# keybindings-hint.py: the keybinds sheet, read from programnkeys.lua: names,
# groups and keycaps for the shell's sheet (--json), Settings → Keys (--keys)
# and Eclipse's cheat sheet; run alone, a menu that runs the bind picked.
import os
import re
import subprocess
import logging

def strip_comment(line):
    """The line without a trailing Lua comment (a -- outside quotes)."""
    quote = None
    for i, char in enumerate(line):
        if quote:
            if char == quote and line[i-1] != '\\':
                quote = None
        elif char in ['"', "'"]:
            quote = char
        elif line.startswith("--", i):
            return line[:i].rstrip()
    return line

def parse_bind_line(line):
    if not line.startswith("hl.bind("):
        return None
    
    # Strip "hl.bind(" from start and ")" from end (after any comment)
    content = strip_comment(line)[8:]
    if content.endswith(")"):
        content = content[:-1]
    
    # Split by top-level commas
    parts = []
    current = []
    depth = 0
    in_quotes = False
    quote_char = None
    
    i = 0
    while i < len(content):
        char = content[i]
        if in_quotes:
            if char == quote_char and (i == 0 or content[i-1] != '\\'):
                in_quotes = False
            current.append(char)
        else:
            if char in ['"', "'"]:
                in_quotes = True
                quote_char = char
                current.append(char)
            elif char in ['(', '{', '[']:
                depth += 1
                current.append(char)
            elif char in [')', '}', ']']:
                depth -= 1
                current.append(char)
            elif char == ',' and depth == 0:
                parts.append("".join(current).strip())
                current = []
            else:
                current.append(char)
        i += 1
    if current:
        parts.append("".join(current).strip())
        
    if len(parts) >= 2:
        return parts[0], parts[1], (parts[2] if len(parts) > 2 else "")
    return None

def trailing_comment(line):
    """The text of a trailing Lua comment, or ""."""
    code = strip_comment(line)
    rest = line[len(code):].strip()
    return rest[2:].strip() if rest.startswith("--") else ""


# The sheet's groups, in the order it shows them.
GROUP_ORDER = ["Apps", "Window", "Workspace", "Utilities", "Desktop", "Screen", "Media", "Looks", "Session"]

SCRIPTS = "~/.config/hypr/scripts/"


def shell_key(name):
    """A key the shell takes itself: its global shortcut NAME (shell.qml)."""
    return f'hl.dsp.global("quickshell:{name}")'

# What each bind is called on the sheet and which group it goes in, by what
# it runs. A bind missing here gets its trailing comment as its name, and a
# group from GROUPS below.
NAMES = {
    # Apps
    "kitty": ("Terminal", "Apps"),
    "dolphin": ("Files", "Apps"),
    "kitty --class yazi -e yazi": ("Files in the terminal (yazi)", "Apps"),
    "keepassxc": ("Passwords (KeePassXC)", "Apps"),
    shell_key("card-launcher"): ("App launcher", "Apps"),
    shell_key("card-apps"): ("Quick apps", "Apps"),
    'hl.dsp.workspace.toggle_special("term")': ("Dropdown terminal", "Apps"),
    SCRIPTS + "network/localsend.sh": ("LocalSend (share files over Wi-Fi)", "Apps"),
    SCRIPTS + "capture/camera-menu.sh": ("Camera", "Apps"),
    SCRIPTS + "phone/mirror.sh": ("Mirror the phone's screen", "Apps"),
    SCRIPTS + "apps/steam-games.sh": ("Steam games", "Apps"),
    SCRIPTS + "apps/workflow-manager.sh": ("App groups (workflow manager)", "Apps"),
    # Window
    "hl.dsp.window.close()": ("Close", "Window"),
    "luafunctions.fullscreen(0)": ("Fullscreen", "Window"),
    "luafunctions.fullscreen(1)": ("Maximize", "Window"),
    'hl.dsp.window.float({ action = "toggle" })': ("Float / tile", "Window"),
    'hl.dsp.layout("togglesplit")': ("Flip the split", "Window"),
    "luafunctions.pin_window": ("Pin (shows on every workspace)", "Window"),
    "hl.dsp.window.drag()": ("Move with the mouse", "Window"),
    "hl.dsp.window.resize()": ("Resize with the mouse", "Window"),
    'hl.dsp.global("quickshell:alttab")': ("Next window (hold Alt)", "Window"),
    'hl.dsp.global("quickshell:alttab-back")': ("Previous window (hold Alt)", "Window"),
    shell_key("card-windowinfo"): ("Window info: what Hyprland knows about the window", "Window"),
    # Workspace (the first two stand for the 1 to 0 loop)
    "workspace": ("Go to workspace 1 to 10", "Workspace"),
    "move-to-workspace": ("Send the window to workspace 1 to 10", "Workspace"),
    'hl.dsp.focus({ workspace = "e+1" })': ("Next workspace", "Workspace"),
    'hl.dsp.focus({ workspace = "e-1" })': ("Previous workspace", "Workspace"),
    'hl.dsp.workspace.toggle_special("magic")': ("Scratchpad", "Workspace"),
    'hl.dsp.window.move({ workspace = "special:magic" })': ("Send the window to the scratchpad", "Workspace"),
    'hl.dsp.global("quickshell:overview")': ("Overview", "Workspace"),
    # Utilities
    shell_key("card-calc"): ("Calculator", "Utilities"),
    shell_key("card-clipboard"): ("Clipboard history", "Utilities"),
    SCRIPTS + "shell/auch-shell.sh card pins": ("Pinned clips", "Utilities"),
    shell_key("card-snippets"): ("Snippets: texts and links to copy or paste", "Utilities"),
    shell_key("snippet"): ("The selected text as a new snippet", "Utilities"),
    shell_key("card-files"): ("Find files", "Utilities"),
    SCRIPTS + "apps/web-search.sh": ("Search the web", "Utilities"),
    SCRIPTS + "clipboard/emoji-picker.sh": ("Emoji, copied", "Utilities"),
    SCRIPTS + "clipboard/glyph-picker.sh": ("Nerd Font icons, copied", "Utilities"),
    "hyprpicker -a -f hex": ("Pick a colour, hex copied", "Utilities"),
    shell_key("todo"): ("Add a to-do", "Utilities"),
    SCRIPTS + "system/updates.sh upgrade": ("Updates", "Utilities"),
    # Desktop: the shell's own panels
    shell_key("toggle"): ("Hide / show the bar", "Desktop"),
    shell_key("card-notifications"): ("Notifications", "Desktop"),
    shell_key("card-controls"): ("Quick settings", "Desktop"),
    shell_key("bottom"): ("Bottom hub", "Desktop"),
    shell_key("settings"): ("Settings", "Desktop"),
    shell_key("widgets"): ("Desktop widgets", "Desktop"),
    shell_key("card-ai"): ("AI chat and anime (left sidebar)", "Desktop"),
    # shell_key("card-pie"): ("Pie menu round the pointer", "Desktop"),   (pie menu off for now)
    shell_key("card-shelf"): ("Drop shelf: files kept for a moment", "Desktop"),
    # Screen
    SCRIPTS + "capture/screenshot.sh s": ("Screenshot an area or a window", "Screen"),
    SCRIPTS + "capture/screenshot.sh sf": ("Screenshot an area, screen frozen", "Screen"),
    SCRIPTS + "capture/screenshot.sh m": ("Screenshot this monitor", "Screen"),
    SCRIPTS + "capture/screenshot.sh p": ("Screenshot every monitor", "Screen"),
    SCRIPTS + "capture/screenshot.sh w": ("Screenshot the window in focus", "Screen"),
    SCRIPTS + "capture/screenshot.sh sc": ("Copy the text in an area (OCR)", "Screen"),
    SCRIPTS + "capture/screenshot.sh sq": ("Read a QR code", "Screen"),
    SCRIPTS + "capture/screenshot.sh lens": ("Search an area with Google Lens", "Screen"),
    SCRIPTS + "audio/music-recognize.sh": ("Recognise the music playing", "Media"),
    SCRIPTS + "shell/auch-shell.sh card capture": ("Capture: every kind, a delay, recording", "Screen"),
    SCRIPTS + "capture/screenrecord.sh": ("Record an area (again to stop)", "Screen"),
    SCRIPTS + "capture/screenrecord.sh --fullscreen": ("Record the screen (again to stop)", "Screen"),
    SCRIPTS + "capture/replay.sh save": ("Save the instant replay", "Screen"),
    SCRIPTS + "system/nightlight.sh toggle": ("Night light", "Screen"),
    SCRIPTS + "system/nightlight.sh warmer": ("Night light warmer", "Screen"),
    SCRIPTS + "system/nightlight.sh cooler": ("Night light cooler", "Screen"),
    SCRIPTS + "system/nightlight.sh gamma-up": ("Gamma up", "Screen"),
    SCRIPTS + "system/nightlight.sh gamma-down": ("Gamma down", "Screen"),
    SCRIPTS + "system/brightness.sh up": ("Brightness up", "Screen"),
    SCRIPTS + "system/brightness.sh down": ("Brightness down", "Screen"),
    SCRIPTS + "system/brightness.sh min": ("Brightness to the lowest", "Screen"),
    SCRIPTS + "system/brightness.sh max": ("Brightness to the highest", "Screen"),
    "luafunctions.zoom_in": ("Zoom in", "Screen"),
    "luafunctions.zoom_out": ("Zoom out", "Screen"),
    "luafunctions.zoom_reset": ("Zoom back to normal", "Screen"),
    SCRIPTS + "look/shader-picker.sh": ("Screen shaders", "Screen"),
    # Media
    SCRIPTS + "audio/volume.sh up": ("Volume up", "Media"),
    SCRIPTS + "audio/volume.sh down": ("Volume down", "Media"),
    SCRIPTS + "audio/volume.sh mute": ("Mute", "Media"),
    SCRIPTS + "audio/volume.sh mic-mute": ("Mute the mic", "Media"),
    "luafunctions.mute_active_window": ("Mute the window in front", "Media"),
    SCRIPTS + "audio/media.sh play-pause": ("Play / pause", "Media"),
    SCRIPTS + "audio/media.sh next": ("Next track", "Media"),
    SCRIPTS + "audio/media.sh previous": ("Previous track", "Media"),
    shell_key("card-media"): ("Music", "Media"),
    # Looks
    SCRIPTS + "look/change-style.sh": ("Desktop style", "Looks"),
    shell_key("card-wallpaper"): ("Wallpapers", "Looks"),
    SCRIPTS + "look/change-lockscreen.sh": ("Lock screen look", "Looks"),
    SCRIPTS + "look/change-animation.sh": ("Animations", "Looks"),
    SCRIPTS + "look/change-workflow.sh": ("Workflow preset", "Looks"),
    SCRIPTS + "look/gtk-theme-picker.sh": ("GTK theme", "Looks"),
    SCRIPTS + "look/gtk-font-picker.sh": ("GTK font", "Looks"),
    "luafunctions.toggle_zsh_theme": ("Terminal prompt style", "Looks"),
    # Session
    SCRIPTS + "system/lock.sh": ("Lock", "Session"),
    shell_key("card-power"): ("Power menu", "Session"),
    'hl.dsp.submap("passthrough")': ("Passthrough: every key to the app", "Session"),
    "luafunctions.toggle_gamemode2": ("Game mode", "Session"),
}

# The same by pattern, for commands with flags that may change.
NAME_PATTERNS = [
    (r"-e btop$", ("System monitor (btop)", "Apps")),
    (r"keybindings-hint\.py|card[ -]keybinds", ("Keybinds (this sheet)", "Utilities")),
    (r"region[ -]lens", ("Search an area with Google Lens", "Screen")),
    (r"region[ -]search", ("Magic pen: pick an area, its words are read; search them or the picture", "Screen")),
    (r"region[ -]text", ("Copy the text in an area (OCR)", "Screen")),
    (r"region[ -]qr", ("Read a QR code", "Screen")),
    (r"region[ -]edit", ("Screen picker: an area or a window, then Lens, Text, QR, Copy, Edit or Record", "Screen")),
    (r"region[ -]copy", ("Snip an area to the clipboard (as Windows' Win+Shift+S)", "Screen")),
    (r"region[ -]record", ("Record an area", "Screen")),
]

# Rows the sheet shows but doesn't run: these need the mouse held down, or
# would only open the sheet again.
NO_RUN = {"hl.dsp.window.drag()", "hl.dsp.window.resize()"}

# Binds that are one bind per arrow, shown as one row.
FAMILIES = [
    (r"^hl\.dsp\.focus\(\{ direction = ", "Focus the window that way", "Window"),
    (r"^luafunctions\.smart_move\(", "Move the window that way (a floating one nudges)", "Window"),
]

# For a bind not in NAMES: its group from what it runs and what it's called.
GROUPS = [
    ("Workspace", r"workspace|special"),
    ("Window", r"hl\.dsp\.window|hl\.dsp\.focus|togglesplit|layout|pin_window|smart_move|alttab|card[ -]windows"),
    ("Media", r"media\.sh|volume\.sh|music"),
    ("Screen", r"brightness|nightlight|shader|screenshot|screenrecord|capture(?!/)|draw|magicpen|display|zoom"),
    ("Session", r"lock\.sh|card[ -]power|logout|suspend|gamemode|passthrough"),
    ("Desktop", r"auch-shell\.sh|quickshell:"),
    ("Apps", r"kitty|dolphin|keepassxc|localsend|code|browser|zen|brave|btop"),
]

# How a key shows on the sheet's keycaps.
KEY_NAMES = {
    "SUPER": "Super", "CTRL": "Ctrl", "CONTROL": "Ctrl", "SHIFT": "Shift", "ALT": "Alt",
    "Return": "Enter", "Escape": "Esc", "Backspace": "Backspace", "Tab": "Tab", "Print": "Print",
    "left": "←", "right": "→", "up": "↑", "down": "↓",
    "comma": ",", "period": ".", "slash": "/",
    "mouse_down": "Scroll down", "mouse_up": "Scroll up", "mouse:272": "LMB", "mouse:273": "RMB",
    "XF86AudioRaiseVolume": "Volume up", "XF86AudioLowerVolume": "Volume down",
    "XF86AudioMute": "Mute", "XF86AudioMicMute": "Mic mute",
    "XF86MonBrightnessUp": "Brightness up", "XF86MonBrightnessDown": "Brightness down",
    "XF86AudioNext": "Next", "XF86AudioPrev": "Previous", "XF86AudioPlay": "Play", "XF86AudioPause": "Pause",
}
MOD_ORDER = ["Super", "Ctrl", "Shift", "Alt"]

# Keys in one spelling, to compare them: the modifiers in capitals in the
# order SUPER, CTRL, ALT, SHIFT, then the key in small letters. hyprland.lua
# spells them the same way to find the binds Settings → Keys moved.
MOD_ALIAS = {"CONTROL": "CTRL", "WIN": "SUPER", "LOGO": "SUPER", "MOD4": "SUPER", "MOD1": "ALT"}
MOD_RANK = {"SUPER": 1, "CTRL": 2, "ALT": 3, "SHIFT": 4}
USER_KEYS = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"),
                         "hypr", "user", "keys.json")


def keyname(keys):
    parts = [p.strip() for p in str(keys).split("+") if p.strip()]
    if not parts:
        return ""
    key = parts.pop().lower()
    mods = []
    for m in parts:
        m = MOD_ALIAS.get(m.upper(), m.upper())
        if m not in mods:
            mods.append(m)
    mods.sort(key=lambda m: (MOD_RANK.get(m, 9), m))
    return " + ".join(mods + [key])


def user_keys():
    """Settings → Keys' moves: {a bind's keys: its new keys, or "" for off}."""
    try:
        import json
        with open(USER_KEYS, encoding="utf-8") as f:
            moves = json.load(f)
        return {keyname(k): v for k, v in moves.items() if isinstance(k, str) and isinstance(v, str)}
    except (OSError, ValueError, AttributeError):
        return {}


def group_of(action, desc):
    text = f"{action} {desc}".lower()
    for name, pattern in GROUPS:
        if re.search(pattern, text):
            return name
    return "Utilities"


def keycaps(keys):
    """'SUPER + SHIFT + q' as (['Super', 'Shift'], 'Q')."""
    parts = [p.strip() for p in keys.split(" + ")]
    mods = sorted((KEY_NAMES.get(p.upper(), p) for p in parts[:-1]),
                  key=lambda m: MOD_ORDER.index(m) if m in MOD_ORDER else len(MOD_ORDER))
    key = KEY_NAMES.get(parts[-1], parts[-1])
    return mods, key.upper() if len(key) == 1 else key


def lua_concat(expr, variables):
    """A Lua expression of string literals and known variables joined with
    `..`, as the string it makes; None for anything else. Variables only count
    as whole pieces, so "camera-menu.sh" keeps its "menu"."""
    pieces, cur, quote = [], "", None
    i = 0
    while i < len(expr):
        c = expr[i]
        if quote:
            cur += c
            if c == quote and expr[i - 1] != "\\":
                quote = None
        elif c in "\"'":
            quote = c
            cur += c
        elif expr.startswith("..", i):
            pieces.append(cur.strip())
            cur = ""
            i += 2
            continue
        else:
            cur += c
        i += 1
    pieces.append(cur.strip())
    out = []
    for p in pieces:
        if len(p) >= 2 and p[0] == p[-1] and p[0] in "\"'":
            out.append(p[1:-1])
        elif p in variables:
            out.append(variables[p])
        else:
            return None
    return "".join(out)


def parse_binds():
    """Every bind in programnkeys.lua: {keys, type, payload, comment}, where
    type is "shell" (a command), "lua" (a dispatcher or a Lua function) or
    "none" (a row standing for several binds, nothing to run)."""
    lua_path = os.path.expanduser("~/.config/hypr/hyprland/programnkeys.lua")
    if not os.path.exists(lua_path):
        return []

    with open(lua_path, "r", encoding="utf-8") as f:
        content = f.read()

    # local terminal = "kitty" and the like
    variables = dict(re.findall(r'local\s+(\w+)\s*=\s*"([^"]+)"', content))
    main_mod = variables.get("mainMod", "SUPER")

    binds = []
    until = None   # inside a loop or a submap: the line that ends it
    for line in content.splitlines():
        line = line.strip()
        if until:
            if line.startswith(until):
                until = None
            continue
        # The workspace loop: written out below. A submap's binds only work
        # inside it (passthrough's way out).
        if re.match(r"for\b.*\bdo$", line):
            until = "end"
            continue
        if line.startswith("hl.define_submap(") and line.endswith("function()"):
            until = "end)"
            continue
        # local closeWindowBind = hl.bind(...)
        line = re.sub(r"^local\s+\w+\s*=\s*(?=hl\.bind\()", "", line)
        if not line.startswith("hl.bind("):
            continue

        parsed = parse_bind_line(line)
        if not parsed:
            continue
        keys_expr, action_expr, opts_expr = parsed
        keys = lua_concat(keys_expr, variables)
        if not keys:
            continue
        keys = re.sub(r"\s*\+\s*", " + ", keys).strip()

        m = re.fullmatch(r"hl\.dsp\.exec_cmd\((.*)\)", action_expr)
        if m:
            cmd = lua_concat(m.group(1), variables)
            bind = {"type": "shell", "payload": cmd} if cmd else {"type": "none", "payload": action_expr}
        else:
            bind = {"type": "lua", "payload": action_expr}
        # a release bind goes with the press on the same keys: one row
        bind.update(keys=keys, comment=trailing_comment(line),
                    release=bool(re.search(r"\brelease\s*=\s*true", opts_expr)))
        binds.append(bind)

    # Settings → Keys' moves (hyprland.lua makes the same ones): each bind
    # keeps its first keys as its id, and shows the keys it has now.
    moves = user_keys()
    for b in binds:
        b["id"] = keyname(b["keys"])
        b["first"] = b["keys"]
        if b["id"] in moves:
            b["keys"] = re.sub(r"\s*\+\s*", " + ", moves[b["id"]]).strip()

    # The workspace loop, as two rows.
    binds.append({"keys": f"{main_mod} + 1…0", "type": "none", "payload": "workspace", "comment": ""})
    binds.append({"keys": f"{main_mod} + SHIFT + 1…0", "type": "none", "payload": "move-to-workspace", "comment": ""})
    return binds


def loop_keys(main_mod="SUPER"):
    """The workspace loop's binds, one by one (the sheet has them as two rows)."""
    keys = [str(i % 10) for i in range(1, 11)]
    return ([(f"{main_mod} + {k}", "Go to workspace 1 to 10") for k in keys]
            + [(f"{main_mod} + SHIFT + {k}", "Send the window to workspace 1 to 10") for k in keys])


def describe(binds, keep_off=False):
    """Each bind as a dict: keys, mods and key (its keycaps), desc, group,
    and what it runs (type, payload); in the sheet's group order. Also its
    id (its first keys, in keyname's spelling), first (them as written) and
    whether Settings → Keys can give it other keys (edit: one bind, or a
    press and its release, on keys you press, not the mouse). A bind
    switched off there is left out, unless keep_off."""
    rows, seen = [], set()
    for b in binds:
        if b.get("release"):
            continue
        if b["keys"] == "" and not keep_off:
            continue
        keys, kind, payload = b["keys"], b["type"], b["payload"]
        family = next((f for f in FAMILIES if re.search(f[0], payload)), None)
        edit = bool(b.get("id")) and not family and "mouse" not in b.get("first", "")
        if family:
            # one row for the four arrows
            keys = keys.rsplit(" + ", 1)[0] + " + ←↑↓→"
            kind, (desc, group) = "none", family[1:]
        else:
            named = NAMES.get(payload) or next((n for p, n in NAME_PATTERNS if re.search(p, payload)), None)
            if named:
                desc, group = named
            else:
                c = b["comment"]
                desc = c[:1].upper() + c[1:] if c else payload
                group = group_of(payload, desc)
        if payload in NO_RUN or desc == "Keybinds (this sheet)":
            kind = "none"
        if (keys, desc) in seen and keys:
            continue
        seen.add((keys, desc))
        mods, key = keycaps(keys) if keys else ([], "")
        rows.append({"keys": keys, "mods": mods, "key": key, "desc": desc, "group": group,
                     "type": kind, "payload": payload, "id": b.get("id", ""),
                     "first": b.get("first", keys), "edit": edit})
    order = {g: i for i, g in enumerate(GROUP_ORDER)}
    rows.sort(key=lambda r: order.get(r["group"], len(order)))
    return rows


MODMASK = [(64, "SUPER"), (4, "CTRL"), (8, "ALT"), (1, "SHIFT"), (2, "CAPS"), (16, "MOD2"), (32, "MOD3"), (128, "MOD5")]


def taken(binds, rows):
    """Keys held by binds Settings → Keys can't move, as {keyname: what they
    do}: the arrows, the workspace loop, the mouse, and binds Hyprland has
    that programnkeys.lua doesn't (custom/, a plugin)."""
    out = {}
    editable = {r["id"] for r in rows if r["edit"]}
    known = set()
    main_mod = "SUPER"
    for b in binds:
        if b.get("payload") == "workspace":
            main_mod = b["keys"].split(" + ")[0]
        if not b.get("id") or not b["keys"]:
            continue
        name = keyname(b["keys"])
        known.add(name)
        if b["id"] not in editable and not b.get("release"):
            out.setdefault(name, describe([b])[0]["desc"])
    for k, desc in loop_keys(main_mod):
        known.add(keyname(k))
        out.setdefault(keyname(k), desc)
    try:
        import json
        live = json.loads(subprocess.run(["hyprctl", "binds", "-j"], capture_output=True,
                                         text=True, timeout=3).stdout or "[]")
    except (OSError, ValueError, subprocess.SubprocessError):
        live = []
    for b in live:
        if b.get("submap") or not b.get("key"):
            continue
        mods = [n for bit, n in MODMASK if b.get("modmask", 0) & bit]
        name = keyname(" + ".join(mods + [b["key"]]))
        if name not in known:
            out.setdefault(name, b.get("description") or "A bind of your own (hypr/custom/ or a plugin)")
    return out


def run(action_type, action_payload):
    """Run one bind's action, as its key would."""
    logging.info(f"Executing: type='{action_type}', payload='{action_payload}'")
    if action_type == "shell":
        subprocess.Popen(action_payload, shell=True, start_new_session=True)
    elif action_type == "lua":
        # A bind's action is a dispatcher (hl.dsp.…, userdata) or a Lua function
        # (luafunctions.…): dispatch the one, call the other, through hyprctl eval.
        lua_cmd = (f"local a = {action_payload}; "
                   "if type(a) == 'function' then a() else hl.dispatch(a) end")
        subprocess.Popen(["hyprctl", "eval", lua_cmd])


def menu(rows):
    """The plain list (the shell's menu, or rofi): pick one to run it."""
    rofi_entries = []
    actions = {}
    max_key_len = min(max((len(r["keys"]) for r in rows), default=25), 28)
    for r in rows:
        display_str = f"{r['keys']:<{max_key_len}} ➔   {r['desc']}"
        row = f"{display_str} ::: {r['type']} ::: {r['payload']}"
        rofi_entries.append(row)
        actions[row.strip()] = (r["type"], r["payload"])

    rofi_input = "\n".join(rofi_entries)

    logging.debug("Launching Rofi dialog")
    try:
        proc = subprocess.Popen(
            [
                # qs-dmenu: the menu drawn by the shell (rofi when it isn't
                # running), as menu-shim.sh does for the shell scripts.
                os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "qs-dmenu"),
                "-dmenu", "-i", "-no-custom",
                "-p", " Keybinds",
                "-display-columns", "1",
                "-display-column-separator", ":::",
            ],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )
        stdout, stderr = proc.communicate(input=rofi_input)
        
        if proc.returncode == 0 and stdout.strip():
            selected = stdout.strip()
            logging.debug(f"User selected: '{selected}'")
            # only a row offered above runs, with its stored action: the reply
            # comes from whatever answers the menu, and shell actions go
            # through a shell
            picked = actions.get(selected)
            if picked:
                run(*picked)
            else:
                logging.warning(f"Not one of the offered rows, so not run: '{selected}'")
        else:
            if proc.returncode != 0 and stderr.strip():
                logging.error(f"Rofi exited with error: {stderr.strip()}")
            else:
                logging.debug("Rofi exited with no selection (ESC or closed)")
    except Exception as e:
        logging.exception("Exception running Rofi process")

def main():
    """keybindings-hint.py            the plain list, pick one to run it
    keybindings-hint.py --json     every bind as JSON, for the shell's sheet
    keybindings-hint.py --run N    run bind N of that list (only a bind that's
                                   really in programnkeys.lua ever runs)
    keybindings-hint.py --keys     for Settings → Keys: every bind with its
                                   first keys and the keys it has now (switched
                                   off ones too), the keys other binds hold,
                                   and the moves saved"""
    import json
    import sys
    logging.basicConfig(filename=os.path.expanduser("~/keybindings-hint.log"), level=logging.INFO,
                        format='%(asctime)s - %(levelname)s - %(message)s')
    args = sys.argv[1:]
    if args[:1] == ["--keys"]:
        binds = parse_binds()
        rows = describe(binds, keep_off=True)
        try:
            with open(USER_KEYS, encoding="utf-8") as f:
                moves = json.load(f)
        except (OSError, ValueError):
            moves = {}
        print(json.dumps({"binds": [{k: r[k] for k in ("id", "first", "keys", "mods", "key", "desc", "group", "edit")}
                                    for r in rows],
                          "taken": taken(binds, rows), "moves": moves if isinstance(moves, dict) else {}}))
        return
    rows = describe(parse_binds())
    if args[:1] == ["--json"]:
        print(json.dumps([{"keys": r["keys"], "mods": r["mods"], "key": r["key"], "desc": r["desc"],
                           "group": r["group"], "run": r["type"] != "none"} for r in rows]))
    elif args[:1] == ["--run"] and len(args) == 2 and args[1].isdigit():
        n = int(args[1])
        if n < len(rows):
            run(rows[n]["type"], rows[n]["payload"])
    elif not rows:
        subprocess.run(["notify-send", "Keybinds", "Couldn't read ~/.config/hypr/hyprland/programnkeys.lua"])
    else:
        menu(rows)


if __name__ == "__main__":
    main()
