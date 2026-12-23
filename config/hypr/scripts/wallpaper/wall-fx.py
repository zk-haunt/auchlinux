#!/usr/bin/env python3
"""Maps for the "trace" wallpaper transition: the subject cut out (IS-Net or
BiRefNet via onnxruntime, else plain ImageMagick) as a signed-distance map
(R/G) plus angle (B), cached in ~/.cache/auch/wallfx. No clear subject:
"colonies".

    wall-fx.py map PICTURE [--wait S] [--aspect W/H]   one JSON line
    wall-fx.py prepare           cut out every wallpaper, low priority
    wall-fx.py setup [fast|fine] download a model (IS-Net 179 MB / BiRefNet 224 MB)
    wall-fx.py --status | clear
"""

import fcntl
import gc
import glob
import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import time
import urllib.request

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "auch", "wallfx")
DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share", "auch", "wallfx")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state")
# name: (file, size, kind, memory cap)
MODELS = {
    "fast": ("isnet-general-use.onnx", 178648008, "isnet", "1500M"),
    "fine": ("BiRefNet-general-bb_swin_v1_tiny-epoch_232.onnx", 224005088, "birefnet", "6G"),
}
CHOICE = os.path.join(STATE, "auch", "wallfx-model")
RELEASES = "https://github.com/danielgatis/rembg/releases/download/v0.0.0/"
PICTURES = (".jpg", ".jpeg", ".png", ".webp", ".bmp", ".gif")
# the map's long side (smooth distances scale well)
MAP_SIDE = 768
# screen shapes whose farthest visible distance is kept
ASPECTS = (16 / 9, 16 / 10, 21 / 9, 32 / 9, 4 / 3, 3 / 2, 9 / 16)
# the plain way's map side (pure Python, so smaller)
PLAIN_SIDE = 320


def out(obj):
    print(json.dumps(obj), flush=True)


def have(name):
    file, size = MODELS[name][:2]
    p = os.path.join(DATA, file)
    return os.path.isfile(p) and os.path.getsize(p) == size


def model():
    """The model in use: the one picked (setup), if it's downloaded, else
    whichever is; "" with none."""
    try:
        with open(CHOICE) as f:
            picked = f.read().strip()
    except OSError:
        picked = "fast"
    for name in [picked] + [n for n in MODELS if n != picked]:
        if name in MODELS and have(name):
            return name
    return ""


def model_path():
    m = model()
    return os.path.join(DATA, MODELS[m][0]) if m else ""


def can_import():
    try:
        import numpy  # noqa: F401
        import onnxruntime  # noqa: F401
        import PIL  # noqa: F401
        import scipy  # noqa: F401
        return True
    except Exception:
        return False


def full():
    """The model's way: a model downloaded and its libraries installed."""
    return bool(model_path()) and can_import()


def plain():
    """The plain way: ImageMagick only."""
    return bool(shutil.which("magick"))


def key(path):
    st = os.stat(path)
    return hashlib.md5(f"{os.path.realpath(path)}\0{st.st_size}\0{int(st.st_mtime)}".encode()).hexdigest()


def cached(path):
    try:
        with open(os.path.join(CACHE, key(path) + ".json")) as f:
            return json.load(f)
    except Exception:
        return None


def answer(info, aspect):
    """The cached JSON → what the shell wants (maxOut for this screen)."""
    if info.get("kind") != "trace":
        return {"kind": "colonies", "why": info.get("why", "")}
    outs = info.get("maxOut", {})
    near = min(outs, key=lambda a: abs(float(a) - aspect)) if outs else None
    return {"kind": "trace", "map": info["map"], "maxIn": info["maxIn"],
            "maxOut": outs[near] if near else 1.0}


def save_info(k, info):
    """Write a picture's JSON (atomically) and return it."""
    info["made"] = int(time.time())
    with open(os.path.join(CACHE, k + ".json.part"), "w") as f:
        json.dump(info, f)
    os.replace(os.path.join(CACHE, k + ".json.part"), os.path.join(CACHE, k + ".json"))
    return info


