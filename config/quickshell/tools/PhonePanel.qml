import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// The Phone page in a panel down the right side (Bus.card "phone"; Settings → Appearance → Phone).
// Opened by the bar's phone, the Phone tool and aluminium's Phone Hub (Tools.openPhone); Esc, Back or an outside click closes it.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool open: Bus.card === "phone" && here

    screen: modelData
    anchors {
        top: true
        bottom: true
        right: true
    }
    // frame look: against the right border, joined to the strip and bottom border (widgets/SidePanelSurface.qml)
    readonly property bool framed: Theme.barFrame && Theme.barEdge === "top"
    readonly property int fillet: 18

    margins {
        top: Theme.inset("top") + (framed ? 0 : Theme.gap)
        bottom: Theme.inset("bottom") + (framed ? 0 : Theme.gap)
        right: framed ? Theme.frameWidth : Theme.inset("right") + Theme.gap
    }
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 540 + (framed ? fillet : 0)
    color: "transparent"
    visible: open || panel.x < implicitWidth
    WlrLayershell.namespace: "auch-sidebar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // An outside click closes it, armed 0.3 s after opening: armed at once, the click that opened it
    // from another panel could clear the grab.
    property bool grabArmed: false
    onOpenChanged: {
        console.log("phone panel:", open ? "open" : "closed");
        grabArmed = false;
        if (open)
            grabArm.restart();
    }
    Timer {
        id: grabArm
        interval: 350
        onTriggered: root.grabArmed = root.open
    }

    HyprlandFocusGrab {
        active: root.open && root.grabArmed
        windows: [root]
        onCleared: {
            console.log("phone panel: closed by a click elsewhere");
            if (Bus.card === "phone")
                Bus.card = "";
        }
    }

    SidePanelSurface {
        anchors.fill: parent
        visible: root.framed
        mirrored: true
        depth: root.width - panel.x - (root.framed ? 0 : 0)
        fillet: root.fillet
    }

    Rectangle {
        id: panel

        x: (root.framed ? root.fillet : 0) + (root.open ? 0 : root.implicitWidth + 20)
        width: parent.width - (root.framed ? root.fillet : 0)
        height: parent.height
        radius: root.framed ? 0 : 28
        color: root.framed ? "transparent" : Theme.cardFill
        border.color: Theme.islandBorder
        border.width: root.framed ? 0 : 1

        // Material 3's emphasized curves, as the frame's cards
        Behavior on x {
            NumberAnimation {
                duration: root.open ? Theme.normal + 100 : Theme.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.open ? Theme.emphasizedIn : Theme.emphasizedOut
            }
        }

        FocusScope {
            anchors.fill: parent
            focus: root.open
            Keys.onEscapePressed: Bus.card = ""

            Flickable {
                id: flick

                anchors.fill: parent
                anchors.margins: 18
                contentWidth: width
                contentHeight: page.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                PhonePage {
                    id: page

                    width: flick.width
                    live: root.open
                    listRoom: Math.max(300, root.height - 520)
                    onBack: Bus.card = ""
                }

                SmoothWheel {
                    flickable: flick
                }
            }
        }
    }
}
