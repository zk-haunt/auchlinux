#!/usr/bin/env python3
"""The Eclipse style's colours (Core/Theme.qml runs it).

    theme.py generate IMAGE [WRITE_ACTIVE]   a dark and a light scheme from a
                                             wallpaper (ImageMagick), into
                                             ~/.cache/auch/eclipse
    theme.py apply                           the active scheme to Hyprland's
                                             window colours (hypr-colors.lua)
"""
import json
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True


# ── Colour helpers ────────────────────────────────────────────────────────

def sanitize_color(c):
    s = str(c)
    if s.startswith("#") and len(s) > 7:
        return "#" + s[-6:]
    return s


def get_brightness(c):
    s = str(c)
    r, g, b = 0, 0, 0
    if s.startswith("#"):
        if len(s) == 7:
            r = int(s[1:3], 16) / 255.0
            g = int(s[3:5], 16) / 255.0
            b = int(s[5:7], 16) / 255.0
        elif len(s) == 9:
            r = int(s[3:5], 16) / 255.0
            g = int(s[5:7], 16) / 255.0
            b = int(s[7:9], 16) / 255.0
        elif len(s) == 4:
            r = int(s[1:2] * 2, 16) / 255.0
            g = int(s[2:3] * 2, 16) / 255.0
            b = int(s[3:4] * 2, 16) / 255.0
    return r * 0.299 + g * 0.587 + b * 0.114


def hypr_color(c, alpha=""):
    s = str(c)
    if s.startswith("#"):
        s = s[1:]
    if len(s) == 8:
        a = s[0:2]
        rgb = s[2:]
        if alpha:
            return f"rgba({rgb}{alpha})"
        else:
            return f"rgba({rgb}{a})"
    if alpha:
        return f"rgba({s}{alpha})"
    else:
        return f"rgb({s})"


def blend_hex(f_hex, b_hex, w):
    f, b = f_hex.lstrip("#"), b_hex.lstrip("#")
    if len(f) == 3:
        f = "".join(c * 2 for c in f)
    if len(b) == 3:
        b = "".join(c * 2 for c in b)
    if len(f) > 6:
        f = f[-6:]
    if len(b) > 6:
        b = b[-6:]
    if len(f) != 6 or len(b) != 6:
        return b_hex
    rf, gf, bf = int(f[0:2], 16), int(f[2:4], 16), int(f[4:6], 16)
    rb, gb, bb = int(b[0:2], 16), int(b[2:4], 16), int(b[4:6], 16)
    return f"#{int(rf*w + rb*(1-w)):02x}{int(gf*w + gb*(1-w)):02x}{int(bf*w + bb*(1-w)):02x}"


def rgb_to_hsl(r, g, b):
    r_pct = r / 255.0
    g_pct = g / 255.0
    b_pct = b / 255.0
    max_c = max(r_pct, g_pct, b_pct)
    min_c = min(r_pct, g_pct, b_pct)
    l = (max_c + min_c) / 2.0
    if max_c == min_c:
        h = s = 0.0
    else:
        d = max_c - min_c
        s = d / (2.0 - max_c - min_c) if l > 0.5 else d / (max_c + min_c)
        if max_c == r_pct:
            h = (g_pct - b_pct) / d + (6.0 if g_pct < b_pct else 0.0)
        elif max_c == g_pct:
            h = (b_pct - r_pct) / d + 2.0
        else:
            h = (r_pct - g_pct) / d + 4.0
        h /= 6.0
    return h * 360.0, s, l


def hue_distance(h1, h2):
    d = abs(h1 - h2) % 360
    return 360 - d if d > 180 else d


def clamp_rgb(val):
    return max(0, min(255, int(val)))


def to_hex(r, g, b):
    return f"#{r:02x}{g:02x}{b:02x}"


