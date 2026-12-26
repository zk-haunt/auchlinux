#!/usr/bin/env python3
"""Make the ready-made colour schemes (config/matugen/presets/*.json).

    python3 scripts/extras/make-colour-presets.py

Each is a matugen colour file, the same shape `matugen --json hex` writes:
wall-menu.sh hands it to `matugen json`, so every template the wallpaper
recolours (the shell, Hyprland, kitty, GTK, Qt) takes the scheme instead.
The Material roles are mapped from each scheme's own colours: its
background, the darker and lighter layers, the text and its dimmer shades,
an accent (primary), two more (secondary, tertiary) and its red (error).
matugen fills in the rest (the tonal palettes, base16) from the accent.
A scheme without a light variant uses the light roles matugen makes from
its accent. Run again after changing one; needs matugen.

Colours from each project's published palette, MIT unless said: Catppuccin,
Gruvbox, Rose Pine, Nord, Tokyo Night, Everforest (medium contrast); and
(after serpantinum's list): Dracula, Kanagawa (its
wave, dragon and lotus), Ayu (dark, mirage, light), One Dark and One Light,
Solarized, Monokai (Wimer Hazenberg's colours), Night Owl, Poimandres,
Vesper, SynthWave '84, Horizon, Material (Palenight, Ocean, Darker),
Nightfox and Carbonfox, Oxocarbon (Apache-2.0), GitHub's, Flexoki, Shades
of Purple, Cobalt2, PaperColor, Iceberg, Zenburn, Catppuccin Frappé and
Macchiato, Rosé Pine Moon, Tokyo Night Storm and Moon. And a set of
gemstones of our own: the surfaces tinted with the stone's colour rather
than plain greys ("colour focused").

Also writes presets/index.json: each scheme's name, label, family and five
colours (background, three accents, text) per mode, for the shell's picker.
"""
import json
import subprocess
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "config/matugen/presets"

# bg, mantle, crust: the background and two darker layers (dark) or the
# background and two layers further from white (light); s0-s2 the raised
# layers; overlay, subtext, text; accent (primary), accent2 (secondary),
# accent3 (tertiary), red (error).
SCHEMES = {
    "catppuccin": {
        "label": "Catppuccin",
        "dark": dict(bg="#1e1e2e", mantle="#181825", crust="#11111b", s0="#313244", s1="#45475a", s2="#585b70",
                     overlay="#6c7086", subtext="#a6adc8", text="#cdd6f4",
                     accent="#cba6f7", accent2="#b4befe", accent3="#f5c2e7", red="#f38ba8"),
        "light": dict(bg="#eff1f5", mantle="#e6e9ef", crust="#dce0e8", s0="#ccd0da", s1="#bcc0cc", s2="#acb0be",
                      overlay="#9ca0b0", subtext="#6c6f85", text="#4c4f69",
                      accent="#8839ef", accent2="#7287fd", accent3="#ea76cb", red="#d20f39"),
    },
    "gruvbox": {
        "label": "Gruvbox",
        "dark": dict(bg="#282828", mantle="#1d2021", crust="#141617", s0="#3c3836", s1="#504945", s2="#665c54",
                     overlay="#7c6f64", subtext="#bdae93", text="#ebdbb2",
                     accent="#fabd2f", accent2="#8ec07c", accent3="#fe8019", red="#fb4934"),
        "light": dict(bg="#fbf1c7", mantle="#f2e5bc", crust="#ebdbb2", s0="#d5c4a1", s1="#bdae93", s2="#a89984",
                      overlay="#928374", subtext="#665c54", text="#3c3836",
                      accent="#b57614", accent2="#427b58", accent3="#af3a03", red="#9d0006"),
    },
    "rosepine": {
        "label": "Rosé Pine",
        "dark": dict(bg="#191724", mantle="#16141f", crust="#110f18", s0="#1f1d2e", s1="#26233a", s2="#403d52",
                     overlay="#6e6a86", subtext="#908caa", text="#e0def4",
                     accent="#c4a7e7", accent2="#9ccfd8", accent3="#ebbcba", red="#eb6f92"),
        "light": dict(bg="#faf4ed", mantle="#f2e9e1", crust="#e4dcd4", s0="#f4ede8", s1="#dfdad9", s2="#cecacd",
                      overlay="#9893a5", subtext="#797593", text="#575279",
                      accent="#907aa9", accent2="#56949f", accent3="#d7827e", red="#b4637a"),
    },
    "nord": {
        "label": "Nord",
        "dark": dict(bg="#2e3440", mantle="#292e39", crust="#242933", s0="#3b4252", s1="#434c5e", s2="#4c566a",
                     overlay="#616e88", subtext="#d8dee9", text="#eceff4",
                     accent="#88c0d0", accent2="#81a1c1", accent3="#b48ead", red="#bf616a"),
        "light": dict(bg="#eceff4", mantle="#e5e9f0", crust="#d8dee9", s0="#d8dee9", s1="#c2c9d6", s2="#aeb6c4",
                      overlay="#8a94a7", subtext="#4c566a", text="#2e3440",
                      accent="#5e81ac", accent2="#81a1c1", accent3="#b48ead", red="#bf616a"),
    },
    "everforest": {
        "label": "Everforest",
        "dark": dict(bg="#2d353b", mantle="#272e33", crust="#232a2e", s0="#343f44", s1="#3d484d", s2="#475258",
                     overlay="#7a8478", subtext="#9da9a0", text="#d3c6aa",
                     accent="#a7c080", accent2="#83c092", accent3="#dbbc7f", red="#e67e80"),
        "light": dict(bg="#fdf6e3", mantle="#f4f0d9", crust="#efebd4", s0="#e6e2cc", s1="#e0dcc7", s2="#bdc3af",
                      overlay="#a6b0a0", subtext="#829181", text="#5c6a72",
                      accent="#8da101", accent2="#35a77c", accent3="#dfa000", red="#f85552"),
    },
    "tokyonight": {
        "label": "Tokyo Night",
        "dark": dict(bg="#1a1b26", mantle="#16161e", crust="#13131a", s0="#24283b", s1="#292e42", s2="#3b4261",
                     overlay="#565f89", subtext="#a9b1d6", text="#c0caf5",
                     accent="#7aa2f7", accent2="#7dcfff", accent3="#bb9af7", red="#f7768e"),
        "light": dict(bg="#e1e2e7", mantle="#d0d5e3", crust="#c4c8da", s0="#c4c8da", s1="#b6bfe2", s2="#a8aecb",
                      overlay="#8990b3", subtext="#6172b0", text="#3760bf",
                      accent="#2e7de9", accent2="#007197", accent3="#9854f1", red="#f52a65"),
    },
}


