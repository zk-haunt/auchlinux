import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.widgets

// Screen-share picker (after vitrum-shell's idea, our own code): when an app
// asks to share, the portal runs screen-share.sh, which passes the screens and
// windows here (Bus.shareRequest) and waits. Offers the last choice, each
// screen and window live, "A part of a screen" (slurp) and "remember" (the
// portal's restore token). Esc or a click outside shares nothing.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool open: Bus.card === "share" && here
    property var request: null
    property bool remember: false
    property var last: null
    property bool answered: false

    readonly property var outputs: request?.outputs ?? []
    readonly property var windows: (request?.windows ?? []).map(w => {
        const t = Hyprland.toplevels.values.find(t => w.address && norm(t.address) === w.address);
        return Object.assign({}, w, { toplevel: t ?? null, name: AppInfo.name(w["class"]) || w["class"], icon: AppInfo.icon(w["class"]) });
    })
    // the last choice, if it can be had now: { label, line }
    readonly property var again: {
        const l = last;
        if (!l || !request)
            return null;
        const f = flags();
        if (l.kind === "screen" && outputs.some(o => o.name === l.output))
            return { label: "The screen " + l.output, line: "[SELECTION]" + f + "/screen:" + l.output };
        if (l.kind === "window") {
            const same = windows.filter(w => w["class"] === l.cls);
            const w = same.find(w => w.title === l.title) ?? same[0];
            if (w)
                return { label: (w.name || w["class"]) + ": " + w.title, line: "[SELECTION]" + f + "/window:" + w.handle };
        }
        if (l.kind === "region" && outputs.some(o => o.name === l.output))
            return { label: "The same part of " + l.output, line: "[SELECTION]" + f + "/region:" + l.output + "@" + l.region };
        return null;
    }

    function norm(a) {
        return String(a ?? "").replace(/^0x/, "").toLowerCase();
    }
    function flags() {
        return remember ? "r" : "";
    }

    // the answer for screen-share.sh, and what to offer again next time
    function answer(line, kept) {
        if (answered || !request)
            return;
        answered = true;
        answerFile.path = request.answer;
        answerFile.setText(line + "\n");
        if (kept)
            lastFile.setText(JSON.stringify(kept));
        Bus.card = "";
    }
    function pickScreen(o) {
        answer("[SELECTION]" + flags() + "/screen:" + o.name, { kind: "screen", output: o.name });
    }
    function pickWindow(w) {
        answer("[SELECTION]" + flags() + "/window:" + w.handle, { kind: "window", cls: w["class"], title: w.title });
    }
    function pickRegion() {
        answer("REGION " + flags(), null);
    }
    function cancel() {
        answer("CANCEL", null);
    }

    onOpenChanged: {
        if (open) {
            answered = false;
            requestFile.path = "";
            requestFile.path = Bus.shareRequest;
            lastFile.reload();
        } else if (!answered && request) {
            // closed some other way (another card): nothing shared
            cancel();
        }
    }

    FileView {
        id: requestFile
        printErrors: false
        onLoaded: {
            try {
                root.request = JSON.parse(text());
                root.remember = !!root.request.allowToken;
            } catch (e) {
                root.request = null;
            }
        }
    }
    FileView {
        id: answerFile
        printErrors: false
    }
    // the last thing shared (never a picture): ~/.local/state/auch/share-last.json
    FileView {
        id: lastFile
        path: (Quickshell.env("XDG_STATE_HOME") || Paths.home + "/.local/state") + "/auch/share-last.json"
        printErrors: false
        onLoaded: {
            try {
                root.last = JSON.parse(text());
            } catch (e) {
                root.last = null;
            }
        }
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
    WlrLayershell.namespace: "auch-share"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        id: shade

        anchors.fill: parent
        color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.55)
        opacity: root.open ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.cancel()
        }
    }

    // a tile: a live picture, an icon, a name, a line under it
    component Tile: Rectangle {
        id: tile

        default property alias picture: shotBox.data
        property string icon: ""
        property string title: ""
        property string text: ""
        signal picked

        width: 232
        height: 178
        radius: 16
        color: tileArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill
        border.width: tileArea.containsMouse ? 2 : 0
        border.color: Theme.primary

        Rectangle {
            id: shotBox
            x: 10
            y: 10
            width: parent.width - 20
            height: 118
            radius: 10
            color: Theme.surfaceContainerLowest
            clip: true
        }

        Row {
            x: 12
            anchors.top: shotBox.bottom
            anchors.topMargin: 8
            width: parent.width - 24
            spacing: 8

            IconImage {
                anchors.verticalCenter: parent.verticalCenter
                visible: tile.icon !== ""
                implicitSize: 18
                source: tile.icon
                asynchronous: true
            }
            Column {
                width: parent.width - (tile.icon !== "" ? 26 : 0)
                Label {
                    width: parent.width
                    text: tile.title
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Label {
                    width: parent.width
                    text: tile.text
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    color: Theme.textMuted
                }
            }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.picked()
        }
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: Math.min(parent.width - 80, 1040)
        height: Math.min(parent.height - 80, body.implicitHeight + 48)
        radius: 26
        color: Theme.popupFill
        border.width: 1
        border.color: Theme.islandBorder
        opacity: shade.opacity
        scale: root.open ? 1 : 0.97
        Behavior on scale {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: 24
            contentHeight: body.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: body

                width: parent.width
                spacing: 14

                // the head: what this is, remember, cancel
                Item {
                    width: parent.width
                    height: 40

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u{F1483}"
                            font.pixelSize: 22
                            color: Theme.primary
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Share your screen"
                            font.pixelSize: 20
                            font.weight: Font.Bold
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: rememberRow.implicitWidth + 24
                            height: 34
                            radius: 17
                            color: root.remember ? Theme.secondaryContainer : rememberArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                            Row {
                                id: rememberRow
                                anchors.centerIn: parent
                                spacing: 6
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.remember ? "\u{F0132}" : "\u{F0131}"
                                    font.pixelSize: 16
                                    color: root.remember ? Theme.secondaryContainerContent : Theme.text
                                }
                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Let the app share it again without asking"
                                    font.pixelSize: 12
                                    color: root.remember ? Theme.secondaryContainerContent : Theme.text
                                }
                            }
                            MouseArea {
                                id: rememberArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.remember = !root.remember
                            }
                        }

                        BarButton {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "\u{F0156}"
                            tooltip: "Don't share (Esc)"
                            onClicked: root.cancel()
                        }
                    }
                }

                // the last one again
                Rectangle {
                    visible: root.again !== null
                    width: parent.width
                    height: 52
                    radius: 16
                    color: againArea.containsMouse ? Theme.primary : Theme.primaryContainer

                    Row {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u{F0450}"
                            font.pixelSize: 18
                            color: againArea.containsMouse ? Theme.primaryContent : Theme.primaryContainerContent
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Again: " + (root.again?.label ?? "")
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: againArea.containsMouse ? Theme.primaryContent : Theme.primaryContainerContent
                        }
                    }
                    MouseArea {
                        id: againArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.answer(root.again.line, root.last)
                    }
                }

                Label {
                    text: "Screens"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.textMuted
                }
                Flow {
                    width: parent.width
                    spacing: 12

                    Repeater {
                        model: root.outputs

                        Tile {
                            id: screenTile

                            required property var modelData
                            readonly property var shellScreen: Quickshell.screens.find(s => s.name === modelData.name) ?? null

                            title: modelData.name
                            text: modelData.w + " × " + modelData.h
                            onPicked: root.pickScreen(modelData)

                            ScreencopyView {
                                anchors.fill: parent
                                captureSource: root.open ? screenTile.shellScreen : null
                                live: true
                            }
                        }
                    }

                    // a part of a screen: picked with slurp once this has closed
                    Tile {
                        title: "A part of a screen"
                        text: "Drag a box after this closes"
                        onPicked: root.pickRegion()

                        Item {
                            anchors.fill: parent
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.6
                                height: parent.height * 0.6
                                radius: 6
                                color: "transparent"
                                border.width: 2
                                border.color: Theme.primary
                            }
                            Icon {
                                anchors.centerIn: parent
                                text: "\u{F0A6C}"
                                font.pixelSize: 26
                                color: Theme.primary
                            }
                        }
                    }
                }

                Label {
                    visible: root.windows.length > 0
                    text: "Windows"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.textMuted
                }
                Flow {
                    width: parent.width
                    spacing: 12

                    Repeater {
                        model: root.windows

                        Tile {
                            id: windowTile

                            required property var modelData

                            icon: modelData.icon
                            title: modelData.name || modelData["class"]
                            text: modelData.title
                            onPicked: root.pickWindow(modelData)

                            ScreencopyView {
                                anchors.fill: parent
                                captureSource: root.open ? (windowTile.modelData.toplevel?.wayland ?? null) : null
                                live: true
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        focus: root.open
        Keys.onEscapePressed: root.cancel()
    }
}
