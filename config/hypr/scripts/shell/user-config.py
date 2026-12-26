#!/usr/bin/env python3
"""Your own Hyprland settings from the Settings app, kept apart from the repo so deploys never undo them:

    user-config.py input '<json>'    Settings → Keyboard & mouse
    user-config.py rules '<json>'    Settings → Keyboard & mouse → Window rules
    user-config.py layout '<json>'   Settings → Layouts
    user-config.py keys '<json>'     Settings → Keys
    user-config.py show input|rules|layout|keys  print what's saved (JSON)

Each writes ~/.config/hypr/user/<what>.lua, a Lua table that hyprland/input.lua
and hyprland.lua loadfile at start (not watched, so no reload), and applies it
at once via `hyprctl eval`. Only the settings listed below are kept, so the
file can't carry arbitrary Lua.

input: { kb_layout, kb_variant, kb_options, repeat_rate, repeat_delay,
         numlock_by_default, sensitivity, accel_profile, left_handed,
         natural_scroll, touchpad: { natural_scroll, tap_to_click,
         disable_while_typing, scroll_factor, clickfinger_behavior,
         tap_and_drag, middle_button_emulation } }
rules: [ { name, on, class, title, float, center, size: [w, h],
           workspace, opacity, pin, no_blur, fullscreen } ]
layout: { layout: dwindle|master|scrolling|monocle,
          dwindle: { preserve_split, smart_split, force_split, default_split_ratio },
          master: { new_status, new_on_top, orientation, mfact },
          scrolling: { column_width, focus_fit_method, fullscreen_on_one_column,
                       wrap_focus } }
keys: { "<a bind's first keys>": "<its new keys>" or "" (off) }, as Hyprland
      writes them ("SUPER + SHIFT + Return"); applied at start, so it reloads the config.
"""
import json
import os
import re
import subprocess
import sys

DIR = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "hypr", "user")

INPUT = {
    "kb_layout": str, "kb_variant": str, "kb_options": str,
    "repeat_rate": int, "repeat_delay": int, "numlock_by_default": bool,
    "sensitivity": float, "accel_profile": str, "left_handed": bool, "natural_scroll": bool,
}
TOUCHPAD = {
    "natural_scroll": bool, "tap_to_click": bool, "disable_while_typing": bool,
    "scroll_factor": float, "clickfinger_behavior": bool, "tap_and_drag": bool,
    "middle_button_emulation": bool,
}


def lua_str(s):
    s = str(s)[:300]
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def lua(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(round(v, 3)) if isinstance(v, float) else str(v)
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x) for x in v) + " }"
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {lua(x)}" for k, x in v.items()) + " }"
    raise ValueError(v)


def typed(spec, data):
    out = {}
    for k, t in spec.items():
        if k in data and data[k] is not None:
            try:
                v = t(data[k]) if t is not bool else bool(data[k])
            except (TypeError, ValueError):
                continue
            if t is str and not re.fullmatch(r"[A-Za-z0-9_,:.+()-]*", v):
                continue   # xkb names and options only
            out[k] = v
    return out


def clean_input(data):
    out = typed(INPUT, data)
    if out.get("accel_profile") not in (None, "adaptive", "flat"):
        out.pop("accel_profile")
    if "repeat_rate" in out:
        out["repeat_rate"] = max(5, min(100, out["repeat_rate"]))
    if "repeat_delay" in out:
        out["repeat_delay"] = max(100, min(2000, out["repeat_delay"]))
    if "sensitivity" in out:
        out["sensitivity"] = max(-1.0, min(1.0, out["sensitivity"]))
    tp = typed(TOUCHPAD, data.get("touchpad") or {})
    if "scroll_factor" in tp:
        tp["scroll_factor"] = max(0.1, min(3.0, tp["scroll_factor"]))
    if tp:
        out["touchpad"] = tp
    return out


LAYOUTS = ("dwindle", "master", "scrolling", "monocle")


