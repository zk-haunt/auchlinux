import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The bar, one per monitor, at Theme.barEdge. Its look (Settings →
// Appearance, after end-4's):
//   corners  "float" (islands off the edge), "rect" (one floating square
//            rectangle), "frame" (a strip that carries on round the screen),
//            "tabs" (after eclipse's Convex: a thin band with a tab under
//            each group, the middle one the dynamic island)
//   groups   "pills" (each group an island) or "lines" (one surface)
// It reserves its room, except with auto-hide: then it slides away and comes
// back while the pointer touches the edge or one of its cards is open.
// Layer "auch-bar" is blurred by hyprland/workflows.lua.
Scope {
    id: root

    required property ShellScreen modelData

    readonly property string edge: Theme.barEdge
    readonly property bool vertical: Theme.barVertical
    readonly property bool flush: Theme.barFlush
    readonly property int thickness: Theme.barThickness

    // Rect squares the windows too (look/window-shape.sh); run from the first
    // screen's bar only
    readonly property string windowShape: Theme.barSquare ? "square" : "round"
    onWindowShapeChanged: if (root.modelData === Quickshell.screens[0])
        Quickshell.execDetached([Paths.script("look/window-shape.sh"), windowShape])

    // Quickshell applies a layer window's margins only when it is shown, so
    // the window is re-shown whenever they change
    readonly property string marginKey: [flush, edge, Theme.barMarginTop, Theme.barMarginSide].join()
    property bool remapping: false
    onMarginKeyChanged: {
        remapping = true;
        remap.restart();
    }
    Timer {
        id: remap
        interval: 30
        onTriggered: root.remapping = false
    }

    // ── Auto-hide ─────────────────────────────────────────────────────────
    readonly property bool autoHide: Prefs.barAutoHide
    property bool edgeHover: false
    readonly property bool cardHere: Bus.card !== "" && (Quickshell.screens.length === 1 || Bus.cardScreen === modelData.name)
    readonly property bool wanted: !autoHide || edgeHover || barHover.hovered || cardHere
    property bool revealed: true

    onWantedChanged: {
        if (wanted) {
            hideLater.stop();
            revealed = true;
        } else {
            hideLater.restart();
        }
    }

    Timer {
        id: hideLater
        interval: Prefs.autoHideAfter || 700
        onTriggered: root.revealed = false
    }

    PanelWindow {
        id: bar

        screen: root.modelData
        anchors {
            top: root.edge !== "bottom"
            bottom: root.edge !== "top"
            left: root.edge !== "right"
            right: root.edge !== "left"
        }
        // floating: 8 px off its edge, 10 px from the sides; a strip sits flush
        margins {
            top: root.flush ? 0 : root.edge === "top" ? Theme.barMarginTop : Theme.barMarginSide
            bottom: root.flush ? 0 : root.edge === "bottom" ? Theme.barMarginTop : Theme.barMarginSide
            left: root.flush ? 0 : root.edge === "left" ? Theme.barMarginTop : Theme.barMarginSide
            right: root.flush ? 0 : root.edge === "right" ? Theme.barMarginTop : Theme.barMarginSide
        }
        implicitHeight: root.vertical ? 0 : root.thickness
        implicitWidth: root.vertical ? root.thickness : 0
        // Normal first, Ignore a moment later (a mode set at creation may not take)
        property bool surfaced: false
        Timer {
            interval: 150
            running: true
            onTriggered: bar.surfaced = true
        }
        exclusionMode: root.autoHide && bar.surfaced ? ExclusionMode.Ignore : ExclusionMode.Normal
        exclusiveZone: root.thickness
        color: "transparent"
        visible: Bus.barVisible && !root.remapping && (root.revealed || slide.running || slideX.running)
        // only the bar itself takes clicks
        mask: Region {
            item: strip
        }
        WlrLayershell.namespace: "auch-bar"
        WlrLayershell.layer: WlrLayer.Top

        Item {
            id: strip

            // the bar proper: `thickness` deep along its edge
            x: root.edge === "right" ? parent.width - width : 0
            y: root.edge === "bottom" ? parent.height - height : 0
            width: root.vertical ? root.thickness : parent.width
            height: root.vertical ? parent.height : root.thickness

            // off its edge while auto-hidden
            transform: Translate {
                readonly property real away: root.thickness + Theme.barMarginTop
                x: root.revealed ? 0 : root.edge === "left" ? -away : root.edge === "right" ? away : 0
                y: root.revealed ? 0 : root.edge === "top" ? -away : root.edge === "bottom" ? away : 0
                Behavior on x {
                    NumberAnimation { id: slideX; duration: Theme.normal; easing.type: Easing.OutCubic }
                }
                Behavior on y {
                    NumberAnimation { id: slide; duration: Theme.normal; easing.type: Easing.OutCubic }
                }
            }

            HoverHandler {
                id: barHover
                onHoveredChanged: Bus.barHovered = hovered
            }

            // one surface behind it all (strip or lines look)
            Rectangle {
                anchors.fill: parent
                visible: Theme.barStrip && !Theme.barTabs
                radius: root.flush || Theme.barSquare ? 0 : Math.min(width, height) / 2
                color: Theme.islandFill
                border.color: root.flush || Theme.barSquare ? "transparent" : Theme.islandBorder
                border.width: 1
            }

            // the tabs look: the band and a tab under each group
            ConvexStrip {
                id: convex

                readonly property real m: (root.thickness - Theme.barHeight) / 2
                readonly property real pad: 10
                property real startTo: m + content.startTo + pad + flare
                property real endFrom: m + content.endFrom - pad - flare
                // under an open card: a tab as wide as the card, so it hangs from a flat
                // edge
                readonly property var span: Bus.frameSpan && Bus.frameSpan.screen === root.modelData.name ? Bus.frameSpan : null
                property real spanMid: length / 2
                onSpanChanged: if (span) spanMid = (span.from + span.to) / 2
                property real spanFrom: span ? span.from - flare - foot - 4 : spanMid
                property real spanTo: span ? span.to + flare + foot + 4 : spanMid

                anchors.fill: parent
                visible: Theme.barTabs
                edge: root.edge
                depth: root.thickness
                band: Theme.frameWidth
                fill: Theme.frameFill
                tabs: [[0, startTo], [m + content.middleFrom - pad - flare, m + content.middleTo + pad + flare], [spanFrom, spanTo], [endFrom, length]]

                Behavior on startTo {
                    enabled: convex.visible
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }
                Behavior on endFrom {
                    enabled: convex.visible
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }
                Behavior on spanFrom {
                    enabled: convex.visible
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }
                Behavior on spanTo {
                    enabled: convex.visible
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }
            }

            BarContent {
                id: content
                anchors.fill: parent
                anchors.margins: (root.thickness - Theme.barHeight) / 2
                monitorName: root.modelData.name
                // OLED care: a pixel's shift now and then
                transform: Translate {
                    x: Wellbeing.shift.x
                    y: Wellbeing.shift.y
                }
            }
        }
    }

    // auto-hide's catch: 2 px along the bar's edge
    PanelWindow {
        screen: root.modelData
        visible: Bus.barVisible && root.autoHide
        anchors {
            top: root.edge !== "bottom"
            bottom: root.edge !== "top"
            left: root.edge !== "right"
            right: root.edge !== "left"
        }
        implicitHeight: root.vertical ? 0 : 2
        implicitWidth: root.vertical ? 2 : 0
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "auch-bar-edge"
        WlrLayershell.layer: WlrLayer.Top

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onContainsMouseChanged: root.edgeHover = containsMouse
        }
    }
}