def force_hsl(h, s, l, target_s, target_l):
    s = max(target_s, s)
    c = (1.0 - abs(2.0 * target_l - 1.0)) * s
    x = c * (1.0 - abs((h / 60.0) % 2.0 - 1.0))
    m = target_l - c / 2.0
    if 0 <= h < 60:
        r, g, b = c, x, 0
    elif 60 <= h < 120:
        r, g, b = x, c, 0
    elif 120 <= h < 180:
        r, g, b = 0, c, x
    elif 180 <= h < 240:
        r, g, b = 0, x, c
    elif 240 <= h < 300:
        r, g, b = x, 0, c
    else:
        r, g, b = c, 0, x
    return to_hex(
        clamp_rgb((r + m) * 255), clamp_rgb((g + m) * 255), clamp_rgb((b + m) * 255)
    )


def get_chroma(color_obj):
    return (
        max(color_obj["r"], color_obj["g"], color_obj["b"])
        - min(color_obj["r"], color_obj["g"], color_obj["b"])
    ) / 255.0


def color_distance(c1, c2):
    r1, g1, b1 = int(c1[1:3], 16), int(c1[3:5], 16), int(c1[5:7], 16)
    r2, g2, b2 = int(c2[1:3], 16), int(c2[3:5], 16), int(c2[5:7], 16)
    return (r1 - r2) ** 2 + (g1 - g2) ** 2 + (b1 - b2) ** 2


def resolve_color(c, bg_color="#000000", fallback=None):
    if not c:
        return fallback if fallback is not None else sanitize_color(bg_color)
    s = str(c).strip()
    bg_clean = sanitize_color(bg_color)
    if s.startswith("#"):
        if len(s) == 9:  # Qt ARGB format: #AARRGGBB
            try:
                alpha = int(s[1:3], 16) / 255.0
                rgb = "#" + s[3:9]
                return blend_hex(rgb, bg_clean, alpha)
            except ValueError:
                return fallback if fallback is not None else bg_clean
        elif len(s) == 7:
            return s
        elif len(s) == 4:
            return "#" + "".join(ch * 2 for ch in s[1:4])
    if fallback is not None:
        return fallback
    return sanitize_color(s)

# ── Reading the wallpaper ─────────────────────────────────────────────────

def prepare_image(image_path):
    processing_path = image_path
    magick_path = image_path

    ext = os.path.splitext(image_path)[1].lower()
    if ext in [".gif", ".webp"]:
        home = os.path.expanduser("~")
        frames_dir = os.path.join(home, ".cache", "auch", "eclipse", "frames")
        os.makedirs(frames_dir, exist_ok=True)
        base_name = os.path.basename(image_path)
        cached_frame = os.path.join(frames_dir, base_name + ".jpg")

        need_extract = True
        if os.path.exists(cached_frame):
            src_mtime = os.path.getmtime(image_path)
            cache_mtime = os.path.getmtime(cached_frame)
            if cache_mtime >= src_mtime:
                need_extract = False

        if need_extract:
            extracted = False
            # 1. Try GdkPixbuf (extremely fast and lightweight for GIF and WebP, reads only frame 0)
            try:
                import gi

                gi.require_version("GdkPixbuf", "2.0")
                from gi.repository import GdkPixbuf

                pixbuf = GdkPixbuf.Pixbuf.new_from_file(image_path)

                if pixbuf.get_has_alpha():
                    bg = GdkPixbuf.Pixbuf.new(
                        GdkPixbuf.Colorspace.RGB,
                        False,
                        8,
                        pixbuf.get_width(),
                        pixbuf.get_height(),
                    )
                    bg.fill(0x000000FF)
                    pixbuf.composite(
                        bg,
                        0,
                        0,
                        pixbuf.get_width(),
                        pixbuf.get_height(),
                        0,
                        0,
                        1.0,
                        1.0,
                        GdkPixbuf.InterpType.BILINEAR,
                        255,
                    )
                    pixbuf = bg

                pixbuf.savev(cached_frame, "jpeg", ["quality"], ["90"])
                extracted = True
            except Exception as e:
                print("Warning: GdkPixbuf frame extraction failed:", e)

            # 2. Fallback to ffmpeg (fast seek, decodes single frame without memory ballooning)
            if not extracted:
                try:
                    res = subprocess.run(
                        [
                            "ffmpeg",
                            "-y",
                            "-ss",
                            "0",
                            "-i",
                            image_path,
                            "-vframes",
                            "1",
                            cached_frame,
                        ],
                        capture_output=True,
                    )
                    if res.returncode == 0 and os.path.exists(cached_frame):
                        extracted = True
                except Exception as e:
                    print("Warning: ffmpeg frame extraction failed:", e)

        if os.path.exists(cached_frame):
            processing_path = cached_frame
            magick_path = cached_frame
        else:
            print("Warning: no cached frame available, using original file.")

    return processing_path, magick_path


