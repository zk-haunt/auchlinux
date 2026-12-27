pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The magic pen's history (off by default): the last 30 searches, never
// the pictures, in magicpen-history.json; turning it off clears it.
Singleton {
    id: root

    property var items: []
    readonly property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/auch/magicpen-history.json"

    function add(words, where) {
        if (!Prefs.magicHistory || String(words).trim() === "")
            return;
        const w = String(words).trim().slice(0, 300);
        items = [{ words: w, where: String(where), at: Date.now() }].concat(items.filter(i => i.words !== w)).slice(0, 30);
        save();
    }

    function clear() {
        items = [];
        save();
    }

    function save() {
        Quickshell.execDetached(["mkdir", "-p", path.replace(/\/[^\/]*$/, "")]);
        writer.setText(JSON.stringify(items));
    }

    Connections {
        target: Prefs
        function onMagicHistoryChanged() {
            if (!Prefs.magicHistory)
                root.clear();
        }
    }

    FileView {
        id: file
        path: root.path
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.items = Array.isArray(d) ? d.filter(i => i && typeof i.words === "string").slice(0, 30) : [];
            } catch (e) {
                root.items = [];
            }
        }
    }
    FileView {
        id: writer
        path: root.path
        printErrors: false
    }
}
