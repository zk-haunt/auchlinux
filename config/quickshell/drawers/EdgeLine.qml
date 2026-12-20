import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// What a hidden bar leaves (Ctrl+Escape; Settings → Appearance → "A line where it
// was", Prefs.edgeLine): a thin line at its edge with a short stretch of
// moving accent colours where the workspace in front sits among the others,
// sliding (with a little overshoot) when it changes, and filling the whole
// line on an empty workspace. Hovering thickens it; a click opens the
// launcher, the wheel steps through the workspaces. onmeds' bar and the
// Windows taskbar are the ones that hide.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property string edge: Style.onmeds ? Theme.barEdge : "bottom"
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property bool hiding: !Bus.barVisible && (Prefs.edgeLine ?? true) && (Style.onmeds || Style.current === "windows")

    readonly property var ids: {
        const s = new Set();
        for (let i = 1; i <= Prefs.workspaces; i++)
            s.add(i);
        for (const ws of Hyprland.workspaces.values)
            if (ws.id > 0 && (!ws.monitor || ws.monitor.name === root.modelData.name))
                s.add(ws.id);
        return Array.from(s).sort((a, b) => a - b);
    }
    readonly property var activeWs: Hyprland.workspaces.values.find(w => w.active && w.monitor?.name === root.modelData.name) ?? null
    readonly property int index: Math.max(0, ids.indexOf(activeWs?.id ?? -1))
    readonly property bool empty: (activeWs?.toplevels?.values?.length ?? 0) === 0

    function go(by) {
        const i = index + by;
        if (i >= 0 && i < ids.length)
            Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.focus({ workspace = ${ids[i]} })` : `workspace ${ids[i]}`);
    }

    screen: modelData
    visible: hiding
    anchors {
        top: edge !== "bottom"
        bottom: edge !== "top"
        left: edge !== "right"
        right: edge !== "left"
    }
    implicitHeight: vertical ? 0 : 10
    implicitWidth: vertical ? 10 : 0
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "auch-edgeline"
    WlrLayershell.layer: WlrLayer.Top

    Item {
        id: track

        property real thick: hover.hovered ? 7 : 3
        readonly property real length: root.vertical ? parent.height : parent.width
        readonly property real seg: root.empty ? length : length / Math.max(1, root.ids.length)
        readonly property real at: root.empty ? 0 : seg * root.index

        anchors.fill: parent

        Behavior on thick {
            NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2 }
        }

        Rectangle {
            x: root.vertical ? (root.edge === "left" ? 0 : parent.width - width) : 0
            y: root.vertical ? 0 : (root.edge === "top" ? 0 : parent.height - height)
            width: root.vertical ? track.thick : parent.width
            height: root.vertical ? parent.height : track.thick
            color: Theme.withAlpha(Theme.text, 0.12)
        }

        FlowFill {
            x: root.vertical ? (root.edge === "left" ? 0 : parent.width - width) : track.at
            y: root.vertical ? track.at : (root.edge === "top" ? 0 : parent.height - height)
            width: root.vertical ? track.thick : track.seg
            height: root.vertical ? track.seg : track.thick
            radius: track.thick / 2
            running: root.visible
            a: Theme.primary
            b: Theme.tertiary
            c: Theme.secondary

            Behavior on x {
                NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
            }
            Behavior on y {
                NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
            }
            Behavior on width {
                NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
            }
            Behavior on height {
                NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
            }
        }

        HoverHandler {
            id: hover
        }

        TapHandler {
            onTapped: Bus.toggleCard("launcher")
        }

        WheelHandler {
            onWheel: event => root.go(event.angleDelta.y > 0 ? -1 : 1)
        }
    }
}
