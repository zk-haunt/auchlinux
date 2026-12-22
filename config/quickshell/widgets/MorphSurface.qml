import QtQuick
import qs.common

// The surface of a card dropping from the bar, filling its window.
// `morphs` (onmeds and eclipse): it grows from the bar button's pill
// (`startW` x `startH`) into the card, as Eclipse's island panels do; the
// content (`contentIn`) fades in after 20 % and is gone by 40 % on close.
// Keep content at the card's full size so it stays put while this grows.
// Otherwise it fades in, sliding 10 px from the bar.
Rectangle {
    id: root

    property bool open: false
    property bool morphs: false
    // the bar's edge: top, bottom, left or right
    property string from: "top"
    property real startW: 0
    property real startH: 0
    property real cornerRadius: Theme.box(28)

    property real grown: open ? 1 : 0
    Behavior on grown {
        enabled: root.morphs
        NumberAnimation {
            duration: root.open ? Theme.slow : Theme.normal
            easing.type: root.open ? Easing.OutQuint : Easing.OutCubic
        }
    }
    readonly property real contentIn: !morphs ? 1 : Math.max(0, Math.min(1, open ? (grown - 0.2) / 0.8 : (grown - 0.4) / 0.6))
    readonly property real sw: Math.min(parent.width, startW)
    readonly property real sh: Math.min(parent.height, startH)

    width: morphs ? sw + (parent.width - sw) * grown : parent.width
    height: morphs ? sh + (parent.height - sh) * grown : parent.height
    x: !morphs ? 0 : from === "right" ? parent.width - width : from === "left" ? 0 : (parent.width - width) / 2
    y: !morphs ? 0 : from === "bottom" ? parent.height - height : from === "top" ? 0 : (parent.height - height) / 2
    radius: morphs ? sh / 2 + (cornerRadius - sh / 2) * grown : cornerRadius
    color: Theme.cardFill
    border.color: Theme.islandBorder
    border.width: 1
    clip: morphs
    opacity: morphs ? Math.min(1, grown / 0.2) : open ? 1 : 0

    transform: Translate {
        x: root.open || root.morphs ? 0 : root.from === "left" ? -10 : root.from === "right" ? 10 : 0
        y: root.open || root.morphs ? 0 : root.from === "bottom" ? 10 : root.from === "top" ? -10 : 0
        Behavior on x {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        }
        Behavior on y {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
        }
    }
    Behavior on opacity {
        enabled: !root.morphs
        NumberAnimation { duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
    }
}
