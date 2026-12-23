pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// To-do list: to do, doing, done lanes (after impasto); saved to todo.json
Singleton {
    id: root

    // { id, text, done, doing }, oldest first
    property var items: []
    property bool loaded: false

    // not done (the bar's count)
    readonly property var open: items.filter(i => !i.done)
    readonly property var waiting: items.filter(i => !i.done && !i.doing)
    readonly property var doing: items.filter(i => !i.done && i.doing)
    readonly property var done: items.filter(i => i.done)

    function add(text) {
        const t = String(text ?? "").trim();
        if (t === "")
            return;
        items = items.concat([{ id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), text: t, done: false }]);
        save.restart();
    }

    function toggle(id) {
        items = items.map(i => i.id === id ? Object.assign({}, i, { done: !i.done, doing: false }) : i);
        save.restart();
    }

    // started, or back to waiting
    function setDoing(id, on) {
        items = items.map(i => i.id === id ? Object.assign({}, i, { doing: on, done: false }) : i);
        save.restart();
    }

    // empty text keeps the old
    function edit(id, text) {
        const t = String(text ?? "").trim();
        if (t === "")
            return;
        items = items.map(i => i.id === id ? Object.assign({}, i, { text: t }) : i);
        save.restart();
    }

    function remove(id) {
        items = items.filter(i => i.id !== id);
        save.restart();
    }

    // never before the file was read
    Timer {
        id: save
        interval: 300
        onTriggered: if (root.loaded) file.setText(JSON.stringify(root.items, null, 1) + "\n")
    }

    FileView {
        id: file
        path: Quickshell.statePath("todo.json")
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(file.text());
                if (Array.isArray(v))
                    root.items = v.filter(i => i && typeof i.text === "string");
                root.loaded = true;
            } catch (e) {
                console.warn("todo: todo.json doesn't read, left alone:", e);
            }
        }
        onLoadFailed: root.loaded = true
    }
}
