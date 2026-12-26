#!/usr/bin/env python3
"""webcam-fx.py: the webcam with the background blurred, as its own camera for calls ("Blurred Camera",
/dev/video11, a v4l2loopback device): pick it in Meet, Discord, Zoom or OBS. After impasto's camera effects
(andreumassanet/impasto), our own code: only ffmpeg, numpy and onnxruntime (no OpenCV or MediaPipe).

  webcam-fx.py run [--blur N]   while the shell's switch is on (Settings → Services → Webcam blur);
                                Ctrl+C / SIGTERM ends it
  webcam-fx.py fetch            get the person-finding model now (~25 MB)
  webcam-fx.py --status         ready | no-device | no-model | no-onnxruntime

How: ffmpeg reads the camera (960x540, 30 fps); a second thread finds you with MODNet (portrait matting,
Apache-2.0, github.com/ZHKKKe/MODNet; ONNX export from huggingface.co/Xenova/modnet, pinned revision,
SHA-256 checked) about 20 times a second; each frame keeps you sharp and blurs the rest, eased at the edge,
and ffmpeg writes it to the loopback camera. Nothing leaves the computer. Kept in ~/.local/share/auch/webcam/.

The loopback camera needs one change as root (the phone's camera keeps /dev/video10):
  echo 'options v4l2loopback devices=2 video_nr=10,11 card_label="Phone Camera,Blurred Camera" exclusive_caps=1,1' | sudo tee /etc/modprobe.d/v4l2loopback.conf
  sudo modprobe -r v4l2loopback && sudo modprobe v4l2loopback

Testing: --input FILE_OR_LAVFI (e.g. lavfi:testsrc2), --output FILE (a video file instead of the camera), --seconds N.
"""
import hashlib
import os
import shutil
import signal
import subprocess
import sys
import threading
import time
import urllib.request

DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "auch", "webcam")
MODEL = os.path.join(DATA, "modnet.onnx")
MODEL_URL = "https://huggingface.co/Xenova/modnet/resolve/fa2fa546052fba4c08921230a26cc69a333fca12/onnx/model.onnx"
MODEL_SUM = "07c308cf0fc7e6e8b2065a12ed7fc07e1de8febb7dc7839d7b7f15dd66584df9"
CAMERA = os.environ.get("WEBCAM_FX_CAMERA", "/dev/video0")
OUT = os.environ.get("WEBCAM_FX_DEVICE", "/dev/video11")
W, H, FPS = 960, 540, 30
MH, MW = 192, 320          # the model's view
SHRINK = 4                 # the blur is made at a quarter of the size


def arg(name, default=None):
    a = sys.argv[1:]
    return a[a.index(name) + 1] if name in a and a.index(name) + 1 < len(a) else default


