import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Undo toast (services/Undo.qml): what was removed and Undo, bottom middle,
// six seconds (paused on hover).
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool shown: Undo.showing && here

    screen: modelData
    visible: shown || pill.opacity > 0.01
    anchors.bottom: true
    margins.bottom: Theme.inset("bottom") + 24
    implicitWidth: pill.width
    implicitHeight: pill.height + 8
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "auch-undo"
    WlrLayershell.layer: WlrLayer.Overlay

    Rectangle {
        id: pill

        width: row.implicitWidth + 24
        height: 44
        radius: Theme.pill(44)
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder
        opacity: root.shown ? 1 : 0
        transform: Translate {
            y: root.shown ? 0 : 16
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal }
        }

        HoverHandler {
            id: hover
        }
        Binding {
            target: Undo
            property: "held"
            value: hover.hovered
        }

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 12

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Undo.text
            }

            BarButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 30
                icon: "\u{F054C}"
                text: "Undo"
                active: true
                onClicked: Undo.undo()
            }

            BarButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 30
                icon: "\u{F0156}"
                tooltip: "Dismiss"
                onClicked: Undo.dismiss()
            }
        }
    }
}
