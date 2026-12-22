import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common

// A card dropping from the bar under `anchorItem`, holding one of cards/.
// Open while Bus.card is `name`; Escape or a click outside closes it. It
// opens away from the bar (Theme.flyoutEdge); in onmeds and eclipse it grows
// out of its button (MorphSurface.qml).
PopupWindow {
    id: root

    required property Item anchorItem
    required property string name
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
    onOpenChanged: {
        if (!open)
            keep.restart();
        else
            noteDepth();
        // after every card has seen the change
        Qt.callLater(root.switched);
    }

    // frame looks: a card swapped for another grows from that one's depth
    // instead of rolling up and down
    function switched() {
        if (!framed)
            return;
        const other = open ? Bus.prevCard : Bus.card;
        const was = Bus.cardDepths[other];
        if (!other || !was || was.anchor !== anchorItem)
            return;
        if (open)
            frameSurface.growFrom(was.depth);
        else
            frameSurface.snap(0);
    }

    // this card's depth and bar item, for the next one
    onImplicitHeightChanged: noteDepth()
    function noteDepth() {
        if (!open || !framed)
            return;
        const d = Object.assign({}, Bus.cardDepths);
        d[name] = { depth: frameSurface.cardHeight, anchor: anchorItem };
        Bus.cardDepths = d;
    }
    Component.onCompleted: noteDepth()
    property Timer depthLater: Timer {
        interval: 50
        running: root.open
        onTriggered: root.noteDepth()
    }

    // the Eclipse morph
    readonly property bool morphs: !framed && Style.morphs

    readonly property string from: Theme.flyoutEdge
    readonly property int edge: from === "bottom" ? Edges.Top : from === "left" ? Edges.Right : from === "right" ? Edges.Left : Edges.Bottom
    // frame look: hangs from the strip and grows out of it
    readonly property bool framed: Theme.barFrame
    readonly property bool across: from === "left" || from === "right"
    readonly property int fillet: 18
    // the button and its bar window, measured as the popup is placed
    property real itemX: 0
    property real itemY: 0
    property real winW: 0
    property real winH: 0
    readonly property real stripIn: Theme.barThickness

    // Tabs look: where it lies along the bar, so the tab widens to hold it
    readonly property var span: framed && Theme.barTabs && visible ? {
        owner: name,
        screen: anchorItem.QsWindow.window?.screen?.name ?? "",
        from: (across ? itemY + anchorItem.height / 2 - implicitHeight / 2 : itemX + anchorItem.width / 2 - implicitWidth / 2),
        to: (across ? itemY + anchorItem.height / 2 + implicitHeight / 2 : itemX + anchorItem.width / 2 + implicitWidth / 2)
    } : null
    onSpanChanged: {
        if (span)
            Bus.frameSpan = span;
        else if (Bus.frameSpan?.owner === name)
            Bus.frameSpan = null;
    }

    anchor.item: anchorItem
    anchor.onAnchoring: if (framed) {
        const p = anchorItem.mapToItem(null, 0, 0);
        const w = anchorItem.QsWindow.window;
        root.itemX = p.x;
        root.itemY = p.y;
        root.winW = w?.width ?? 0;
        root.winH = w?.height ?? 0;
    }
    anchor.rect.x: framed ? (from === "right" ? (winW - stripIn) - itemX : 0) : from === "right" ? -Theme.gap : 0
    anchor.rect.y: framed ? (from === "bottom" ? (winH - stripIn) - itemY : 0) : from === "bottom" ? -Theme.gap : 0
    anchor.rect.width: framed ? (from === "left" ? Math.max(1, stripIn - itemX) : from === "right" ? 1 : anchorItem.width)
        : anchorItem.width + (across ? Theme.gap : 0)
    anchor.rect.height: framed ? (from === "top" ? Math.max(1, stripIn - itemY) : from === "bottom" ? 1 : anchorItem.height)
        : anchorItem.height + (from === "top" || from === "bottom" ? Theme.gap : 0)
    anchor.edges: edge
    anchor.gravity: edge
    implicitWidth: cardWidth + (framed && !across ? 2 * fillet : 0)
    implicitHeight: column.implicitHeight + padding * 2 + (framed && across ? 2 * fillet : 0)
    color: "transparent"
    visible: open || surface.opacity > 0.01 || frameSurface.reveal > 0.01

    FrameSurface {
        id: frameSurface

        anchors.fill: parent
        visible: root.framed
        open: root.open && root.framed
        edge: root.from
        fillet: root.fillet
        cardHeight: root.across ? root.cardWidth : column.implicitHeight + root.padding * 2

        // a card opened by hover stays while the pointer is on it
        HoverHandler {
            enabled: root.open
            onHoveredChanged: Bus.cardHovered = hovered
        }
    }

    // (no focus grab while open by hover, so other bar buttons can swap it)
    HyprlandFocusGrab {
        active: root.open && !Bus.hoverCard
        windows: [root, root.anchorItem.QsWindow.window]
        onCleared: if (Bus.card === root.name) Bus.card = ""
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
