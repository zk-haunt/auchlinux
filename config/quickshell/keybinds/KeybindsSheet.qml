import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.widgets

// Keybinds sheet (Super+/; after end-4): every bind in programnkeys.lua as
// keycaps, grouped in columns. Type to search, Up/Down or Tab picks, Enter or
// a click runs it; Esc clears, then closes. List and running come from
// keybindings-hint.py (--json, --run N), so only real binds run.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "keybinds" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/shell/keybindings-hint.py"

    // every bind, as the script lists them: { keys, mods, key, desc, group, run }
    property var binds: []
    // the ones the search keeps, each with its place in `binds` (n)
    readonly property var shown: {
        const words = search.text.toLowerCase().split(/\s+/).filter(w => w);
        return binds.map((b, n) => Object.assign({ n: n }, b)).filter(b => {
            const text = (b.desc + " " + b.mods.join(" ") + " " + b.key + " " + b.group).toLowerCase();
            return words.every(w => text.includes(w));
        });
    }
    // the shown binds by group, in the script's group order
    readonly property var groups: {
        const out = [];
        for (const b of shown) {
            let g = out.find(g => g.name === b.group);
            if (!g)
                out.push(g = { name: b.group, rows: [] });
            g.rows.push(b);
        }
        return out;
    }
    // the groups dealt into columns, each to the shortest so far
    readonly property int columnCount: Math.max(1, Math.min(4, Math.floor((sheet.width - 56) / 420)))
    readonly property var columns: {
        const cols = Array.from({ length: columnCount }, () => ({ groups: [], size: 0 }));
        for (const g of groups) {
            const c = cols.reduce((a, b) => b.size < a.size ? b : a);
            c.groups.push(g);
            c.size += g.rows.length + 2;
        }
        return cols.map(c => c.groups);
    }
    // the binds you can run, in reading order (down each column), for the
    // arrow keys; `picked` is one of their n
    readonly property var runnable: columns.reduce((all, col) => all.concat(...col.map(g => g.rows)), []).filter(b => b.run).map(b => b.n)
    property int picked: -1

    function move(step) {
        if (!runnable.length)
            return;
        const i = runnable.indexOf(picked);
        picked = runnable[i < 0 ? (step > 0 ? 0 : runnable.length - 1) : (i + step + runnable.length) % runnable.length];
    }

    // Closed first, so a screenshot bind doesn't catch the sheet.
    function runBind(n) {
        if (!(binds[n]?.run))
            return;
        Bus.card = "";
        runLater.n = n;
        runLater.restart();
    }

    screen: modelData
    visible: open || shade.opacity > 0.01
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-keybinds"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: {
        if (open) {
            search.text = "";
            picked = -1;
            list.running = true;
            search.forceActiveFocus();
        }
    }

    Process {
        id: list
        command: ["python3", root.script, "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.binds = JSON.parse(text);
                } catch (e) {
                    console.warn("keybinds: the list didn't read:", e);
                }
            }
        }
    }

    Timer {
        id: runLater

        property int n: -1

        interval: Theme.normal + 60
        onTriggered: Quickshell.execDetached(["python3", root.script, "--run", String(n)])
    }

    // a lightly blurred still of the screen (Hyprland's layer blur is too strong)
    ScreencopyView {
        id: behind
        anchors.fill: parent
        captureSource: root.visible ? root.modelData : null
        live: false
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: behind
        visible: behind.hasContent
        opacity: shade.opacity
        blurEnabled: true
        blurMax: 32
        blur: 0.35
    }

    Rectangle {
        id: shade

        anchors.fill: parent
        color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.3)
        opacity: root.open ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: Bus.card = ""
        }

        Rectangle {
            id: sheet

            anchors.centerIn: parent
            width: Math.min(parent.width - 120, 1760)
            height: Math.min(parent.height - 120, header.height + body.contentHeight + 64)
            radius: 28
            color: Theme.cardFill
            border.color: Theme.islandBorder
            border.width: 1
            scale: root.open ? 1 : 0.97

            Behavior on scale {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            // clicks on the sheet stay on it
            MouseArea {
                anchors.fill: parent
            }

            // ── Title and search ──────────────────────────────────────────
            Item {
                id: header

                x: 28
                y: 24
                width: parent.width - 56
                height: 48

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Keybinds"
                    font.pixelSize: 26
                    font.weight: Font.Normal
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(420, parent.width / 2)
                    height: 44
                    radius: height / 2
                    color: Theme.tileFill
                    border.width: 1
                    border.color: search.activeFocus ? Theme.primary : "transparent"

                    Icon {
                        id: glyph
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0349}"
                        font.pixelSize: 17
                        color: Theme.textMuted
                    }

                    TextInput {
                        id: search

                        anchors.left: glyph.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.text
                        selectionColor: Theme.withAlpha(Theme.primary, 0.4)
                        selectedTextColor: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 14
                        clip: true

                        // the first match, once the list has caught up
                        onTextChanged: Qt.callLater(() => root.picked = text !== "" && root.runnable.length ? root.runnable[0] : -1)
                        Keys.onDownPressed: root.move(1)
                        Keys.onUpPressed: root.move(-1)
                        Keys.onTabPressed: root.move(1)
                        Keys.onBacktabPressed: root.move(-1)
                        Keys.onReturnPressed: root.runBind(root.picked)
                        Keys.onEnterPressed: root.runBind(root.picked)
                        Keys.onEscapePressed: {
                            if (text !== "")
                                text = "";
                            else
                                Bus.card = "";
                        }
                    }

                    Label {
                        anchors.left: search.left
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        text: "Search: a name, a key, a group"
                        color: Theme.textMuted
                    }
                }
            }

            // ── The groups, in columns ────────────────────────────────────
            Flickable {
                id: body

                anchors.top: header.bottom
                anchors.topMargin: 20
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20
                x: 28
                width: parent.width - 56
                contentHeight: Math.max(columnsRow.implicitHeight, empty.visible ? 120 : 0)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: columnsRow

                    width: parent.width
                    spacing: 28

                    Repeater {
                        model: root.columns

                        Column {
                            id: column

                            required property var modelData

                            width: (columnsRow.width - columnsRow.spacing * (root.columnCount - 1)) / root.columnCount
                            spacing: 18

                            Repeater {
                                model: column.modelData

                                Column {
                                    id: group

                                    required property var modelData
                                    // the widest keys in the group, so the names line up
                                    property real keysWidth: 0

                                    width: column.width
                                    spacing: 4

                                    Label {
                                        text: group.modelData.name
                                        font.pixelSize: 22
                                        font.weight: Font.Normal
                                        bottomPadding: 4
                                    }

                                    Repeater {
                                        model: group.modelData.rows

                                        Item {
                                            id: bind

                                            required property var modelData
                                            readonly property bool picked: root.picked === modelData.n

                                            width: group.width
                                            // room for the keys at their size (Settings → Keys → Key size)
                                            height: Prefs.keySize === "large" ? 40 : Prefs.keySize === "small" ? 30 : 34
                                            onPickedChanged: if (picked) {
                                                const y = bind.mapToItem(columnsRow, 0, 0).y;
                                                if (y < body.contentY)
                                                    body.contentY = y;
                                                else if (y + height > body.contentY + body.height)
                                                    body.contentY = y + height - body.height;
                                            }

                                            Rectangle {
                                                anchors.fill: parent
                                                anchors.leftMargin: -8
                                                radius: 10
                                                color: bind.picked ? Theme.secondaryContainer : "transparent"
                                            }

                                            Row {
                                                id: caps

                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 6
                                                onImplicitWidthChanged: group.keysWidth = Math.max(group.keysWidth, implicitWidth)

                                                Keycap {
                                                    visible: bind.modelData.mods.length > 0
                                                    mods: bind.modelData.mods
                                                }

                                                Label {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: bind.modelData.mods.length > 0
                                                    text: "+"
                                                    color: Theme.textMuted
                                                }

                                                Keycap {
                                                    text: bind.modelData.key
                                                }
                                            }

                                            Label {
                                                x: Math.min(group.keysWidth + 18, parent.width * 0.55)
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - x - 4
                                                text: bind.modelData.desc
                                                elide: Text.ElideRight
                                                color: bind.picked ? Theme.secondaryContainerContent : bind.modelData.run ? Theme.text : Theme.textMuted
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: bind.modelData.run ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onEntered: if (bind.modelData.run) root.picked = bind.modelData.n
                                                onClicked: root.runBind(bind.modelData.n)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Label {
                    id: empty
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 40
                    visible: root.binds.length > 0 && root.shown.length === 0
                    text: "No bind matches"
                    color: Theme.textMuted
                }

                SmoothWheel {
                    flickable: body
                }
            }
        }
    }

    // A keycap: a key, or the modifiers together; Super and size per
    // Settings → Keys (Prefs.keySuper, keySize).
    component Keycap: Rectangle {
        id: cap

        property var mods: []
        property string text: ""
        // small, medium, large
        readonly property real zoom: Prefs.keySize === "small" ? 0.85 : Prefs.keySize === "large" ? 1.25 : 1
        // the Super key: a logo (a glyph) or the word
        readonly property string superGlyph: ({ arch: "\u{F303}", tux: "\u{F31A}", windows: "\u{F05B3}", command: "\u{F0633}" })[Prefs.keySuper] ?? ""
        // Settings → Interface → Keys as symbols (after end-4's sheet): ⇧ ⌃ ⌥ ⏎ ←
        readonly property var symbols: ({ Shift: "⇧", Ctrl: "⌃", Control: "⌃", Alt: "⌥", Return: "⏎", Enter: "⏎", Space: "␣", Tab: "⇥", Backspace: "⌫", Escape: "⎋", Esc: "⎋", Delete: "⌦", Left: "←", Right: "→", Up: "↑", Down: "↓", Print: "⎙", Home: "⇱", End: "⇲", PageUp: "⇞", PageDown: "⇟" })
        function shown(k) {
            return Prefs.keySymbols ? (symbols[k] ?? k) : k;
        }

        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: capRow.implicitWidth + Math.round(16 * zoom)
        height: Math.round(26 * zoom)
        radius: Math.round(7 * zoom)
        color: Theme.tileFill
        border.width: 1
        border.color: Theme.withAlpha(Theme.text, 0.35)

        Row {
            id: capRow

            anchors.centerIn: parent
            spacing: 5

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: cap.mods.includes("Super") && cap.superGlyph !== ""
                text: cap.superGlyph
                font.pixelSize: Math.round(13 * cap.zoom)
                color: Theme.text
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                // Super as a word when no logo is picked
                text: cap.mods.length ? cap.mods.filter(m => m !== "Super" || cap.superGlyph === "").map(m => cap.shown(m)).join(" ") : cap.shown(cap.text)
                font.family: Theme.monoFont
                font.pixelSize: Math.round(12 * cap.zoom)
                color: Theme.text
            }
        }
    }
}
