pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services

// Desktop widgets: kinds, per-monitor placement, editor state.
// widgets.json (statePath), per monitor:
//   { "eDP-1": [ { id, type, style, metric?, path?, text?, kind?, app?, label?,
//                place?, x, y, w, h, opacity } ] }
// path: picture/note/shortcut target; text: quote or terminal command;
// kind/app/label: shortcut; place: "free", "quiet" or "busy".
// Styles with their own set (aluminium) use "@<set>", seeded with defaults.
// x, y are screen fractions; w, h in screen units.
Singleton {
    id: root

    // kind: name, icon, start and min size, styles (first default), `square` ones
    readonly property var types: ({
        clock: { label: "Clock", icon: "\u{F0954}", w: 320, h: 150, minW: 140, minH: 70,
            styles: ["digital", "analog", "cookie", "minimal", "onmeds", "aluminium", "pacman", "glass", "sticker", "concentric", "split"], square: ["analog", "cookie", "aluminium", "concentric"] },
        music: { label: "Music", icon: "\u{F075A}", w: 380, h: 136, minW: 260, minH: 96,
            styles: ["card", "compact", "mono", "capsule", "sticker"] },
        weather: { label: "Weather", icon: "\u{F0595}", w: 260, h: 130, minW: 160, minH: 90,
            styles: ["card", "minimal", "aluminium", "pacman", "pill", "sticker", "analogue"], square: ["pill"] },
        visualizer: { label: "Visualizer", icon: "\u{F0EA2}", w: 380, h: 120, minW: 160, minH: 50,
            styles: ["bars", "mirror"] },
        stat: { label: "Usage", icon: "\u{F035B}", w: 160, h: 160, minW: 100, minH: 100,
            styles: ["ring", "bar", "sticker", "analogue"], square: ["ring", "sticker", "analogue"] },
        image: { label: "Image", icon: "\u{F02E9}", w: 280, h: 280, minW: 100, minH: 100,
            styles: ["rounded", "circle", "polaroid"], square: ["circle"] },
        user: { label: "User", icon: "\u{F0004}", w: 340, h: 116, minW: 220, minH: 90,
            styles: ["card", "greeting"] },
        calendar: { label: "Calendar", icon: "\u{F00F0}", w: 300, h: 290, minW: 180, minH: 170,
            styles: ["card", "minimal", "page", "aluminium", "mono", "pacman", "sticker"], square: ["page", "aluminium", "pacman"] },
        note: { label: "Note", icon: "\u{F039E}", w: 300, h: 220, minW: 160, minH: 110,
            styles: ["card", "paper"] },
        // your own line: end-4's pill, or words on the wallpaper/card (QuoteFace)
        quote: { label: "Quote", icon: "\u{F0757}", w: 380, h: 80, minW: 140, minH: 44,
            styles: ["pill", "plain", "card"] },
        // A click away: an app, a folder or a file (ShortcutFace.qml).
        shortcut: { label: "Shortcut", icon: "\u{F0337}", w: 110, h: 110, minW: 64, minH: 64,
            styles: ["tile", "icon", "pill"], square: ["tile", "icon"] },
        // Pixel's "At a glance": the date and the weather.
        glance: { label: "At a glance", icon: "\u{F00F6}", w: 420, h: 110, minW: 220, minH: 70,
            styles: ["aluminium"] },
        // Five gauges side by side, and quick controls: the mono set.
        resources: { label: "Resources", icon: "\u{F0EE0}", w: 280, h: 220, minW: 180, minH: 140,
            styles: ["mono"] },
        controls: { label: "Quick controls", icon: "\u{F0493}", w: 280, h: 160, minW: 200, minH: 120,
            styles: ["mono"] },
        // A terminal program drawn by kitty on the desktop (TerminalFace.qml).
        terminal: { label: "Terminal", icon: "\u{F018D}", w: 560, h: 320, minW: 200, minH: 120,
            styles: ["glass", "clear"] },
        // The to-do list, the timer and your cities' times (TodoFace,
        // TimerFace, WorldClockFace).
        todo: { label: "To do", icon: "\u{F0C52}", w: 300, h: 300, minW: 200, minH: 160,
            styles: ["card", "plain"] },
        timer: { label: "Timer", icon: "\u{F051B}", w: 220, h: 260, minW: 160, minH: 200,
            styles: ["card", "plain", "sticker", "analogue"] },
        worldclock: { label: "World clock", icon: "\u{F0A4F}", w: 280, h: 190, minW: 200, minH: 70,
            styles: ["card", "plain"] },
        // An app folder: its apps in a bubble, a click opens them (FolderFace).
        folder: { label: "App folder", icon: "\u{F0257}", w: 110, h: 130, minW: 80, minH: 100,
            styles: ["bubble", "glass"] },
        // eyes that follow the pointer; styles are colours ("theme" = accent)
        bubbles: { label: "Bubbles", icon: "\u{F0644}", w: 150, h: 150, minW: 80, minH: 80,
            styles: ["theme", "dark", "light", "pink", "mint", "sky", "lavender", "peach"] },
        // The words of what plays, word by word (LyricsFace, services/Lyrics.qml)
        lyrics: { label: "Lyrics", icon: "\u{F09AA}", w: 420, h: 200, minW: 240, minH: 120,
            styles: ["card", "plain"] },
        // One huge word across the wallpaper, behind its subject (PosterFace)
        poster: { label: "Poster word", icon: "\u{F0284}", w: 1500, h: 380, minW: 300, minH: 90,
            styles: ["serif", "grotesk", "condensed", "outline"] },
        // after vitrum-shell, ii-p3drovfx, serpantinum: Moon, Air, Stopwatch, Habits,
        // Command, Github, Buds, Countdown, Water, WordClock
        moon: { label: "Moon phase", icon: "\u{F0F65}", w: 300, h: 130, minW: 200, minH: 90, styles: ["card", "plain"] },
        air: { label: "Air quality", icon: "\u{F0D44}", w: 320, h: 140, minW: 220, minH: 100, styles: ["card"] },
        stopwatch: { label: "Stopwatch", icon: "\u{F051B}", w: 320, h: 240, minW: 240, minH: 130, styles: ["card"] },
        habits: { label: "Habits", icon: "\u{F0C51}", w: 420, h: 170, minW: 300, minH: 90, styles: ["card"] },
        command: { label: "Command output", icon: "\u{F018D}", w: 420, h: 180, minW: 200, minH: 70, styles: ["card", "plain"] },
        github: { label: "GitHub grid", icon: "\u{F02A4}", w: 560, h: 140, minW: 240, minH: 120, styles: ["card"] },
        buds: { label: "Earbuds battery", icon: "\u{F02CB}", w: 320, h: 170, minW: 140, minH: 130, styles: ["card"] },
        countdown: { label: "Countdowns", icon: "\u{F09D3}", w: 320, h: 200, minW: 220, minH: 70, styles: ["card"] },
        water: { label: "Water", icon: "\u{F058C}", w: 300, h: 170, minW: 200, minH: 120, styles: ["card"] },
        wordclock: { label: "Word clock", icon: "\u{F0954}", w: 330, h: 300, minW: 180, minH: 160, styles: ["card", "plain"] },
        // plugin widget; size from plugin.json
        plugin: { label: "Plugin", icon: "\u{F0431}", w: 320, h: 160, minW: 100, minH: 60, styles: ["card", "plain"] }
    })
    // What a usage gauge can show.
    readonly property var metrics: [
        { value: "cpu", label: "CPU", icon: "\u{F0EE0}" },
        { value: "ram", label: "Memory", icon: "\u{F035B}" },
        { value: "temp", label: "Temperature", icon: "\u{F050F}" },
        { value: "disk", label: "Disk", icon: "\u{F02CA}" },
        { value: "battery", label: "Battery", icon: "\u{F0079}" }
    ]
    // The Add menu: every kind, the gauges one per metric.
    readonly property var catalogue: [
        { type: "clock", label: "Clock", icon: types.clock.icon },
        { type: "music", label: "Music", icon: types.music.icon },
        { type: "weather", label: "Weather", icon: types.weather.icon },
        { type: "visualizer", label: "Visualizer", icon: types.visualizer.icon },
        { type: "image", label: "Image", icon: types.image.icon },
        { type: "user", label: "User", icon: types.user.icon },
        { type: "calendar", label: "Calendar", icon: types.calendar.icon },
        { type: "note", label: "Note", icon: types.note.icon },
        { type: "quote", label: "Quote", icon: types.quote.icon },
        { type: "shortcut", label: "Shortcut", icon: types.shortcut.icon },
        { type: "glance", label: "At a glance", icon: types.glance.icon },
        { type: "resources", label: "Resources", icon: types.resources.icon },
        { type: "controls", label: "Quick controls", icon: types.controls.icon },
        { type: "terminal", label: "Terminal program", icon: types.terminal.icon },
        { type: "todo", label: "To do", icon: types.todo.icon },
        { type: "timer", label: "Timer", icon: types.timer.icon },
        { type: "worldclock", label: "World clock", icon: types.worldclock.icon },
        { type: "folder", label: "App folder", icon: types.folder.icon },
        { type: "bubbles", label: "Bubbles", icon: types.bubbles.icon },
        { type: "lyrics", label: "Lyrics", icon: types.lyrics.icon },
        { type: "poster", label: "Poster word", icon: types.poster.icon },
        { type: "moon", label: "Moon phase", icon: types.moon.icon },
        { type: "air", label: "Air quality", icon: types.air.icon },
        { type: "stopwatch", label: "Stopwatch", icon: types.stopwatch.icon },
        { type: "habits", label: "Habits", icon: types.habits.icon },
        { type: "command", label: "Command output", icon: types.command.icon },
        { type: "github", label: "GitHub grid", icon: types.github.icon },
        { type: "buds", label: "Earbuds battery", icon: types.buds.icon },
        { type: "countdown", label: "Countdowns", icon: types.countdown.icon },
        { type: "water", label: "Water", icon: types.water.icon },
        { type: "wordclock", label: "Word clock", icon: types.wordclock.icon }
    ].concat(metrics.map(m => ({ type: "stat", metric: m.value, label: m.label, icon: m.icon })))
        .concat(Plugins.widgets.map(p => ({ type: "plugin", plugin: p.id, label: p.name, icon: p.icon || types.plugin.icon })))

    // whole file: shared monitors plus "@<set>" per style
    property var all: ({})
    // read (or missing): only then may a style set be seeded
    property bool loaded: false
    // The set showing: the style's own, or "" for the shared one.
    readonly property string setName: Style.info?.widgets?.set ?? ""
    // Its widgets, per monitor.
    readonly property var layout: {
        if (setName !== "")
            return all["@" + setName] ?? {};
        const l = {};
        for (const k in all) {
            if (!k.startsWith("@"))
                l[k] = all[k];
        }
        return l;
    }
    // The monitor whose widgets the editor has open (Super+Shift+D), or "".
    property string editing: ""
    property bool grid: true
    readonly property int gridSize: 20

    function list(monitor) {
        return layout[monitor] ?? [];
    }

    function ids(monitor) {
        return list(monitor).map(w => w.id);
    }

    function get(monitor, id) {
        return list(monitor).find(w => w.id === id) ?? null;
    }

    function isSquare(w) {
        return (types[w?.type]?.square ?? []).includes(w?.style);
    }

    function snap(v) {
        return grid ? Math.round(v / gridSize) * gridSize : Math.round(v);
    }

    // new widget in the quietest free spot (QuietSpot), else near the middle;
    // returns its id
    function add(monitor, item, screenW, screenH) {
        const t = types[item.type];
        const id = item.type + "-" + Date.now().toString(36);
        const n = list(monitor).length;
        const others = list(monitor).map(o => Qt.rect(o.x * screenW, o.y * screenH, o.w, o.h));
        const spot = QuietSpot.find(Wallpapers.current, screenW, screenH, t.w, t.h, others, QuietSpot.keepClear, "quiet");
        const w = {
            id: id, type: item.type, style: t.styles[0], w: t.w, h: t.h, opacity: 1,
            x: spot ? spot.x / screenW : Math.min(0.9, Math.max(0, (screenW - t.w) / 2 / screenW + n * 0.02)),
            y: spot ? spot.y / screenH : Math.min(0.9, Math.max(0, (screenH - t.h) / 2 / screenH + n * 0.03))
        };
        if (item.metric)
            w.metric = item.metric;
        if (item.plugin) {
            const p = Plugins.byId(item.plugin);
            w.plugin = item.plugin;
            w.w = Math.max(t.minW, Number(p?.width) || t.w);
            w.h = Math.max(t.minH, Number(p?.height) || t.h);
        }
        // a new quote starts with the clock's, when there is one
        if (item.type === "quote")
            w.text = Prefs.clockQuote;
        // a poster stands behind the picture's subject, across the middle
        if (item.type === "poster") {
            w.depth = true;
            w.w = Math.round(Math.min(t.w, screenW * 0.9));
            w.x = (screenW - w.w) / 2 / screenW;
            w.y = 0.22;
        }
        set(monitor, list(monitor).concat([w]));
        return id;
    }

    function update(monitor, id, patch) {
        set(monitor, list(monitor).map(w => w.id === id ? Object.assign({}, w, patch) : w));
    }

    function remove(monitor, id) {
        const before = list(monitor);
        const gone = before.find(w => w.id === id);
        set(monitor, before.filter(w => w.id !== id));
        // one step back (services/Undo.qml): it comes back where it was
        if (gone)
            Undo.offer((types[gone.type]?.label ?? "Widget") + " removed", () => set(monitor, before));
    }

    // Back to its kind's size (and square again if its style wants that).
    function resetSize(monitor, id) {
        const w = get(monitor, id);
        if (w)
            update(monitor, id, { w: types[w.type].w, h: isSquare(w) ? types[w.type].w : types[w.type].h });
    }

    // ── Presets (after iNiR) ──
    // named layouts of every monitor (editor > Presets or `bar widgetPreset NAME`),
    // with Undo; widget-presets.json
    property var presets: ({})

    function savePreset(name) {
        name = String(name || "").trim().slice(0, 40);
        if (!name)
            return;
        // every monitor there is now, an empty one too (a "clean" preset)
        const l = JSON.parse(JSON.stringify(layout));
        for (const sc of Quickshell.screens)
            l[sc.name] = l[sc.name] ?? [];
        const p = Object.assign({}, presets);
        p[name] = { set: setName, layout: l };
        presets = p;
        presetsFile.setText(JSON.stringify(p, null, 1));
    }

    function applyPreset(name) {
        const p = presets[name];
        if (!p)
            return;
        const before = JSON.parse(JSON.stringify(layout));
        setLayout(p.layout ?? {});
        Undo.offer("Desktop preset “" + name + "”", () => setLayout(before));
    }

    function removePreset(name) {
        const gone = presets[name];
        if (!gone)
            return;
        const p = Object.assign({}, presets);
        delete p[name];
        presets = p;
        presetsFile.setText(JSON.stringify(p, null, 1));
        Undo.offer("Preset “" + name + "” deleted", () => {
            const q = Object.assign({}, presets);
            q[name] = gone;
            presets = q;
            presetsFile.setText(JSON.stringify(q, null, 1));
        });
    }

    // apply to named monitors; others keep theirs
    function setLayout(l) {
        const a = Object.assign({}, all);
        if (setName !== "")
            a["@" + setName] = Object.assign({}, a["@" + setName] ?? {}, l);
        else
            Object.assign(a, l);
        all = a;
        save.restart();
    }

    FileView {
        id: presetsFile
        path: Quickshell.statePath("widget-presets.json")
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(presetsFile.text());
                root.presets = d && typeof d === "object" ? d : {};
            } catch (e) {}
        }
    }

    function clear(monitor) {
        const before = list(monitor);
        set(monitor, []);
        if (before.length)
            Undo.offer(before.length + (before.length === 1 ? " widget" : " widgets") + " cleared away", () => set(monitor, before));
    }

    function set(monitor, widgets) {
        const a = Object.assign({}, all);
        if (setName !== "") {
            const l = Object.assign({}, a["@" + setName] ?? {});
            l[monitor] = widgets;
            a["@" + setName] = l;
        } else {
            a[monitor] = widgets;
        }
        all = a;
        save.restart();
    }

    // a style set starts as its defaults on first show
    function seed() {
        if (!loaded || setName === "" || all["@" + setName] !== undefined)
            return;
        const defs = Style.info?.widgets?.defaults ?? [];
        const stamp = Date.now().toString(36);
        const l = {};
        for (const s of Quickshell.screens) {
            l[s.name] = defs.filter(d => types[d.type]).map((d, i) => {
                const t = types[d.type];
                const style = t.styles.includes(d.style) ? d.style : t.styles[0];
                const w = Math.max(t.minW, d.w ?? t.w);
                const h = (t.square ?? []).includes(style) ? w : Math.max(t.minH, d.h ?? t.h);
                const x = d.right !== undefined ? s.width - w - d.right : (d.left ?? 0);
                return {
                    id: d.type + "-" + i + "-" + stamp, type: d.type, style: style,
                    w: w, h: h, opacity: 1,
                    x: Math.max(0, Math.min(0.95, x / s.width)),
                    y: Math.max(0, Math.min(0.95, (d.top ?? 0) / s.height))
                };
            });
        }
        const a = Object.assign({}, all);
        a["@" + setName] = l;
        all = a;
        save.restart();
    }

    onLoadedChanged: seed()
    onSetNameChanged: seed()

    // Whether any monitor has a gauge that needs the system stats.
    readonly property bool wantsStats: Object.values(layout).some(ws => ws.some(w => (w.type === "stat" && w.metric !== "battery") || w.type === "resources"))

    Binding {
        target: Bus
        property: "desktopStats"
        // not while every desktop is under windows (DesktopCover)
        value: root.wantsStats && !DesktopCover.everyCovered
    }

    // each save backs up to widgets.prev.json
    Timer {
        id: save
        interval: 300
        onTriggered: {
            const before = file.text();
            const after = JSON.stringify(root.all, null, 1) + "\n";
            if (before.trim() !== "" && before !== after)
                prev.setText(before);
            file.setText(after);
        }
    }

    FileView {
        id: prev
        path: Quickshell.statePath("widgets.prev.json")
        printErrors: false
    }

    FileView {
        id: file
        path: Quickshell.statePath("widgets.json")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.all = JSON.parse(file.text());
                root.loaded = true;
            } catch (e) {
                // unreadable file: never saved over
                console.warn("widgets: widgets.json doesn't read, left alone:", e);
            }
        }
        onLoadFailed: root.loaded = true
    }
}
