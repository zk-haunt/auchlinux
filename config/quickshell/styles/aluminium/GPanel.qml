import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import "m3.js" as M3

// An aluminium panel: an opaque tonal card (28 dp corners) dropping from the
// status bar or rising from the taskbar when its card opens on its monitor. A
// click outside closes it (clicks on the style's bars don't, so their button
// toggles it); Esc once it has the keyboard.
PanelWindow {
    id: root

    required property ShellScreen modelData
    // The Bus.card that opens it.
    required property string name
    // The bar windows on this screen.
    property var bars: []
    // Which bar it opens from: "top" or "bottom".
    property string edge: "top"
    // Along that bar: "left", "center" or "right"; `offset` is how far from
    // that side (left or right), for a panel lined up with its button.
    property string align: "right"
    property real offset: M3.sideMargin
    // Whether it takes the keyboard while open (a search field), and whether
    // it may (a password field, given on click).
    property bool keyboard: false
    property bool keyboardOnDemand: false
    property int panelWidth: 340
    property real panelHeight: body.childrenRect.height
    default property alias content: body.data
    readonly property Item panel: surface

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
    // Room around the card inside the window, for its shadow.
    readonly property int pad: 12

    signal escapePressed

    screen: modelData
    visible: open || surface.opacity > 0.01
    anchors {
        top: edge === "top"
        bottom: edge === "bottom"
        left: align === "left"
        right: align === "right"
    }
    // The pad (room for the shadow) is the gap to the bar; from the side,
    // `offset` less the pad.
    margins {
        left: align === "left" ? Math.max(0, offset - pad) : 0
        right: align === "right" ? Math.max(0, offset - pad) : 0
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
        radius: M3.panelRadius
        color: Theme.surfaceContainer
        opacity: root.open ? 1 : 0
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.5
            shadowColor: Qt.rgba(0, 0, 0, 0.35)
            shadowVerticalOffset: 2
        }
        // Drops in from its bar, a little scaled down, and goes back.
        transform: [
            Translate {
                y: root.open ? 0 : (root.edge === "top" ? -16 : 16)
                Behavior on y {
                    NumberAnimation {
                        duration: root.open ? M3.enterMs : M3.exitMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: root.open ? M3.enterCurve : M3.exitCurve
                    }
                }
            },
            Scale {
                origin.x: root.align === "left" ? 0 : root.align === "right" ? surface.width : surface.width / 2
                origin.y: root.edge === "top" ? 0 : surface.height
                xScale: root.open ? 1 : 0.96
                yScale: xScale
                Behavior on xScale {
                    NumberAnimation {
                        duration: root.open ? M3.enterMs : M3.exitMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: root.open ? M3.enterCurve : M3.exitCurve
                    }
                }
            }
        ]
        Behavior on opacity {
            NumberAnimation { duration: root.open ? 150 : M3.exitMs }
        }

        FocusScope {
            id: keys

            anchors.fill: parent
            focus: root.open
            Keys.onEscapePressed: {
                root.escapePressed();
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
