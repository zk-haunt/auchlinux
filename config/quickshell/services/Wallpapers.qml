pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

// Picker wallpapers (~/Pictures/wallpapers, Save paths folder, or
// $AUCH_WALLPAPER_DIR), the current one, setting via `wall-menu.sh apply`
// (then matugen recolours). Also candidate colours, effects, and per file:
// mtime, folder, favourite, three main colours (wall-palettes.py).
Singleton {
    id: root

    readonly property string dir: Quickshell.env("AUCH_WALLPAPER_DIR") || Prefs.wallpaperDir || (Paths.home + "/Pictures/wallpapers")

    onDirChanged: refresh()
    // absolute paths, natural order; anime/ hidden per Work safety
    property var allFiles: []
    readonly property var files: Prefs.wallHideBooru ? allFiles.filter(f => !f.startsWith(dir + "/anime/") && !f.startsWith(dir + "/booru/")) : allFiles
    property string current: ""
    // being set, until ~/.cache/current_wallpaper confirms
    property string applying: ""
    // candidate colours for the last coloursOf
    property string coloursOf: ""
    property var colours: []
    // path -> chosen colour (when not the first)
    property var picked: ({})

    // path → mtime, seconds
    property var mtimes: ({})

    // folder ("" = top)
    function folderOf(path) {
        const rest = path.startsWith(dir + "/") ? path.slice(dir.length + 1) : path;
        const i = rest.indexOf("/");
        return i > 0 ? rest.slice(0, i) : "";
    }

    // [{ name, count }], biggest first
    readonly property var folders: {
        const n = {};
        for (const f of files) {
            const d = folderOf(f);
            n[d] = (n[d] ?? 0) + 1;
        }
        return Object.keys(n).map(k => ({ name: k, count: n[k] })).sort((a, b) => b.count - a.count || a.name.localeCompare(b.name));
    }

    // ── Favourites ────────────────────────────────────────────────────────
    property var favourites: ({})

    function isFavourite(path) {
        return favourites[path] === true;
    }

    function toggleFavourite(path) {
        if (!path)
            return;
        const f = Object.assign({}, favourites);
        if (f[path])
            delete f[path];
        else
            f[path] = true;
        favourites = f;
        favFile.setText(Object.keys(f).sort().join("\n") + "\n");
    }

    FileView {
        id: favFile
        path: Paths.home + "/.local/state/auch/wallpaper-favourites"
        printErrors: false
        atomicWrites: true
        onLoaded: {
            const f = {};
            for (const l of favFile.text().split("\n"))
                if (l.startsWith("/"))
                    f[l] = true;
            root.favourites = f;
        }
    }

    // ── Lists ──
    // name -> paths; rotation can use one (wall-menu.sh reads it too)
    property var lists: ({})
    readonly property var listNames: Object.keys(lists).sort((a, b) => a.localeCompare(b))

    function inList(name, path) {
        return (lists[name] ?? []).includes(path);
    }

    function saveLists(l) {
        lists = l;
        listFile.setText(JSON.stringify(l, null, 1) + "\n");
    }

    function toggleInList(name, path) {
        if (!name || !path || !lists[name])
            return;
        const l = Object.assign({}, lists);
        l[name] = l[name].includes(path) ? l[name].filter(p => p !== path) : l[name].concat([path]);
        saveLists(l);
    }

    // new list with PATH; false if the name is empty or taken
    function makeList(name, path) {
        name = (name ?? "").trim().slice(0, 40);
        if (!name || lists[name])
            return false;
        const l = Object.assign({}, lists);
        l[name] = path ? [path] : [];
        saveLists(l);
        return true;
    }

    function removeList(name) {
        const l = Object.assign({}, lists);
        delete l[name];
        saveLists(l);
    }

    FileView {
        id: listFile
        path: Paths.home + "/.local/state/auch/wallpaper-lists.json"
        printErrors: false
        atomicWrites: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const l = JSON.parse(listFile.text());
                const clean = {};
                for (const k in l)
                    if (Array.isArray(l[k]))
                        clean[k] = l[k].filter(p => typeof p === "string");
                root.lists = clean;
            } catch (e) {
                root.lists = {};
            }
        }
    }

    // ── Colours ──
    // md5(path) -> { colours: 3 x "#rrggbb", key } (wall-palettes.py)
    property var palettes: ({})

    function paletteOf(path) {
        return palettes[md5(path)] ?? null;
    }

    FileView {
        id: paletteFile
        path: Paths.home + "/.cache/auch/wall-palettes.tsv"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const p = {};
            for (const l of paletteFile.text().split("\n")) {
                const t = l.split("\t");
                if (t.length === 3)
                    p[t[0]] = { colours: t[1].split(" "), key: Number(t[2]) };
            }
            root.palettes = p;
        }
    }

    // after thumbnails are listed; only new ones computed
    Process {
        id: paletteMaker
        command: ["nice", "-n", "15", Paths.script("wallpaper/wall-palettes.py")]
    }

    function refresh() {
        list.running = true;
    }

    function apply(path) {
        // a picture replaces the live wallpaper
        if (path && Prefs.liveWallpaper)
            Prefs.liveWallpaper = "";
        if (!path || path === current)
            return;
        applying = path;
        Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "apply", path]);
        settle.restart();
    }

    // ── Any file (Ctrl+P) ──
    // picker hides for the chooser (`wall-menu.sh choose` copies it in), returns
    // with it selected; Cancel restores
    property string chosen: ""

    function chooseFile() {
        if (chooser.running)
            return;
        Bus.card = "";
        chooser.running = true;
    }

    Process {
        id: chooser

        command: [Paths.script("wallpaper/wall-menu.sh"), "choose"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p !== "") {
                    root.chosen = p;
                    root.refresh();
                    root.apply(p);
                }
                Bus.show("wallpaper");
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const why = text.trim();
                if (why !== "")
                    Quickshell.execDetached(["notify-send", "-a", "Wallpaper", "-i", "preferences-desktop-wallpaper", "Not set", why]);
            }
        }
    }

    // ── Per screen ──
    // `wall-menu.sh screen`; colours follow the main one
    property var screenWalls: ({})

    // ── Parallax: slid with the workspace ──
    readonly property bool parallaxOn: Prefs.wallParallax && Prefs.liveWallpaper === "" && !Prefs.wallDepth
    // 3D wallpaper instead
    readonly property bool depthOn: Prefs.wallDepth && Prefs.liveWallpaper === ""
    readonly property real parallaxZoom: Math.max(1.02, Math.min(1.5, Prefs.wallParallaxZoom))
    readonly property int parallaxMs: 700

    // position for screen `name`: 0 (ws 1) to 1 (ws 10); 11-20 repeat
    function parallaxAt(name) {
        const ws = Hyprland.monitors.values.find(m => m.name === name)?.activeWorkspace?.id ?? 1;
        return ws > 0 ? ((ws - 1) % 10) / 9 : 0;
    }

    // screen's own, else the main one
    function currentFor(name) {
        return screenWalls[name] || current;
    }

    function hasOwn(name) {
        return !!screenWalls[name];
    }

    function applyTo(name, path) {
        if (!name || !path || path === currentFor(name))
            return;
        if (Prefs.liveWallpaper)
            Prefs.liveWallpaper = "";
        applying = path;
        Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "screen", name, path]);
        settle.restart();
    }

    // back to the main one
    function forgetScreen(name) {
        if (hasOwn(name))
            Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "screen", name]);
    }

    FileView {
        id: screensFile
        path: Paths.home + "/.local/state/auch/wallpaper-screens"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let m = {};
            try {
                const v = JSON.parse(screensFile.text());
                if (v && typeof v === "object" && !Array.isArray(v))
                    m = v;
            } catch (e) {}
            root.screenWalls = m;
            if (root.applying !== "" && Object.values(m).includes(root.applying))
                root.applying = "";
        }
        onLoadFailed: root.screenWalls = {}
    }

    // debounced: no matugen run per scrolled picture
    function loadColours(path) {
        if (path === coloursOf)
            return;
        coloursOf = path;
        colours = [];
        if (path)
            coloursSoon.restart();
    }

    function colourIndex(path) {
        return picked[path] ?? 0;
    }

    // theme from colour i (and apply if not shown)
    function setColour(path, i) {
        if (!path || i < 0 || i > 4)
            return;
        if (path !== current)
            applying = path;
        const p = Object.assign({}, picked);
        if (i > 0)
            p[path] = i;
        else
            delete p[path];
        picked = p;
        Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "colour", path, String(i)]);
        settle.restart();
    }

    // "pink_gothic_girl.jpg" → "pink gothic girl"
    function name(path) {
        const base = path.slice(path.lastIndexOf("/") + 1).replace(/\.[^.]+$/, "");
        return base.replace(/[_-]+/g, " ").trim();
    }

    // thumbnail (a video's still), or the picture until made; decoded small
    function thumb(path) {
        const p = still(path);
        if (!p)
            return "";
        const k = md5(path);
        return thumbs[k] ? "file://" + thumbDir + "/" + k + ".jpg" : "file://" + p.split("/").map(encodeURIComponent).join("/");
    }

    readonly property string thumbDir: Paths.home + "/.cache/auch/wall-thumbs"
    // md5(path) -> true for existing thumbnails
    property var thumbs: ({})
    property bool thumbsAfterMaker: false

    Process {
        id: thumbList
        command: ["sh", "-c", 'cd "$1" 2>/dev/null && ls -1 -- *.jpg 2>/dev/null', "sh", root.thumbDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = {};
                for (const l of text.split("\n"))
                    if (/^[0-9a-f]{32}\.jpg$/.test(l))
                        t[l.slice(0, 32)] = true;
                root.thumbs = t;
                if (!paletteMaker.running)
                    paletteMaker.running = true;
                // once per listing (no retry of failures)
                if (!root.thumbsAfterMaker && root.allFiles.some(f => !t[root.md5(f)]) && !thumbMaker.running)
                    thumbMaker.running = true;
                root.thumbsAfterMaker = false;
            }
        }
    }

    // make missing ones in the background, then relist
    Process {
        id: thumbMaker
        command: [Paths.script("wallpaper/wall-menu.sh"), "thumbs"]
        onExited: {
            root.thumbsAfterMaker = true;
            thumbList.running = true;
        }
    }

    function isVideo(path) {
        return /\.(mp4|webm|mkv|mov)$/i.test(path ?? "");
    }

    function still(path) {
        return isVideo(path) ? Paths.home + "/.cache/auch/video-frames/" + md5(path) + ".jpg" : (path ?? "");
    }

    // Qt.md5 is slow: cached per path, silently
    readonly property var md5s: ({})
    function md5(path) {
        let k = md5s[path];
        if (k === undefined) {
            k = Qt.md5(path);
            md5s[path] = k;
        }
        return k;
    }

    // as a picture (video still), for the dock glass and clock ink
    readonly property string picture: still(current)

    Process {
        id: list
        command: ["find", root.dir, "-maxdepth", "4", "(", "-path", root.dir + "/anime/*", "-o", "!", "-path", root.dir + "/*/*/*", ")",
            "-type", "f", "(",
            "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.png", "-o",
            "-iname", "*.webp", "-o", "-iname", "*.bmp", "-o", "-iname", "*.gif", "-o",
            "-iname", "*.mp4", "-o", "-iname", "*.webm", "-o", "-iname", "*.mkv", "-o", "-iname", "*.mov", ")",
            "-printf", "%T@\t%p\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const times = {};
                const all = text.split("\n").filter(l => l).map(l => {
                    const tab = l.indexOf("\t");
                    const p = l.slice(tab + 1);
                    times[p] = Number(l.slice(0, tab)) || 0;
                    return p;
                }).sort((a, b) => a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" }));
                root.mtimes = times;
                // videos only once playable; stills made now
                root.allFiles = root.canPlay ? all : all.filter(f => !root.isVideo(f));
                thumbList.running = true;
                if (root.canPlay && all.some(f => root.isVideo(f)))
                    Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "frames"]);
            }
        }
    }

    // Qt's player and ffmpeg present: offer videos
    property bool canPlay: false

    Process {
        running: true
        command: ["sh", "-c", "[ -d /usr/lib/qt6/qml/QtMultimedia ] && command -v ffmpeg >/dev/null && echo yes"]
        stdout: StdioCollector {
            onStreamFinished: root.canPlay = text.trim() === "yes"
        }
    }

    FileView {
        id: currentFile
        path: Paths.home + "/.cache/current_wallpaper"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.current = currentFile.text().trim();
            if (root.current === root.applying)
                root.applying = "";
        }
    }

    Timer {
        id: coloursSoon
        interval: 180
        onTriggered: coloursProc.exec([Paths.script("wallpaper/wall-menu.sh"), "colours", root.coloursOf])
    }

    Process {
        id: coloursProc
        stdout: StdioCollector {
            onStreamFinished: {
                const path = coloursProc.command[2];
                if (path === root.coloursOf)
                    root.colours = text.split("\n").filter(l => /^#[0-9a-fA-F]{6}$/.test(l));
            }
        }
    }

    FileView {
        id: pickedFile
        path: Paths.home + "/.local/state/auch/wallpaper-colours"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const p = {};
            for (const line of pickedFile.text().split("\n")) {
                const tab = line.indexOf("\t");
                const n = parseInt(line.slice(0, tab));
                if (tab > 0 && n > 0 && n <= 4)
                    p[line.slice(tab + 1)] = n;
            }
            root.picked = p;
        }
        onLoadFailed: root.picked = ({})
    }

    // a failed set mustn't stay busy
    Timer {
        id: settle
        interval: 8000
        onTriggered: root.applying = ""
    }

    // ── Effects ───────────────────────────────────────────────────────────
    readonly property var effects: [
        { value: "blur", label: "Blur", icon: "\u{F00B5}" },
        { value: "darken", label: "Darken", icon: "\u{F00DD}" },
        { value: "grayscale", label: "Grey", icon: "\u{F02F0}" },
        { value: "sepia", label: "Sepia", icon: "\u{F02F8}" },
        { value: "pixelate", label: "Pixelate", icon: "\u{F013A}" },
        { value: "oil", label: "Oil paint", icon: "\u{F00E3}" },
        { value: "sketch", label: "Sketch", icon: "\u{F0F49}" },
        { value: "posterize", label: "Fewer colours", icon: "\u{F08B5}" }
    ]
    // effect in progress ("" none) and its source
    property string effecting: ""
    property string effectingOf: ""
    // effect -> source
    property var effectSources: ({})

    function sourceOf(path) {
        return effectSources[path] ?? "";
    }

    function effect(path, kind) {
        if (!path || effecting !== "")
            return;
        if (Prefs.liveWallpaper)
            Prefs.liveWallpaper = "";
        effecting = kind;
        effectingOf = path;
        effectProc.exec([Paths.script("wallpaper/wall-menu.sh"), "effect", kind, path]);
    }

    function original(path) {
        const o = sourceOf(path);
        if (o)
            apply(o);
    }

    Process {
        id: effectProc
        // new picture's path, printed when made
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("/")) {
                    root.applying = line;
                    settle.restart();
                    root.refresh();
                }
            }
        }
        onExited: {
            root.effecting = "";
            root.effectingOf = "";
        }
    }

    FileView {
        path: Paths.home + "/.local/state/auch/wallpaper-effects"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = {};
            for (const line of text().split("\n")) {
                const tab = line.indexOf("\t");
                if (tab > 0)
                    m[line.slice(0, tab)] = line.slice(tab + 1);
            }
            root.effectSources = m;
        }
        onLoadFailed: root.effectSources = ({})
    }

    Component.onCompleted: refresh()
}
