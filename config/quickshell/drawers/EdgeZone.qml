import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common

// Where an edge drawer comes from: a 2 px strip down a screen edge (between
// bar and bottom, clear of corners). Resting Prefs.edgeDelay ms opens it
// (closes on leaving); a click opens it until a click elsewhere or Esc.
// An item in the desktop's window (a window costs ~16 MB), so it only sees
// the pointer where no window is. With windows on the workspace the rest
// must last at least 2 s (stops accidental opens next to app sidebars).
// Onmeds opens EdgeDrawer; other styles their own panel (Bus.drawerTarget).
Item {
    id: root

    property string side: "left"
    property string screenName: ""
    readonly property string kind: side === "left" ? Prefs.edgeLeft : Prefs.edgeRight
    // not on the bar's edge, while a panel is open, or locked
    readonly property bool live: (kind === "controls" || kind === "inbox") && Theme.barEdge !== side && Bus.card === "" && !Bus.locked
    // windows on this screen's workspace
    readonly property bool busy: (Hyprland.monitors.values.find(m => m.name === screenName)?.activeWorkspace?.toplevels?.values?.length ?? 0) > 0

    // (Bus.show routes it per style)
    function pull(byHover) {
        dwell.stop();
        Bus.drawerScreen = screenName;
        Bus.drawerHover = byHover;
        Bus.show("drawer-" + side);
    }

    x: side === "left" ? 0 : parent.width - width
    y: Theme.inset("top") + 40
    width: 2
    height: Math.max(0, parent.height - y - Theme.inset("bottom") - 40)
    visible: live

    onLiveChanged: dwell.stop()

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onEntered: dwell.restart()
        onExited: dwell.stop()
        onPressed: root.pull(false)
    }

    Timer {
        id: dwell
        interval: root.busy ? Math.max(2000, Prefs.edgeDelay) : Math.max(100, Prefs.edgeDelay)
        onTriggered: root.pull(true)
    }

    // the desktop window's input mask for it (unless the right-click menu takes
    // the whole desktop)
    readonly property Region area: Region {
        item: root
    }
}