def image_brightness(magick_path):
    try:
        cmd_mean = [
            "magick",
            magick_path,
            "-background",
            "black",
            "-alpha",
            "remove",
            "-colorspace",
            "gray",
            "-format",
            "%[fx:mean]",
            "info:",
        ]
        res_mean = subprocess.run(
            cmd_mean,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=True,
        )
        out_clean = res_mean.stdout.strip()
        val = out_clean.split()[0] if out_clean else "0.2"
        match = re.search(r"[0-9\.]+", val)
        if match:
            return float(match.group(0))
        return 0.2
    except Exception as e:
        print("Error getting image mean, falling back to dark:", e)
        return 0.2


def extract_histogram_colors(magick_path):
    histogram_colors = {}
    try:
        cmd_magick = [
            "magick",
            magick_path,
            "-background",
            "black",
            "-alpha",
            "remove",
            "-resize",
            "100x100",
            "-colors",
            "32",
            "-format",
            "%c",
            "histogram:info:",
        ]
        res_magick = subprocess.run(
            cmd_magick,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=True,
        )
        for line in res_magick.stdout.splitlines():
            m = re.search(r"(\d+):\s*\(.*?\)\s*(#[0-9a-fA-F]{6})", line)
            if m:
                count = int(m.group(1))
                hex_c = m.group(2).lower()
                histogram_colors[hex_c] = histogram_colors.get(hex_c, 0) + count
    except Exception as e:
        print("Warning: failed to extract colors from ImageMagick histogram:", e)
    return histogram_colors


