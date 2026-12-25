import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services

// Crosshair overlay (after iNiR, our own code) for games without one. Toggled
// in the game bar or `qs ipc call bar crosshair`; Prefs.crosshair* style it.
// Focused monitor, games only unless "Always": game mode on, or a fullscreen
// game in front (Steam, Proton/Wine, gamescope...). Takes no input.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    // (the game bar draws its own while open)
    // front window looks like a game, by app id
    readonly property string front: ToplevelManager.activeToplevel?.appId ?? ""
    readonly property bool gameInFront: /^(steam_app_\d+|gamescope|.*\.exe|.*minecraft.*|osu!?|retroarch|.*proton.*|.*wine.*|lutris.*|heroic.*|bottles.*)$/i.test(front)
    readonly property bool wanted: Prefs.crosshair && here && (Prefs.crosshairAlways || Bus.minimal || (Notifs.fullscreen && gameInFront)) && Bus.card !== "gamebar"
    screen: modelData
    visible: wanted
    implicitWidth: mark.implicitWidth
    implicitHeight: mark.implicitHeight
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // no anchors: centred
    mask: Region {}
    WlrLayershell.namespace: "auch-crosshair"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    CrosshairMark {
        id: mark
        anchors.centerIn: parent
    }

    // The crosshair: cross, T, dot or ring with a thin dark edge. Centred on this item.
    // Used by the overlay and the game bar's preview.
    component CrosshairMark: Item {
        id: root

        readonly property int size: Math.max(8, Math.min(80, Prefs.crosshairSize))
        readonly property string kind: ["cross", "t", "dot", "circle"].includes(Prefs.crosshairStyle) ? Prefs.crosshairStyle : "cross"
        readonly property color ink: Prefs.crosshairColor || "#3cff7a"
        readonly property color edge: Qt.rgba(0, 0, 0, 0.75)
        readonly property int thick: Math.max(2, Math.round(size / 10))
        readonly property int arm: Math.round(size * 0.42)
        readonly property int gap: Math.round(size * 0.18)

        implicitWidth: size * 2 + 8
        implicitHeight: size * 2 + 8

        Item {
            anchors.centerIn: parent
            width: 0
            height: 0

            // arms: left, right, down, up (not for T), each with a 1 px dark edge
            Rectangle {
                color: root.ink
                border.width: 1
                border.color: root.edge
                antialiasing: true
                visible: root.kind === "cross" || root.kind === "t"
                x: -root.gap - root.arm
                y: -root.thick / 2 - 1
                width: root.arm
                height: root.thick + 2
            }
            Rectangle {
                color: root.ink
                border.width: 1
                border.color: root.edge
                antialiasing: true
                visible: root.kind === "cross" || root.kind === "t"
                x: root.gap
                y: -root.thick / 2 - 1
                width: root.arm
                height: root.thick + 2
            }
            Rectangle {
                color: root.ink
                border.width: 1
                border.color: root.edge
                antialiasing: true
                visible: root.kind === "cross" || root.kind === "t"
                x: -root.thick / 2 - 1
                y: root.gap
                width: root.thick + 2
                height: root.arm
            }
            Rectangle {
                color: root.ink
                border.width: 1
                border.color: root.edge
                antialiasing: true
                visible: root.kind === "cross"
                x: -root.thick / 2 - 1
                y: -root.gap - root.arm
                width: root.thick + 2
                height: root.arm
            }

            // ring
            Rectangle {
                visible: root.kind === "circle"
                readonly property int d: root.size + 2
                x: -d / 2
                y: -d / 2
                width: d
                height: d
                radius: d / 2
                color: "transparent"
                border.width: root.thick + 2
                border.color: root.edge
                antialiasing: true

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: width / 2
                    color: "transparent"
                    border.width: root.thick
                    border.color: root.ink
                    antialiasing: true
                }
            }

            // centre dot
            Rectangle {
                color: root.ink
                border.width: 1
                border.color: root.edge
                antialiasing: true
                visible: root.kind === "dot" || root.kind === "circle"
                readonly property int d: Math.round(root.thick * (root.kind === "dot" ? 2.4 : 1.6)) + 2
                x: -d / 2
                y: -d / 2
                width: d
                height: d
                radius: d / 2
            }
        }
    }
}
