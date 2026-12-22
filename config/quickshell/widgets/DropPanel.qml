import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common

// DropCard's twin for cards you type in (the to-do list, the tools pages),
// in a window of its own: a popup's keys go to the bar on Wayland. Open
// while Bus.card is `name`; Escape or a click outside closes it.
PanelWindow {
    id: root

    required property Item anchorItem
    required property string name
    property string monitorName: ""
    default property alias content: column.data
    property int cardWidth: 420
    property int padding: 18

    readonly property bool open: Bus.card === name
    // what the content is made for: open, and two minutes after, so a quick
    // reopen is instant
    readonly property bool live: open || keep.running
    property Timer keep: Timer {
        interval: 120000
    }

    // against the bar's edge, clear of it, centred along it
    readonly property string from: Theme.flyoutEdge
    // frame look: growing out of the strip
    readonly property bool framed: Theme.barFrame
    readonly property bool across: from === "left" || from === "right"
    readonly property int fillet: 18
    // onmeds and eclipse: growing out of the bar's middle
    readonly property bool morphs: !framed && Style.morphs

    // Tabs look: where it lies along the bar, so the tab widens to hold it
    readonly property var span: framed && Theme.barTabs && visible ? {
        owner: name,
        screen: screen?.name ?? "",
        from: across ? (screen.height - implicitHeight) / 2 : (screen.width - implicitWidth) / 2,
        to: across ? (screen.height + implicitHeight) / 2 : (screen.width + implicitWidth) / 2
    } : null
    onSpanChanged: {
        if (span)
            Bus.frameSpan = span;
        else if (Bus.frameSpan?.owner === name)
            Bus.frameSpan = null;
    }

    screen: Quickshell.screens.find(s => s.name === monitorName) ?? Quickshell.screens[0]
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
    implicitHeight: column.implicitHeight + padding * 2 + (framed && across ? 2 * fillet : 0)
    color: "transparent"
    visible: open || surface.opacity > 0.01 || frameSurface.reveal > 0.01
    WlrLayershell.namespace: "auch-card"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onOpenChanged: {
        if (open)
            column.forceActiveFocus();
        else
            keep.restart();
    }

    HyprlandFocusGrab {
        active: root.open
        windows: [root, root.anchorItem.QsWindow.window]
        onCleared: if (Bus.card === root.name) Bus.card = ""
    }

    FrameSurface {
        id: frameSurface

        anchors.fill: parent
        visible: root.framed
        open: root.open && root.framed
        edge: root.from
        fillet: root.fillet
        cardHeight: root.across ? root.cardWidth : column.implicitHeight + root.padding * 2
    }

    MorphSurface {
        id: surface

        open: root.open
        morphs: root.morphs
        from: root.from
        startW: root.anchorItem.width
        startH: root.anchorItem.height
        visible: !root.framed

        Column {
            id: column

            parent: root.framed ? frameSurface.body : surface
            // (morphing, it stays put while the surface grows round it)
            x: root.padding - (root.morphs ? surface.x : 0)
            y: root.padding - (root.morphs ? surface.y : 0)
            // the card's full width, so nothing reflows as it opens
            width: (root.framed || root.morphs ? root.cardWidth : parent.width) - root.padding * 2
            spacing: 14
            opacity: surface.contentIn
            scale: 0.94 + 0.06 * surface.contentIn
            transformOrigin: root.from === "bottom" ? Item.Bottom : Item.Top
            focus: root.open
            Keys.onEscapePressed: Bus.card = ""

            // back to the card it was opened from (the Tools card has its own)
            BackRow {
                allowed: root.open && !(root.name === "hub" && Bus.hubPaged)
            }
        }
    }
}