# ── The cut-out ────────────────────────────────────────────────────────────
class Cutter:
    def __init__(self, threads=4):
        import onnxruntime as ort
        opts = ort.SessionOptions()
        opts.log_severity_level = 3
        opts.intra_op_num_threads = threads
        # no arena or mem patterns: a long run grew past 7 GB
        opts.enable_cpu_mem_arena = False
        opts.enable_mem_pattern = False
        self.kind = MODELS[model()][2]
        self.session = ort.InferenceSession(model_path(), opts, providers=["CPUExecutionProvider"])
        self.input = self.session.get_inputs()[0].name

    def mask(self, img):
        """The subject's mask (0..1, the picture's size / 2 at most) of a PIL RGB image."""
        import numpy as np
        from PIL import Image
        x = np.asarray(img.resize((1024, 1024), Image.Resampling.BILINEAR), dtype=np.float32)
        x = x / max(1.0, float(x.max()))
        mean = np.array([0.485, 0.456, 0.406], np.float32)
        if self.kind == "birefnet":
            x = (x - mean) / np.array([0.229, 0.224, 0.225], np.float32)
        else:
            x = x - mean
        x = x.transpose(2, 0, 1)[None].astype(np.float32)
        y = self.session.run(None, {self.input: x})[0][0, 0]
        if self.kind == "birefnet":
            y = 1 / (1 + np.exp(-y))
        lo, hi = float(y.min()), float(y.max())
        y = (y - lo) / max(1e-6, hi - lo)
        return y


def make(path, cutter):
    """Cut PICTURE out, write its map and JSON; returns the JSON."""
    import numpy as np
    from PIL import Image
    from scipy import ndimage

    os.makedirs(CACHE, exist_ok=True)
    k = key(path)
    img = Image.open(path)
    img.seek(0)
    img.draft("RGB", (1024, 1024))   # a JPEG decodes smaller, faster
    img = img.convert("RGB")
    w, h = img.size
    soft = cutter.mask(img)
    s = MAP_SIDE / max(w, h)
    mw, mh = max(8, round(w * s)), max(8, round(h * s))
    p = np.asarray(Image.fromarray((soft * 255).astype(np.uint8)).resize((mw, mh), Image.Resampling.BILINEAR), np.float32) / 255

    fg = p > 0.5
    frac = float(fg.mean())
    if frac < 0.012:
        return save_info(k, {"kind": "colonies", "why": "no subject"})
    if frac > 0.6:
        return save_info(k, {"kind": "colonies", "why": "the subject is most of it"})
    # unsure edges everywhere: no subject
    unsure = float(((p > 0.15) & (p < 0.85)).sum()) / max(1, int(fg.sum()))
    if unsure > 0.6:
        return save_info(k, {"kind": "colonies", "why": "no clear subject"})
    # keep big parts
    labels, n = ndimage.label(fg)
    if n > 1:
        sizes = ndimage.sum(fg, labels, range(1, n + 1))
        keep = [i + 1 for i, a in enumerate(sizes) if a >= max(0.12 * sizes.max(), 0.002 * fg.size)]
        fg = np.isin(labels, keep)
    fg = ndimage.binary_fill_holes(fg)
    border = np.concatenate([fg[0], fg[-1], fg[:, 0], fg[:, -1]])
    if float(border.mean()) > 0.45:
        return save_info(k, {"kind": "colonies", "why": "it runs off the edges: not a subject"})

    inside = ndimage.distance_transform_edt(fg)
    outside = ndimage.distance_transform_edt(~fg)
    d = np.where(fg, -(inside - 0.5), outside - 0.5)
    # smooth the outline's steps
    d = ndimage.gaussian_filter(d, 1.2)
    diag = math.hypot(mw, mh)
    dn = np.clip(d / diag, -1, 1)
    v = np.round((dn * 0.5 + 0.5) * 65535).astype(np.uint32)
    ys, xs = np.nonzero(fg)
    cy, cx = float(ys.mean()), float(xs.mean())
    yy, xx = np.mgrid[0:mh, 0:mw]
    ang = (np.arctan2(xx - cx, -(yy - cy)) / (2 * math.pi)) % 1.0
    rgb = np.stack([(v >> 8).astype(np.uint8), (v & 255).astype(np.uint8),
                    np.round(ang * 255).astype(np.uint8)], axis=-1)
    mp = os.path.join(CACHE, k + ".png")
    Image.fromarray(rgb, "RGB").save(mp + ".part.png", optimize=False)
    os.replace(mp + ".part.png", mp)

    # farthest distance per screen shape (centre crop, as awww)
    max_out = {}
    for a in ASPECTS:
        if mw / mh > a:
            cw, ch = round(mh * a), mh
        else:
            cw, ch = mw, round(mw / a)
        x0, y0 = (mw - cw) // 2, (mh - ch) // 2
        part = dn[y0:y0 + ch, x0:x0 + cw]
        max_out[f"{a:.3f}"] = round(max(0.01, float(part.max())), 5)
    return save_info(k, {"kind": "trace", "map": mp, "maxIn": round(max(0.003, float(-dn.min())), 5), "maxOut": max_out})


