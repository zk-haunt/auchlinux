import QtQuick
import QtQuick.Shapes
import qs.common

// The background of a side panel in the frame look (left sidebar, phone
// panel): the frame's colour out to `depth`, joined to the strip and bottom
// border by curved fillets, so the panel seems pulled out of the border.
// `mirrored` puts it on the right.
Item {
    id: root

    // how far out it is, px from the side border
    property real depth: 0
    property int fillet: 18
    property bool mirrored: false

    Shape {
        id: shape

        readonly property real d: Math.max(0, root.depth)
        readonly property real f: Math.min(root.fillet, d)
        readonly property real tall: height

        anchors.fill: parent
        visible: d > 0.5
        preferredRendererType: Shape.CurveRenderer
        transform: Scale {
            origin.x: shape.width / 2
            xScale: root.mirrored ? -1 : 1
        }

        ShapePath {
            fillColor: Theme.frameFill
            strokeColor: "transparent"

            // along the strip, out to the top fillet
            startX: 0
            startY: 0
            PathLine { x: shape.d + shape.f; y: 0 }
            // the top fillet, into the panel's side
            PathArc { x: shape.d; y: root.fillet; radiusX: shape.f; radiusY: root.fillet; direction: PathArc.Counterclockwise }
            PathLine { x: shape.d; y: shape.tall - root.fillet }
            // the bottom fillet, out along the bottom border
            PathArc { x: shape.d + shape.f; y: shape.tall; radiusX: shape.f; radiusY: root.fillet; direction: PathArc.Counterclockwise }
            PathLine { x: 0; y: shape.tall }
            PathLine { x: 0; y: 0 }
        }
    }
}
