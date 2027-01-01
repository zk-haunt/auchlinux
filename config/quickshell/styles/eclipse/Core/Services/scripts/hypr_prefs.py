#!/usr/bin/env python3
"""Hyprland's window settings for Eclipse's Settings (Core/Services/HyprlandService.qml).

    hypr_prefs.py read          the current values, as JSON (hyprctl getoption)
    hypr_prefs.py update JSON   write them into the style's userprefs.lua and
                                apply the eclipse look again
"""
import json
import os
import re
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True


OPTIONS = [
    "decoration:blur:enabled",
    "decoration:rounding",
    "decoration:active_opacity",
    "decoration:inactive_opacity",
    "decoration:blur:size",
    "decoration:blur:passes",
    "general:gaps_in",
    "general:gaps_out",
    "general:border_size",
    "decoration:shadow:enabled",
    "decoration:shadow:range",
    "decoration:shadow:render_power",
    "animations:enabled",
    "input:sensitivity",
    "input:accel_profile",
    "input:natural_scroll",
    "input:scroll_factor",
    "input:left_handed",
    "input:follow_mouse",
    "cursor:inactive_timeout",
    "cursor:no_warps",
    "input:touchpad:natural_scroll",
    "input:touchpad:tap-to-click",
    "input:touchpad:disable_while_typing",
]


def read():
    res = {}
    for opt in OPTIONS:
        try:
            out = subprocess.check_output(
                ["hyprctl", "getoption", opt, "-j"],
                stderr=subprocess.DEVNULL,
            ).decode("utf-8")
            data = json.loads(out)
            if "int" in data:
                res[opt] = data["int"]
            elif "float" in data:
                res[opt] = data["float"]
            elif "bool" in data:
                res[opt] = data["bool"]
            elif "str" in data:
                res[opt] = data["str"]
            elif "custom" in data:
                res[opt] = data["custom"]
            elif "css" in data:
                parts = str(data["css"]).split()
                if parts:
                    res[opt] = int(parts[0])
        except Exception:
            continue

    print(json.dumps(res))


def update_lua(content, updates):
    lines = content.split("\n")
    scope = []

    flat_updates = {}

    def flatten(d, prefix=""):
        for k, v in d.items():
            if isinstance(v, dict):
                flatten(v, prefix + k + ".")
            else:
                flat_updates[prefix + k] = v

    flatten(updates)

    out_lines = []
    i = 0
    seen_keys = set()
    seen_top_level = set()

    def format_lua_val(v):
        if isinstance(v, bool):
            return str(v).lower()
        if isinstance(v, (int, float)):
            return str(v)
        if isinstance(v, str):
            if (v.startswith('"') and v.endswith('"')) or (
                v.startswith("'") and v.endswith("'")
            ):
                return v
            return f'"{v}"'
        return str(v)

    while i < len(lines):
        line = lines[i]

        m_config_end = re.search(r"^\s*\}\)", line)
        if m_config_end and len(scope) == 0:
            for top_k, top_v in updates.items():
                if top_k not in seen_top_level:
                    out_lines.append(f"        {top_k} = {{")

                    def write_block(d, indent_lvl):
                        for k, v in d.items():
                            indent = " " * (indent_lvl * 8)
                            if isinstance(v, dict):
                                out_lines.append(f"{indent}{k} = {{")
                                write_block(v, indent_lvl + 1)
                                out_lines.append(f"{indent}}},")
                            else:
                                v_str = format_lua_val(v)
                                out_lines.append(f"{indent}{k} = {v_str},")

                    write_block(top_v, 2)
                    out_lines.append("        },")
            out_lines.append(line)
            i += 1
            continue

        m_start = re.search(r"^\s*([a-zA-Z0-9_]+)\s*=\s*\{", line)
        if m_start:
            scope_name = m_start.group(1)
            scope.append(scope_name)
            if len(scope) == 1:
                seen_top_level.add(scope_name)
            out_lines.append(line)
            i += 1
            continue

        m_end = re.search(r"^\s*\},?", line)
        if m_end and len(scope) > 0:
            current_prefix = ".".join(scope) + "."

            missing_in_scope = {}
            for k, v in flat_updates.items():
                if k.startswith(current_prefix) and k not in seen_keys:
                    sub_path = k[len(current_prefix) :].split(".")
                    curr = missing_in_scope
                    for p in sub_path[:-1]:
                        if p not in curr:
                            curr[p] = {}
                        curr = curr[p]
                    curr[sub_path[-1]] = v
                    seen_keys.add(k)

            if missing_in_scope:

                def write_missing(d, indent_lvl):
                    indent_str = " " * (indent_lvl * 8 - 8)
                    for mk, mv in d.items():
                        if isinstance(mv, dict):
                            out_lines.append(f"{indent_str}{mk} = {{")
                            write_missing(mv, indent_lvl + 1)
                            out_lines.append(f"{indent_str}}},")
                        else:
                            v_str = format_lua_val(mv)
                            out_lines.append(f"{indent_str}{mk} = {v_str},")

                write_missing(missing_in_scope, len(scope) + 2)

            scope.pop()
            out_lines.append(line)
            i += 1
            continue

        m_kv = re.search(r"^(\s*)([a-zA-Z0-9_]+)(\s*=\s*)([^,]+)(,?)", line)
        if m_kv and len(scope) > 0:
            key = m_kv.group(2)
            full_key = ".".join(scope) + "." + key
            if full_key in flat_updates:
                val = flat_updates[full_key]
                v_str = format_lua_val(val)
                out_lines.append(
                    f"{m_kv.group(1)}{key}{m_kv.group(3)}{v_str}{m_kv.group(5)}"
                )
                seen_keys.add(full_key)
                i += 1
                continue

        out_lines.append(line)
        i += 1

    return "\n".join(out_lines)


def update():
    if len(sys.argv) < 2:
        return

    try:
        updates = json.loads(sys.argv[1])
    except json.JSONDecodeError:
        return

    # auchlinux: eclipse's Hyprland preferences live with the desktop's
    # state, where the eclipse style's look (~/.config/hypr/styles/eclipse.lua)
    # reads them, started from eclipse's own (userprefs.default.lua); then
    # that look is applied again, as eclipse's Hyprland reloads its file.
    state = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    prefs_path = os.path.join(state, "auch", "eclipse", "userprefs.lua")
    if not os.path.exists(prefs_path):
        os.makedirs(os.path.dirname(prefs_path), exist_ok=True)
        here = os.path.dirname(os.path.abspath(__file__))
        shutil.copyfile(os.path.join(here, "userprefs.default.lua"), prefs_path)

    with open(prefs_path, "r") as f:
        content = f.read()

    new_content = update_lua(content, updates)

    tmp = prefs_path + ".tmp"
    with open(tmp, "w") as f:
        f.write(new_content)
    os.replace(tmp, prefs_path)
    reapply_style(state)


def reapply_style(state):
    """The eclipse style's Hyprland look again, if it's the style now."""
    try:
        with open(os.path.join(state, "auch", "style")) as f:
            if f.read().strip() != "eclipse":
                return
    except OSError:
        return
    subprocess.run(
        [
            "hyprctl",
            "eval",
            "package.loaded['hyprland/workflows'] = nil; "
            "require('hyprland/workflows').apply_style('eclipse')",
        ],
        stderr=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
    )


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    sys.argv = [sys.argv[0]] + sys.argv[2:]
    if cmd == "read":
        read()
    elif cmd == "update":
        update()
    else:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
