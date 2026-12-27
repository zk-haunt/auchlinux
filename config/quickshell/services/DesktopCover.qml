pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Which monitors' desktops are covered by a tiled or fullscreen window
// (after iNiR's widget power manager, our own code): desktop widgets there
// pause their timers and stats stop being read for them.
Singleton {
    id: root

    // the covered monitors' names
    readonly property var covered: {
        const out = [];
        for (const ws of Hyprland.workspaces.values) {
            if (!ws.active || !ws.monitor)
                continue;
            const busy = Hyprland.toplevels.values.some(t => {
                const o = t.lastIpcObject ?? {};
                const on = (t.workspace?.id ?? o.workspace?.id) === ws.id;
                return on && (o.floating === false || (o.fullscreen ?? 0) > 0);
            });
            if (busy)
                out.push(ws.monitor.name);
        }
        return out;
    }
    readonly property bool everyCovered: Quickshell.screens.length > 0 && Quickshell.screens.every(s => covered.includes(s.name))

    function isCovered(name) {
        return covered.includes(name);
    }

    // a window floated, made fullscreen or moved: ask its details again
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["changefloatingmode", "fullscreen", "openwindow", "closewindow", "movewindow", "movewindowv2"].includes(event.name))
                refresh.restart();
        }
    }

    Timer {
        id: refresh
        interval: 300
        onTriggered: Hyprland.refreshToplevels()
    }
}
