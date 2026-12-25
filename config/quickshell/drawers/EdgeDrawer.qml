import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import qs.services
import qs.cards

// Edge drawer (after prism-shell, ideas only): a full-height panel sliding
// out of the left or right edge ("drawer-left"/"drawer-right", from EdgeZone
// or `auch-shell.sh card drawer-left`). Holds the edge's pick from Settings >
// Appearance > Edge drawers: controls or inbox. Opened by hovering it goes
// back 0.5 s after the pointer leaves; opened by a click it stays until a
// click outside or Esc. Grows from the frame in the frame look.
PanelWindow {
    id: root

    required property ShellScreen modelData
    property string side: "left"
    readonly property string kind: side === "left" ? Prefs.edgeLeft : Prefs.edgeRight
    // the screen whose edge opened it, else the focused one; never follows focus
    readonly property bool here: Quickshell.screens.length === 1 || (Bus.drawerScreen || Bus.cardScreen) === modelData.name
    readonly property bool open: Bus.card === "drawer-" + side && here
    readonly property bool right: side === "right"

    // frame look: joined to the frame by fillets
    readonly property bool framed: Theme.barFrame && Theme.barEdge === "top"
    readonly property int fillet: 18
    // edge to panel: the window starts at the edge, so a resting pointer is inside
    readonly property real offset: framed ? Theme.frameWidth : Theme.inset(side) + Theme.gap
    readonly property int panelWidth: 440

    function close() {
        if (Bus.card === "drawer-" + side)
            Bus.card = "";
    }

    screen: modelData
    anchors {
        top: true
        bottom: true
        left: !right
        right: right
    }
    margins {
        top: Theme.inset("top") + (framed ? 0 : Theme.gap)
        bottom: Theme.inset("bottom") + (framed ? 0 : Theme.gap)
    }
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: offset + panelWidth + (framed ? fillet : 0)
    color: "transparent"
    visible: open || (right ? panel.x < width : panel.x + panel.width > 0)
    WlrLayershell.namespace: "auch-drawer"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onOpenChanged: {
        if (open) {
            everIn = hover.hovered;
            panel.forceActiveFocus();
        } else {
            leave.stop();
            // closed: forget how it opened, unless another drawer opens now
            if (!Bus.card.startsWith("drawer-")) {
                Bus.drawerScreen = "";
                Bus.drawerHover = false;
            }
        }
    }

    // opened by a click: a click elsewhere closes
    HyprlandFocusGrab {
        active: root.open && !Bus.drawerHover
        windows: [root]
        onCleared: root.close()
    }

    // opened by hover: closes once the pointer has been in and left
    property bool everIn: false

    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (hovered) {
                root.everIn = true;
                leave.stop();
            } else if (root.open && Bus.drawerHover && root.everIn) {
                leave.restart();
            }
        }
    }

    Timer {
        id: leave
        interval: 500
        onTriggered: if (!hover.hovered) root.close()
    }

    SidePanelSurface {
        x: root.right ? 0 : root.offset
        width: parent.width - root.offset
        height: parent.height
        visible: root.framed
        mirrored: root.right
        depth: root.right ? (parent.width - root.offset) - panel.x : panel.x + panel.width - root.offset
        fillet: root.fillet
    }

    Rectangle {
        id: panel

        readonly property real outX: root.right ? root.width + 20 : -width - 20
        readonly property real inX: root.right ? root.width - root.offset - width : root.offset

        x: root.open ? inX : outX
        width: root.panelWidth
        height: parent.height
        radius: root.framed ? 0 : 28
        color: root.framed ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: root.framed ? 0 : 1
        clip: true
        focus: true

        // M3 emphasized curves, as the sidebar
        Behavior on x {
            NumberAnimation {
                duration: root.open ? Theme.normal + 100 : Theme.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.open ? Theme.emphasizedIn : Theme.emphasizedOut
            }
        }

        Keys.onEscapePressed: root.close()

        Loader {
            x: 18
            y: 18
            width: parent.width - 36
            height: parent.height - 36
            active: root.kind === "controls" || root.kind === "inbox"
            sourceComponent: root.kind === "inbox" ? inbox : controls
        }
    }

    Component {
        id: controls
        DrawerControls {
            open: root.open
        }
    }

    Component {
        id: inbox
        DrawerInbox {
            open: root.open
        }
    }

    // Controls drawer: brightness, the controls card, then music while playing;
    // scrolls when too tall
    component DrawerControls: Flickable {
        id: root

        property bool open: false

        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        // hold the backlight reader while open
        property bool held: false
        function holdIfOpen() {
            if (open && !held) {
                held = true;
                Brightness.hold();
            } else if (!open && held) {
                held = false;
                Brightness.release();
            }
        }
        onOpenChanged: holdIfOpen()
        Component.onCompleted: holdIfOpen()
        Component.onDestruction: if (held) Brightness.release()

        Column {
            id: column

            width: root.width
            spacing: 14

            Label {
                leftPadding: 4
                text: "Controls"
                font.pixelSize: 14
                font.weight: Font.Bold
            }

            Rectangle {
                visible: Brightness.present
                width: parent.width
                height: 56
                radius: 20
                color: Theme.tileFill

                Slider {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 24
                    icon: "\u{F00DF}"
                    value: Math.max(0, Brightness.value)
                    onMoved: v => Brightness.set(v)
                }
            }

            Controls {
                width: parent.width
                open: root.open
                // its own slider is above
                showBrightness: false
            }

            Rectangle {
                visible: Media.player !== null
                width: parent.width
                height: music.implicitHeight + 28
                radius: 20
                color: Theme.tileFill

                Music {
                    id: music
                    x: 14
                    y: 14
                    width: parent.width - 28
                    open: root.open
                }
            }
        }

        SmoothWheel {
            flickable: root
        }
    }

    // Inbox drawer: notifications as in the bar card (grows, then scrolls), and
    // the month at the bottom
    component DrawerInbox: Item {
        id: root

        property bool open: false

        onOpenChanged: if (open) month.offset = 0

        NotificationList {
            width: parent.width
            // room left by the month and its line
            listHeight: Math.max(150, root.height - month.height - 30 - 12 - 40)
        }

        Rectangle {
            anchors.bottom: month.top
            anchors.bottomMargin: 16
            width: parent.width
            height: 1
            color: Theme.islandBorder
        }

        MonthGrid {
            id: month

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
        }
    }
}
