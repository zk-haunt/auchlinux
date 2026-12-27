import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import "fluent.js" as F

// A taskbar flyout (Start, Action Centre, notifications, tray overflow): a
// panel 12 px above the taskbar sliding up when its card opens on its monitor.
// A click outside closes it (taskbar clicks don't, so their button toggles);
// Esc when it has the keyboard.
PanelWindow {
    id: root

    required property ShellScreen modelData
    // The Bus.card that opens it.
    required property string name
    // The taskbar window on this screen.
    property var taskbar: null
    // Where along the taskbar: "left", "center" or "right".
    property string align: "center"
    // Whether it takes the keyboard while open (a search field), and whether
    // it may (a password field it can be given on click).
    property bool keyboard: false
    property bool keyboardOnDemand: false
    property int panelWidth: 360
    // No panel of its own: the content draws its own cards (the Action
    // Centre's media card over its settings; the notifications over the
    // calendar). It still slides, fades and closes as one.
    property bool bare: false
    // The panel's height; by default its content's.
    property real panelHeight: body.childrenRect.height
    default property alias content: body.data
    // The panel, for content that wants its size.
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
    // Room around the panel inside the window for its shadow.
    readonly property int pad: 12

    signal escapePressed

    screen: modelData
    visible: open || surface.opacity > 0.01
    anchors {
        bottom: true
        left: align === "left"
        right: align === "right"
    }
    exclusiveZone: 0
    implicitWidth: panelWidth + 2 * pad
    implicitHeight: panelHeight + 2 * pad
    color: "transparent"
    // Only the panel takes clicks; the shadow's margin lets them through.
    mask: Region {
        item: surface
    }
    WlrLayershell.namespace: "auch-flyout"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None
        : keyboard ? WlrKeyboardFocus.Exclusive
        : keyboardOnDemand ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    onOpenChanged: if (open && keyboard) keys.forceActiveFocus()

    HyprlandFocusGrab {
        active: root.open
        windows: root.taskbar ? [root, root.taskbar] : [root]
        onCleared: if (Bus.card === root.name) Bus.card = ""
    }

    Rectangle {
        id: surface

        x: root.pad
        y: root.pad
        width: root.panelWidth
        height: root.panelHeight
        radius: F.radius
        color: root.bare ? "transparent" : Theme.withAlpha(Theme.surfaceContainer, 0.98)
        border.width: root.bare ? 0 : 1
        border.color: Theme.withAlpha(Theme.text, F.fill.stroke)
        opacity: root.open ? 1 : 0
        layer.enabled: !root.bare
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.6
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowVerticalOffset: 4
        }
        transform: Translate {
            y: root.open ? 0 : 40
            Behavior on y {
                NumberAnimation {
                    duration: root.open ? F.enterMs : F.exitMs
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.open ? F.enterCurve : F.exitCurve
                }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: root.open ? F.enterMs : F.exitMs }
        }

        // Holds the keyboard while open, for Esc; fields inside take it while
        // you type.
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
