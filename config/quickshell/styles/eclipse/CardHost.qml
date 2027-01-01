import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.cards
import qs.common
import qs.mixer
import qs.styles.eclipse.Core.Services as Eclipse
import qs.timer
import qs.widgets

// The desktop's bar cards in the eclipse style. Onmeds drops them from its
// own bar (bar/BarContent.qml), which isn't up here; this drops them from
// Eclipse's island instead, on the focused screen, growing out of it as
// Eclipse's own panels do (widgets/MorphSurface.qml), in Eclipse's colours
// (Style.chromeLook). A card opens here when Bus.card names it, so an
// Eclipse widget Style.qml's `taken` map hands to one of these opens it.
//
//   timer     the timer, stopwatch and pomodoro (Eclipse's Pomodoro)
//   controls  the quick settings (Eclipse's Control Center; with the Convex
//             bar, in its right drawer: ConvexDesktop.qml)
//   media     the music (Eclipse's Music)
//   system    the system stats (Eclipse's System Usage)
//   mixer, hub  what the controls card opens (the volume mixer, the tools)
//   calendar  the clock's card (Eclipse's Calendar), also its To Do tab:
//             Super+Ctrl+N (`auch-shell.sh todo`); with the Convex bar, in
//             its centre (AppState.centreCard), as the scripts' menus are
//
// All are DropPanels (windows of their own, not popups): nothing hangs off
// a bar window of this shell here.
Scope {
    id: root

    readonly property string monitorName: Hyprland.focusedMonitor?.name ?? ""

    // Where Eclipse's island is: the size the cards grow from, and the
    // window their focus grab leaves alone. It takes no clicks and draws
    // nothing.
    PanelWindow {
        screen: Quickshell.screens.find(s => s.name === root.monitorName) ?? Quickshell.screens[0]
        anchors.top: true
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: island.width
        implicitHeight: island.height
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "eclipse-anchor"
        WlrLayershell.layer: WlrLayer.Top

        Item {
            id: island

            width: Style.chromeLook?.pillW || 180
            height: Style.chromeLook?.pillH || 34
        }
    }

    DropPanel {
        id: timerPanel

        anchorItem: island
        monitorName: root.monitorName
        name: "timer"
        cardWidth: 420

        Loader {
            width: parent.width
            active: timerPanel.live
            sourceComponent: TimerCard {}
        }
    }

    DropPanel {
        id: controlsPanel

        anchorItem: island
        monitorName: root.monitorName
        name: "controls"
        // wider with more cells across, as onmeds' (bar/BarContent.qml)
        cardWidth: 440 + (Math.max(4, Math.min(6, Prefs.quickCols)) - 4) * 74

        Loader {
            width: parent.width
            active: controlsPanel.live
            sourceComponent: Controls {}
        }
    }

    DropPanel {
        id: mediaPanel

        anchorItem: island
        monitorName: root.monitorName
        name: "media"
        cardWidth: 460

        Loader {
            width: parent.width
            active: mediaPanel.live
            sourceComponent: Music {}
        }
    }

    DropPanel {
        id: systemPanel

        anchorItem: island
        monitorName: root.monitorName
        name: "system"
        cardWidth: 520

        Loader {
            width: parent.width
            active: systemPanel.live
            sourceComponent: SystemStats {}
        }
    }

    DropPanel {
        id: plannerPanel

        anchorItem: island
        monitorName: root.monitorName
        // a name no card has while the Convex bar's centre has it
        name: Eclipse.AppState.convexUp ? "calendar@convex" : "calendar"
        cardWidth: (planner.item?.implicitWidth ?? 600) + 36

        Loader {
            id: planner

            width: parent.width
            active: plannerPanel.live
            sourceComponent: Planner {}
        }
    }

    DropPanel {
        id: mixerPanel

        anchorItem: island
        monitorName: root.monitorName
        name: "mixer"
        cardWidth: 460

        Loader {
            width: parent.width
            active: mixerPanel.live
            sourceComponent: Mixer {}
        }
    }

    DropPanel {
        id: hubPanel

        anchorItem: island
        monitorName: root.monitorName
        name: "hub"
        cardWidth: 520

        Loader {
            width: parent.width
            active: hubPanel.live
            sourceComponent: ToolHub {}
        }
    }
}