def generate_palette(histogram_colors):
    sorted_hist = sorted(histogram_colors.items(), key=lambda x: x[1], reverse=True)
    unique_hex = [c[0] for c in sorted_hist]

    color_objs = []
    for hex_c in unique_hex:
        r = int(hex_c[1:3], 16)
        g = int(hex_c[3:5], 16)
        b = int(hex_c[5:7], 16)
        h, s, l = rgb_to_hsl(r, g, b)
        pixels = histogram_colors[hex_c]
        color_objs.append(
            {
                "hex": hex_c,
                "r": r,
                "g": g,
                "b": b,
                "h": h,
                "s": s,
                "l": l,
                "pixels": pixels,
            }
        )

    if not color_objs:
        return None, None

    bg_color = color_objs[0]

    total_colorful_px = 0
    total_px = 0
    best_tint_hue = 0.0
    max_tint_chroma = -1.0
    total_px_count = sum(histogram_colors.values())

    for hex_c, count in histogram_colors.items():
        hr, hg, hb = int(hex_c[1:3], 16), int(hex_c[3:5], 16), int(hex_c[5:7], 16)
        h, s, l = rgb_to_hsl(hr, hg, hb)
        hchroma = (max(hr, hg, hb) - min(hr, hg, hb)) / 255.0

        if (
            l > 0.20
            and l < 0.90
            and hchroma < 0.15
            and (count / total_px_count) > 0.005
        ):
            if hchroma > max_tint_chroma:
                max_tint_chroma = hchroma
                best_tint_hue = h

        if hchroma >= 0.08:
            total_colorful_px += count
        total_px += count

    colorful_ratio = total_colorful_px / total_px if total_px > 0 else 0.0
    is_grayscale_image = colorful_ratio < 0.05

    colorful_candidates = [c for c in color_objs if get_chroma(c) >= 0.08]
    if is_grayscale_image:
        dominant_hue = best_tint_hue
        dominant_sat = 0.15
    elif colorful_candidates:
        dominant_cand = max(colorful_candidates, key=lambda c: c["pixels"])
        dominant_hue = dominant_cand["h"]
        dominant_sat = dominant_cand["s"]
    else:
        dominant_hue = best_tint_hue
        dominant_sat = 0.15

    bg_s = max(0.10, min(0.20, dominant_sat * 0.5))
    bg_val_dark = force_hsl(dominant_hue, bg_s, bg_color["l"], bg_s, 0.04)
    bg_val_light = force_hsl(dominant_hue, bg_s, bg_color["l"], bg_s, 0.92)

    top_colors = color_objs[:10]
    colorful_top = [c for c in top_colors if get_chroma(c) >= 0.08]
    if colorful_top and not is_grayscale_image:
        primary_accent = max(colorful_top, key=get_chroma)
    else:
        primary_accent = top_colors[0]

    is_grayscale_theme = (get_chroma(primary_accent) < 0.08) or is_grayscale_image

    if is_grayscale_theme:
        if max_tint_chroma > 0.01:
            accent_color_dark = force_hsl(dominant_hue, 0.40, 0.0, 0.40, 0.80)
            accent_color_light = force_hsl(dominant_hue, 0.40, 0.0, 0.40, 0.40)
        else:
            accent_color_dark = force_hsl(0, 0.0, 0.0, 0.0, 0.95)
            accent_color_light = force_hsl(0, 0.0, 0.0, 0.0, 0.05)
    else:
        accent_color_dark = force_hsl(
            primary_accent["h"], primary_accent["s"], primary_accent["l"], 0.50, 0.60
        )
        accent_color_light = force_hsl(
            primary_accent["h"], primary_accent["s"], primary_accent["l"], 0.50, 0.45
        )

    fg_val_dark = force_hsl(dominant_hue, bg_s, 0.5, bg_s * 0.15, 0.95)
    fg_val_light = force_hsl(dominant_hue, bg_s, 0.5, bg_s * 0.15, 0.16)

    def get_comp(acc):
        h_acc, s_acc, l_acc = rgb_to_hsl(
            int(acc[1:3], 16), int(acc[3:5], 16), int(acc[5:7], 16)
        )
        return force_hsl((h_acc + 45) % 360, s_acc, l_acc, s_acc, l_acc)

    dark = {
        "name": "Wallpaper Theme",
        "generateFromWallpaper": True,
        "bg": bg_val_dark,
        "fg": fg_val_dark,
        "accent": accent_color_dark,
        "accentComplementary": get_comp(accent_color_dark),
    }

    light = {
        "name": "Wallpaper Theme Light",
        "generateFromWallpaper": True,
        "bg": bg_val_light,
        "fg": fg_val_light,
        "accent": accent_color_light,
        "accentComplementary": get_comp(accent_color_light),
    }

    return dark, light

# ── Hyprland's colours ────────────────────────────────────────────────────

