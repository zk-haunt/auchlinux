import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import Quickshell.Io
import qs.services

// Colour scheme picker window (ThemeView), under the bar, with the keyboard.
// A click outside closes and keeps what shows.
DropWindow {
    id: root

    open: Bus.card === "themes" && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-themes"

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "themes") Bus.card = ""
    }

    ThemeView {
        id: view
        open: root.open
    }

    // Colour scheme picker (Super+Ctrl+T; after serpantinum): the 57 presets
    // (make-colour-presets.py), your own and the wallpaper's, five colours each.
    // Moving recolours the desktop after a pause (wall-menu.sh preset); Enter
    // keeps, Esc restores. Click picks, double click keeps. Type to search.
    component ThemeView: Rectangle {
        id: view

        property bool open: false
        property bool bare: false
        // in use when opened ("" = wallpaper), and showing now
        property string original: ""
        property string showing: ""
        property bool kept: false
        property var index: []
        property var mine: []
        property int current: 0
        readonly property int rowHeight: 44
        readonly property int visibleRows: 9
        readonly property string mode: Theme.dark ? "dark" : "light"

        // headings and schemes after the search
        readonly property var rows: {
            const q = search.text.trim().toLowerCase();
            const fits = s => !q || s.label.toLowerCase().includes(q) || s.name.includes(q) || (s.family === "gem" && "gemstone".includes(q));
            const groups = [
                ["", [{ name: "", label: "The wallpaper's colours", family: "wallpaper", dots: null }]],
                ["Yours", mine],
                ["Editor schemes", index.filter(s => s.family !== "gem")],
                ["Gemstones", index.filter(s => s.family === "gem")]
            ];
            const out = [];
            for (const [title, list] of groups) {
                const hits = list.filter(fits);
                if (!hits.length)
                    continue;
                if (title)
                    out.push({ heading: title });
                for (const s of hits)
                    out.push(s);
            }
            return out;
        }

        function pickable(i) {
            return i >= 0 && i < rows.length && rows[i].heading === undefined;
        }

        function move(by) {
            let i = current;
            do
                i += by;
            while (i >= 0 && i < rows.length && !pickable(i));
            if (pickable(i)) {
                current = i;
                list.positionViewAtIndex(i, ListView.Contain);
                preview.restart();
            }
        }

        // recolour to the one under the cursor (newest request wins)
        property string wanted: ""
        function show(name) {
            wanted = name;
            if (!applier.running)
                applyWanted();
        }
        function applyWanted() {
            if (wanted === showing)
                return;
            showing = wanted;
            applier.command = [Paths.script("wallpaper/wall-menu.sh"), "preset", wanted || "off"];
            applier.running = true;
        }

        function keep() {
            preview.stop();
            if (pickable(current))
                show(rows[current].name);
            kept = true;
            Bus.card = "";
        }

        function cancel() {
            preview.stop();
            show(original);
            kept = true;
            Bus.card = "";
        }

        Timer {
            id: preview
            interval: 450
            onTriggered: if (view.pickable(view.current)) view.show(view.rows[view.current].name)
        }

        Process {
            id: applier
            onExited: if (view.wanted !== view.showing) view.applyWanted()
        }

        // the list, and what's in use now
        FileView {
            path: (Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config") + "/matugen/presets/index.json"
            printErrors: false
            onLoaded: {
                try {
                    view.index = JSON.parse(text());
                } catch (e) {
                    view.index = [];
                }
            }
        }

        Process {
            id: reader
            command: ["sh", "-c", 'w="$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh"; echo "now=$("$w" preset)"; d="${XDG_DATA_HOME:-$HOME/.local/share}/auch/colour-presets"; for f in "$d"/*.json; do [ -f "$f" ] || continue; n=$(basename "$f" .json); jq -c --arg n "$n" \'{name: $n, label: $n, family: "mine", dots: {dark: [.colors.background.dark.color, .colors.primary.dark.color, .colors.secondary.dark.color, .colors.tertiary.dark.color, .colors.on_background.dark.color], light: [.colors.background.light.color, .colors.primary.light.color, .colors.secondary.light.color, .colors.tertiary.light.color, .colors.on_background.light.color]}}\' "$f" 2>/dev/null; done']
            stdout: StdioCollector {
                onStreamFinished: {
                    const lines = text.split("\n").filter(l => l.trim());
                    const mine = [];
                    for (const l of lines) {
                        if (l.startsWith("now=")) {
                            view.original = l.slice(4).trim();
                            view.showing = view.original;
                            view.wanted = view.original;
                        } else {
                            try {
                                mine.push(JSON.parse(l));
                            } catch (e) {}
                        }
                    }
                    view.mine = mine;
                    // start on the one in use
                    const at = view.rows.findIndex(r => r.heading === undefined && r.name === view.original);
                    view.current = Math.max(0, at);
                    list.positionViewAtIndex(view.current, ListView.Center);
                }
            }
        }

        onOpenChanged: {
            if (open) {
                kept = false;
                search.text = "";
                reader.running = true;
                search.forceActiveFocus();
            } else if (!kept) {
                // closed by a click outside: keep the pick (apply if pending)
                const waiting = preview.running;
                preview.stop();
                if (waiting && pickable(current))
                    show(rows[current].name);
            }
        }

        width: 600
        height: column.implicitHeight + 28
        radius: Theme.box(30)
        color: bare ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: bare ? 0 : 1
        opacity: view.open || view.bare ? 1 : 0
        transform: Translate {
            y: view.open || view.bare ? 0 : -12
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        }

        Column {
            id: column

            x: 14
            y: 14
            width: parent.width - 28
            spacing: 10

            // ── Search ────────────────────────────────────────────────────
            Search.Box {
                width: parent.width
                height: 48
                radius: Theme.box(height / 2)
                focused: search.activeFocus

                Icon {
                    id: glass
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F03D8}"
                    font.pixelSize: 19
                    color: Theme.primary
                }

                TextInput {
                    id: search

                    anchors.left: glass.right
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    clip: true
                    focus: view.open

                    onTextChanged: {
                        const first = view.rows.findIndex((r, i) => view.pickable(i));
                        view.current = Math.max(0, first);
                        list.positionViewAtBeginning();
                    }

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        if (event.key === Qt.Key_Escape)
                            view.cancel();
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            view.keep();
                        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_J))
                            view.move(1);
                        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_K))
                            view.move(-1);
                        else if (event.key === Qt.Key_PageDown)
                            view.move(8);
                        else if (event.key === Qt.Key_PageUp)
                            view.move(-8);
                        else
                            return;
                        event.accepted = true;
                    }

                    Search.Hint {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        pixelSize: 15
                        parts: ["Colour schemes", "·", { key: "↑ ↓" }, "tries each", { key: "↵" }, "keeps it", { key: "esc" }, "goes back"]
                    }
                }
            }

            ListView {
                id: list

                width: parent.width
                height: view.visibleRows * view.rowHeight
                clip: true
                model: view.rows
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool heading: modelData.heading !== undefined
                    readonly property bool selected: index === view.current
                    readonly property bool inUse: !heading && modelData.name === view.showing
                    readonly property var dots: heading || !modelData.dots ? [] : (modelData.dots[view.mode] ?? modelData.dots.dark)

                    width: ListView.view.width
                    height: heading ? 30 : view.rowHeight

                    Label {
                        visible: row.heading
                        x: 12
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: row.heading ? row.modelData.heading : ""
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 0.8
                        font.capitalization: Font.AllUppercase
                        color: Theme.primary
                    }

                    Rectangle {
                        visible: !row.heading
                        anchors.fill: parent
                        anchors.topMargin: 2
                        anchors.bottomMargin: 2
                        radius: Theme.box(16)
                        color: row.selected ? Theme.withAlpha(Theme.primary, 0.16) : rowMouse.containsMouse ? Theme.tileFill : "transparent"

                        // background, three accents, text
                        Row {
                            id: dotRow

                            x: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: -5

                            Repeater {
                                model: row.dots.length ? row.dots : []

                                Rectangle {
                                    required property string modelData
                                    width: 20
                                    height: 20
                                    radius: 10
                                    color: modelData
                                    border.width: 1.5
                                    border.color: Theme.withAlpha(Theme.text, 0.25)
                                }
                            }

                            // the wallpaper's colours
                            Rectangle {
                                visible: !row.dots.length
                                width: 20 * 5 - 5 * 4
                                height: 20
                                radius: 10
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: Theme.primary }
                                    GradientStop { position: 0.5; color: Theme.secondary }
                                    GradientStop { position: 1; color: Theme.tertiary }
                                }
                            }
                        }

                        Label {
                            anchors.left: dotRow.right
                            anchors.leftMargin: 16
                            anchors.right: tag.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.heading ? "" : row.modelData.label
                            elide: Text.ElideRight
                            font.pixelSize: 14
                            font.weight: row.selected ? Font.DemiBold : Font.Medium
                            color: row.selected ? Theme.primary : Theme.text
                        }

                        Label {
                            id: tag
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.inUse ? (row.modelData.name === view.original ? "in use" : "showing") : row.heading || row.modelData.family === "wallpaper" || row.modelData.light !== false ? "" : "dark only"
                            font.pixelSize: Theme.smallSize
                            color: row.inUse ? Theme.primary : Theme.textMuted
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                view.current = row.index;
                                view.show(row.modelData.name);
                                search.forceActiveFocus();
                            }
                            onDoubleClicked: {
                                view.current = row.index;
                                view.keep();
                            }
                        }
                    }
                }

                SmoothWheel {
                    flickable: list
                }
            }

            Label {
                width: parent.width
                wrapMode: Text.Wrap
                text: "The shell, Hyprland, kitty, GTK, Qt, Zen and Neovim all take it; light or dark follows the mode. \"Dark only\": its light side is made from its accent."
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }
}
