import QtQuick
import QtQuick.Shapes
import qs.common

// Material 3's expressive progress line: the filled part squiggles, the rest
// is a flat, faint track. `animate` lets the wave drift while it is on screen.
Item {
    id: root

    // 0–1.
    property real value: 0
    property color color: Theme.primary
    property real amplitude: 2.2
    property real wavelength: 14
    property real thickness: 3
    property bool animate: false
    property real phase: 0

    property real shown: Math.max(0, Math.min(1, value))
    readonly property real fillEnd: Math.max(thickness / 2, shown * (width - thickness))
    readonly property var wave: {
        const pts = [];
        const mid = height / 2;
        const step = 1.5;
        for (let x = thickness / 2; x <= fillEnd; x += step)
            pts.push(Qt.point(x, mid + amplitude * Math.sin(x / wavelength * 2 * Math.PI - phase)));
        if (pts.length < 2)
            pts.push(Qt.point(thickness / 2 + 0.5, mid));
        return pts;
    }

    implicitHeight: 10

    Behavior on shown {
        NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
    }

    NumberAnimation on phase {
        from: 0
        to: 2 * Math.PI
        duration: 1800
        loops: Animation.Infinite
        running: root.animate && root.visible
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            strokeWidth: root.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: root.wave
            }
        }

        ShapePath {
            strokeColor: root.fillEnd + 8 < root.width ? Theme.withAlpha(root.color, 0.22) : "transparent"
            strokeWidth: root.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: Math.min(root.width - root.thickness / 2, root.fillEnd + 8)
            startY: root.height / 2
            PathLine {
                x: root.width - root.thickness / 2
                y: root.height / 2
            }
        }
    }
}
