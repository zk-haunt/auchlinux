pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The clipboard history behind Super+V (clipboard/): what cliphist keeps:
// the texts and images clip-watch.sh stores, password-manager copies
// left out, the newest 7 images, and the pinned texts in
// ~/.cache/cliphist_favorites. Read each time
// the card opens; the actions run hypr/scripts/clipboard/clip.sh.
Singleton {
    id: root

    // [{ id, text, image: { size, format, width, height } | null, thumb }],
    // newest first. `text` is cliphist's one-line preview (100 characters).
    property var entries: []
    // [{ line, text }]: `line` counts from 1 in the pins file.
    property var pins: []
    property bool loading: false

    // Settings → General → Work safety can keep pictures out of it
    readonly property var images: Prefs.clipHideImages ? [] : entries.filter(e => e.image)
    readonly property var visibleEntries: Prefs.clipHideImages ? entries.filter(e => !e.image) : entries

    function refresh() {
        loading = true;
        Quickshell.execDetached([Paths.script("clipboard/clip-watch.sh")]);   // the watchers, if they died
        list.running = true;
        pinsFile.reload();
    }

    function isPinned(entry) {
        return !entry.image && pins.some(p => p.text.replace(/\s+/g, " ").trim().startsWith(entry.text.replace(/…$/, "").trim()));
    }

    // Copy, and paste into the window the card came from unless `copyOnly`.
    function use(entry, copyOnly) {
        clip(["copy", String(entry.id)].concat(copyOnly ? [] : ["--paste"]));
    }

    function usePin(pin, copyOnly) {
        clip(["copy-pin", String(pin.line)].concat(copyOnly ? [] : ["--paste"]));
    }

    function pin(entry) {
        if (!entry.image)
            clip(["pin", String(entry.id)], () => pinsFile.reload());
    }

    function unpin(pin) {
        clip(["unpin", String(pin.line)], () => pinsFile.reload());
    }

    function remove(entry) {
        entries = entries.filter(e => e.id !== entry.id);
        clip(["delete", String(entry.id)], refresh);
    }

    // Several at once (the card's marked entries).
    function removeMany(list) {
        const ids = list.map(e => e.id);
        entries = entries.filter(e => !ids.includes(e.id));
        clip(["delete"].concat(ids.map(String)), refresh);
    }

    // Every picture, the texts kept (the Images view's Delete images).
    function removeImages() {
        removeMany(entries.filter(e => e.image));
    }

    function unpinMany(list) {
        clip(["unpin"].concat(list.map(p => String(p.line))), () => pinsFile.reload());
    }

    // The texts of several entries as one, a line each, in the order given;
    // pasted too unless `copyOnly`.
    function useMany(list, copyOnly) {
        clip(["copy-many"].concat(list.filter(e => !e.image && !e.binary).map(e => String(e.id))).concat(copyOnly ? [] : ["--paste"]));
    }

    function usePins(list, copyOnly) {
        clip(["copy-pins"].concat(list.map(p => String(p.line))).concat(copyOnly ? [] : ["--paste"]));
    }

    // An entry's whole text, for the preview pane: done(text) once read.
    function fullText(entry, done) {
        const p = reader.createObject(root, { command: [Paths.script("clipboard/clip.sh"), "text", String(entry.id)], done: done });
        p.running = true;
    }

    function wipe() {
        entries = [];
        wiper.running = true;
    }

    function ocr(entry) {
        clip(["ocr", String(entry.id)]);
    }

    function qr(entry) {
        clip(["qr", String(entry.id)]);
    }

    // clip.sh with `args`; `then` runs once it is done (pin, delete).
    function clip(args, then) {
        const p = runner.createObject(root, { command: [Paths.script("clipboard/clip.sh")].concat(args) });
        p.exited.connect(() => {
            if (then)
                then();
            p.destroy();
        });
        p.running = true;
    }

    // A pin's line → its text: base64 → bytes → UTF-8.
    function decode(b64) {
        const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        const bytes = [];
        let bits = 0, n = 0;
        for (const ch of b64) {
            const v = abc.indexOf(ch);
            if (v < 0)
                continue;   // "=" padding, line breaks
            bits = bits << 6 | v;
            n += 6;
            if (n >= 8) {
                n -= 8;
                bytes.push(bits >> n & 0xff);
            }
        }
        return utf8(bytes);
    }

    function utf8(bytes) {
        let out = "";
        for (let i = 0; i < bytes.length;) {
            const c = bytes[i++];
            const more = () => bytes[i++] & 0x3f;
            if (c < 0x80)
                out += String.fromCharCode(c);
            else if (c < 0xe0)
                out += String.fromCharCode((c & 0x1f) << 6 | more());
            else if (c < 0xf0)
                out += String.fromCharCode((c & 0x0f) << 12 | more() << 6 | more());
            else {
                // Not UTF-8 (a Latin-1 pin, say): "�", never a throw that
                // would leave the whole pin list unread.
                const cp = (c & 0x07) << 18 | more() << 12 | more() << 6 | more();
                out += c < 0xf5 && cp <= 0x10ffff ? String.fromCodePoint(cp) : "\ufffd";
            }
        }
        return out;
    }

    Component {
        id: runner
        Process {}
    }

    Component {
        id: reader
        Process {
            id: proc
            property var done: null
            stdout: StdioCollector {
                onStreamFinished: {
                    if (proc.done)
                        proc.done(text);
                    proc.destroy();
                }
            }
        }
    }

    // "465\t[[ binary data 709 KiB png 932x555 ]]" or "466\tsome text".
    Process {
        id: list
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const thumbs = {};
                for (const e of root.entries)
                    if (e.thumb)
                        thumbs[e.id] = e.thumb;
                root.entries = text.split("\n").filter(l => l.includes("\t")).map(l => {
                    const tab = l.indexOf("\t");
                    const id = Number(l.slice(0, tab));
                    const body = l.slice(tab + 1);
                    const m = /^\[\[ binary data (.+?)(?: (\w+) (\d+)x(\d+))? \]\]$/.exec(body);
                    return {
                        id: id,
                        text: m ? "" : body,
                        image: m && m[2] ? { size: m[1], format: m[2], width: Number(m[3]), height: Number(m[4]) } : null,
                        binary: !!m && !m[2],
                        thumb: thumbs[id] ?? ""
                    };
                }).filter(e => Number.isFinite(e.id));
                root.loading = false;
                if (root.images.length)
                    decoder.running = true;
            }
        }
    }

    // The images, decoded once into $XDG_RUNTIME_DIR/cliphist for the
    // thumbnails ("ID<TAB>PATH" lines; copies no longer listed are cleared).
    Process {
        id: decoder
        command: [Paths.script("clipboard/clip.sh"), "thumbs"]
        stdout: StdioCollector {
            onStreamFinished: {
                const paths = {};
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab > 0)
                        paths[Number(line.slice(0, tab))] = line.slice(tab + 1);
                }
                root.entries = root.entries.map(e => e.image && paths[e.id] ? Object.assign({}, e, { thumb: "file://" + paths[e.id] }) : e);
            }
        }
    }

    Process {
        id: wiper
        command: ["cliphist", "wipe"]
        onExited: root.refresh()
    }

    FileView {
        id: pinsFile
        path: Paths.home + "/.cache/cliphist_favorites"
        printErrors: false
        onLoaded: {
            root.pins = pinsFile.text().split("\n").map((l, i) => ({ line: i + 1, data: l.trim() }))
                .filter(p => p.data)
                .map(p => ({ line: p.line, text: root.decode(p.data) }));
        }
        onLoadFailed: root.pins = []
    }
}
