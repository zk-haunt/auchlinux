import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets

// Live pins (after iNiR, our own code): a window's live view in a small
// frame over everything (`bar livepin`, pie menu; up to four). Drag moves,
// scroll resizes, click goes to the window, x unpins; closes with its window.
// Paused while memory is short. One window per screen; only pins take input.
PanelWindow {
    id: root

    required property ShellScreen modelData

    // pins on this screen: [{ id, toplevel }]
    property var pins: []

    function add(toplevel) {
        if (!toplevel || pins.some(p => p.toplevel === toplevel))
            return;
        pins = pins.slice(-3).concat([{ id: Date.now(), toplevel: toplevel }]);
    }

    function remove(id) {
        pins = pins.filter(p => p.id !== id);
    }

    Connections {
        target: Bus
        function onLivePinChanged() {
            const on = Hyprland.focusedMonitor?.name ?? "";
            if (Bus.livePin && (Quickshell.screens.length === 1 || on === root.modelData.name))
                root.add(Bus.livePin);
        }
    }

    Connections {
        target: Bus
        function onLivePinClearChanged() {
            root.pins = [];
        }
    }

    // closed window: drop its pin
    Connections {
        target: ToplevelManager.toplevels
        function onValuesChanged() {
            const alive = ToplevelManager.toplevels.values;
            root.pins = root.pins.filter(p => alive.includes(p.toplevel));
        }
    }

    screen: modelData
    visible: pins.length > 0
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {
        regions: frames.children.filter(c => c.isPin).map(c => c.area)
    }
    WlrLayershell.namespace: "auch-livepin"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item {
        id: frames

        anchors.fill: parent

        Repeater {
            model: root.pins

            Rectangle {
                id: pin

                required property var modelData
                required property int index
                readonly property bool isPin: true
                property real w: 380
                readonly property real ratio: view.sourceSize.width > 0 ? view.sourceSize.height / view.sourceSize.width : 0.5625
                readonly property Region area: Region { item: pin }

                width: w
                height: w * ratio + 30
                x: root.width - width - 24
                y: root.height - (index + 1) * (height + 14) - 24
                radius: 14
                color: Theme.cardFill
                border.width: 1
                border.color: hover.hovered ? Theme.primary : Theme.islandBorder
                clip: true

                HoverHandler {
                    id: hover
                }

                // the window, live
                ScreencopyView {
                    id: view

                    x: 4
                    y: 26
                    width: parent.width - 8
                    height: parent.height - 30
                    captureSource: pin.modelData.toplevel
                    live: !Bus.memoryTight
                    paintCursor: false
                }

                Label {
                    x: 12
                    y: 5
                    width: parent.width - 48
                    text: pin.modelData.toplevel?.title || pin.modelData.toplevel?.appId || ""
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    color: Theme.textMuted
                }

                BarButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    y: 1
                    implicitHeight: 24
                    icon: "\u{F0156}"
                    tooltip: "Unpin"
                    onClicked: root.remove(pin.modelData.id)
                }

                // drag moves, click goes there, scroll resizes
                MouseArea {
                    anchors.fill: view
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    drag.target: pin
                    drag.threshold: 6
                    onClicked: pin.modelData.toplevel?.activate()
                    onWheel: w => pin.w = Math.max(200, Math.min(root.width * 0.6, pin.w + (w.angleDelta.y > 0 ? 30 : -30)))
                }
            }
        }
    }
}
