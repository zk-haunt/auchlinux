import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Bedtime overlay (services/Wellbeing.qml): screens dim warm; the focused one
// shows a card with "15 more minutes" and "Done for tonight".
PanelWindow {
    id: root

    required property ShellScreen modelData
    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name

    screen: modelData
    visible: Wellbeing.bedtimeDue || shade.opacity > 0.01

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        enabled: root.visible
    }
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-bedtime"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        id: shade
        anchors.fill: parent
        color: "#1a0d05"
        opacity: Wellbeing.bedtimeDue ? 0.62 : 0

        Behavior on opacity {
            NumberAnimation { duration: Wellbeing.bedtimeDue ? 4000 : Theme.normal; easing.type: Easing.InOutQuad }
        }
    }

    // clicks don't reach what's under it while it shows
    MouseArea {
        anchors.fill: parent
        enabled: Wellbeing.bedtimeDue
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.here
        width: 440
        height: column.implicitHeight + 56
        radius: Theme.box(28)
        color: Theme.cardFill
        border.color: Theme.islandBorder
        border.width: 1
        opacity: Wellbeing.bedtimeDue ? 1 : 0
        scale: Wellbeing.bedtimeDue ? 1 : 0.96

        Behavior on opacity {
            NumberAnimation { duration: 900; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 900; easing.type: Easing.OutCubic }
        }

        Column {
            id: column

            anchors.centerIn: parent
            width: parent.width - 56
            spacing: 14

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "\u{F0594}"
                font.pixelSize: 34
                color: Theme.primary
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(clock.date, Prefs.clock24h ? "HH:mm" : "h:mm ap")
                font.pixelSize: 40
                font.weight: Font.Light
            }

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "It's past " + Wellbeing.bedtimeAt + ", your bedtime. Time to wind down: save what you're on and rest your eyes."
                font.pixelSize: 14
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10

                Repeater {
                    model: [{ text: "15 more minutes", act: "snooze" }, { text: "Done for tonight", act: "done" }]

                    Rectangle {
                        required property var modelData
                        readonly property bool main: modelData.act === "done"

                        width: btnText.implicitWidth + 36
                        height: 38
                        radius: Theme.box(19)
                        color: main ? Theme.primary : btnMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                        Label {
                            id: btnText
                            anchors.centerIn: parent
                            text: parent.modelData.text
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: parent.main ? Theme.primaryContent : Theme.text
                        }

                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: parent.modelData.act === "done" ? Wellbeing.bedtimeDone() : Wellbeing.snoozeBedtime(15)
                        }
                    }
                }
            }
        }
    }
}
