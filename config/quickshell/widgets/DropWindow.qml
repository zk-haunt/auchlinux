import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common

// The window for a card you type in, under the bar's middle: the
// launcher, calculator, clipboard, pickers, file finder, window info. The
// card is `cardView` (it draws its own surface). Floating looks: under the
// bar with a gap. Frame looks: a FrameSurface unrolls it from the strip.
// onmeds and eclipse: a MorphSurface grows it out of the bar's middle.
PanelWindow {
    id: root

    required property ShellScreen modelData
    property bool open: false
    // the card: a view with `open` and `bare`
    property Item cardView: null
    // gone at once on close (the capture card: a screenshot follows)
    property bool instantClose: false

    // on this screen: the only one, or the focused one
    readonly property bool onScreen: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    readonly property bool framed: Theme.barFrame
    // the edge it floats from when not hanging
    property string floatEdge: "top"
    readonly property string from: framed ? Theme.flyoutEdge : floatEdge
    readonly property bool across: from === "left" || from === "right"
    readonly property int fillet: 18
    readonly property bool morphs: !framed && Style.morphs

    // Tabs look: where it lies along the bar
    readonly property var span: framed && Theme.barTabs && visible ? {
        owner: WlrLayershell.namespace + "@" + modelData.name,
        screen: modelData.name,
        from: across ? (modelData.height - implicitHeight) / 2 : (modelData.width - implicitWidth) / 2,
        to: across ? (modelData.height + implicitHeight) / 2 : (modelData.width + implicitWidth) / 2
    } : null
    onSpanChanged: {
        if (span)
            Bus.frameSpan = span;
        else if (Bus.frameSpan?.owner === WlrLayershell.namespace + "@" + modelData.name)
            Bus.frameSpan = null;
    }

    screen: modelData
    visible: open || (!instantClose && (framed ? frameSurface.reveal > 0.01 : morphs ? morph.grown > 0.001 : (cardView?.opacity ?? 0) > 0.01))
    anchors.top: from === "top"
    anchors.bottom: from === "bottom"
    anchors.left: from === "left"
    anchors.right: from === "right"
    // floating: clear of the bars plus a gap; hanging: against the strip
    exclusionMode: framed ? ExclusionMode.Ignore : ExclusionMode.Normal
    margins.top: framed ? Theme.inset("top") : Theme.gap
    margins.bottom: framed ? Theme.inset("bottom") : from === "bottom" ? Theme.gap : 0
    margins.left: framed ? Theme.inset("left") : 0
    margins.right: framed ? Theme.inset("right") : 0
    implicitWidth: (cardView?.width ?? 0) + (framed && !across ? 2 * fillet : 0)
    implicitHeight: (cardView?.height ?? 0) + (framed && across ? 2 * fillet : 0)
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    FrameSurface {
        id: frameSurface

        anchors.fill: parent
        visible: root.framed
        open: root.open && root.framed
        edge: root.from
        fillet: root.fillet
        cardHeight: root.cardView ? (root.across ? root.cardView.width : root.cardView.height) : 0
    }

    // the surface that grows the card out of a pill
    MorphSurface {
        id: morph

        visible: root.morphs
        open: root.open && root.morphs
        morphs: root.morphs
        from: root.from
        startW: Style.chromeLook?.pillW || 200
        startH: Style.chromeLook?.pillH || Theme.barHeight
        cornerRadius: root.cardView?.radius ?? Theme.box(28)

        // the card, staying put while the surface grows round it
        Item {
            id: morphBody

            x: -morph.x
            y: -morph.y
            width: root.width
            height: root.height
            opacity: morph.contentIn
            scale: 0.94 + 0.06 * morph.contentIn
            transformOrigin: root.from === "bottom" ? Item.Bottom : Item.Top
        }
    }

    // hanging or morphing: the card goes in bare
    Binding {
        target: root.cardView
        property: "parent"
        value: root.framed ? frameSurface.body : morphBody
        when: (root.framed || root.morphs) && root.cardView !== null
    }
    Binding {
        target: root.cardView
        property: "bare"
        value: true
        when: (root.framed || root.morphs) && root.cardView !== null
    }
}
