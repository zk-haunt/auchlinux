import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import "mac.js" as M

// A tahoe panel: a glass popover under the menu bar (Control Centre,
// Notification Centre, the shared cards) or mid-screen (Spotlight) when its
// card opens on its monitor. A click outside closes it (menu bar and dock
// clicks don't, so their item toggles); Esc once it has the keyboard.
PanelWindow {
    id: root

    required property ShellScreen modelData
    // The Bus.card that opens it.
    required property string name
    property var bars: []
    // "left", "center" or "right" under the menu bar; `offset` from that
    // side; `top` how far below the menu bar (Spotlight sits lower).
    property string align: "right"
    property real offset: M.sideMargin
    property real top: 0
    property bool keyboard: false
    property bool keyboardOnDemand: false
    // No glass of its own: the content draws its own (the Notification
    // Centre's stack of cards).
    property bool bare: false
    property int panelWidth: 340
    property real panelHeight: body.childrenRect.height
    property real radius: M.panelRadius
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
    readonly property int pad: 14

    signal escapePressed

    screen: modelData
    visible: open || surface.opacity > 0.01
    anchors {
        top: true
        left: align === "left"
        right: align === "right"
    }
    margins {
        top: root.top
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

    onOpenChanged: if (open) {
        keys.forceActiveFocus();
        Style.checkBlur();
    }

    HyprlandFocusGrab {
        active: root.open
        windows: [root].concat(root.bars.filter(b => b))
        onCleared: if (Bus.card === root.name) Bus.card = ""
    }

    Item {
        id: surface

        x: root.pad
        y: root.pad
        width: root.panelWidth
        height: root.panelHeight
        opacity: root.open ? 1 : 0
        // Opens a touch smaller and settles, as macOS popovers do.
        scale: root.open ? 1 : 0.97
        transformOrigin: root.align === "left" ? Item.TopLeft : root.align === "right" ? Item.TopRight : Item.Top
        Behavior on opacity {
            NumberAnimation { duration: root.open ? M.enterMs : M.exitMs }
        }
        Behavior on scale {
            NumberAnimation {
                duration: root.open ? M.enterMs : M.exitMs
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.open ? M.enterCurve : M.exitCurve
            }
        }

        Glass {
            anchors.fill: parent
            visible: !root.bare
            radius: root.radius
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowBlur: 0.8
                shadowColor: Qt.rgba(0, 0, 0, 0.35)
                shadowVerticalOffset: 6
            }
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