def rgb(h):
    return [int(h[i:i + 2], 16) for i in (1, 3, 5)]


def mix(a, b, t):
    """a toward b by t (0 = a, 1 = b)."""
    x, y = rgb(a), rgb(b)
    return "#%02x%02x%02x" % tuple(round(x[i] + (y[i] - x[i]) * t) for i in range(3))


def fill(dark, bg, text, accent, accent2, accent3, red, **given):
    """A whole palette from a scheme's background, text, three accents and
    red: the layers and the dimmer text mixed between them where the scheme
    doesn't name its own (given)."""
    if dark:
        p = dict(mantle=mix(bg, "#000000", 0.18), crust=mix(bg, "#000000", 0.34),
                 s0=mix(bg, text, 0.09), s1=mix(bg, text, 0.16), s2=mix(bg, text, 0.25),
                 overlay=mix(bg, text, 0.42), subtext=mix(bg, text, 0.72))
    else:
        p = dict(mantle=mix(bg, text, 0.04), crust=mix(bg, text, 0.09),
                 s0=mix(bg, text, 0.13), s1=mix(bg, text, 0.2), s2=mix(bg, text, 0.28),
                 overlay=mix(bg, text, 0.45), subtext=mix(bg, text, 0.75))
    p.update(bg=bg, text=text, accent=accent, accent2=accent2, accent3=accent3, red=red)
    p.update(given)
    return p


def D(*a, **k):
    return fill(True, *a, **k)


def L(*a, **k):
    return fill(False, *a, **k)


