pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Notes shared with the sticky notes (apps/notes-menu.sh --list); the tab
// writes as you type and calls saved().
Singleton {
    id: root

    readonly property string dir: Quickshell.env("AUCH_NOTES_DIR") || Quickshell.env("HOME") + "/Documents/sticky-notes"
    // { path, time, text }, newest first
    property var notes: []

    function reload() {
        list.running = false;
        list.running = true;
    }

    function title(text) {
        const line = String(text).split("\n").find(l => l.trim() !== "") ?? "";
        return line.replace(/^\s*#*\s*/, "");
    }

    // title and words apart
    function split(text) {
        const lines = String(text).split("\n");
        const first = lines.findIndex(l => l.trim() !== "");
        if (first < 0 || !/^\s*#/.test(lines[first]))
            return { title: "", body: String(text) };
        return { title: lines[first].replace(/^\s*#+\s*/, "").trim(), body: lines.slice(first + 1).join("\n").replace(/^\s*\n/, "") };
    }

    function compose(title, body) {
        return "# " + String(title).replace(/\s+/g, " ").trim() + "\n\n" + String(body).replace(/^\s*\n/, "");
    }

    // a missing title: the next number
    function nextNumber() {
        let n = notes.length + 1;
        while (notes.some(i => title(i.text) === String(n)))
            n++;
        return String(n);
    }

    function preview(text) {
        const lines = String(text).split("\n").filter(l => l.trim() !== "");
        return lines.slice(1).map(l => l.trim()).join("  ·  ");
    }

    function age(time) {
        const s = Math.max(0, Date.now() / 1000 - time);
        return s < 3600 ? Math.floor(s / 60) + "m" : s < 86400 ? Math.floor(s / 3600) + "h" : Math.floor(s / 86400) + "d";
    }

    // named by the second (-2, -3 within one)
    function newPath() {
        const stamp = root.dir + "/" + Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss");
        let p = stamp + ".md", n = 1;
        while (notes.some(i => i.path === p))
            p = stamp + "-" + (++n) + ".md";
        return p;
    }

    function saved(path, text) {
        notes = [{ path: path, time: Date.now() / 1000, text: text }].concat(notes.filter(i => i.path !== path));
    }

    function trash(path) {
        Quickshell.execDetached(["gio", "trash", "--", path]);
        notes = notes.filter(i => i.path !== path);
    }

    function pin(path) {
        Quickshell.execDetached([Paths.script("apps/notes-menu.sh"), "pin", path]);
    }

    Process {
        id: list
        command: [Paths.script("apps/notes-menu.sh"), "--list"]
        environment: ({ AUCH_NOTES_DIR: root.dir })
        stdout: StdioCollector {
            onStreamFinished: root.notes = text.split("\n").filter(l => l).map(l => {
                try {
                    return JSON.parse(l);
                } catch (e) {
                    return null;
                }
            }).filter(n => n)
        }
    }
}
