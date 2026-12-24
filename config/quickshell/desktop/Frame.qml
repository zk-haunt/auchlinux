import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Frame (Settings > Appearance > Corners: Frame; after Caelestia): onmeds'
// bar strip continues round the screen with a rounded inner edge. One
// click-through window draws it; thin ones on the other edges reserve space.
// Hidden with the bar, on auto-hide and under fullscreen. Animates in like
// eclipse's. Follows the bar's position.
Scope {
    id: root

    required property ShellScreen modelData

    readonly property bool on: Theme.barFrame && Bus.barVisible && !Prefs.barAutoHide && !Notifs.fullscreen
    readonly property int w: Theme.frameWidth
    readonly property int r: Theme.frameRadius
    // 0 gone, 1 there: how far it has come in
    property real grow: on ? 1 : 0
    Behavior on grow {
        NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
    }
    // how deep the frame is at each edge: the bar's strip at its own
    function depth(edge) {
        return edge === Theme.barEdge ? Theme.barThickness : root.w;
    }

    PanelWindow {
        screen: root.modelData
        visible: root.on || root.grow > 0
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "auch-frame"
        WlrLayershell.layer: WlrLayer.Top

        Shape {
            id: ring

            // how far past the border the hole still reaches while it comes in
            readonly property real off: (1 - root.grow) * 28
            readonly property real t: root.depth("top") - off
            readonly property real b: root.depth("bottom") - off
            readonly property real l: root.depth("left") - off
            readonly property real rr: root.depth("right") - off
            readonly property real iw: width - l - rr
            readonly property real ih: height - t - b
            // the bar draws its own strip: the frame starts past it
            readonly property real ox: Theme.barEdge === "left" ? root.depth("left") : 0
            readonly property real oy: Theme.barEdge === "top" ? root.depth("top") : 0
            readonly property real ox2: Theme.barEdge === "right" ? width - root.depth("right") : width
            readonly property real oy2: Theme.barEdge === "bottom" ? height - root.depth("bottom") : height

            anchors.fill: parent
            opacity: root.grow
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: Theme.frameFill
                strokeColor: "transparent"
                fillRule: ShapePath.OddEvenFill

                // the screen, but the bar's strip
                startX: ring.ox
                startY: ring.oy
                PathLine { x: ring.ox2; y: ring.oy }
                PathLine { x: ring.ox2; y: ring.oy2 }
                PathLine { x: ring.ox; y: ring.oy2 }
                PathLine { x: ring.ox; y: ring.oy }

                // the hole: a rounded rectangle inside the border
                PathMove { x: ring.l + root.r; y: ring.t }
                PathLine { x: ring.l + ring.iw - root.r; y: ring.t }
                PathArc { x: ring.l + ring.iw; y: ring.t + root.r; radiusX: root.r; radiusY: root.r }
                PathLine { x: ring.l + ring.iw; y: ring.t + ring.ih - root.r }
                PathArc { x: ring.l + ring.iw - root.r; y: ring.t + ring.ih; radiusX: root.r; radiusY: root.r }
                PathLine { x: ring.l + root.r; y: ring.t + ring.ih }
                PathArc { x: ring.l; y: ring.t + ring.ih - root.r; radiusX: root.r; radiusY: root.r }
                PathLine { x: ring.l; y: ring.t + root.r }
                PathArc { x: ring.l + root.r; y: ring.t; radiusX: root.r; radiusY: root.r }
            }
        }
    }

    // the room the border takes at the other three edges
    Variants {
        model: ["top", "bottom", "left", "right"].filter(e => e !== Theme.barEdge)

        PanelWindow {
            required property string modelData

            screen: root.modelData
            visible: root.on
            anchors {
                top: modelData !== "bottom"
                bottom: modelData !== "top"
                left: modelData !== "right"
                right: modelData !== "left"
            }
            implicitWidth: modelData === "left" || modelData === "right" ? 1 : 0
            implicitHeight: modelData === "top" || modelData === "bottom" ? 1 : 0
            exclusiveZone: root.w
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "frame-room"
            // overlay layer: on the bottom layer they pushed the bar's strip in; harmless
            // here (invisible, no clicks)
            WlrLayershell.layer: WlrLayer.Overlay
        }
    }
}
