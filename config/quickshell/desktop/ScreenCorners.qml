import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Rounded screen corners (Prefs.screenCorners radius, 0 off): click-through
// black curves, hidden over fullscreen.
PanelWindow {
    id: root

    required property ShellScreen modelData
    readonly property real r: Prefs.screenCorners ?? 0

    screen: modelData
    visible: r > 0 && !Notifs.fullscreen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "auch-corners"
    WlrLayershell.layer: WlrLayer.Overlay

    component Corner: Shape {
        width: root.r
        height: root.r
        preferredRendererType: Shape.CurveRenderer

        // the square's outer corner, less a quarter circle centred inside
        ShapePath {
            fillColor: "black"
            strokeWidth: -1
            startX: 0
            startY: 0
            PathLine { x: root.r; y: 0 }
            PathArc { x: 0; y: root.r; radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: 0; y: 0 }
        }
    }

    Corner { x: 0; y: 0 }
    Corner { x: parent.width - width; y: 0; rotation: 90 }
    Corner { x: parent.width - width; y: parent.height - height; rotation: 180 }
    Corner { x: 0; y: parent.height - height; rotation: 270 }
}