def clean_layout(data):
    """Only these values, each checked against what Hyprland 0.57 takes."""
    out = {}
    if data.get("layout") in LAYOUTS:
        out["layout"] = data["layout"]
    d = data.get("dwindle") or {}
    dw = {}
    for k in ("preserve_split", "smart_split"):
        if isinstance(d.get(k), bool):
            dw[k] = d[k]
    if d.get("force_split") in (0, 1, 2):
        dw["force_split"] = d["force_split"]
    try:
        if d.get("default_split_ratio") is not None:
            dw["default_split_ratio"] = max(0.1, min(1.9, float(d["default_split_ratio"])))
    except (TypeError, ValueError):
        pass
    if dw:
        out["dwindle"] = dw
    m = data.get("master") or {}
    ms = {}
    if m.get("new_status") in ("master", "slave", "inherit"):
        ms["new_status"] = m["new_status"]
    if isinstance(m.get("new_on_top"), bool):
        ms["new_on_top"] = m["new_on_top"]
    if m.get("orientation") in ("left", "right", "top", "bottom", "center"):
        ms["orientation"] = m["orientation"]
    try:
        if m.get("mfact") is not None:
            ms["mfact"] = max(0.1, min(0.9, float(m["mfact"])))
    except (TypeError, ValueError):
        pass
    if ms:
        out["master"] = ms
    c = data.get("scrolling") or {}
    sc = {}
    try:
        if c.get("column_width") is not None:
            sc["column_width"] = max(0.1, min(1.0, float(c["column_width"])))
    except (TypeError, ValueError):
        pass
    if c.get("focus_fit_method") in (0, 1):
        sc["focus_fit_method"] = c["focus_fit_method"]
    for k in ("fullscreen_on_one_column", "wrap_focus"):
        if isinstance(c.get(k), bool):
            sc[k] = c[k]
    if sc:
        out["scrolling"] = sc
    return out


def layout_config(t):
    """The table for hl.config: general.layout plus each layout's options."""
    cfg = {k: v for k, v in t.items() if k != "layout"}
    if "layout" in t:
        cfg["general"] = {"layout": t["layout"]}
    return cfg


def clean_rules(data):
    rules = []
    for r in data if isinstance(data, list) else []:
        if not isinstance(r, dict):
            continue
        cls, title = str(r.get("class") or ""), str(r.get("title") or "")
        if not cls and not title:
            continue
        rule = {"name": re.sub(r"[^a-z0-9_]", "_", str(r.get("name") or "rule").lower())[:40],
                "on": r.get("on") is not False, "class": cls[:200], "title": title[:200]}
        for k in ("float", "center", "pin", "no_blur", "fullscreen"):
            if r.get(k) is True:
                rule[k] = True
        if isinstance(r.get("size"), list) and len(r["size"]) == 2:
            try:
                rule["size"] = [max(50, int(r["size"][0])), max(50, int(r["size"][1]))]
            except (TypeError, ValueError):
                pass
        if r.get("workspace") not in (None, ""):
            try:
                rule["workspace"] = max(1, min(99, int(r["workspace"])))
            except (TypeError, ValueError):
                pass
        if r.get("opacity") not in (None, ""):
            try:
                rule["opacity"] = max(0.2, min(1.0, float(r["opacity"])))
            except (TypeError, ValueError):
                pass
        rules.append(rule)
    return rules[:60]


def rule_lua(r):
    """One rule as Hyprland's window_rule (named, so applying again replaces it)."""
    match = {}
    if r["class"]:
        match["class"] = r["class"]
    if r["title"]:
        match["title"] = r["title"]
    fields = {"name": "user_" + r["name"], "match": match}
    if r.get("float"):
        fields["float"] = True
    if r.get("center"):
        fields["center"] = True
    if r.get("pin"):
        fields["pin"] = True
    if r.get("fullscreen"):
        fields["fullscreen"] = True
    if r.get("no_blur"):
        fields["no_blur"] = True
    if "size" in r:
        fields["size"] = f'{r["size"][0]} {r["size"][1]}'
    if "workspace" in r:
        fields["workspace"] = str(r["workspace"])
    if "opacity" in r:
        fields["opacity"] = str(r["opacity"])
    return "hl.window_rule(" + lua(fields) + "):set_enabled(" + ("true" if r["on"] else "false") + ")"


