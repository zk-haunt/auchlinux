pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common

// Quick-settings tiles per style: choice, order, size and Android-style
// pages (Prefs.quickTiles), plus what each switch does (isOn, act).
// Any tool can be a tile ("tool:<name>").
Singleton {
    id: root

    // each style's switches (add-list order, tools follow) and default set
    readonly property var catalog: ({
            onmeds: ["wifi", "bluetooth", "nightlight", "caffeine", "updates", "mic", "speaker", "vpn", "dnd", "dark", "flashbang", "greyscale", "invert", "paper", "airplane", "offline", "saver", "record", "picker"],
            aluminium: ["dnd", "nightlight", "dark", "flashbang", "greyscale", "invert", "paper", "caffeine", "airplane", "offline", "mic", "speaker", "saver", "record", "picker"],
            pacman: ["dnd", "nightlight", "dark", "flashbang", "greyscale", "invert", "paper", "caffeine", "airplane", "offline", "mic", "speaker", "saver", "record", "picker"]
        })
    readonly property var defaults: ({
            onmeds: [
                { id: "caffeine", size: "wide" }, { id: "wifi", size: "wide" },
                { id: "nightlight", size: "wide" }, { id: "tool:Music", size: "small" }, { id: "tool:Capture", size: "small" },
                { id: "mic", size: "small" }, { id: "dnd", size: "small" }, { id: "tool:Draw", size: "wide" },
                { id: "saver", size: "wide" }, { id: "tool:Phone", size: "wide" }
            ],
            aluminium: ["dnd", "nightlight", "dark", "caffeine", "airplane", "mic", "saver", "tool:Quick Share"],
            pacman: ["dnd", "nightlight", "dark", "caffeine", "airplane", "mic", "saver", "tool:Capture"]
        })

    // sizes in grid cells
    readonly property var sizes: ({
            small: { w: 1, h: 1 },
            wide: { w: 2, h: 1 },
            large: { w: 2, h: 2 }
        })
    // the corner handle's order
    readonly property var sizeOrder: ["small", "wide", "large"]
    // size for plain ids (old saved lists)
    readonly property var defaultSize: ({
            onmeds: "wide",
            aluminium: "small",
            pacman: "small"
        })

    // ── The tools as tiles ────────────────────────────────────────────────
    function isTool(id) {
        return typeof id === "string" && id.startsWith("tool:");
    }

    // its Tools entry, or null
    function toolOf(id) {
        return isTool(id) ? (Tools.all.find(e => "tool:" + e.name === id) ?? null) : null;
    }

    // tools this style keeps
    readonly property var toolIds: Tools.available.map(e => "tool:" + e.name)

    // not Array.isArray: Qt 6.12.1 rejects lists read from settings.json
    function isList(v) {
        return v !== null && v !== undefined && typeof v === "object" && typeof v.length === "number";
    }

    function known(style) {
        return (catalog[style] ?? []).concat(toolIds);
    }

    // ── What each style shows ──
    // [{ id, size }], in order
    function entries(style) {
        const k = known(style);
        const def = defaultSize[style] ?? "wide";
        const mine = (Prefs.quickTiles ?? {})[style];
        const list = isList(mine) ? Array.from(mine) : (defaults[style] ?? []);
        return list.map(e => typeof e === "string" ? { id: e, size: def } : { id: e?.id, size: sizes[e?.size] ? e.size : def })
            .filter((e, i, all) => k.includes(e.id) && all.findIndex(o => o.id === e.id) === i);
    }

    function list(style) {
        return entries(style).map(e => e.id);
    }

    function sizeOf(style, id) {
        return entries(style).find(e => e.id === id)?.size ?? (defaultSize[style] ?? "wide");
    }

    // addable: switches, then tools
    function spare(style) {
        const shown = list(style);
        return known(style).filter(id => !shown.includes(id));
    }

    function setEntries(style, list) {
        const all = Object.assign({}, Prefs.quickTiles ?? {});
        all[style] = list.map(e => ({ id: e.id, size: e.size }));
        Prefs.quickTiles = all;
    }

    // plain ids, sizes kept
    function set(style, ids) {
        setEntries(style, ids.map(id => ({ id: id, size: sizeOf(style, id) })));
    }

    function add(style, id) {
        if (!list(style).includes(id) && known(style).includes(id))
            setEntries(style, entries(style).concat([{ id: id, size: defaultSize[style] ?? "wide" }]));
    }

    function remove(style, id) {
        setEntries(style, entries(style).filter(e => e.id !== id));
    }

    function setSize(style, id, size) {
        if (sizes[size])
            setEntries(style, entries(style).map(e => e.id === id ? { id: e.id, size: size } : e));
    }

    function cycleSize(style, id) {
        const now = sizeOrder.indexOf(sizeOf(style, id));
        setSize(style, id, sizeOrder[(now + 1) % sizeOrder.length]);
    }

    // drag to `index`
    function move(style, id, index) {
        const list = entries(style);
        const from = list.findIndex(e => e.id === id);
        if (from < 0)
            return;
        const e = list.splice(from, 1)[0];
        list.splice(Math.max(0, Math.min(list.length, index)), 0, e);
        setEntries(style, list);
    }

    // back to the style's defaults
    function reset(style) {
        const all = Object.assign({}, Prefs.quickTiles ?? {});
        delete all[style];
        Prefs.quickTiles = all;
    }

    function changed(style) {
        return isList((Prefs.quickTiles ?? {})[style]);
    }

    // ── Pages ──
    // each tile at the first free spot, else a new page
    // [[{ id, size, index, x, y, w, h }]], in cells
    function pages(style, cols, rows) {
        cols = Math.max(1, cols);
        rows = Math.max(1, rows);
        const out = [];
        let page = [], used = [];
        const fresh = () => {
            page = [];
            used = Array.from({ length: rows }, () => Array(cols).fill(false));
        };
        const fits = (x, y, w, h) => {
            if (x + w > cols || y + h > rows)
                return false;
            for (let r = y; r < y + h; r++)
                for (let c = x; c < x + w; c++)
                    if (used[r][c])
                        return false;
            return true;
        };
        const spot = (w, h) => {
            for (let y = 0; y < rows; y++)
                for (let x = 0; x < cols; x++)
                    if (fits(x, y, w, h))
                        return { x: x, y: y };
            return null;
        };
        fresh();
        entries(style).forEach((e, index) => {
            const s = sizes[e.size];
            const w = Math.min(s.w, cols), h = Math.min(s.h, rows);
            let at = spot(w, h);
            if (!at) {
                out.push(page);
                fresh();
                at = spot(w, h);
            }
            for (let r = at.y; r < at.y + h; r++)
                for (let c = at.x; c < at.x + w; c++)
                    used[r][c] = true;
            page.push({ id: e.id, size: e.size, index: index, x: at.x, y: at.y, w: w, h: h });
        });
        if (page.length > 0 || out.length === 0)
            out.push(page);
        return out;
    }

    // ── What the switches do ──
    function isOn(id) {
        if (isTool(id))
            return toolOn(id);
        switch (id) {
        case "dnd":
            return Notifs.dnd;
        case "nightlight":
            return Toggles.nightlight;
        case "dark":
            return Toggles.dark;
        case "caffeine":
            return Toggles.caffeine;
        case "airplane":
            return Toggles.airplane;
        case "mic":
            // mic live
            return Audio.hasMic && !Audio.micMuted;
        case "speaker":
            // sound on
            return Audio.hasOutput && !Audio.muted;
        case "flashbang":
            return Toggles.flashbang;
        case "greyscale":
            return Toggles.greyscale;
        case "invert":
            return Toggles.invert;
        case "paper":
            return Toggles.paper;
        case "offline":
            return Toggles.offline;
        case "saver":
            return PowerProfiles.profile === PowerProfile.PowerSaver;
        case "record":
            return Toggles.recording;
        }
        return false;
    }

    function act(id) {
        if (isTool(id)) {
            const e = toolOf(id);
            if (e)
                Tools.open(e);
            return;
        }
        switch (id) {
        case "dnd":
            Notifs.dnd = !Notifs.dnd;
            break;
        case "mic":
            Audio.toggleMic();
            break;
        case "speaker":
            Audio.toggleMute();
            break;
        case "saver":
            PowerProfiles.profile = PowerProfiles.profile === PowerProfile.PowerSaver ? PowerProfile.Balanced : PowerProfile.PowerSaver;
            break;
        case "picker":
        case "record":
            // close the panel first so it isn't captured
            if (id === "record")
                Bus.rememberForMenu();
            Bus.card = "";
            if (id === "record")
                Toggles.flip("record");
            else
                Toggles.run([id]);
            break;
        default:
            // the rest: shell/quick-toggles.sh
            Toggles.flip(id);
        }
    }

    // ── The tools' status ──
    // name -> { cls, icon, summary } from --status, read when the panel opens
    property var toolStatus: ({})

    // what a style needs to draw a tool tile
    function toolInfo(id) {
        const e = toolOf(id);
        if (!e)
            return { name: "", glyph: "", summary: "", on: false };
        const s = toolStatus[e.name] ?? {};
        return { name: e.name, glyph: s.icon || e.glyph || e.icon || "", summary: s.summary ?? e.summary ?? "", on: toolOn(id) };
    }

    // lit while busy: active or connected
    function toolOn(id) {
        const e = toolOf(id);
        return !!e && ["active", "connected"].includes((toolStatus[e.name] ?? {}).cls ?? "");
    }

    function refreshTools(style) {
        const shown = list(style).map(id => toolOf(id)).filter(e => e && e.status);
        if (shown.length === 0 || statusJob.running)
            return;
        // name<TAB>status command, one per line
        statusJob.command = ["bash", "-c", "while IFS=$'\\t' read -r -a a; do { out=$(\"${a[@]:1}\" 2>/dev/null | tail -n 1); printf '%s\\t%s\\n' \"${a[0]}\" \"$out\"; } & done <<<\"$1\"; wait", "_",
            shown.map(e => [e.name, Paths.script(e.status[0])].concat(e.status.slice(1)).join("\t")).join("\n")];
        statusJob.running = true;
    }

    Process {
        id: statusJob

        stdout: StdioCollector {
            onStreamFinished: {
                const next = Object.assign({}, root.toolStatus);
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0)
                        continue;
                    try {
                        const d = JSON.parse(line.slice(tab + 1));
                        next[line.slice(0, tab)] = {
                            cls: Array.isArray(d.class) ? (d.class[0] ?? "") : (d.class ?? ""),
                            icon: Markup.iconOf(d.text ?? ""),
                            summary: d.summary ?? Markup.valueOf(d.text ?? "")
                        };
                    } catch (e) {}
                }
                root.toolStatus = next;
            }
        }
    }
}