def apply_hyprland(home, colors):
    bg = colors["bg"]
    border = colors["border"]
    accent = colors["accent"]
    accentComplementary = colors["accentComplementary"]
    muted = colors["muted"]
    shadow = colors["shadow"]
    bgSecondary = colors["bgSecondary"]
    bgTertiary = colors.get("bgTertiary", bgSecondary)
    bgAccent = colors.get("bgAccent", accent)
    bgAccentComplementary = colors.get("bgAccentComplementary", accentComplementary)

    hypr_shadow_color = hypr_color(
        shadow, "73" if len(str(shadow).lstrip("#")) <= 6 else ""
    )
    hypr_content = f"""-- Generated by Quickshell Theme service
return {{
  bg = "{hypr_color(bg)}",
  border = "{hypr_color(border)}",
  border_alpha = "{hypr_color(border, "aa")}",
  accent = "{hypr_color(accent)}",
  accent_alpha = "{hypr_color(accent, "ee")}",
  accent_complementary = "{hypr_color(accentComplementary)}",
  accent_complementary_alpha = "{hypr_color(accentComplementary, "ee")}",
  bg_secondary = "{hypr_color(bgSecondary)}",
  bg_tertiary = "{hypr_color(bgTertiary)}",
  bg_accent = "{hypr_color(bgAccent)}",
  bg_accent_complementary = "{hypr_color(bgAccentComplementary)}",
  muted = "{hypr_color(muted)}",
  shadow = "{hypr_shadow_color}",
}}
"""
    hypr_conf_content = f"""# Generated by Quickshell Theme service
$bg = {hypr_color(bg)}
$border = {hypr_color(border)}
$border_alpha = {hypr_color(border, "aa")}
$accent = {hypr_color(accent)}
$accent_alpha = {hypr_color(accent, "ee")}
$accent_complementary = {hypr_color(accentComplementary)}
$accent_complementary_alpha = {hypr_color(accentComplementary, "ee")}
$bg_secondary = {hypr_color(bgSecondary)}
$bg_tertiary = {hypr_color(bgTertiary)}
$bg_accent = {hypr_color(bgAccent)}
$bg_accent_complementary = {hypr_color(bgAccentComplementary)}
$muted = {hypr_color(muted)}
$muted_alpha = {hypr_color(muted, "aa")}
"""
    # auchlinux: the colours go with the desktop's state, where the eclipse
    # style's look (~/.config/hypr/styles/eclipse.lua) reads them, not over
    # ~/.config/hypr's own files; and the style is applied again in place of
    # a whole `hyprctl reload`.
    state = os.environ.get("XDG_STATE_HOME") or os.path.join(home, ".local", "state")
    out_dir = os.path.join(state, "auch", "eclipse")
    os.makedirs(out_dir, exist_ok=True)
    for name, content in (("hypr-colors.lua", hypr_content), ("hypr-colors.conf", hypr_conf_content)):
        tmp = os.path.join(out_dir, name + ".tmp")
        with open(tmp, "w") as f2:
            f2.write(content)
        os.replace(tmp, os.path.join(out_dir, name))
    reapply_style(home)


def reapply_style(home):
    """The eclipse style's Hyprland look again, if it's the style now."""
    state = os.environ.get("XDG_STATE_HOME") or os.path.join(home, ".local", "state")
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

# ── generate ──────────────────────────────────────────────────────────────

def generate():
    if len(sys.argv) < 2:
        print("Usage: theme.py generate <image_path> [write_active]")
        sys.exit(1)

    image_path = sys.argv[1]
    if not os.path.exists(image_path):
        print(f"Error: image not found: {image_path}")
        sys.exit(1)

    processing_path, magick_path = prepare_image(image_path)
    brightness = image_brightness(magick_path)
    is_dark = brightness <= 0.4

    histogram_colors = extract_histogram_colors(magick_path)
    if not histogram_colors:
        print("Error: ImageMagick returned no colors.")
        sys.exit(1)

    generated_dark, generated_light = generate_palette(histogram_colors)
    if not generated_dark:
        print("Error processing colors.")
        sys.exit(1)

    home = os.path.expanduser("~")
    cache_dir = os.path.join(home, ".cache", "auch", "eclipse")
    os.makedirs(cache_dir, exist_ok=True)

    wallpaper_file_dark = os.path.join(cache_dir, "wallpaper_colorscheme_dark.json")
    with open(wallpaper_file_dark, "w") as f:
        json.dump(generated_dark, f, indent=2)

    wallpaper_file_light = os.path.join(cache_dir, "wallpaper_colorscheme_light.json")
    with open(wallpaper_file_light, "w") as f:
        json.dump(generated_light, f, indent=2)

    active_file = os.path.join(cache_dir, "colorscheme.json")
    should_write_active = True
    user_is_dark = is_dark

    if os.path.exists(active_file):
        try:
            with open(active_file, "r") as f:
                curr_data = json.load(f)
                should_write_active = curr_data.get("generateFromWallpaper", False)
                if "wallpaperIsDark" in curr_data:
                    user_is_dark = curr_data["wallpaperIsDark"]
        except Exception:
            pass

    if len(sys.argv) >= 3:
        should_write_active = sys.argv[2].lower() in ["true", "1", "yes"]

    active_generated = dict(generated_dark if user_is_dark else generated_light)
    active_generated["wallpaperIsDark"] = user_is_dark

    wallpaper_file = os.path.join(cache_dir, "wallpaper_colorscheme.json")
    with open(wallpaper_file, "w") as f:
        json.dump(active_generated, f, indent=2)

    if should_write_active:
        with open(active_file, "w") as f:
            json.dump(active_generated, f, indent=2)
        print("Success: Generated colorscheme.json and wallpaper variants")
    else:
        print("Success: Generated wallpaper variants (active colorscheme preserved)")

    print(
        "COLORS:"
        + json.dumps(
            {
                "dark": generated_dark,
                "light": generated_light,
                "activeIsDark": user_is_dark,
            }
        )
    )

