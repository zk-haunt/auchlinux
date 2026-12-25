import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common
import qs.widgets

// Settings → Keys: every shortcut, grouped as on Super+/. Click a bind's keys
// and press new ones; a clash asks (swap, or take and switch the other off).
// Binds can be switched off or reset. List from keybindings-hint.py --keys;
// changes saved by user-config.py to ~/.config/hypr/user/keys.lua (deploys
// never undo them). While pressing, Hyprland is in passthrough so binds don't
// fire; it ends after the press, Esc or 10 s. Super+Esc can't be picked.
SettingsPage {
    id: page

    property bool shown: false
    // { id, first, keys, mods, key, desc, group, edit } (keys "" when off)
    property var binds: []
    // keys other binds hold that can't move from here: { keyname: what }
    property var taken: ({})
    // what's saved: { a bind's first keys: its new keys, or "" }
    property var moves: ({})
    property string query: ""

    // the bind whose new keys are being pressed, and the modifiers held so far
    property string capturing: ""
    property string held: ""
    // a word under one bind: { id, text }
    property var note: null
    // keys that clash: { id, keys, other }; the row asks what to do
    property var clash: null

    readonly property int changed: Object.keys(moves).length
    readonly property var groups: {
        const words = query.toLowerCase().split(/\s+/).filter(w => w);
        const out = [];
        for (const b of binds) {
            const text = (b.desc + " " + b.group + " " + b.mods.join(" ") + " " + b.key + " " + pretty(b.keys)).toLowerCase();
            if (!words.every(w => text.includes(w)))
                continue;
            let g = out.find(g => g.name === b.group);
            if (!g)
                out.push(g = { name: b.group, rows: [] });
            g.rows.push(b);
        }
        return out;
    }

    title: "Keys"
    subtitle: "Every shortcut and its keys. Click the keys to press new ones; it applies at once and stays after updates."

    onShownChanged: {
        if (shown)
            relist();
        else
            stopCapture();
    }
    Component.onDestruction: if (capturing !== "" && !wasPassthrough) passthrough(false)

    // ── Keys in one spelling (keybindings-hint.py's keyname, hyprland.lua's) ──

    function keyname(keys) {
        const parts = String(keys).split("+").map(p => p.trim()).filter(p => p);
        if (!parts.length)
            return "";
        const key = parts.pop().toLowerCase();
        const alias = { CONTROL: "CTRL", WIN: "SUPER", LOGO: "SUPER", MOD4: "SUPER", MOD1: "ALT" };
        const rank = { SUPER: 1, CTRL: 2, ALT: 3, SHIFT: 4 };
        const mods = [];
        for (const p of parts) {
            const m = alias[p.toUpperCase()] ?? p.toUpperCase();
            if (!mods.includes(m))
                mods.push(m);
        }
        mods.sort((a, b) => ((rank[a] ?? 9) - (rank[b] ?? 9)) || (a < b ? -1 : a > b ? 1 : 0));
        return mods.concat([key]).join(" + ");
    }

    // "SUPER + SHIFT + Return" as "Super + Shift + Enter"
    function pretty(keys) {
        if (!keys)
            return "";
        const parts = String(keys).split("+").map(p => p.trim()).filter(p => p);
        const key = parts.pop();
        const mods = { SUPER: "Super", CTRL: "Ctrl", CONTROL: "Ctrl", ALT: "Alt", SHIFT: "Shift" };
        const names = {
            Return: "Enter", Escape: "Esc", BackSpace: "Backspace", space: "Space", left: "←", right: "→", up: "↑", down: "↓",
            comma: ",", period: ".", slash: "/", minus: "-", equal: "=", semicolon: ";", apostrophe: "'", grave: "`",
            backslash: "\\", bracketleft: "[", bracketright: "]", Page_Up: "Page Up", Page_Down: "Page Down",
            XF86AudioRaiseVolume: "Volume up", XF86AudioLowerVolume: "Volume down", XF86AudioMute: "Mute",
            XF86AudioMicMute: "Mic mute", XF86MonBrightnessUp: "Brightness up", XF86MonBrightnessDown: "Brightness down",
            XF86AudioNext: "Next", XF86AudioPrev: "Previous", XF86AudioPlay: "Play", XF86AudioPause: "Pause"
        };
        const k = names[key] ?? (key.length === 1 ? key.toUpperCase() : key);
        return parts.map(m => mods[m.toUpperCase()] ?? m).concat([k]).join(" + ");
    }

    // ── Pressing new keys ──

    function passthrough(on) {
        Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.submap("${on ? "passthrough" : "reset"}")` : `submap ${on ? "passthrough" : "reset"}`);
    }

    // passthrough already on when pressing began stays on after
    property bool wasPassthrough: false

    function startCapture(b) {
        if (!b.edit)
            return;
        clash = null;
        note = null;
        held = "";
        if (capturing === "") {
            wasPassthrough = Bus.submap === "passthrough";
            if (!wasPassthrough)
                passthrough(true);
        }
        capturing = b.id;
        catcher.forceActiveFocus();
        giveUp.restart();
    }

    function stopCapture() {
        if (capturing === "")
            return;
        capturing = "";
        held = "";
        giveUp.stop();
        if (!wasPassthrough)
            passthrough(false);
        page.forceActiveFocus();
    }

    // Qt key to Hyprland's name, by place for symbols (Shift+1 is "1", not "!")
    readonly property var named: {
        const n = {};
        n[Qt.Key_Escape] = "Escape";
        n[Qt.Key_Tab] = "Tab";
        n[Qt.Key_Backtab] = "Tab";
        n[Qt.Key_Backspace] = "BackSpace";
        n[Qt.Key_Return] = "Return";
        n[Qt.Key_Enter] = "KP_Enter";
        n[Qt.Key_Insert] = "Insert";
        n[Qt.Key_Delete] = "Delete";
        n[Qt.Key_Pause] = "Pause";
        n[Qt.Key_Print] = "Print";
        n[Qt.Key_Home] = "Home";
        n[Qt.Key_End] = "End";
        n[Qt.Key_Left] = "left";
        n[Qt.Key_Up] = "up";
        n[Qt.Key_Right] = "right";
        n[Qt.Key_Down] = "down";
        n[Qt.Key_PageUp] = "Page_Up";
        n[Qt.Key_PageDown] = "Page_Down";
        n[Qt.Key_Space] = "space";
        n[Qt.Key_Menu] = "Menu";
        n[Qt.Key_VolumeDown] = "XF86AudioLowerVolume";
        n[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume";
        n[Qt.Key_VolumeMute] = "XF86AudioMute";
        n[Qt.Key_MicMute] = "XF86AudioMicMute";
        n[Qt.Key_MediaPlay] = "XF86AudioPlay";
        n[Qt.Key_MediaTogglePlayPause] = "XF86AudioPlay";
        n[Qt.Key_MediaPause] = "XF86AudioPause";
        n[Qt.Key_MediaStop] = "XF86AudioStop";
        n[Qt.Key_MediaNext] = "XF86AudioNext";
        n[Qt.Key_MediaPrevious] = "XF86AudioPrev";
        n[Qt.Key_MonBrightnessUp] = "XF86MonBrightnessUp";
        n[Qt.Key_MonBrightnessDown] = "XF86MonBrightnessDown";
        n[Qt.Key_Calculator] = "XF86Calculator";
        for (let i = 0; i < 24; i++)
            n[Qt.Key_F1 + i] = "F" + (i + 1);
        return n;
    }
    // xkb keycodes of the number row and the punctuation keys
    readonly property var places: ({
            10: "1", 11: "2", 12: "3", 13: "4", 14: "5", 15: "6", 16: "7", 17: "8", 18: "9", 19: "0",
            20: "minus", 21: "equal", 34: "bracketleft", 35: "bracketright", 47: "semicolon",
            48: "apostrophe", 49: "grave", 51: "backslash", 59: "comma", 60: "period", 61: "slash"
        })
    readonly property var modKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Meta, Qt.Key_Alt, Qt.Key_Super_L, Qt.Key_Super_R,
        Qt.Key_AltGr, Qt.Key_Hyper_L, Qt.Key_Hyper_R, Qt.Key_CapsLock, Qt.Key_NumLock]

    function modsOf(event) {
        const m = [];
        const k = event.key;
        if ((event.modifiers & Qt.MetaModifier) || k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R)
            m.push("SUPER");
        if ((event.modifiers & Qt.ControlModifier) || k === Qt.Key_Control)
            m.push("CTRL");
        if ((event.modifiers & Qt.AltModifier) || k === Qt.Key_Alt)
            m.push("ALT");
        if ((event.modifiers & Qt.ShiftModifier) || k === Qt.Key_Shift)
            m.push("SHIFT");
        return m;
    }

    function pressed(event) {
        event.accepted = true;
        giveUp.restart();
        const mods = modsOf(event);
        if (modKeys.includes(event.key)) {
            held = mods.length ? pretty(mods.join(" + ") + " + …") : "";
            return;
        }
        if (event.key === Qt.Key_Escape && !mods.length) {
            stopCapture();
            return;
        }
        let key = named[event.key];
        if (!key && event.key >= Qt.Key_A && event.key <= Qt.Key_Z)
            key = String.fromCharCode(event.key);
        if (!key)
            key = places[event.nativeScanCode];
        const id = capturing;
        if (!key) {
            note = { id: id, text: "That key can't be used for a shortcut. Pick another." };
            return;
        }
        // a key you type with, alone or with Shift, would stop typing it
        const bare = !mods.some(m => m !== "SHIFT");
        const free = /^(F\d+|XF86\w+|Print|Pause|Menu|Insert)$/.test(key);
        if (bare && !free) {
            note = { id: id, text: "Add Super, Ctrl or Alt: " + pretty(mods.concat([key]).join(" + ")) + " alone would stop that key typing." };
            held = "";
            return;
        }
        stopCapture();
        choose(binds.find(b => b.id === id), mods.concat([key]).join(" + "));
    }

    // New keys for a bind: saved at once, unless another bind has them.
    function choose(b, keys) {
        if (!b)
            return;
        const name = keyname(keys);
        if (b.keys && keyname(b.keys) === name)
            return;
        const other = binds.find(x => x.id !== b.id && x.keys && keyname(x.keys) === name);
        if (other && other.edit) {
            clash = { id: b.id, keys: keys, other: other };
            return;
        }
        const holder = other ? other.desc : taken[name];
        if (holder) {
            note = { id: b.id, text: pretty(keys) + " already runs \"" + holder + "\", which can't move from here. Pick other keys." };
            return;
        }
        save(withMove(Object.assign({}, moves), b, keys));
    }

    // saved moves with one changed (dropped when back on its first keys)
    function withMove(next, b, keys) {
        for (const k of Object.keys(next))
            if (keyname(k) === b.id)
                delete next[k];
        if (keys === "" || keyname(keys) !== b.id)
            next[b.first] = keys;
        return next;
    }

    function swap() {
        const b = binds.find(x => x.id === clash.id);
        let next = withMove(Object.assign({}, moves), b, clash.keys);
        next = withMove(next, clash.other, b.keys);
        clash = null;
        save(next);
    }

    function takeOver() {
        const b = binds.find(x => x.id === clash.id);
        let next = withMove(Object.assign({}, moves), b, clash.keys);
        next = withMove(next, clash.other, "");
        clash = null;
        save(next);
    }

    // reset or re-enable: whoever holds the keys now gives them up first
    function reset(b) {
        clash = null;
        note = null;
        const name = b.id;
        const other = binds.find(x => x.id !== b.id && x.keys && keyname(x.keys) === name);
        if (other) {
            note = { id: b.id, text: pretty(b.first) + " runs \"" + other.desc + "\" now. Give that one other keys first." };
            return;
        }
        save(withMove(Object.assign({}, moves), b, b.first));
    }

    function switchOff(b) {
        clash = null;
        note = null;
        save(withMove(Object.assign({}, moves), b, ""));
    }

    // ── Reading and saving ──

    property bool again: false
    // asked again mid-read: the old read is stale, read again
    property bool relistAfter: false

    function relist() {
        if (list.running)
            relistAfter = true;
        else
            list.running = true;
    }

    function save(next) {
        moves = next;
        if (write.running) {
            again = true;
            return;
        }
        write.command = [Paths.script("shell/user-config.py"), "keys", JSON.stringify(next)];
        write.running = true;
    }

    Timer {
        id: giveUp
        interval: 10000
        onTriggered: page.stopCapture()
    }

    // Super + Esc in passthrough leaves it: stop waiting for keys then too.
    Connections {
        target: Bus
        function onSubmapChanged() {
            if (page.capturing !== "" && Bus.submap === "") {
                page.note = { id: page.capturing, text: "Super + Esc is passthrough's own key (every key to the app in front), so it can't be picked." };
                page.capturing = "";
                page.held = "";
                giveUp.stop();
            }
        }
    }

    Process {
        id: list
        command: ["python3", Paths.script("shell/keybindings-hint.py"), "--keys"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (page.relistAfter)
                    return;
                try {
                    const d = JSON.parse(text);
                    page.binds = d.binds ?? [];
                    page.taken = d.taken ?? {};
                    if (!write.running)
                        page.moves = d.moves ?? {};
                } catch (e) {
                    console.warn("keys: the list didn't read:", e);
                }
            }
        }
        onExited: {
            if (page.relistAfter) {
                page.relistAfter = false;
                running = true;
            }
        }
    }

    Process {
        id: write
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {};
                try {
                    r = JSON.parse(text);
                } catch (e) {}
                if (r.ok === false)
                    page.note = { id: "", text: "Couldn't apply: " + (r.error ?? "") };
            }
        }
        onExited: {
            if (page.again) {
                page.again = false;
                page.save(page.moves);
            } else {
                page.relist();
            }
        }
    }

    // takes every key while new keys are pressed
    Item {
        id: catcher
        width: 0
        height: 0
        Keys.onPressed: event => page.pressed(event)
        Keys.onReleased: event => {
            event.accepted = true;
            if (page.capturing !== "" && page.modKeys.includes(event.key))
                page.held = "";
        }
        Keys.onShortcutOverride: event => event.accepted = true
    }

    // ── The keys you press, on screen (services/KeyCast.qml) ─────────────
    Section {
        title: "Keypress display"
        note: "Wayland keeps each app's keys from the others, so showmethekey's helper reads them (sudo pacman -S showmethekey; it asks for your password the first time, as its own app does). It stops while the screen is locked, and it's off again at the next login."

        SettingRow {
            icon: "\u{F030C}"
            title: "Show the keys you press"
            text: "Low in the middle of the screen, for a recording or showing someone a shortcut. Super+Alt+K turns it on and off."

            Toggle {
                checked: Bus.keyCast
                onToggled: Bus.keyCast = !Bus.keyCast
            }

            below: Chips {
                options: [{ label: "Shortcuts only", value: "shortcuts" }, { label: "Every key", value: "all" }]
                value: Prefs.keyDisplayMode === "all" ? "all" : "shortcuts"
                onPicked: v => Prefs.keyDisplayMode = v
            }
        }
    }

    Section {
        title: "All keys"
        note: "Click a bind's keys, then press the new ones (Esc stops). The round buttons beside them put a bind back on its first keys, or switch it off. The arrows, the workspace numbers and the mouse binds stay as they are."

        SettingRow {
            icon: "\u{F09F9}"
            title: "Changed keys"
            text: page.changed ? page.changed + (page.changed === 1 ? " bind has" : " binds have") + " keys of your own." : "Every bind is on its first keys."

            ActionButton {
                visible: page.changed > 0
                icon: "\u{F099B}"
                text: "Reset every key"
                onClicked: {
                    page.clash = null;
                    page.note = null;
                    page.save({});
                }
            }
        }

        // after end-4's sheet: the modifiers and named keys as symbols
        SettingRow {
            icon: "\u{F030C}"
            title: "Keys as symbols"
            text: "The keybinds sheet (Super+/) shows ⇧ ⌃ ⌥ ⏎ ⌫ ← → instead of the words."

            Toggle {
                checked: Prefs.keySymbols
                onToggled: Prefs.keySymbols = !Prefs.keySymbols
            }
        }

        // after end-4's cheat sheet settings
        SettingRow {
            icon: "\u{F303}"
            title: "The Super key"
            text: "How the keybinds sheet (Super+/) draws Super."

            below: Chips {
                options: [
                    { label: "Arch", value: "arch", icon: "\u{F303}" },
                    { label: "Tux", value: "tux", icon: "\u{F31A}" },
                    { label: "Windows", value: "windows", icon: "\u{F05B3}" },
                    { label: "Command", value: "command", icon: "\u{F0633}" },
                    { label: "Super", value: "word" }
                ]
                value: Prefs.keySuper
                onPicked: v => Prefs.keySuper = v
            }
        }

        SettingRow {
            icon: "\u{F027F}"
            title: "Key size"
            text: "How big the keybinds sheet draws its keys."

            below: Chips {
                options: [{ label: "Small", value: "small" }, { label: "Medium", value: "medium" }, { label: "Large", value: "large" }]
                value: Prefs.keySize
                onPicked: v => Prefs.keySize = v
            }
        }

        SettingRow {
            icon: "\u{F0349}"
            title: "Find a shortcut"

            Rectangle {
                width: 260
                height: 34
                radius: Theme.r(12)
                color: findInput.activeFocus ? Theme.tileFillHigh : Theme.tileFill
                border.width: findInput.activeFocus ? 1 : 0
                border.color: Theme.primary

                TextInput {
                    id: findInput
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text
                    clip: true
                    selectByMouse: true
                    onTextChanged: page.query = text
                    Keys.onEscapePressed: event => {
                        if (text !== "") {
                            text = "";
                            event.accepted = true;
                        } else {
                            event.accepted = false;
                        }
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !findInput.text
                        text: "What it does, or its keys"
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }
        }

        SettingRow {
            visible: page.note !== null && page.note.id === ""
            icon: "\u{F0026}"
            title: "Hyprland said no"
            text: page.note?.text ?? ""
        }
    }

    Label {
        visible: page.binds.length > 0 && page.groups.length === 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: "No shortcut matches"
        color: Theme.textMuted
    }

    Repeater {
        model: page.groups

        delegate: Section {
            id: group

            required property var modelData

            title: modelData.name

            Repeater {
                model: group.modelData.rows

                delegate: SettingRow {
                    id: row

                    required property var modelData
                    readonly property var b: modelData
                    readonly property bool off: b.edit && b.keys === ""
                    readonly property bool moved: b.edit && b.keys !== "" && page.keyname(b.keys) !== b.id
                    readonly property bool asking: page.clash !== null && page.clash.id === b.id
                    readonly property bool told: page.note !== null && page.note.id === b.id

                    title: b.desc
                    text: off ? "Off. Its keys were " + page.pretty(b.first) + "." : moved ? "Was " + page.pretty(b.first) + "." : ""

                    Row {
                        spacing: 6

                        KeyField {
                            bind: row.b
                        }

                        // (both always take their place, so the keys line up)
                        SmallButton {
                            active: row.off || row.moved
                            icon: "\u{F054C}"
                            onClicked: page.reset(row.b)
                        }

                        SmallButton {
                            active: row.b.edit && !row.off
                            icon: "\u{F0E4B}"
                            onClicked: page.switchOff(row.b)
                        }
                    }

                    below: Column {
                        width: parent ? parent.width : 0
                        visible: row.asking || row.told
                        spacing: 10

                        Label {
                            width: parent.width
                            visible: row.told
                            text: page.note?.text ?? ""
                            wrapMode: Text.WordWrap
                            font.pixelSize: Theme.smallSize
                            color: Theme.error
                        }

                        Label {
                            width: parent.width
                            visible: row.asking
                            text: row.asking ? page.pretty(page.clash.keys) + " already runs \"" + page.clash.other.desc + "\"." : ""
                            wrapMode: Text.WordWrap
                            font.pixelSize: Theme.smallSize
                            color: Look.text
                        }

                        Row {
                            visible: row.asking
                            spacing: 8

                            ActionButton {
                                visible: row.b.keys !== ""
                                primary: true
                                text: "Swap them"
                                onClicked: page.swap()
                            }

                            ActionButton {
                                primary: row.b.keys === ""
                                text: "Take them, switch that off"
                                onClicked: page.takeOver()
                            }

                            ActionButton {
                                text: "Cancel"
                                onClicked: page.clash = null
                            }
                        }
                    }
                }
            }
        }
    }

    // A bind's keys as keycaps; click to press new ones. Off, it says so.
    component KeyField: Rectangle {
        id: field

        property var bind
        readonly property bool live: bind !== undefined && page.capturing === bind.id

        width: Math.max(caps.implicitWidth, waiting.implicitWidth) + 20
        height: 34
        radius: Theme.r(10)
        color: live ? Theme.primaryContainer : area.containsMouse && bind.edit ? Theme.tileFillHigh : "transparent"
        border.width: live ? 1 : 0
        border.color: Theme.primary
        opacity: bind.edit ? 1 : 0.7

        Row {
            id: caps

            anchors.centerIn: parent
            visible: !field.live
            spacing: 6

            Keycap {
                visible: field.bind.keys !== "" && field.bind.mods.length > 0
                mods: field.bind.mods
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.bind.keys !== "" && field.bind.mods.length > 0
                text: "+"
                color: Theme.textMuted
            }

            Keycap {
                visible: field.bind.keys !== ""
                text: field.bind.key
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.bind.keys === ""
                text: "Off"
                color: Theme.textMuted
            }
        }

        Label {
            id: waiting

            anchors.centerIn: parent
            visible: field.live
            text: page.held || "Press the keys…"
            color: Theme.primaryContainerContent
        }

        MouseArea {
            id: area
            anchors.fill: parent
            enabled: field.bind.edit
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: field.live ? page.stopCapture() : page.startCapture(field.bind)
        }
    }

    // a keycap, as the keybinds sheet draws them
    component Keycap: Rectangle {
        id: cap

        property var mods: []
        property string text: ""

        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: capRow.implicitWidth + 16
        height: 26
        radius: 7
        color: Theme.tileFill
        border.width: 1
        border.color: Theme.withAlpha(Theme.text, 0.35)

        Row {
            id: capRow

            anchors.centerIn: parent
            spacing: 5

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: cap.mods.includes("Super")
                text: "\u{F303}"
                font.pixelSize: 13
                color: Theme.text
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: cap.mods.length ? cap.mods.filter(m => m !== "Super").join(" ") : cap.text
                font.family: Theme.monoFont
                font.pixelSize: 12
                color: Theme.text
            }
        }
    }

    // a round icon button beside the keys; not active, an empty place
    component SmallButton: Rectangle {
        id: btn

        property string icon
        property bool active: true
        signal clicked

        opacity: active ? 1 : 0

        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 30
        height: 30
        radius: 15
        color: hit.containsMouse ? Theme.tileFillHigh : "transparent"

        Icon {
            anchors.centerIn: parent
            text: btn.icon
            font.pixelSize: 15
            color: Look.muted
        }

        MouseArea {
            id: hit
            anchors.fill: parent
            enabled: btn.active
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
