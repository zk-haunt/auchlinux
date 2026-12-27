import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import "nd.js" as N

// A pacman panel: solid black (white in light mode), hairline border, 24 px
// corners, from the status bar or the dock when its card opens on its monitor.
// A click outside closes it (bar clicks don't, so their button toggles); Esc
// once it has the keyboard.
PanelWindow {
    id: root

    required property ShellScreen modelData
    required property string name
    property var bars: []
    // Which bar it opens from: "top" or "bottom"; "left", "center" or
    // "right" along it.
    property string edge: "top"
    property string align: "right"
    property bool keyboard: false
    property bool keyboardOnDemand: false
    property int panelWidth: 340
    property real panelHeight: body.childrenRect.height
    default property alias content: body.data

    readonly property var c: N.palette(Theme.dark)
    readonly property bool onScreen: Quickshell.screens.length === 1 || Bus.cardScreen === modelData.name
    readonly property bool open: Bus.card === name && onScreen
    // what its card is made for (the style's CardHost.qml loads each one only
    // then): open, and two minutes after it closes, so its fade and a quick
    // reopen have it; a hidden card's items cost memory for nothing
    readonly property bool live: open || keep.running
    property Timer keep: Timer {
        interval: 120000
    }
    // (a second handler on `open`: the window's own onOpenChanged stays)
    property Connections keepOnClose: Connections {
        target: root
        function onOpenChanged() {
            if (!root.open)
                root.keep.restart();
        }
    }
    readonly property int pad: 10

    screen: modelData
    visible: open || surface.opacity > 0.01
    anchors {
        top: edge === "top"
        bottom: edge === "bottom"
        left: align === "left"
        right: align === "right"
    }
    exclusiveZone: 0
    implicitWidth: panelWidth + 2 * pad
    implicitHeight: panelHeight + 2 * pad
    color: "transparent"
    mask: Region {
        item: surface
    }
    WlrLayershell.namespace: "auch-panel"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None
        : keyboard ? WlrKeyboardFocus.Exclusive
        : keyboardOnDemand ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    onOpenChanged: if (open) keys.forceActiveFocus()

    HyprlandFocusGrab {
        active: root.open
        windows: [root].concat(root.bars.filter(b => b))
        onCleared: if (Bus.card === root.name) Bus.card = ""
    }

    Rectangle {
        id: surface

        x: root.pad
        y: root.pad
        width: root.panelWidth
        height: root.panelHeight
        radius: N.panelRadius
        color: root.c.surface
        border.width: 1
        border.color: root.c.line
        opacity: root.open ? 1 : 0
        transform: Translate {
            y: root.open ? 0 : (root.edge === "top" ? -10 : 10)
            Behavior on y {
                NumberAnimation { duration: root.open ? N.enterMs : N.exitMs; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: root.open ? N.enterMs : N.exitMs }
        }

        FocusScope {
            id: keys

            anchors.fill: parent
            focus: root.open
            Keys.onEscapePressed: {
                if (Bus.card === root.name)
                    Bus.card = "";
            }

            Item {
                id: body

                anchors.fill: parent
            }
        }
    }
}
