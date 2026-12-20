import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The bar, one per monitor, at Theme.barEdge (Settings → Appearance: top unless
// moved). Its look comes from Settings → Appearance too, after end-4's:
//   corners  "float": islands 8 px off the edge (the window itself is
//            transparent, only the islands draw); "rect": one rectangle with
//            square corners round them, floating off the edge as they do;
//            "frame": a strip against the edge going on as a thin border round
//            the screen (desktop/Frame.qml); "tabs": after eclipse's Convex
//            bar (the Eclipse style's), the frame with the strip only a thin
//            band and a tab hanging under each group, flared where it joins
//            (ConvexStrip.qml); the middle tab carries the dynamic island, so
//            the volume and the rest open out of it
//   groups   "pills": each group an island; "lines": one surface, thin lines
//            between the groups (Theme.barStrip)
// It keeps its strip free of windows (the zone is its thickness, and for
// floating islands Hyprland adds the margin). With auto-hide it keeps
// nothing: it slides off its edge and comes back while the pointer touches
// that edge (a 2 px window there), rests on it, or one of its cards is open.
//
// Layer namespace "auch-bar": hyprland/workflows.lua blurs it (the islands are
// slightly see-through).
Scope {
    id: root

    required property ShellScreen modelData

    readonly property string edge: Theme.barEdge
    readonly property bool vertical: Theme.barVertical
    readonly property bool flush: Theme.barFlush
    readonly property int thickness: Theme.barThickness

    // Rect (shown as Boxer) squares the windows too, with a thinner border;
    // the others keep them round (hypr/scripts/look/window-shape.sh;
    // hyprland/workflows.lua reads it). Run from the first screen's bar only.
    readonly property string windowShape: Theme.barSquare ? "square" : "round"
    onWindowShapeChanged: if (root.modelData === Quickshell.screens[0])
        Quickshell.execDetached([Paths.script("look/window-shape.sh"), windowShape])

    // Quickshell sends a layer window's margins only when it is shown, never
    // a change after: a bar made before the settings were read kept the
    // floating look's 8 px and 10 px off the edges in Rect, Frame and Tabs.
    // So the window is put away and shown again whenever its margins change.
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
        interval: 700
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
        // floating: 8 px off its edge, 10 px in from the two beside it;
        // a strip sits right against the edges
        margins {
            top: root.flush ? 0 : root.edge === "top" ? Theme.barMarginTop : Theme.barMarginSide
            bottom: root.flush ? 0 : root.edge === "bottom" ? Theme.barMarginTop : Theme.barMarginSide
            left: root.flush ? 0 : root.edge === "left" ? Theme.barMarginTop : Theme.barMarginSide
            right: root.flush ? 0 : root.edge === "right" ? Theme.barMarginTop : Theme.barMarginSide
        }
        implicitHeight: root.vertical ? 0 : root.thickness
        implicitWidth: root.vertical ? root.thickness : 0
        // a mode given at creation may not take (see styles/pacman/Dock.qml):
        // Normal first, Ignore a moment later when it hides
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

        // fades when idle (Settings → Appearance → Fade when idle)
        IdleFader {
            target: bar.contentItem
        }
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

            // one surface behind it all: against the edge, or the islands
            // made one with lines between them
            Rectangle {
                anchors.fill: parent
                visible: Theme.barStrip && !Theme.barTabs
                radius: root.flush || Theme.barSquare ? 0 : Math.min(width, height) / 2
                color: Theme.islandFill
                border.color: root.flush || Theme.barSquare ? "transparent" : Theme.islandBorder
                border.width: 1
            }

            // the tabs look: the band and a tab under each group, the start
            // and end tabs easing as their groups change width (the middle
            // one follows the island, which has its own spring)
            ConvexStrip {
                id: convex

                readonly property real m: (root.thickness - Theme.barHeight) / 2
                readonly property real pad: 10
                property real startTo: m + content.startTo + pad + flare
                property real endFrom: m + content.endFrom - pad - flare
                // a card dropping from the bar (Bus.frameSpan): a tab as wide
                // as it and its fillets, with room for the tab's own feet, so
                // the card hangs from a flat edge; it opens out from the
                // card's middle and folds back there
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
                // OLED care: a pixel's shift now and then (services/Bedtime.qml)
                transform: Translate {
                    x: Bedtime.shift.x
                    y: Bedtime.shift.y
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