def fetch():
    if os.path.isfile(MODEL):
        return True
    if os.path.exists(os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "auch", "offline")):
        print("offline mode: the model isn't fetched", file=sys.stderr)
        return False
    os.makedirs(DATA, exist_ok=True)
    tmp = MODEL + ".part"
    h = hashlib.sha256()
    req = urllib.request.Request(MODEL_URL, headers={"User-Agent": "auch-webcam/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r, open(tmp, "wb") as f:
        while chunk := r.read(1 << 20):
            h.update(chunk)
            f.write(chunk)
    if h.hexdigest() != MODEL_SUM:
        os.remove(tmp)
        print("the model didn't match its checksum: not kept", file=sys.stderr)
        return False
    os.replace(tmp, MODEL)
    return True


def status():
    try:
        import onnxruntime  # noqa: F401
    except ImportError:
        return "no-onnxruntime"
    if not os.path.exists(OUT):
        return "no-device"
    if not os.path.isfile(MODEL):
        return "no-model"
    return "ready"


def run():
    import numpy as np
    import onnxruntime as ort

    # one at a time: end an older one (left by a shell reload) to free the camera
    pidfile = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}", "auch-webcam-fx.pid")
    try:
        old = int(open(pidfile).read().strip())
        if old != os.getpid() and "webcam-fx" in open(f"/proc/{old}/cmdline", "rb").read().decode(errors="replace"):
            os.kill(old, signal.SIGTERM)
            time.sleep(0.5)
    except (OSError, ValueError):
        pass
    try:
        with open(pidfile, "w") as f:
            f.write(str(os.getpid()))
    except OSError:
        pass

    blur = max(2, min(30, int(arg("--blur", "12"))))
    seconds = float(arg("--seconds", "0") or 0)
    src = arg("--input")
    dst = arg("--output")
    if not fetch():
        sys.exit(1)

    if src and src.startswith("lavfi:"):
        inp = ["-f", "lavfi", "-i", f"{src[6:]}=size={W}x{H}:rate={FPS}"]
    elif src:
        inp = ["-stream_loop", "-1", "-re", "-i", src]
    else:
        inp = ["-f", "v4l2", "-framerate", str(FPS), "-video_size", "1280x720", "-i", CAMERA]
    reader = subprocess.Popen(["ffmpeg", "-nostdin", "-loglevel", "error", *inp,
                               "-vf", f"scale={W}:{H},hflip" if not src else f"scale={W}:{H}",
                               "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
    out = ["-f", "v4l2", "-pix_fmt", "yuv420p", OUT] if not dst else ["-c:v", "libx264", "-preset", "ultrafast", "-y", dst]
    writer = subprocess.Popen(["ffmpeg", "-nostdin", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
                               "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", *out], stdin=subprocess.PIPE)

    def stop(*_):
        for p in (reader, writer):
            try:
                p.terminate()
            except OSError:
                pass
        sys.exit(0)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    so = ort.SessionOptions()
    so.intra_op_num_threads = 4
    sess = ort.InferenceSession(MODEL, so, providers=["CPUExecutionProvider"])
    name = sess.get_inputs()[0].name

    # where the model looks (nearest pixels), and the way back up (linear)
    iy = (np.arange(MH) * H / MH).astype(np.int32)
    ix = (np.arange(MW) * W / MW).astype(np.int32)

    def up_weights(n_small, n_big):
        pos = (np.arange(n_big) + 0.5) * n_small / n_big - 0.5
        lo = np.clip(np.floor(pos).astype(np.int32), 0, n_small - 1)
        hi = np.clip(lo + 1, 0, n_small - 1)
        w = np.clip(pos - lo, 0, 1).astype(np.float32)
        return lo, hi, w

    def upscale(a, ys, xs):
        (y0, y1, wy), (x0, x1, wx) = ys, xs
        rows = a[y0] * (1 - wy)[:, None, None] + a[y1] * wy[:, None, None] if a.ndim == 3 else a[y0] * (1 - wy)[:, None] + a[y1] * wy[:, None]
        if a.ndim == 3:
            return rows[:, x0] * (1 - wx)[None, :, None] + rows[:, x1] * wx[None, :, None]
        return rows[:, x0] * (1 - wx)[None, :] + rows[:, x1] * wx[None, :]

    mask_up = (up_weights(MH, H), up_weights(MW, W))

    def box(a, r):
        # a box blur, each way, by running sums
        for axis in (0, 1):
            c = np.cumsum(np.pad(a, [(r + 1, r) if i == axis else (0, 0) for i in range(a.ndim)], mode="edge"), axis=axis, dtype=np.float32)
            n = a.shape[axis]
            hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
            lo = np.take(c, np.arange(0, n), axis=axis)
            a = (hi - lo) / (2 * r + 1)
        return a

    latest = {"frame": None, "mask": np.ones((H, W), np.float32)}
    lock = threading.Lock()
    running = True

    def finder():
        last = None
        while running:
            with lock:
                f = latest["frame"]
            if f is None or f is last:
                time.sleep(0.005)
                continue
            last = f
            small = f[iy][:, ix].astype(np.float32) / 127.5 - 1
            matte = sess.run(None, {name: small.transpose(2, 0, 1)[None]})[0][0, 0]
            m = np.clip(upscale(matte, *mask_up), 0, 1)
            with lock:
                # eased from the last, so the edge doesn't flicker
                latest["mask"] = latest["mask"] * 0.35 + m * 0.65

    threading.Thread(target=finder, daemon=True).start()
    size = W * H * 3
    started = time.time()
    try:
        while True:
            raw = reader.stdout.read(size)
            if len(raw) < size:
                break
            frame = np.frombuffer(raw, np.uint8).reshape(H, W, 3)
            with lock:
                latest["frame"] = frame
                m = latest["mask"]
            # blur: every fourth pixel, blurred twice (tent-smooth), repeated back to size
            r = max(1, blur // 2)
            small = frame[SHRINK // 2::SHRINK, SHRINK // 2::SHRINK].astype(np.float32)
            back = np.repeat(np.repeat(box(box(small, r), r), SHRINK, axis=0), SHRINK, axis=1)
            f = frame.astype(np.float32)
            np.subtract(f, back, out=f)
            f *= m[..., None]
            f += back
            writer.stdin.write(f.astype(np.uint8).tobytes())
            if seconds and time.time() - started > seconds:
                break
    except BrokenPipeError:
        pass
    running = False
    stop()


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "--status":
        print(status())
    elif cmd == "fetch":
        sys.exit(0 if fetch() else 1)
    elif cmd == "run":
        if not shutil.which("ffmpeg"):
            sys.exit("ffmpeg is needed")
        run()
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