# the editor schemes: (bg, text, accent, accent2, accent3, red), the layers
# named where the scheme has them
SCHEMES.update({
    "dracula": {"label": "Dracula",
        "dark": D("#282a36", "#f8f8f2", "#bd93f9", "#8be9fd", "#ff79c6", "#ff5555",
                  mantle="#21222c", crust="#191a21", s0="#343746", s1="#44475a", overlay="#6272a4")},
    "kanagawa": {"label": "Kanagawa",
        "dark": D("#1f1f28", "#dcd7ba", "#7e9cd8", "#7aa89f", "#957fb8", "#e82424",
                  mantle="#1a1a22", crust="#16161d", s0="#2a2a37", s1="#363646", s2="#54546d", overlay="#727169", subtext="#c8c093"),
        "light": L("#f2ecbc", "#545464", "#4d699b", "#597b75", "#624c83", "#c84053",
                   mantle="#e5ddb0", crust="#dcd5ac", s0="#d5cea3", overlay="#8a8980", subtext="#716e61")},
    "kanagawa-dragon": {"label": "Kanagawa Dragon",
        "dark": D("#181616", "#c5c9c5", "#8ba4b0", "#8ea4a2", "#a292a3", "#c4746e",
                  mantle="#12120f", crust="#0d0c0c", s0="#282727", s1="#393836", s2="#625e5a", overlay="#737c73", subtext="#a6a69c")},
    "ayu": {"label": "Ayu",
        "dark": D("#0b0e14", "#bfbdb6", "#e6b450", "#39bae6", "#ffb454", "#d95757",
                  mantle="#0d1017", crust="#080a0f", s0="#131721", s1="#1b1f29", overlay="#565b66"),
        "light": L("#fcfcfc", "#5c6166", "#ffaa33", "#55b4d4", "#fa8d3e", "#e65050",
                   mantle="#f8f9fa", crust="#eef0f2", overlay="#8a9199")},
    "ayu-mirage": {"label": "Ayu Mirage",
        "dark": D("#242936", "#cccac2", "#ffcc66", "#5ccfe6", "#ffad66", "#ff6666",
                  mantle="#1f2430", crust="#1a1f29", overlay="#707a8c")},
    "onedark": {"label": "One Dark",
        "dark": D("#282c34", "#abb2bf", "#61afef", "#56b6c2", "#c678dd", "#e06c75",
                  mantle="#21252b", crust="#1b1f23", s0="#2c313a", s1="#3e4451", s2="#4b5263", overlay="#5c6370"),
        "light": L("#fafafa", "#383a42", "#4078f2", "#0184bc", "#a626a4", "#e45649",
                   mantle="#f0f0f1", crust="#e5e5e6", overlay="#a0a1a7", subtext="#696c77")},
    "solarized": {"label": "Solarized",
        "dark": D("#002b36", "#93a1a1", "#268bd2", "#2aa198", "#6c71c4", "#dc322f",
                  s0="#073642", s1="#0e4553", overlay="#586e75", subtext="#839496"),
        "light": L("#fdf6e3", "#586e75", "#268bd2", "#2aa198", "#6c71c4", "#dc322f",
                   mantle="#eee8d5", crust="#e4ddc8", overlay="#93a1a1", subtext="#657b83")},
    "monokai": {"label": "Monokai",
        "dark": D("#272822", "#f8f8f2", "#a6e22e", "#66d9ef", "#ae81ff", "#f92672",
                  mantle="#1e1f1c", crust="#171814", s0="#3e3d32", s1="#49483e", overlay="#75715e")},
    "nightowl": {"label": "Night Owl",
        "dark": D("#011627", "#d6deeb", "#82aaff", "#7fdbca", "#c792ea", "#ef5350",
                  mantle="#010e1a", crust="#010b14", s0="#0b2942", s1="#1d3b53", overlay="#637777")},
    "poimandres": {"label": "Poimandres",
        "dark": D("#1b1e28", "#a6accd", "#5de4c7", "#add7ff", "#fcc5e9", "#d0679d",
                  mantle="#171922", crust="#12141c", s0="#252b37", s1="#303340", overlay="#767c9d")},
    "vesper": {"label": "Vesper",
        "dark": D("#101010", "#ffffff", "#ffc799", "#99ffe4", "#a0a0a0", "#ff8080",
                  mantle="#0b0b0b", crust="#070707", s0="#1c1c1c", s1="#232323", s2="#282828", overlay="#505050", subtext="#a0a0a0")},
    "synthwave": {"label": "SynthWave '84",
        "dark": D("#262335", "#f4eee4", "#ff7edb", "#36f9f6", "#fede5d", "#fe4450",
                  mantle="#241b2f", crust="#171520", s0="#34294f", overlay="#848bbd")},
    "horizon": {"label": "Horizon",
        "dark": D("#1c1e26", "#d5d8da", "#e95678", "#25b0bc", "#b877db", "#e95678",
                  mantle="#16161c", crust="#121217", s0="#232530", s1="#2e303e", overlay="#6c6f93")},
    "palenight": {"label": "Palenight",
        "dark": D("#292d3e", "#a6accd", "#c792ea", "#89ddff", "#82aaff", "#f07178",
                  mantle="#202331", crust="#1b1e2b", s0="#34324a", overlay="#676e95")},
    "material-ocean": {"label": "Material Ocean",
        "dark": D("#0f111a", "#a6accd", "#84ffff", "#82aaff", "#c792ea", "#f07178",
                  mantle="#0b0d14", crust="#090b10", s0="#1a1c25", s1="#1f2233", overlay="#464b5d")},
    "material-darker": {"label": "Material Darker",
        "dark": D("#212121", "#eeffff", "#ff9800", "#89ddff", "#c792ea", "#f07178",
                  mantle="#1a1a1a", crust="#141414", s0="#292929", overlay="#545454", subtext="#b0bec5")},
    "nightfox": {"label": "Nightfox",
        "dark": D("#192330", "#cdcecf", "#719cd6", "#63cdcf", "#9d79d6", "#c94f6d",
                  mantle="#131a24", crust="#0e141c", s0="#212e3f", s1="#29394f", s2="#39506d", overlay="#738091")},
    "carbonfox": {"label": "Carbonfox",
        "dark": D("#161616", "#f2f4f8", "#78a9ff", "#3ddbd9", "#be95ff", "#ee5396",
                  mantle="#0c0c0c", crust="#080808", s0="#252525", s1="#353535", s2="#484848", overlay="#6e6f70")},
    "oxocarbon": {"label": "Oxocarbon",
        "dark": D("#161616", "#dde1e6", "#be95ff", "#3ddbd9", "#ff7eb6", "#ee5396",
                  s0="#262626", s1="#393939", s2="#525252"),
        "light": L("#ffffff", "#393939", "#8a3ffc", "#08bdba", "#ee5396", "#da1e28",
                   mantle="#f2f4f8", crust="#dde1e6")},
    "github": {"label": "GitHub",
        "dark": D("#0d1117", "#e6edf3", "#58a6ff", "#3fb950", "#bc8cff", "#f85149",
                  mantle="#010409", crust="#010409", s0="#161b22", s1="#21262d", s2="#30363d", overlay="#6e7681", subtext="#8b949e"),
        "light": L("#ffffff", "#1f2328", "#0969da", "#1a7f37", "#8250df", "#cf222e",
                   mantle="#f6f8fa", crust="#eaeef2", s0="#d0d7de", overlay="#8c959f", subtext="#656d76")},
    "flexoki": {"label": "Flexoki",
        "dark": D("#100f0f", "#cecdc3", "#3aa99f", "#4385be", "#ce5d97", "#d14d41",
                  mantle="#0b0a0a", crust="#080707", s0="#1c1b1a", s1="#282726", s2="#343331", overlay="#575653", subtext="#878580"),
        "light": L("#fffcf0", "#100f0f", "#24837b", "#205ea6", "#a02f6f", "#af3029",
                   mantle="#f2f0e5", crust="#e6e4d9", s0="#dad8ce", s1="#cecdc3", overlay="#b7b5ac", subtext="#6f6e69")},
    "shadesofpurple": {"label": "Shades of Purple",
        "dark": D("#2d2b55", "#ffffff", "#fad000", "#9effff", "#fb94ff", "#ff628c",
                  mantle="#1e1e3f", crust="#191936", overlay="#b362ff", subtext="#a599e9")},
    "cobalt2": {"label": "Cobalt2",
        "dark": D("#193549", "#ffffff", "#ffc600", "#9effff", "#ff9d00", "#ff628c",
                  mantle="#15232d", crust="#122738", s0="#1f4662", overlay="#0088ff")},
    "papercolor": {"label": "PaperColor",
        "dark": D("#1c1c1c", "#d0d0d0", "#5fafd7", "#00afaf", "#af87d7", "#ff5faf", overlay="#808080"),
        "light": L("#eeeeee", "#444444", "#005f87", "#0087af", "#8700af", "#af0000",
                   mantle="#e4e4e4", crust="#dadada", overlay="#878787")},
    "iceberg": {"label": "Iceberg",
        "dark": D("#161821", "#c6c8d1", "#84a0c6", "#89b8c2", "#a093c7", "#e27878",
                  s0="#1e2132", s1="#2a3158", overlay="#6b7089"),
        "light": L("#e8e9ec", "#33374c", "#2d539e", "#3f83a6", "#7759b4", "#cc517a",
                   mantle="#dcdfe7", crust="#cad0de", overlay="#8389a3")},
    "zenburn": {"label": "Zenburn",
        "dark": D("#3f3f3f", "#dcdccc", "#8cd0d3", "#93e0e3", "#dc8cc3", "#cc9393",
                  mantle="#383838", crust="#2b2b2b", s0="#4f4f4f", s1="#5f5f5f", overlay="#7f9f7f")},
    "catppuccin-frappe": {"label": "Catppuccin Frappé",
        "dark": D("#303446", "#c6d0f5", "#ca9ee6", "#babbf1", "#f4b8e4", "#e78284",
                  mantle="#292c3c", crust="#232634", s0="#414559", s1="#51576d", s2="#626880", overlay="#737994", subtext="#a5adce")},
    "catppuccin-macchiato": {"label": "Catppuccin Macchiato",
        "dark": D("#24273a", "#cad3f5", "#c6a0f6", "#b7bdf8", "#f5bde6", "#ed8796",
                  mantle="#1e2030", crust="#181926", s0="#363a4f", s1="#494d64", s2="#5b6078", overlay="#6e738d", subtext="#a5adcb")},
    "rosepine-moon": {"label": "Rosé Pine Moon",
        "dark": D("#232136", "#e0def4", "#c4a7e7", "#9ccfd8", "#ea9a97", "#eb6f92",
                  mantle="#2a273f", crust="#1d1b2d", s0="#393552", s1="#44415a", s2="#56526e", overlay="#6e6a86", subtext="#908caa")},
    "tokyonight-storm": {"label": "Tokyo Night Storm",
        "dark": D("#24283b", "#c0caf5", "#7aa2f7", "#7dcfff", "#bb9af7", "#f7768e",
                  mantle="#1f2335", crust="#1b1e2d", s0="#292e42", s1="#3b4261", s2="#414868", overlay="#565f89", subtext="#a9b1d6")},
    "tokyonight-moon": {"label": "Tokyo Night Moon",
        "dark": D("#222436", "#c8d3f5", "#82aaff", "#86e1fc", "#c099ff", "#ff757f",
                  mantle="#1e2030", crust="#191b29", s0="#2f334d", s1="#3b4261", s2="#444a73", overlay="#636da6", subtext="#828bb8")},
})
for _n, _s in SCHEMES.items():
    _s.setdefault("family", "editor")

