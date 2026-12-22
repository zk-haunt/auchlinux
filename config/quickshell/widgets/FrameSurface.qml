import QtQuick
import QtQuick.Shapes
import qs.common

// A card growing out of the bar's strip in the frame looks: the strip's
// colour, joined to it by two curved fillets, all one shape. It unrolls away
// from the bar and rolls back. `edge` is the bar's; what it holds goes in
// `body`, clipped to what's unrolled. Size: the card plus a fillet each side
// along the strip, `cardHeight` away from it.
Item {
    id: root

    property bool open: false
    property string edge: "top"
    property real cardHeight: 0
    property int fillet: 18
    property real radius: 26
    readonly property alias body: clipper
    // how far it's out (snap(): grow from another card's depth)
    property real snapped: -1
    readonly property real reveal: snapped >= 0 ? snapped : grow.value
    property real morphFrom: -1
    property real morphT: 1
    readonly property real shownHeight: morphFrom >= 0 ? morphFrom + (cardHeight - morphFrom) * morphT : cardHeight

    // open (1) or gone (0) at once
    function snap(v) {
        snapped = v;
        snapReset.restart();
    }

    // open at another card's depth, then grow to its own
    function growFrom(h) {
        morphFrom = h;
        morphT = 0;
        snap(1);
        morphAnim.restart();
    }

    onOpenChanged: {
        snapped = -1;
        snapReset.stop();
    }

    // the unrolling catches up with the snap
    Timer {
        id: snapReset
        interval: Theme.normal + 150
        onTriggered: root.snapped = -1
    }

    NumberAnimation {
        id: morphAnim
        target: root
        property: "morphT"
        from: 0
        to: 1
        duration: Theme.normal
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.emphasized
        onFinished: root.morphFrom = -1
    }

    readonly property bool across: edge === "left" || edge === "right"
    // the drawing's frame: along the strip, and away from it
    readonly property real along: across ? height : width
    readonly property real depth: Math.max(0, shownHeight * reveal)

    QtObject {
        id: grow

        property real value: root.open ? 1 : 0

        Behavior on value {
            NumberAnimation {
                duration: root.open ? Theme.normal + 100 : Theme.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.open ? Theme.emphasizedIn : Theme.emphasizedOut
            }
        }
    }

    // drawn as for a top bar, then turned to the bar's edge
    Item {
        width: root.along
        height: root.across ? root.width : root.height
        anchors.centerIn: parent
        rotation: root.edge === "bottom" ? 180 : root.edge === "left" ? -90 : root.edge === "right" ? 90 : 0

        Shape {
            id: shape

            readonly property real h: root.depth
            readonly property real f: Math.min(root.fillet, h)
            readonly property real r: Math.min(root.radius, Math.max(0, h - f), (width - 2 * root.fillet) / 2)
            readonly property real wide: width

            anchors.fill: parent
            visible: h > 0.5
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: Theme.frameFill
                strokeColor: "transparent"

                // along the strip, fillet to fillet
                startX: 0
                startY: 0
                PathLine { x: shape.wide; y: 0 }
                // the right fillet, into the card's side
                PathArc { x: shape.wide - root.fillet; y: shape.f; radiusX: root.fillet; radiusY: shape.f; direction: PathArc.Counterclockwise }
                PathLine { x: shape.wide - root.fillet; y: shape.h - shape.r }
                PathArc { x: shape.wide - root.fillet - shape.r; y: shape.h; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: root.fillet + shape.r; y: shape.h }
                PathArc { x: root.fillet; y: shape.h - shape.r; radiusX: shape.r; radiusY: shape.r }
                PathLine { x: root.fillet; y: shape.f }
                // the left fillet, back to the strip
                PathArc { x: 0; y: 0; radiusX: root.fillet; radiusY: shape.f; direction: PathArc.Counterclockwise }
            }
        }
    }

    // what it holds, clipped to the unrolled part (not turned)
    Item {
        id: clipper

        x: root.edge === "right" ? root.width - root.depth : root.across ? 0 : root.fillet
        y: root.edge === "bottom" ? root.height - root.depth : root.across ? root.fillet : 0
        width: root.across ? root.depth : root.width - 2 * root.fillet
        height: root.across ? root.height - 2 * root.fillet : root.depth
        clip: true
        visible: shape.visible
    }
}
