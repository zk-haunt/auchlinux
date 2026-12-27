import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets

// The Wi-Fi and Bluetooth cards (Bus.card "wifi" / "bluetooth"), dropping
// from under the bar like the other cards. A window of its own, as
// draw/DrawWindow.qml is: popups never get the keyboard on Wayland, and a
// Wi-Fi password has to be typed. Esc or a click elsewhere closes it.
// In the frame looks (Theme.barFrame) it unrolls from the bar's strip as
// DropPanel.qml does, and in Tabs the tab above widens to hold it
// (Bus.frameSpan); floating, it sits clear of the bar.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool onScreen: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool open: (Bus.card === "wifi" || Bus.card === "bluetooth") && onScreen
    // The card last opened: kept while it slides away.
    property string showing: "wifi"
    readonly property int padding: 18
    readonly property int cardWidth: 440
    readonly property real cardHeight: (showing === "wifi" ? wifi.implicitHeight : bluetooth.implicitHeight) + padding * 2 + (backRow.wanted ? backRow.height + 8 : 0)

    readonly property bool framed: Theme.barFrame
    readonly property string from: framed ? Theme.flyoutEdge : "top"
    readonly property bool across: from === "left" || from === "right"
    readonly property int fillet: 18

    // In the Tabs look, where it lies along the bar while it shows (centred)
    readonly property var span: framed && Theme.barTabs && visible ? {
        owner: "network@" + modelData.name,
        screen: modelData.name,
        from: across ? (modelData.height - implicitHeight) / 2 : (modelData.width - implicitWidth) / 2,
        to: across ? (modelData.height + implicitHeight) / 2 : (modelData.width + implicitWidth) / 2
    } : null
    onSpanChanged: {
        if (span)
            Bus.frameSpan = span;
        else if (Bus.frameSpan?.owner === "network@" + modelData.name)
            Bus.frameSpan = null;
    }

    screen: modelData
    visible: open || surface.opacity > 0.01 || frameSurface.reveal > 0.01
    anchors.top: from === "top"
    anchors.bottom: from === "bottom"
    anchors.left: from === "left"
    anchors.right: from === "right"
    margins.top: Theme.inset("top") + (framed && from === "top" ? 0 : Theme.gap)
    margins.bottom: Theme.inset("bottom") + (framed && from === "bottom" ? 0 : Theme.gap)
    margins.left: Theme.inset("left") + (framed && from === "left" ? 0 : Theme.gap)
    margins.right: Theme.inset("right") + (framed && from === "right" ? 0 : Theme.gap)
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: cardWidth + (framed && !across ? 2 * fillet : 0)
    implicitHeight: cardHeight + (framed && across ? 2 * fillet : 0)
    color: "transparent"
    WlrLayershell.namespace: "auch-network"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: if (open) {
        showing = Bus.card;
        keys.forceActiveFocus();
    }

    Connections {
        target: Bus
        function onCardChanged() {
            if (Bus.card === "wifi" || Bus.card === "bluetooth")
                root.showing = Bus.card;
        }
    }

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "wifi" || Bus.card === "bluetooth") Bus.card = ""
    }

    FrameSurface {
        id: frameSurface

        anchors.fill: parent
        visible: root.framed
        open: root.open && root.framed
        edge: root.from
        fillet: root.fillet
        cardHeight: root.across ? root.cardWidth : root.cardHeight
    }

    Rectangle {
        id: surface

        width: parent.width
        height: parent.height
        visible: !root.framed
        radius: Theme.cr(28)
        color: Theme.cardFill
        border.color: Theme.islandBorder
        border.width: 1
        opacity: root.open ? 1 : 0
        transform: Translate {
            y: root.open ? 0 : -10
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        // Holds the keyboard while open: Esc closes. The password field takes
        // it while you type, and gives it back after.
        Item {
            id: keys

            // hanging, it goes into the unrolling surface; its own size either
            // way, so nothing reflows as it unrolls
            parent: root.framed ? frameSurface.body : surface
            width: root.cardWidth
            height: root.cardHeight
            focus: root.open
            Keys.onEscapePressed: Bus.card = ""

            // back to the card it was opened from (the controls' chevron)
            BackRow {
                id: backRow
                x: root.padding
                y: root.padding
                width: parent.width - root.padding * 2
                allowed: root.open
            }

            WifiCard {
                id: wifi

                x: root.padding
                y: root.padding + (backRow.wanted ? backRow.height + 8 : 0)
                width: parent.width - root.padding * 2
                visible: root.showing === "wifi"
                shown: root.open && root.showing === "wifi"
            }

            BluetoothCard {
                id: bluetooth

                x: root.padding
                y: root.padding + (backRow.wanted ? backRow.height + 8 : 0)
                width: parent.width - root.padding * 2
                visible: root.showing === "bluetooth"
                shown: root.open && root.showing === "bluetooth"
            }
        }
    }
}
