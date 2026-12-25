import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import Quickshell.Io

// Screens card window, under the bar with the keyboard; a click outside closes.
DropWindow {
    id: root

    open: Bus.card === "screens" && onScreen
    cardView: view

    WlrLayershell.namespace: "auch-screens"

    // released while a change applies, held again after
    HyprlandFocusGrab {
        active: root.open && !view.holding
        windows: [root]
        onCleared: if (Bus.card === "screens" && !view.holding) Bus.card = ""
    }

    ScreensView {
        id: view
        open: root.open
    }

    // Screens card (Super+Ctrl+D, the display key): laptop only, duplicate,
    // extend, external only, plus saved arrangements, one click each. Saved and
    // last-used setups return with their screens (display.sh; Hyprland runs
    // `display.sh auto` on plug changes). Left/Right or 1-4 move, Enter uses,
    // Esc closes; sizes and places are in Settings > Display.
    component ScreensView: Rectangle {
        id: view

        property bool open: false
        property bool bare: false
        // display.sh: {screens, laptop, saved, current}
        property var info: ({ screens: [], laptop: true, saved: [], current: "" })
        property int current: 0
        property string error: ""
        property bool naming: false
        // while a change settles: a reload drops the keyboard hold, not a click outside
        readonly property bool holding: runner.running || settleHold.running

        readonly property int count: info.screens.length
        readonly property bool several: count > 1
        readonly property var ways: [
            { id: "laptop", name: info.laptop ? "Laptop screen only" : "Main screen only" },
            { id: "mirror", name: "Duplicate" },
            { id: "extend", name: "Extend" },
            { id: "external", name: "Other screens only" }
        ]
        // key rows: the four ways, then saved ones
        readonly property int total: ways.length + info.saved.length

        function idAt(i) {
            return i < ways.length ? ways[i].id : info.saved[i - ways.length]?.name ?? "";
        }

        function move(by) {
            if (total)
                current = (current + by + total) % total;
        }

        function use(what) {
            if (runner.running || !what)
                return;
            error = "";
            runner.command = [Paths.script("system/display.sh"), "use", what];
            runner.running = true;
        }

        function save(name) {
            name = name.trim();
            if (runner.running || !name)
                return;
            error = "";
            runner.command = [Paths.script("system/display.sh"), "save", name];
            runner.running = true;
            naming = false;
        }

        function forget(name) {
            if (runner.running)
                return;
            runner.command = [Paths.script("system/display.sh"), "forget", name];
            runner.running = true;
        }

        function refresh() {
            reader.running = true;
        }

        function take(text) {
            try {
                const d = JSON.parse(text);
                if (d && d.screens)
                    info = d;
            } catch (e) {}
        }

        Process {
            id: reader
            command: [Paths.script("system/display.sh"), "arrangements"]
            stdout: StdioCollector {
                onStreamFinished: {
                    view.take(text);
                    // start on the one in use
                    const at = [...view.ways.map(w => w.id), ...view.info.saved.map(s => s.name)].indexOf(view.info.current);
                    view.current = Math.max(0, at);
                }
            }
        }

        Timer {
            id: settleHold
            interval: 2500
        }

        Process {
            id: runner
            onExited: settleHold.restart()
            stdout: StdioCollector {
                onStreamFinished: view.take(text)
            }
            stderr: StdioCollector {
                onStreamFinished: if (text.trim()) view.error = text.trim().split("\n").pop()
            }
        }

        // screens changed while open
        Connections {
            target: Quickshell
            function onScreensChanged() {
                if (view.open)
                    settle.restart();
            }
        }

        Timer {
            id: settle
            interval: 2500
            onTriggered: view.refresh()
        }

        onOpenChanged: {
            if (open) {
                error = "";
                naming = false;
                nameInput.text = "";
                refresh();
                keys.forceActiveFocus();
            }
        }

        width: 640
        height: column.implicitHeight + 32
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

        Item {
            id: keys
            focus: view.open && !view.naming

            Keys.onPressed: event => {
                const k = event.key;
                if (k === Qt.Key_Escape)
                    Bus.card = "";
                else if (k === Qt.Key_Right || k === Qt.Key_Down || k === Qt.Key_Tab || k === Qt.Key_L || k === Qt.Key_J)
                    view.move(1);
                else if (k === Qt.Key_Left || k === Qt.Key_Up || k === Qt.Key_Backtab || k === Qt.Key_H || k === Qt.Key_K)
                    view.move(-1);
                else if (k >= Qt.Key_1 && k <= Qt.Key_4) {
                    view.current = k - Qt.Key_1;
                    view.use(view.idAt(view.current));
                } else if (k === Qt.Key_Return || k === Qt.Key_Enter)
                    view.use(view.idAt(view.current));
                else if (k === Qt.Key_S && view.several) {
                    view.naming = true;
                    nameInput.forceActiveFocus();
                } else
                    return;
                event.accepted = true;
            }
        }

        Column {
            id: column

            x: 16
            y: 16
            width: parent.width - 32
            spacing: 12

            // ── The title, and the screens there ─────────────────────────────
            Item {
                width: parent.width
                height: 40

                Icon {
                    id: titleIcon
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0379}"
                    font.pixelSize: 22
                    color: Theme.primary
                }

                Column {
                    anchors.left: titleIcon.right
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        text: "Screens"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Label {
                        text: view.count === 0 ? "…" : view.count === 1 ? "One plugged in: " + (view.info.screens[0].description || view.info.screens[0].name)
                            : view.info.screens.map(s => s.name + (s.on ? "" : " (off)")).join("  ·  ")
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                        width: column.width - 200
                        elide: Text.ElideRight
                    }
                }

                Label {
                    id: settingsLink
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Sizes and places…"
                    font.pixelSize: Theme.smallSize
                    color: settingsMouse.containsMouse ? Theme.primary : Theme.textMuted
                    font.underline: settingsMouse.containsMouse

                    MouseArea {
                        id: settingsMouse
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Bus.card = "";
                            Quickshell.execDetached([Paths.script("shell/auch-shell.sh"), "settings", "display"]);
                        }
                    }
                }
            }

            // ── The four ways ─────────────────────────────────────────────────
            Row {
                id: waysRow
                spacing: 10

                Repeater {
                    model: view.ways

                    Rectangle {
                        id: way

                        required property var modelData
                        required property int index
                        readonly property bool selected: view.current === index
                        readonly property bool inUse: view.info.current === modelData.id
                        readonly property bool usable: view.several || modelData.id === "laptop" || modelData.id === "extend"

                        width: (column.width - 30) / 4
                        height: 128
                        radius: Theme.box(20)
                        color: selected ? Theme.withAlpha(Theme.primary, 0.16) : wayMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                        border.width: inUse ? 1.5 : 0
                        border.color: Theme.withAlpha(Theme.primary, 0.7)
                        opacity: usable ? 1 : 0.45

                        Behavior on color {
                            ColorAnimation { duration: Theme.fast }
                        }

                        // small drawing: laptop left, other right
                        Item {
                            id: drawing

                            readonly property bool leftOn: way.modelData.id !== "external"
                            readonly property bool rightOn: way.modelData.id !== "laptop"
                            readonly property bool joined: way.modelData.id === "extend"

                            width: 96
                            height: 44
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 22

                            Repeater {
                                model: 2

                                Rectangle {
                                    required property int index
                                    readonly property bool lit: index === 0 ? drawing.leftOn : drawing.rightOn

                                    x: index === 0 ? 0 : drawing.joined ? 48 : 52
                                    width: drawing.joined ? 48 : 44
                                    height: 34
                                    radius: drawing.joined ? 0 : 5
                                    topLeftRadius: drawing.joined && index === 1 ? 0 : 5
                                    bottomLeftRadius: drawing.joined && index === 1 ? 0 : 5
                                    topRightRadius: drawing.joined && index === 0 ? 0 : 5
                                    bottomRightRadius: drawing.joined && index === 0 ? 0 : 5
                                    color: lit ? Theme.withAlpha(Theme.primary, way.selected || way.inUse ? 0.85 : 0.55) : "transparent"
                                    border.width: lit ? 0 : 1.5
                                    border.color: Theme.withAlpha(Theme.textMuted, 0.6)

                                    // its number: 1 laptop, 2 other (Duplicate: 1 on both)
                                    Label {
                                        anchors.centerIn: parent
                                        text: way.modelData.id === "mirror" ? 1 : parent.index + 1
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: parent.lit ? Theme.primaryContent : Theme.textMuted
                                    }
                                }
                            }

                            // the stands
                            Repeater {
                                model: 2

                                Rectangle {
                                    required property int index
                                    x: (index === 0 ? 0 : drawing.joined ? 48 : 52) + (drawing.joined ? 18 : 16)
                                    y: 36
                                    width: 12
                                    height: 4
                                    radius: 2
                                    color: Theme.withAlpha(Theme.textMuted, 0.5)
                                }
                            }
                        }

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 78
                            width: parent.width - 16
                            horizontalAlignment: Text.AlignHCenter
                            text: way.modelData.name
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            font.pixelSize: 13
                            font.weight: way.selected ? Font.DemiBold : Font.Medium
                            color: way.selected || way.inUse ? Theme.primary : Theme.text
                        }

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
                            text: way.inUse ? "in use" : String(way.index + 1)
                            font.pixelSize: 10
                            color: way.inUse ? Theme.primary : Theme.withAlpha(Theme.textMuted, 0.6)
                        }

                        MouseArea {
                            id: wayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: way.usable ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                view.current = way.index;
                                view.naming = false;
                                keys.forceActiveFocus();
                                if (way.usable)
                                    view.use(way.modelData.id);
                            }
                        }
                    }
                }
            }

            Label {
                visible: !view.several && view.count > 0
                width: parent.width
                wrapMode: Text.Wrap
                text: "Plug in another screen (a monitor, a TV, a projector) to show the desktop on both, across both or on it alone."
                font.pixelSize: 12
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            // ── Saved ─────────────────────────────────────────────────────────
            Label {
                visible: view.info.saved.length > 0
                leftPadding: 6
                text: "Saved"
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 0.8
                font.capitalization: Font.AllUppercase
                color: Theme.primary
            }

            Column {
                width: parent.width
                spacing: 4
                visible: view.info.saved.length > 0

                Repeater {
                    model: view.info.saved

                    Rectangle {
                        id: savedRow

                        required property var modelData
                        required property int index
                        readonly property int at: view.ways.length + index
                        readonly property bool selected: view.current === at
                        readonly property bool inUse: view.info.current === modelData.name

                        width: parent.width
                        height: 44
                        radius: Theme.box(16)
                        color: selected ? Theme.withAlpha(Theme.primary, 0.16) : savedMouse.containsMouse ? Theme.tileFill : "transparent"

                        Icon {
                            id: savedIcon
                            x: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: savedRow.modelData.screens > 1 ? "\u{F0379}" : "\u{F0322}"
                            font.pixelSize: 18
                            color: savedRow.selected || savedRow.inUse ? Theme.primary : Theme.textMuted
                        }

                        Label {
                            anchors.left: savedIcon.right
                            anchors.leftMargin: 14
                            anchors.right: savedTag.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: savedRow.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: 14
                            font.weight: savedRow.selected ? Font.DemiBold : Font.Medium
                            color: savedRow.selected ? Theme.primary : Theme.text
                        }

                        Label {
                            id: savedTag
                            anchors.right: forgetButton.left
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: (savedRow.inUse ? "in use  ·  " : "") + savedRow.modelData.screens + (savedRow.modelData.screens === 1 ? " screen" : " screens")
                                + (savedRow.modelData.on < savedRow.modelData.screens ? ", " + (savedRow.modelData.screens - savedRow.modelData.on) + " off" : "")
                                + (savedRow.modelData.here ? "  ·  these screens" : "  ·  not all plugged in")
                            font.pixelSize: Theme.smallSize
                            color: savedRow.inUse ? Theme.primary : Theme.textMuted
                        }

                        MouseArea {
                            id: savedMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                view.current = savedRow.at;
                                view.naming = false;
                                keys.forceActiveFocus();
                                view.use(savedRow.modelData.name);
                            }
                        }

                        Rectangle {
                            id: forgetButton
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28
                            height: 28
                            radius: 14
                            color: forgetMouse.containsMouse ? Theme.tileFillHigh : "transparent"

                            Icon {
                                anchors.centerIn: parent
                                text: "\u{F0156}"
                                font.pixelSize: 15
                                color: forgetMouse.containsMouse ? Theme.text : Theme.textMuted
                            }

                            MouseArea {
                                id: forgetMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.forget(savedRow.modelData.name)
                            }
                        }
                    }
                }
            }

            // ── Save these ────────────────────────────────────────────────────
            Rectangle {
                width: parent.width
                height: 44
                radius: Theme.box(height / 2)
                color: Theme.tileFill
                border.color: nameInput.activeFocus ? Theme.withAlpha(Theme.primary, 0.55) : "transparent"
                border.width: 1.5

                Icon {
                    id: saveIcon
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0193}"
                    font.pixelSize: 17
                    color: Theme.primary
                }

                TextInput {
                    id: nameInput

                    anchors.left: saveIcon.right
                    anchors.leftMargin: 12
                    anchors.right: saveButton.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 14
                    clip: true
                    maximumLength: 32

                    onActiveFocusChanged: if (activeFocus) view.naming = true
                    onAccepted: view.save(text)
                    Keys.onEscapePressed: {
                        text = "";
                        view.naming = false;
                        keys.forceActiveFocus();
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: nameInput.text === ""
                        text: "Save the screens as they are now as… (Desk, Projector)"
                        font.pixelSize: 14
                        font.weight: Font.Normal
                        color: Theme.withAlpha(Theme.textMuted, 0.6)
                    }
                }

                Rectangle {
                    id: saveButton
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: saveLabel.implicitWidth + 28
                    height: 32
                    radius: Theme.box(16)
                    visible: nameInput.text.trim() !== ""
                    color: Theme.primary

                    Label {
                        id: saveLabel
                        anchors.centerIn: parent
                        text: "Save"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.primaryContent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.save(nameInput.text)
                    }
                }
            }

            Label {
                width: parent.width
                leftPadding: 6
                wrapMode: Text.Wrap
                text: view.error !== "" ? view.error
                    : "Whatever you use with a set of screens comes back when they're plugged in again; a saved arrangement keeps each screen's size, place and scale too.  ← → or 1-4 moves, ↵ uses it, S saves."
                font.pixelSize: 11
                font.weight: Font.Normal
                color: view.error !== "" ? Theme.error : Theme.textMuted
            }
        }
    }
}
