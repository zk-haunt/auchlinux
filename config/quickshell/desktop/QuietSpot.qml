pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Calm and busy spots of the wallpaper, for self-placing widgets and new
// ones (after end-4's least_busy_region.py, GPL-3.0). ImageMagick makes a grey
// 128-cell-wide copy cropped like awww; a cell's busyness is its difference
// from right and lower neighbours, a spot's the mean. Cached per picture and
// screen shape.
Singleton {
    id: root

    readonly property int cols: 128
    // "path|cols|rows" -> { cols, rows, sum } (summed-area table), or { failed };
    // last few only
    property var maps: ({})
    // up by one as each copy is read, so whatever asked looks again
    property int revision: 0
    // copies still to make, in the order asked for
    property var queue: []

    // keep clear of widget-safe strips and the bar's room (onmeds' floating bar)
    readonly property var keepClear: ({
            top: Math.max(Theme.widgetSafe.top, Theme.inset("top")),
            bottom: Math.max(Theme.widgetSafe.bottom, Theme.inset("bottom")),
            left: Math.max(Theme.widgetSafe.left, Theme.inset("left")),
            right: Math.max(Theme.widgetSafe.right, Theme.inset("right"))
        })

    function rowsFor(sw, sh) {
        return Math.max(1, Math.round(cols * sh / sw));
    }

    // The map of `path` on a sw x sh screen, or null while it is being made.
    function map(path, sw, sh) {
        if (!path || sw < 1 || sh < 1)
            return null;
        const k = path + "|" + cols + "|" + rowsFor(sw, sh);
        if (maps[k])
            return maps[k].failed ? null : maps[k];
        if (!queue.includes(k)) {
            queue = queue.concat([k]);
            next();
        }
        return null;
    }

    function next() {
        if (reader.running || queue.length === 0)
            return;
        const k = queue[0];
        const parts = k.split("|");
        const rows = Number(parts.pop()), cols = Number(parts.pop());
        const path = parts.join("|");
        reader.key = k;
        reader.command = ["magick", "-define", "jpeg:size=" + 4 * cols + "x" + 4 * rows, path + "[0]",
            "-resize", cols + "x" + rows + "^", "-gravity", "center", "-extent", cols + "x" + rows,
            "-colorspace", "Gray", "-depth", "8", "-compress", "none", "pgm:-"];
        reader.running = true;
    }

    // The mean busyness of the cells under a w x h spot at x, y (pixels).
    function busyness(m, x, y, w, h, sw, sh) {
        const cw = sw / m.cols, ch = sh / m.rows;
        const c0 = Math.max(0, Math.min(m.cols - 1, Math.floor(x / cw)));
        const r0 = Math.max(0, Math.min(m.rows - 1, Math.floor(y / ch)));
        const c1 = Math.max(c0 + 1, Math.min(m.cols, Math.ceil((x + w) / cw)));
        const r1 = Math.max(r0 + 1, Math.min(m.rows, Math.ceil((y + h) / ch)));
        const W = m.cols + 1, s = m.sum;
        return (s[r1 * W + c1] - s[r0 * W + c1] - s[r1 * W + c0] + s[r0 * W + c0]) / ((c1 - c0) * (r1 - r0));
    }

    // How much of the rect a covers of the rect b.
    function overlap(ax, ay, aw, ah, b) {
        const w = Math.min(ax + aw, b.x + b.width) - Math.max(ax, b.x);
        const h = Math.min(ay + ah, b.y + b.height) - Math.max(ay, b.y);
        return w > 0 && h > 0 ? w * h : 0;
    }

    // top-left for a w x h widget: calmest or busiest spot inside the screen
    // less `safe` and a margin, avoiding `avoid` if possible; null while mapping
    function find(path, sw, sh, w, h, avoid, safe, mode) {
        const m = map(path, sw, sh);
        if (!m)
            return null;
        const margin = 24, gap = 16;
        const x0 = (safe?.left ?? 0) + margin, y0 = (safe?.top ?? 0) + margin;
        const x1 = Math.max(x0, sw - (safe?.right ?? 0) - margin - w);
        const y1 = Math.max(y0, sh - (safe?.bottom ?? 0) - margin - h);
        // every cell's step, and the far edge itself
        const steps = (a, b, d) => {
            const l = [];
            for (let v = a; v < b; v += d)
                l.push(v);
            l.push(b);
            return l;
        };
        const xs = steps(x0, x1, sw / m.cols), ys = steps(y0, y1, sh / m.rows);
        const sign = mode === "busy" ? -1 : 1;
        let best = null;
        for (const y of ys) {
            for (const x of xs) {
                let clash = 0;
                for (const r of avoid ?? [])
                    clash += overlap(x - gap, y - gap, w + 2 * gap, h + 2 * gap, r);
                // any spot clear of the others beats every one that isn't
                const score = sign * busyness(m, x, y, w, h, sw, sh) + 1e4 * clash / (w * h);
                if (best === null || score < best.score)
                    best = { x: x, y: y, score: score };
            }
        }
        return Qt.point(Math.round(best.x), Math.round(best.y));
    }

    Process {
        id: reader

        property string key

        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim().split(/\s+/).map(Number);
                const cols = t[1], rows = t[2], px = t.slice(4);
                const maps = {};
                for (const k of Object.keys(root.maps).slice(-5))
                    maps[k] = root.maps[k];
                if (t.length < 4 || px.length < cols * rows) {
                    console.warn("QuietSpot: could not read", reader.key.split("|")[0]);
                    maps[reader.key] = { failed: true };
                    root.maps = maps;
                } else {
                    // each cell vs its right and lower neighbours, summed from the top left
                    const W = cols + 1, sum = new Float64Array(W * (rows + 1));
                    for (let r = 0; r < rows; r++) {
                        let line = 0;
                        for (let c = 0; c < cols; c++) {
                            const v = px[r * cols + c];
                            const right = c + 1 < cols ? px[r * cols + c + 1] : v;
                            const below = r + 1 < rows ? px[(r + 1) * cols + c] : v;
                            line += Math.abs(right - v) + Math.abs(below - v);
                            sum[(r + 1) * W + c + 1] = sum[r * W + c + 1] + line;
                        }
                    }
                    maps[reader.key] = { cols: cols, rows: rows, sum: sum };
                    root.maps = maps;
                    root.revision++;
                }
                root.queue = root.queue.filter(k => k !== reader.key);
                Qt.callLater(root.next);
            }
        }
    }
}