# ── apply ─────────────────────────────────────────────────────────────────

# auchlinux: only Hyprland's window colours (hypr-colors.lua, read by
# hypr/styles/eclipse.lua). The apps are coloured by the desktop (matugen,
# from the wallpaper), so minflair's appliers for kitty, GTK, Qt, Neovim,
# Starship, btop, Lazygit, Obsidian and SDDM are gone.
def apply():
    home = os.environ.get("HOME", "")
    cache_file = os.path.join(home, ".cache", "auch", "eclipse", "colorscheme.json")

    if not os.path.exists(cache_file):
        print("Colorscheme cache not found.")
        return

    with open(cache_file, "r") as f:
        data = json.load(f)

    bg = sanitize_color(data.get("bg", "#000000"))
    opaqueBg = sanitize_color(data.get("opaqueBg", bg))
    fg = sanitize_color(data.get("fg", "#ffffff"))
    accent = sanitize_color(data.get("accent", "#a77ef5"))
    accentComplementary = sanitize_color(data.get("accentComplementary", "#f57eb6"))
    shadow = sanitize_color(data.get("shadow", "#000000"))

    brightness = get_brightness(bg)
    is_dark = brightness <= 0.5

    # Derive overlayBase and all alpha/blended surfaces
    overlay_fallback = blend_hex(accent, fg, 0.7 if is_dark else 1.0)
    overlayBase = resolve_color(data.get("overlayBase"), bg, fallback=overlay_fallback)

    bgSecondary = resolve_color(
        data.get("bgSecondary"),
        bg,
        fallback=blend_hex(overlayBase, bg, 0.06 if is_dark else 0.10),
    )
    bgTertiary = resolve_color(
        data.get("bgTertiary"),
        bg,
        fallback=blend_hex(overlayBase, bg, 0.02 if is_dark else 0.04),
    )
    bgAccent = resolve_color(
        data.get("bgAccent"),
        bg,
        fallback=blend_hex(accent, bg, 0.15 if is_dark else 0.30),
    )
    bgAccentComplementary = resolve_color(
        data.get("bgAccentComplementary"),
        bg,
        fallback=blend_hex(accentComplementary, bg, 0.15 if is_dark else 0.30),
    )
    muted = resolve_color(data.get("muted"), bg, fallback=blend_hex(fg, bg, 0.40))
    border = resolve_color(
        data.get("border"),
        bg,
        fallback=blend_hex(fg, bg, 0.10 if is_dark else 0.20),
    )

    colors = {
        "bg": bg,
        "opaqueBg": opaqueBg,
        "fg": fg,
        "overlayBase": overlayBase,
        "bgSecondary": bgSecondary,
        "bgTertiary": bgTertiary,
        "bgAccent": bgAccent,
        "bgAccentComplementary": bgAccentComplementary,
        "muted": muted,
        "border": border,
        "accent": accent,
        "accentComplementary": accentComplementary,
        "shadow": shadow,
        "is_dark": is_dark,
    }

    apply_hyprland(home, colors)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    sys.argv = [sys.argv[0]] + sys.argv[2:]
    if cmd == "generate":
        generate()
    elif cmd == "apply":
        apply()
    else:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