# Gemstones, our own: each stone's colour is the accent and tints every
# surface (dark: deep and coloured, not grey; light: a pale wash of it); a
# second stone that goes with it is the third accent. (name, label, stone,
# companion)
GEMS = [
    ("amethyst", "Amethyst", "#9b6bd6", "#e8a6c9"),
    ("ruby", "Ruby", "#e0245e", "#f2b880"),
    ("sapphire", "Sapphire", "#2f6fd8", "#8fd3e8"),
    ("emerald", "Emerald", "#2fbf71", "#d8c46a"),
    ("topaz", "Topaz", "#f0a640", "#7fb8e8"),
    ("jade", "Jade", "#2fa37f", "#c9d98a"),
    ("lapis", "Lapis", "#3d5fbf", "#e6c35c"),
    ("garnet", "Garnet", "#b23a48", "#e8b4a0"),
    ("opal", "Opal", "#7fc7c0", "#e8a6d6"),
    ("obsidian", "Obsidian", "#8a87b8", "#c7a6e8"),
    ("amber", "Amber", "#e8a317", "#d96c3a"),
    ("citrine", "Citrine", "#d9c22e", "#9fd9a0"),
    ("aquamarine", "Aquamarine", "#4fd6c1", "#9fb4f0"),
    ("rosequartz", "Rose Quartz", "#e8a0b8", "#b8a6e8"),
    ("peridot", "Peridot", "#9cc43a", "#e8d27a"),
    ("turquoise", "Turquoise", "#2ec4c4", "#f0a070"),
    ("moonstone", "Moonstone", "#a8bcd8", "#d8c8e8"),
    ("malachite", "Malachite", "#1fa36b", "#7fd6c1"),
    ("tanzanite", "Tanzanite", "#5a5fd6", "#c08ae8"),
    ("coral", "Coral", "#f0785a", "#f0c07a"),
]
for _name, _label, _stone, _with in GEMS:
    SCHEMES[_name] = {"label": _label, "family": "gem",
        "dark": D(mix("#0c0b10", _stone, 0.10), mix("#ededf2", _stone, 0.10), _stone, mix(_stone, "#ffffff", 0.35), _with, "#e5534b",
                  mantle=mix("#08070b", _stone, 0.08), crust=mix("#050408", _stone, 0.06),
                  s0=mix("#16151c", _stone, 0.16), s1=mix("#1f1d27", _stone, 0.20), s2=mix("#2b2935", _stone, 0.24)),
        "light": L(mix("#fbfbfd", _stone, 0.07), mix("#1d1b22", _stone, 0.12), mix(_stone, "#000000", 0.25), mix(_stone, "#000000", 0.45), mix(_with, "#000000", 0.3), "#c62f2f",
                   mantle=mix("#f2f2f5", _stone, 0.10), crust=mix("#e6e6eb", _stone, 0.13))}


