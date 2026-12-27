pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The keypress display: every key you press, on screen (KeyCastView.qml).
// Allowed by Settings → Services → Keypress display; then Super+Alt+K turns
// it on and off (this session only). Wayland hides other apps' keys, so
// showmethekey's helper reads them (polkit asks for the password) and prints
// JSON lines. Stopped while locked.
Singleton {
    id: root

    readonly property bool wanted: Prefs.keyDisplay && Bus.keyCast && !Bus.locked
    property bool missing: false
    // what shows: [{ id, mods, key, count }], newest last
    property var shown: []
    // the modifiers held now
    property var held: []
    property int next: 0

    readonly property var modNames: ({ KEY_LEFTMETA: "Super", KEY_RIGHTMETA: "Super", KEY_LEFTCTRL: "Ctrl", KEY_RIGHTCTRL: "Ctrl", KEY_LEFTALT: "Alt", KEY_RIGHTALT: "AltGr", KEY_LEFTSHIFT: "Shift", KEY_RIGHTSHIFT: "Shift" })
    readonly property var names: ({ KEY_ESC: "Esc", KEY_ENTER: "Enter", KEY_KPENTER: "Enter", KEY_SPACE: "Space", KEY_TAB: "Tab", KEY_BACKSPACE: "Backspace", KEY_DELETE: "Delete", KEY_UP: "Up", KEY_DOWN: "Down", KEY_LEFT: "Left", KEY_RIGHT: "Right", KEY_HOME: "Home", KEY_END: "End", KEY_PAGEUP: "PageUp", KEY_PAGEDOWN: "PageDown", KEY_SYSRQ: "Print", KEY_CAPSLOCK: "Caps", KEY_MINUS: "-", KEY_EQUAL: "=", KEY_LEFTBRACE: "[", KEY_RIGHTBRACE: "]", KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'", KEY_GRAVE: "`", KEY_BACKSLASH: "\\", KEY_COMMA: ",", KEY_DOT: ".", KEY_SLASH: "/", KEY_VOLUMEUP: "Vol+", KEY_VOLUMEDOWN: "Vol-", KEY_MUTE: "Mute", KEY_BRIGHTNESSUP: "Bright+", KEY_BRIGHTNESSDOWN: "Bright-" })

    function nameOf(k) {
        if (names[k])
            return names[k];
        const m = /^KEY_(.+)$/.exec(k);
        if (!m)
            return "";
        return m[1].length === 1 ? m[1] : m[1].charAt(0) + m[1].slice(1).toLowerCase();
    }

    function press(k) {
        if (modNames[k]) {
            if (!held.includes(modNames[k]))
                held = held.concat([modNames[k]]);
            return;
        }
        const key = nameOf(k);
        if (!key)
            return;
        const mods = held.slice();
        const last = shown[shown.length - 1];
        // the same again: a count (Ctrl+Z ×3)
        if (last && last.key === key && JSON.stringify(last.mods) === JSON.stringify(mods) && Date.now() - last.at < 1500) {
            const s = shown.slice();
            s[s.length - 1] = Object.assign({}, last, { count: last.count + 1, at: Date.now() });
            shown = s;
        } else {
            shown = shown.concat([{ id: next++, mods: mods, key: key, count: 1, at: Date.now() }]).slice(-5);
        }
        fade.restart();
    }

    function release(k) {
        if (modNames[k])
            held = held.filter(m => m !== modNames[k]);
    }

    function stop() {
        if (proc.running)
            proc.write("stop\n");
        held = [];
        shown = [];
    }

    onWantedChanged: {
        if (wanted) {
            missing = false;
            check.running = true;
        } else {
            stop();
        }
    }
    Component.onCompleted: if (wanted) check.running = true

    // switched off in Settings: the display goes too, and stays off
    Connections {
        target: Prefs
        function onKeyDisplayChanged() {
            if (!Prefs.keyDisplay)
                Bus.keyCast = false;
        }
    }

    // is the helper installed?
    Process {
        id: check
        command: ["sh", "-c", "command -v showmethekey-cli"]
        onExited: code => {
            root.missing = code !== 0;
            if (root.missing && root.wanted) {
                Bus.keyCast = false;
                Quickshell.execDetached(["notify-send", "-a", "Keys", "-i", "input-keyboard", "The keypress display needs showmethekey", "Install it once: sudo pacman -S showmethekey"]);
            } else if (root.wanted) {
                proc.running = true;
            }
        }
    }

    Process {
        id: proc
        command: ["pkexec", "showmethekey-cli"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let e;
                try {
                    e = JSON.parse(line);
                } catch (x) {
                    return;
                }
                if (e.event_name !== "KEYBOARD_KEY")
                    return;
                if (e.state_name === "PRESSED")
                    root.press(e.key_name);
                else if (e.state_name === "RELEASED")
                    root.release(e.key_name);
            }
        }
        // stopped (or polkit refused): marked off, so the next Super+Alt+K starts it
        onExited: {
            root.held = [];
            if (root.wanted)
                Bus.keyCast = false;
        }
    }

    // keys fade a while after the last
    Timer {
        id: fade
        interval: 2500
        onTriggered: root.shown = []
    }
}
