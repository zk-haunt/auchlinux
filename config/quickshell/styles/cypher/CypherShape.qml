import QtQuick
import QtQuick.Shapes
import "cy.js" as C

// The cypher style's frame, used instead of every rounded rectangle: the top
// left and both bottom corners cut off, and (with `notch`) a small notch
// pressed into the top edge's middle.
Shape {
    id: s

    property color fill: C.panel
    property color stroke: C.red
    property real strokeWidth: 1
    property real cut: C.cut
    // the notch's width (0: none)
    property real notch: 0
    readonly property real h: 0.5

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: s.fill
        strokeColor: s.stroke
        strokeWidth: s.strokeWidth
        joinStyle: ShapePath.MiterJoin

        startX: s.cut
        startY: s.h

        PathLine { x: s.notch > 0 ? (s.width - s.notch) / 2 : s.width - s.h; y: s.h }
        PathLine { x: s.notch > 0 ? (s.width - s.notch) / 2 + 5 : s.width - s.h; y: s.notch > 0 ? 5 : s.h }
        PathLine { x: s.notch > 0 ? (s.width + s.notch) / 2 - 5 : s.width - s.h; y: s.notch > 0 ? 5 : s.h }
        PathLine { x: s.notch > 0 ? (s.width + s.notch) / 2 : s.width - s.h; y: s.h }
        PathLine { x: s.width - s.h; y: s.h }
        PathLine { x: s.width - s.h; y: s.height - s.cut }
        PathLine { x: s.width - s.cut; y: s.height - s.h }
        PathLine { x: s.cut; y: s.height - s.h }
        PathLine { x: s.h; y: s.height - s.cut }
        PathLine { x: s.h; y: s.cut }
        PathLine { x: s.cut; y: s.h }
    }
}
