pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Snippets (Super+I) in ~/.local/state/auch/snippets.json: links (one
// address) first, then texts; pinned, then most used; #tags in titles;
// deliver() fills {date} {time} {clipboard} {setup} and asks for {?name}.
Singleton {
    id: root

    property var items: []
    property bool loaded: false
    // unreadable file: never written over
    property bool broken: false

    readonly property string path: Paths.home + "/.local/state/auch/snippets.json"

    function isLink(s) {
        return /^(https?:\/\/|www\.)\S+$/i.test((s?.text ?? "").trim());
    }
    // code-like: mono font
    function isCode(s) {
        const t = s?.text ?? "";
        return /^(\t| {2,}\S)|[{};]\s*$|^\$ |^#!|^(sudo|git|cd|ls|cat|echo|curl|ssh|systemctl|pacman|yay|cp|mv|rm|mkdir|chmod|grep|find) /m.test(t);
    }

    function tagsOf(s) {
        const out = [];
        const re = /(^|\s)#([^\s#]+)/g;
        let m;
        while ((m = re.exec(s?.title ?? "")))
            if (!out.includes(m[2].toLowerCase()))
                out.push(m[2].toLowerCase());
        return out;
    }

    function plainTitle(s) {
        return (s?.title ?? "").replace(/(^|\s)#[^\s#]+/g, " ").replace(/\s+/g, " ").trim();
    }

    readonly property var tags: {
        const n = {};
        for (const s of items)
            for (const t of tagsOf(s))
                n[t] = (n[t] || 0) + 1;
        return Object.keys(n).sort((a, b) => n[b] - n[a] || a.localeCompare(b)).map(t => ({ tag: t, count: n[t] }));
    }

    // a missing title: a link's site, else the first line
    function autoTitle(text) {
        const t = String(text ?? "").trim();
        const link = /^(https?:\/\/)?(www\.)?([^\/\s?#]+)/i.exec(t);
        if (/^(https?:\/\/|www\.)\S+$/i.test(t) && link)
            return link[3];
        const first = t.split("\n")[0].trim();
        return first.length > 48 ? first.slice(0, 47) + "…" : first;
    }

    function matches(query, everywhere, tag) {
        const words = query.toLowerCase().split(/\s+/).filter(w => w);
        const scored = [];
        for (const s of items) {
            if (tag && !tagsOf(s).includes(tag))
                continue;
            const title = (s.title || "").toLowerCase();
            const text = (s.text || "").toLowerCase();
            let score = 1;
            if (words.length) {
                score = 0;
                let all = true;
                for (const w of words) {
                    if (title.startsWith(w))
                        score += 6;
                    else if (title.includes(w))
                        score += 4;
                    else if (everywhere && text.includes(w))
                        score += 1;
                    else
                        all = false;
                }
                if (!all)
                    continue;
            }
            scored.push({ s: s, score: score });
        }
        return scored.sort((a, b) => (isLink(b.s) ? 1 : 0) - (isLink(a.s) ? 1 : 0) || (b.s.pinned ? 1 : 0) - (a.s.pinned ? 1 : 0) || b.score - a.score
            || (b.s.uses || 0) - (a.s.uses || 0) || (b.s.made || 0) - (a.s.made || 0)).map(x => x.s);
    }

    function byId(id) {
        return items.find(s => s.id === id) ?? null;
    }

    function write(list) {
        if (broken) {
            Quickshell.execDetached(["notify-send", "-a", "Snippets", "-i", "accessories-text-editor", "Snippets not saved", root.path + " couldn't be read, so it isn't written over: fix it or move it away"]);
            return;
        }
        items = list;
        file.setText(JSON.stringify(list, null, 1) + "\n");
    }

    function add(title, text) {
        const id = Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36);
        write(items.concat([{ id: id, title: title.trim(), text: text, pinned: false, uses: 0, made: Date.now(), used: 0 }]));
        return id;
    }

    function update(id, title, text) {
        write(items.map(s => s.id === id ? Object.assign({}, s, { title: title.trim(), text: text }) : s));
    }

    function remove(id) {
        write(items.filter(s => s.id !== id));
    }

    function togglePin(id) {
        write(items.map(s => s.id === id ? Object.assign({}, s, { pinned: !s.pinned }) : s));
    }

    function counted(s) {
        write(items.map(x => x.id === s.id ? Object.assign({}, x, { uses: (x.uses || 0) + 1, used: Date.now() }) : x));
    }

    function copy(s, text) {
        if (!s)
            return;
        Quickshell.execDetached(["wl-copy", "--", text ?? s.text]);
        counted(s);
    }

    function paste(s, text) {
        if (!s)
            return;
        Bus.card = "";
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy && exec "$0" paste', Paths.script("clipboard/clip.sh"), text ?? s.text]);
        counted(s);
    }

    function open(s) {
        if (!isLink(s))
            return;
        const t = s.text.trim();
        Bus.card = "";
        Quickshell.execDetached(["xdg-open", /^www\./i.test(t) ? "https://" + t : t]);
        counted(s);
    }

    // ── Fill-ins ───────────────────────────────────────────────────────────
    // what the card asks: { kind: "fill", id, text, how } or { kind: "new", text }
    property var request: null

    function asks(text) {
        const out = [];
        const re = /\{\?([^{}\n]{1,40})\}/g;
        let m;
        while ((m = re.exec(text ?? "")))
            if (!out.includes(m[1].trim()))
                out.push(m[1].trim());
        return out;
    }

    function fill(text, answers, clip) {
        const d = new Date();
        return String(text ?? "").replace(/\{(date|time|clipboard|setup|\?([^{}\n]{1,40}))\}/g, (all, k, q) => {
            if (k === "date")
                return Qt.formatDate(d, "d MMMM yyyy");
            if (k === "time")
                return Qt.formatTime(d, Prefs.clock24h ? "HH:mm" : "h:mm " + Prefs.ampm);
            if (k === "clipboard")
                return clip ?? "";
            if (k === "setup")
                return AiChat.machine(false);
            const a = answers?.[q.trim()];
            return a === undefined ? all : a;
        });
    }

    function deliver(s, text, how, answers) {
        if (!s)
            return true;
        const t = text ?? s.text;
        if (asks(t).length && !answers) {
            request = { kind: "fill", id: s.id, text: t, how: how };
            Bus.show("snippets");
            return false;
        }
        if (/\{clipboard\}/.test(t)) {
            clipReader.pending = { s: s, t: t, how: how, answers: answers ?? {} };
            clipReader.running = true;
            return true;
        }
        finish(s, fill(t, answers ?? {}, ""), how);
        return true;
    }

    function finish(s, out, how) {
        if (how === "paste")
            paste(s, out);
        else
            copy(s, out);
    }

    Process {
        id: clipReader

        property var pending: null

        command: ["sh", "-c", "wl-paste -n -t text 2>/dev/null | head -c 100000"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = clipReader.pending;
                clipReader.pending = null;
                if (p)
                    root.finish(p.s, root.fill(p.t, p.answers, text), p.how);
            }
        }
    }

    // ── New ones from elsewhere ────────────────────────────────────────────
    function fromSelection() {
        if (!selReader.running)
            selReader.running = true;
    }

    Process {
        id: selReader

        command: ["sh", "-c", "wl-paste -p -n -t text 2>/dev/null | head -c 20000"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "") {
                    root.tell("Nothing selected", "Select some text first (in any app), then Super+Shift+I");
                    return;
                }
                root.request = { kind: "new", text: text };
                Bus.show("snippets");
            }
        }
    }

    function fromClipboard(ids) {
        if (clipSaver.running || !ids.length)
            return;
        clipSaver.command = ["sh", "-c", 'for id; do "$0" text "$id"; printf "\\036"; done', Paths.script("clipboard/clip.sh")].concat(ids.map(String));
        clipSaver.running = true;
    }

    Process {
        id: clipSaver

        stdout: StdioCollector {
            onStreamFinished: {
                const texts = text.split("\u001e").filter(t => t.trim() !== "");
                const n = root.merge(texts.map(t => ({ title: root.autoTitle(t), text: t })));
                root.tell(n ? "Saved to Snippets" : "Already in Snippets", n ? (n === 1 ? "Super+I has it" : n + " of them: Super+I has them") : "");
            }
        }
    }

    // the clipboard's old pins, copied in once
    Process {
        id: pinsJob

        command: ["sh", "-c", 'm="$HOME/.local/state/auch/snippets-pins-moved"; p="$HOME/.cache/cliphist_favorites"; '
            + '[ -e "$m" ] && exit 0; [ -s "$p" ] || { mkdir -p "${m%/*}"; touch "$m"; exit 0; }; '
            + 'python3 -I -c \'import base64, json, sys\nout = []\nfor l in open(sys.argv[1]):\n    l = l.strip()\n    if l:\n        try:\n            out.append(base64.b64decode(l).decode("utf-8"))\n        except Exception:\n            pass\nprint(json.dumps(out))\' "$p"']
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "")
                    return;
                try {
                    const pins = JSON.parse(text).filter(t => typeof t === "string" && t.trim() !== "");
                    const n = root.merge(pins.map(t => ({ title: root.autoTitle(t), text: t })));
                    Quickshell.execDetached(["sh", "-c", 'mkdir -p "$HOME/.local/state/auch" && touch "$HOME/.local/state/auch/snippets-pins-moved"']);
                    if (n)
                        root.tell("Your clipboard pins are in Snippets now", n + (n === 1 ? " pin" : " pins") + ": Super+I (Super+Shift+V opens it too)");
                } catch (e) {}
            }
        }
    }

    // ── Export and import ──────────────────────────────────────────────────
    function exportFile() {
        runFile("export");
    }

    function importFile() {
        runFile("import");
    }

    function runFile(what) {
        if (fileJob.running)
            return;
        Bus.card = "";
        fileJob.what = what;
        fileJob.command = [Paths.script("apps/snippets-file.py"), what];
        fileJob.running = true;
    }

    function tell(title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Snippets", "-i", "accessories-text-editor", title, body]);
    }

    // new ones only (same title and text skipped)
    function merge(list) {
        const have = new Set(items.map(s => s.title + "\u0000" + s.text));
        const fresh = [];
        for (const s of list) {
            if (typeof s?.text !== "string" || have.has((s.title ?? "") + "\u0000" + s.text))
                continue;
            have.add((s.title ?? "") + "\u0000" + s.text);
            fresh.push({ id: Date.now().toString(36) + Math.floor(Math.random() * 1e9).toString(36), title: String(s.title ?? "").trim(), text: s.text, pinned: !!s.pinned, uses: 0, made: Date.now(), used: 0 });
        }
        if (fresh.length)
            write(items.concat(fresh));
        return fresh.length;
    }

    Process {
        id: fileJob

        property string what: ""

        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                if (fileJob.what === "export" && out !== "") {
                    root.tell("Snippets exported", root.items.length + " to " + out.replace(Paths.home, "~"));
                } else if (fileJob.what === "import" && out !== "") {
                    try {
                        const list = JSON.parse(out);
                        const n = root.merge(list);
                        root.tell(n ? "Snippets imported" : "Nothing new to import", n + " added" + (list.length > n ? ", " + (list.length - n) + " were here already" : ""));
                    } catch (e) {
                        root.tell("Snippets not imported", "The file couldn't be read");
                    }
                }
                Bus.show("snippets");
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const why = text.trim();
                if (why !== "")
                    root.tell(fileJob.what === "export" ? "Snippets not exported" : "Snippets not imported", why);
            }
        }
    }

    FileView {
        id: file

        path: root.path
        printErrors: false
        atomicWrites: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const l = file.text().trim() === "" ? [] : JSON.parse(file.text());
                if (!Array.isArray(l))
                    throw new Error("not a list");
                root.items = l.filter(s => s && typeof s.id === "string" && typeof s.text === "string")
                    .map(s => Object.assign({ title: "", pinned: false, uses: 0, made: 0, used: 0 }, s));
                root.broken = false;
            } catch (e) {
                console.warn("Snippets: couldn't read", root.path, e);
                root.broken = true;
            }
            root.loaded = true;
            if (!root.broken && !pinsJob.running)
                pinsJob.running = true;
        }
        onLoadFailed: {
            root.loaded = true;
            if (!pinsJob.running)
                pinsJob.running = true;
        }
    }
}
