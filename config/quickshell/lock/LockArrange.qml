import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets

// Arrange the onmeds lock (Settings > Display > Lock screen; after
// serpantinum): drag the clock and password bar (Prefs.lockLayout). Nothing
// is locked. Put back resets; Done or Esc closes.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "lockarrange" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)

    screen: modelData
    visible: open
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "black"
    WlrLayershell.namespace: "auch-lock-arrange"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    LockContext {
        id: ctx
    }

    Loader {
        anchors.fill: parent
        active: root.open

        sourceComponent: LockSurface {
            context: ctx
            style: "onmeds"
            arranging: true
            snapScreen: root.modelData
        }
    }

    // hint and Done
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 22
        width: tools.implicitWidth + 24
        height: 48
        radius: 24
        color: Theme.withAlpha(Theme.surfaceContainer, 0.95)
        border.width: 1
        border.color: Theme.islandBorder

        Row {
            id: tools

            anchors.centerIn: parent
            spacing: 8

            Label {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 8
                rightPadding: 8
                text: "Drag the clock and the password bar where you want them"
                font.pixelSize: 13
            }
            BarButton {
                icon: "\u{F0450}"
                text: "Put back"
                onClicked: Prefs.lockLayout = {}
            }
            BarButton {
                icon: "\u{F012C}"
                text: "Done"
                active: true
                onClicked: Bus.card = ""
            }
        }
    }

    Item {
        id: keys
        focus: root.open
        Keys.onEscapePressed: Bus.card = ""
    }

    onOpenChanged: if (open) keys.forceActiveFocus()
}