KEYS = re.compile(r"^[A-Za-z0-9_:]+( \+ [A-Za-z0-9_:]+)*$")


def clean_keys(data):
    """Only {keys: keys or ""}, each in Hyprland's "MOD + MOD + key" form."""
    out = {}
    if not isinstance(data, dict):
        return out
    for k, v in list(data.items())[:300]:
        if not isinstance(k, str) or not isinstance(v, str):
            continue
        k = re.sub(r"\s*\+\s*", " + ", k.strip())
        v = re.sub(r"\s*\+\s*", " + ", v.strip())
        if KEYS.match(k) and (v == "" or KEYS.match(v)) and len(k) < 80 and len(v) < 80 and k != v:
            out[k] = v
    return out


def write(name, body):
    os.makedirs(DIR, exist_ok=True)
    path = os.path.join(DIR, name + ".lua")
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(body)
    os.replace(tmp, path)


def apply(code):
    r = subprocess.run(["hyprctl", "eval", code], capture_output=True, text=True)
    out = (r.stdout + r.stderr).strip()
    if r.returncode != 0 or out.startswith("error"):
        print(json.dumps({"ok": False, "error": out[:400]}))
        sys.exit(1)


def main():
    if len(sys.argv) < 3:
        print(__doc__.strip())
        sys.exit(2)
    what, arg = sys.argv[1], sys.argv[2]
    if what == "show":
        path = os.path.join(DIR, arg + ".json")
        try:
            print(open(path).read().strip() or "{}")
        except OSError:
            print("[]" if arg == "rules" else "{}")
        return
    data = json.loads(arg)
    if what == "input":
        t = clean_input(data)
        write("input", "-- Settings → Keyboard & mouse writes this (hypr/scripts/shell/user-config.py); hyprland/input.lua reads it.\nreturn " + lua(t) + "\n")
        apply("hl.config({ input = " + lua(t) + " })")
        saved = t
    elif what == "layout":
        t = clean_layout(data)
        write("layout", "-- Settings → Layouts writes this (hypr/scripts/shell/user-config.py); hyprland.lua reads it.\nreturn " + lua(layout_config(t)) + "\n")
        if t:
            apply("hl.config(" + lua(layout_config(t)) + ")")
        saved = t
    elif what == "rules":
        rules = clean_rules(data)
        try:
            before = {r["name"] for r in json.load(open(os.path.join(DIR, "rules.json")))}
        except (OSError, ValueError, TypeError, KeyError):
            before = set()
        body = "\n".join(rule_lua(r) for r in rules)
        write("rules", "-- Settings → Keyboard & mouse → Window rules writes this (hypr/scripts/shell/user-config.py); hyprland.lua runs it.\n-- Each rule is named, so running it again replaces it.\nreturn function()\n" + body + "\nend\n")
        with open(os.path.join(DIR, "rules.json"), "w") as f:
            json.dump(rules, f)
        if before - {r["name"] for r in rules}:
            # a removed rule can't be dropped live: reload the config (it runs this file last)
            subprocess.run(["hyprctl", "reload"], capture_output=True)
        elif body:
            apply(body)
        saved = rules
    elif what == "keys":
        moves = clean_keys(data)
        write("keys", "-- Settings → Keys writes this (hypr/scripts/shell/user-config.py); hyprland.lua moves the binds.\n"
              "-- A bind's first keys = its new keys (\"\" switches it off).\nreturn {\n"
              + "".join(f"    [{lua_str(k)}] = {lua_str(v)},\n" for k, v in moves.items()) + "}\n")
        with open(os.path.join(DIR, "keys.json"), "w") as f:
            json.dump(moves, f)
        r = subprocess.run(["hyprctl", "reload"], capture_output=True, text=True)
        if r.returncode != 0:
            print(json.dumps({"ok": False, "error": (r.stdout + r.stderr).strip()[:400]}))
            sys.exit(1)
        saved = moves
    else:
        print(__doc__.strip())
        sys.exit(2)
    with open(os.path.join(DIR, what + ".json"), "w") as f:
        json.dump(saved, f)
    print(json.dumps({"ok": True, "saved": saved}))


if __name__ == "__main__":
    main()
