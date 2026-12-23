import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// A ringing alarm: a card on top of everything with Snooze (10 min) and
// Stop. Space snoozes, Enter or Esc stops.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property var alarm: Alarms.ringing
    readonly property bool shown: alarm !== null && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)

    function two(n) {
        return String(n).padStart(2, "0");
    }

    screen: modelData
    visible: shown
    anchors.top: true
    margins.top: Theme.inset("top") + 12
    implicitWidth: 420
    implicitHeight: card.height + 16
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "auch-alarm"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Rectangle {
        id: card

        x: 8
        y: 8
        width: parent.width - 16
        height: body.implicitHeight + 36
        radius: Theme.cr(28)
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.withAlpha(Theme.primary, 0.5)

        SequentialAnimation on border.color {
            running: root.shown
            loops: Animation.Infinite
            ColorAnimation { to: Theme.primary; duration: 700 }
            ColorAnimation { to: Theme.withAlpha(Theme.primary, 0.25); duration: 700 }
        }

        FocusScope {
            anchors.fill: parent
            focus: root.shown
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Space)
                    Alarms.snooze();
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Escape)
                    Alarms.stop();
                else
                    return;
                e.accepted = true;
            }

            Column {
                id: body

                x: 22
                y: 18
                width: parent.width - 44
                spacing: 12

                Row {
                    spacing: 14

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\u{F0020}"
                        font.pixelSize: 30
                        color: Theme.primary

                        SequentialAnimation on rotation {
                            running: root.shown
                            loops: Animation.Infinite
                            NumberAnimation { to: 14; duration: 90 }
                            NumberAnimation { to: -14; duration: 180 }
                            NumberAnimation { to: 0; duration: 90 }
                            PauseAnimation { duration: 700 }
                        }
                    }

                    Column {
                        Label {
                            text: root.alarm ? root.two(root.alarm.h) + ":" + root.two(root.alarm.m) : ""
                            font.pixelSize: 34
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }

                        Label {
                            text: root.alarm?.label || "Alarm"
                            textFormat: Text.PlainText
                            font.pixelSize: 13
                            color: Theme.textMuted
                            elide: Text.ElideRight
                            width: body.width - 60
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: (parent.width - 10) / 2
                        height: 46
                        radius: Theme.cr(23)
                        color: snoozeArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                        border.width: Theme.tileEdge
                        border.color: Theme.tileEdgeColor

                        Label {
                            anchors.centerIn: parent
                            text: "Snooze " + Alarms.snoozeMin + " min"
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: snoozeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Alarms.snooze()
                        }
                    }

                    Rectangle {
                        width: (parent.width - 10) / 2
                        height: 46
                        radius: Theme.cr(23)
                        color: Theme.primary

                        Label {
                            anchors.centerIn: parent
                            text: "Stop"
                            font.weight: Font.DemiBold
                            color: Theme.primaryContent
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Alarms.stop()
                        }
                    }
                }

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Space snoozes  ·  Enter stops"
                    font.pixelSize: 10
                    color: Theme.textMuted
                }
            }
        }
    }
}