# ── The plain way: no model, no numpy ──────────────────────────────────────
def read_ppm(path, side):
    """PATH shrunk to SIDE on its long edge and softened: (w, h, rgb bytes)."""
    r = subprocess.run(["magick", path + "[0]", "-auto-orient", "-resize", f"{side}x{side}",
                        "-blur", "0x1.2", "-depth", "8", "ppm:-"], capture_output=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError("magick couldn't read it")
    data, parts, i = r.stdout, [], 0
    while len(parts) < 4:
        while data[i:i + 1].isspace():
            i += 1
        if data[i:i + 1] == b"#":
            while data[i:i + 1] != b"\n":
                i += 1
            continue
        j = i
        while not data[j:j + 1].isspace():
            j += 1
        parts.append(data[i:j])
        i = j
    if parts[0] != b"P6" or parts[3] != b"255":
        raise RuntimeError("unexpected picture data")
    w, h = int(parts[1]), int(parts[2])
    return w, h, data[i + 1:i + 1 + w * h * 3]


def edt1(f, n):
    """Squared distance to the nearest zero of F along one line (Felzenszwalb)."""
    inf = 1e20
    d = [0.0] * n
    v = [0] * n
    z = [0.0] * (n + 1)
    k = 0
    z[0], z[1] = -inf, inf
    for q in range(1, n):
        fq = f[q] + q * q
        while True:
            vk = v[k]
            s = (fq - (f[vk] + vk * vk)) / (2 * q - 2 * vk)
            if s > z[k]:
                break
            k -= 1
        k += 1
        v[k] = q
        z[k] = s
        z[k + 1] = inf
    k = 0
    for q in range(n):
        while z[k + 1] < q:
            k += 1
        d[q] = (q - v[k]) ** 2 + f[v[k]]
    return d


def edt(target, w, h):
    """Distance of every pixel to the nearest one where TARGET is true."""
    inf = 1e20
    g = [0.0 if t else inf for t in target]
    for x in range(w):
        col = edt1(g[x::w], h)
        g[x::w] = col
    out_ = [0.0] * (w * h)
    for y in range(h):
        row = edt1(g[y * w:(y + 1) * w], w)
        out_[y * w:(y + 1) * w] = [math.sqrt(a) for a in row]
    return out_


def blur(vals, w, h, sigma):
    r = max(1, int(sigma * 3))
    ker = [math.exp(-(i * i) / (2 * sigma * sigma)) for i in range(-r, r + 1)]
    t = sum(ker)
    ker = [k / t for k in ker]
    tmp = [0.0] * (w * h)
    for y in range(h):
        b = y * w
        for x in range(w):
            acc = 0.0
            for i, k in enumerate(ker):
                xx = min(w - 1, max(0, x + i - r))
                acc += vals[b + xx] * k
            tmp[b + x] = acc
    res = [0.0] * (w * h)
    for y in range(h):
        for x in range(w):
            acc = 0.0
            for i, k in enumerate(ker):
                yy = min(h - 1, max(0, y + i - r))
                acc += tmp[yy * w + x] * k
            res[y * w + x] = acc
    return res


def make_plain(path):
    """Find PICTURE's subject without a model: what differs from a background
    drawn in from its edges (so a sky's gradient counts as background), a
    little favouring the middle; then the same map as make()."""
    os.makedirs(CACHE, exist_ok=True)
    k = key(path)
    w, h, rgb = read_ppm(path, PLAIN_SIDE)
    n = w * h
    R, G, B = rgb[0::3], rgb[1::3], rgb[2::3]

    def at(x, y):
        i = y * w + x
        return R[i], G[i], B[i]

    top = [at(x, 0) for x in range(w)]
    bot = [at(x, h - 1) for x in range(w)]
    left = [at(0, y) for y in range(h)]
    right = [at(w - 1, y) for y in range(h)]
    sal = [0.0] * n
    for y in range(h):
        v = y / max(1, h - 1)
        ly, ry = left[y], right[y]
        b = y * w
        for x in range(w):
            u = x / max(1, w - 1)
            tx, bx = top[x], bot[x]
            i = b + x
            d2 = 0.0
            for c, px in enumerate((R[i], G[i], B[i])):
                bg = 0.5 * (tx[c] * (1 - v) + bx[c] * v) + 0.5 * (ly[c] * (1 - u) + ry[c] * u)
                d2 += (px - bg) ** 2
            centre = 1 - 0.35 * ((2 * u - 1) ** 2 + (2 * v - 1) ** 2) / 2
            sal[i] = math.sqrt(d2) * centre

    # Otsu's threshold
    top_ = max(sal) or 1.0
    q = [min(255, int(s / top_ * 255)) for s in sal]
    hist = [0] * 256
    for a in q:
        hist[a] += 1
    total = sum(i * c for i, c in enumerate(hist))
    best, t, wb, sb = -1.0, 0, 0, 0.0
    for i in range(256):
        wb += hist[i]
        if wb == 0:
            continue
        wf = n - wb
        if wf == 0:
            break
        sb += i * hist[i]
        mb, mf = sb / wb, (total - sb) / wf
        between = wb * wf * (mb - mf) ** 2
        if between > best:
            best, t = between, i
    fg = [a > t for a in q]
    count = sum(fg)
    if not count:
        return save_info(k, {"kind": "colonies", "why": "no subject"})
    mean_fg = sum(a for a, f in zip(q, fg) if f) / count
    mean_bg = sum(a for a, f in zip(q, fg) if not f) / max(1, n - count)
    if mean_fg < 2.2 * max(1.0, mean_bg):
        return save_info(k, {"kind": "colonies", "why": "no clear subject"})
    unsure = sum(1 for a in q if abs(a - t) < 0.2 * max(1, t)) / count
    if unsure > 0.6:
        return save_info(k, {"kind": "colonies", "why": "no clear subject"})

    # keep big parts (4-connected)
    label = [0] * n
    sizes = [0]
    for s0 in range(n):
        if fg[s0] and not label[s0]:
            lab = len(sizes)
            label[s0] = lab
            stack, size = [s0], 0
            while stack:
                i = stack.pop()
                size += 1
                x, y = i % w, i // w
                for j, ok in ((i - 1, x > 0), (i + 1, x < w - 1), (i - w, y > 0), (i + w, y < h - 1)):
                    if ok and fg[j] and not label[j]:
                        label[j] = lab
                        stack.append(j)
            sizes.append(size)
    big = max(sizes)
    keep = {i for i, a in enumerate(sizes) if i and a >= max(0.12 * big, 0.002 * n)}
    fg = [label[i] in keep for i in range(n)]
    # fill holes
    seen = [False] * n
    stack = [i for i in list(range(w)) + list(range(n - w, n)) + list(range(0, n, w)) + list(range(w - 1, n, w)) if not fg[i]]
    for i in stack:
        seen[i] = True
    while stack:
        i = stack.pop()
        x, y = i % w, i // w
        for j, ok in ((i - 1, x > 0), (i + 1, x < w - 1), (i - w, y > 0), (i + w, y < h - 1)):
            if ok and not fg[j] and not seen[j]:
                seen[j] = True
                stack.append(j)
    fg = [not a for a in seen]

    frac = sum(fg) / n
    if frac < 0.012:
        return save_info(k, {"kind": "colonies", "why": "no subject"})
    if frac > 0.6:
        return save_info(k, {"kind": "colonies", "why": "the subject is most of it"})
    border = [fg[i] for i in range(w)] + [fg[i] for i in range(n - w, n)] + [fg[i] for i in range(0, n, w)] + [fg[i] for i in range(w - 1, n, w)]
    if sum(border) / len(border) > 0.45:
        return save_info(k, {"kind": "colonies", "why": "it runs off the edges: not a subject"})

    inside = edt([not a for a in fg], w, h)
    outside = edt(fg, w, h)
    d = [-(inside[i] - 0.5) if fg[i] else outside[i] - 0.5 for i in range(n)]
    d = blur(d, w, h, 1.2)
    diag = math.hypot(w, h)
    dn = [max(-1.0, min(1.0, a / diag)) for a in d]
    xs = [i % w for i in range(n) if fg[i]]
    ys = [i // w for i in range(n) if fg[i]]
    cx, cy = sum(xs) / len(xs), sum(ys) / len(ys)
    pix = bytearray(n * 3)
    for i in range(n):
        val = round((dn[i] * 0.5 + 0.5) * 65535)
        x, y = i % w, i // w
        ang = (math.atan2(x - cx, -(y - cy)) / (2 * math.pi)) % 1.0
        pix[3 * i] = val >> 8
        pix[3 * i + 1] = val & 255
        pix[3 * i + 2] = round(ang * 255) % 256
    mp = os.path.join(CACHE, k + ".png")
    r = subprocess.run(["magick", "-size", f"{w}x{h}", "-depth", "8", "rgb:-", mp + ".part.png"], input=bytes(pix), capture_output=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError("magick couldn't write the map")
    os.replace(mp + ".part.png", mp)

    max_out = {}
    for a in ASPECTS:
        if w / h > a:
            cw, ch = round(h * a), h
        else:
            cw, ch = w, round(w / a)
        x0, y0 = (w - cw) // 2, (h - ch) // 2
        m = max(dn[y * w + x] for y in range(y0, y0 + ch) for x in range(x0, x0 + cw))
        max_out[f"{a:.3f}"] = round(max(0.01, m), 5)
    return save_info(k, {"kind": "trace", "map": mp, "maxIn": round(max(0.003, -min(dn)), 5), "maxOut": max_out, "how": "plain"})


# ── Commands ───────────────────────────────────────────────────────────────
def wallpaper_dir():
    d = os.environ.get("AUCH_WALLPAPER_DIR", "")
    if not d:
        for f in glob.glob(os.path.join(STATE, "quickshell/by-shell/*/settings.json")):
            try:
                with open(f) as fh:
                    d = json.load(fh).get("wallpaperDir", "") or ""
            except Exception:
                pass
            if d:
                break
    return d or HOME + "/Pictures/wallpapers"


def wallpapers():
    """As wall-menu.sh finds them: two levels deep, anime/ four; no videos
    (their stills are cut out when they're set)."""
    root = wallpaper_dir()
    found = []
    for dirpath, dirs, files in os.walk(root):
        rel = os.path.relpath(dirpath, root)
        depth = 0 if rel == "." else rel.count(os.sep) + 1
        limit = 3 if rel.split(os.sep)[0] == "anime" else 1
        if depth >= limit:
            dirs[:] = []
        if depth > limit:
            continue
        found += [os.path.join(dirpath, f) for f in files if f.lower().endswith(PICTURES)]
    return sorted(found)


def lock(name):
    os.makedirs(CACHE, exist_ok=True)
    f = open(os.path.join(CACHE, name + ".lock"), "w")
    try:
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return None
    return f


# each cut-out runs in its own capped systemd unit (memory, no swap,
# lowest priority, OOM-first), so a runaway one dies alone
def jail():
    cap = MODELS[model()][3] if model() else "1500M"
    return ["-p", f"MemoryMax={cap}", "-p", "MemorySwapMax=0",
            "-p", "CPUWeight=idle", "-p", "Nice=19", "-p", "IOSchedulingClass=idle", "-p", "OOMScoreAdjust=900"]


def jailed(args, unit):
    """Start this script with ARGS in a capped unit; False if it couldn't."""
    if os.environ.get("AUCH_WALLFX_JAILED") or not shutil.which("systemd-run"):
        return False
    r = subprocess.run(["systemd-run", "--user", "--quiet", "--collect", f"--unit={unit}", *jail(),
                        "--setenv=AUCH_WALLFX_JAILED=1",
                        *[f"--setenv={k}={os.environ[k]}" for k in ("XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "AUCH_WALLPAPER_DIR") if os.environ.get(k)],
                        sys.executable, "-I", os.path.abspath(__file__), *args],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return r.returncode == 0


def cmd_map(path, wait, aspect):
    if not os.path.isfile(path):
        return out({"kind": "colonies", "why": "no such picture"})
    info = cached(path)
    if info:
        return out(answer(info, aspect))
    if not full() and not plain():
        return out({"kind": "colonies", "why": "needs imagemagick (or the model and python-onnxruntime-cpu)"})
    # tried before and failed: not again until `clear`
    tried = os.path.join(CACHE, key(path) + ".tried")
    running = lock("make-" + key(path))
    if running is None:
        return out({"kind": "colonies", "why": "still cutting it out: next time"})
    running.close()
    if os.path.exists(tried):
        return out({"kind": "colonies", "why": "its cut-out failed"})
    open(tried, "w").close()
    if full() and model() == "fine":
        wait = 0
    # cut out in its own unit; a second ask finds it running
    if not jailed(["make", path], "auch-wallfx-" + key(path)[:12]):
        subprocess.Popen(["nice", "-n", "19", sys.executable, "-I", os.path.abspath(__file__), "make", path],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    end = time.time() + wait
    while time.time() < end:
        time.sleep(0.25)
        info = cached(path)
        if info:
            return out(answer(info, aspect))
    out({"kind": "colonies", "why": "still cutting it out: next time"})


def cmd_make(path):
    held = lock("make-" + key(path))
    if held is None:
        # already being cut: wait for it
        held = open(os.path.join(CACHE, "make-" + key(path) + ".lock"), "w")
        fcntl.flock(held, fcntl.LOCK_EX)
        return
    if cached(path):
        return
    if full():
        make(path, Cutter())
    else:
        make_plain(path)


def cmd_prepare():
    if not (full() or plain()):
        return out({"ok": False, "msg": "Can't cut out: needs imagemagick"})
    # run in its own capped unit
    if not os.environ.get("AUCH_WALLFX_JAILED"):
        held = lock("prepare")
        if held is None:
            return out({"ok": False, "msg": "Already preparing"})
        held.close()
        if jailed(["prepare"], "auch-wallfx-prepare"):
            return out({"ok": True, "msg": "Cutting them out in the background"})
    held = lock("prepare")
    if held is None:
        return out({"ok": False, "msg": "Already preparing"})
    try:
        os.nice(19)
    except OSError:
        pass
    todo = [p for p in wallpapers() if not cached(p) and not os.path.exists(os.path.join(CACHE, key(p) + ".tried"))]
    status = os.path.join(CACHE, "prepare.json")
    # half the cores
    cutter = Cutter(max(1, (os.cpu_count() or 2) // 2)) if todo and full() else None
    for i, p in enumerate(todo):
        # a fresh session now and then (memory creeps)
        if cutter and i and i % 40 == 0:
            del cutter
            gc.collect()
            cutter = Cutter(max(1, (os.cpu_count() or 2) // 2))
        with open(status, "w") as f:
            json.dump({"done": i, "of": len(todo), "now": os.path.basename(p)}, f)
        try:
            held_one = lock("make-" + key(p))
            if held_one:
                if not cached(p):
                    open(os.path.join(CACHE, key(p) + ".tried"), "w").close()
                    make(p, cutter) if cutter else make_plain(p)
                held_one.close()
            gc.collect()
        except Exception as e:
            print(f"wall-fx: {p}: {e}", file=sys.stderr)
    try:
        os.remove(status)
    except OSError:
        pass
    out({"ok": True, "msg": f"Cut out {len(todo)} wallpaper{'s' if len(todo) != 1 else ''}"})


def cmd_setup(which):
    file, size = MODELS[which][:2]
    os.makedirs(DATA, exist_ok=True)
    dest = os.path.join(DATA, file)
    if os.path.isfile(dest) and os.path.getsize(dest) == size:
        use(which)
        return out({"ok": True, "msg": "Using it"})
    part = dest + ".part"
    try:
        with urllib.request.urlopen(RELEASES + file, timeout=30) as r, open(part, "wb") as f:
            shutil.copyfileobj(r, f, 1 << 20)
    except Exception as e:
        return out({"ok": False, "msg": f"Download failed: {e}"})
    if os.path.getsize(part) != size:
        os.remove(part)
        return out({"ok": False, "msg": "The download came out the wrong size"})
    os.replace(part, dest)
    use(which)
    out({"ok": True, "msg": f"Downloaded {file}" + ("" if can_import() else "; now sudo pacman -S python-onnxruntime-cpu")})


def use(which):
    """Cut out with WHICH from now on; the failed tries get another go."""
    os.makedirs(os.path.dirname(CHOICE), exist_ok=True)
    with open(CHOICE, "w") as f:
        f.write(which + "\n")
    for t in glob.glob(os.path.join(CACHE, "*.tried")):
        os.remove(t)


def cmd_status():
    done = len(glob.glob(os.path.join(CACHE, "*.json"))) - (1 if os.path.exists(os.path.join(CACHE, "prepare.json")) else 0)
    prep = None
    free = lock("prepare")
    if free:
        # nothing holds it: a leftover prepare.json is stale
        free.close()
        try:
            os.remove(os.path.join(CACHE, "prepare.json"))
        except OSError:
            pass
    else:
        try:
            with open(os.path.join(CACHE, "prepare.json")) as f:
                prep = json.load(f)
        except Exception:
            pass
    out({"imports": can_import(), "plain": plain(), "model": model(), "have": [n for n in MODELS if have(n)],
         "cutouts": max(0, done), "preparing": prep})


def main(a):
    if not a or a[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0 if a else 2
    if a[0] == "map" and len(a) >= 2:
        wait, aspect = 20.0, 16 / 9
        rest = a[2:]
        while rest:
            try:
                if rest[0] == "--wait" and len(rest) > 1:
                    wait = max(0.0, float(rest[1]))
                elif rest[0] == "--aspect" and len(rest) > 1:
                    w, _, h = rest[1].partition("/")
                    aspect = float(w) / float(h) if h else float(w)
            except (ValueError, ZeroDivisionError):
                pass   # a bad value keeps the default
            rest = rest[2:]
        cmd_map(a[1], wait, aspect)
    elif a[0] == "make" and len(a) == 2:
        cmd_make(a[1])
    elif a[0] == "prepare":
        cmd_prepare()
    elif a[0] == "setup":
        which = a[1] if len(a) > 1 else "fast"
        if which not in MODELS:
            print("usage: wall-fx.py setup [fast|fine]", file=sys.stderr)
            return 2
        cmd_setup(which)
    elif a[0] == "--status":
        cmd_status()
    elif a[0] == "clear":
        shutil.rmtree(CACHE, ignore_errors=True)
        out({"ok": True})
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