def roles(p, dark):
    on_accent = p["crust"] if dark else "#ffffff"
    r = {
        "background": p["bg"], "surface": p["bg"],
        "on_background": p["text"], "on_surface": p["text"],
        "surface_variant": p["s0"] if dark else p["crust"],
        "on_surface_variant": p["subtext"],
        "outline": p["overlay"], "outline_variant": p["s1"],
        "inverse_surface": p["text"], "inverse_on_surface": p["bg"],
        "inverse_primary": mix(p["accent"], p["bg"], 0.45),
        "surface_tint": p["accent"], "source_color": p["accent"],
        "scrim": "#000000", "shadow": "#000000",
    }
    if dark:
        r.update({
            "surface_dim": p["crust"], "surface_bright": p["s1"],
            "surface_container_lowest": p["crust"], "surface_container_low": p["mantle"],
            "surface_container": mix(p["bg"], p["s0"], 0.5),
            "surface_container_high": p["s0"], "surface_container_highest": p["s1"],
        })
    else:
        r.update({
            "surface_dim": p["crust"], "surface_bright": mix(p["bg"], "#ffffff", 0.6),
            "surface_container_lowest": mix(p["bg"], "#ffffff", 0.6), "surface_container_low": p["bg"],
            "surface_container": p["mantle"],
            "surface_container_high": p["crust"], "surface_container_highest": p["s0"],
        })
    for role, key in (("primary", "accent"), ("secondary", "accent2"), ("tertiary", "accent3"), ("error", "red")):
        c = p[key]
        r[role] = c
        r["on_" + role] = on_accent
        r[role + "_container"] = mix(c, p["bg"], 0.72 if dark else 0.78)
        r["on_" + role + "_container"] = mix(c, p["text"], 0.35 if dark else 0.55)
        if role != "error":
            r[role + "_fixed"] = c
            r[role + "_fixed_dim"] = mix(c, p["bg"], 0.25)
            r["on_" + role + "_fixed"] = p["crust"] if dark else p["text"]
            r["on_" + role + "_fixed_variant"] = mix(c, p["bg"], 0.6)
    return r


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    index = []
    for name, s in SCHEMES.items():
        dump = subprocess.run(["matugen", "color", "hex", s["dark"]["accent"], "--dry-run", "--json", "hex", "-q"],
                              check=True, capture_output=True, text=True).stdout
        d = json.loads(dump)
        for mode in ("dark", "light"):
            if mode in s:
                for role, colour in roles(s[mode], mode == "dark").items():
                    if role in d["colors"]:
                        d["colors"][role][mode] = {"color": colour}
        # "default" is set to the mode in use when it's applied (wall-menu.sh)
        for role in d["colors"]:
            d["colors"][role]["default"] = dict(d["colors"][role]["dark"])
        d["image"] = ""
        d["preset"] = {"name": name, "label": s["label"], "family": s.get("family", "editor")}
        (OUT / f"{name}.json").write_text(json.dumps(d, indent=1) + "\n")
        print("wrote", OUT / f"{name}.json")
        dots = {}
        for mode in ("dark", "light"):
            c = d["colors"]
            dots[mode] = [c[r][mode]["color"] for r in ("background", "primary", "secondary", "tertiary", "on_background")]
        index.append({"name": name, "label": s["label"], "family": s.get("family", "editor"), "dots": dots,
                      "light": "light" in s})
    (OUT / "index.json").write_text(json.dumps(index, indent=1, ensure_ascii=False) + "\n")
    print("wrote", OUT / "index.json")


if __name__ == "__main__":
    main()
