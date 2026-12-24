import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import Quickshell.Io
import qs.services
import qs.desktop.living

// Live wallpaper (Settings > Display > Live wallpaper), over awww, under
// widgets, per screen; made only while on. Moves only while the desktop
// shows (empty workspace, no fullscreen, unlocked, no transition), else
// still and free. Picking a picture turns it off.
// Prefs.liveWallpaper: "space" (LiveWallView), "train" (living/TrainScene,
// leans to the pointer via cursor-watch.py), "city" (living/CityScene,
// Cypher's night city in rain; `living-wall.sh make city`).
Scope {
    id: root

    required property ShellScreen modelData

    LazyLoader {
        active: Prefs.liveWallpaper !== "" && !Bus.memoryTight

        PanelWindow {
            id: win

            readonly property var activeWs: Hyprland.workspaces.values.find(w => w.active && w.monitor?.name === root.modelData.name) ?? null
            readonly property bool empty: (activeWs?.toplevels?.values?.length ?? 0) === 0

            screen: root.modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "live-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            readonly property bool moving: Prefs.liveMotion && win.empty && !Notifs.fullscreen && !Bus.locked && !Bus.wallFxRunning

            Loader {
                anchors.fill: parent
                active: Prefs.liveWallpaper === "city"
                sourceComponent: CityScene {
                    dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/auch/living/city"
                    moving: win.moving
                }
            }

            Loader {
                anchors.fill: parent
                active: Prefs.liveWallpaper === "train"
                sourceComponent: TrainScene {
                    dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/auch/living/train"
                    moving: win.moving
                    pointerX: win.pointerX
                    pointerY: win.pointerY
                }
            }

            // the pointer, for the train's lean: from Hyprland while it moves
            property real pointerX: 0
            property real pointerY: 0
            Process {
                running: Prefs.liveWallpaper === "train" && win.moving
                command: ["python3", Paths.script("shell/cursor-watch.py")]
                stdout: SplitParser {
                    onRead: line => {
                        const m = line.match(/^\s*(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)/);
                        if (!m)
                            return;
                        const sx = root.modelData.x, sy = root.modelData.y;
                        win.pointerX = Math.max(-1, Math.min(1, ((Number(m[1]) - sx) / Math.max(1, root.modelData.width) - 0.5) * 2));
                        win.pointerY = Math.max(-1, Math.min(1, ((Number(m[2]) - sy) / Math.max(1, root.modelData.height) - 0.5) * 2));
                    }
                }
            }

            LiveWallView {
                visible: Prefs.liveWallpaper === "space"
                anchors.fill: parent
                mood: Prefs.liveMood
                seed: Prefs.liveSeed
                stars: Prefs.liveParts?.stars ?? true
                shooting: Prefs.liveParts?.shooting ?? true
                ships: Prefs.liveParts?.ships ?? true
                trees: Prefs.liveParts?.trees ?? true
                rocks: Prefs.liveParts?.rocks ?? true
                traveller: Prefs.liveParts?.traveller ?? true
                scene: Prefs.liveScene
                pan: Math.max(0, (win.activeWs?.id ?? 1) - 1) * 0.1
                moving: Prefs.liveWallpaper === "space" && win.moving

                Behavior on pan {
                    NumberAnimation { duration: 1400; easing.type: Easing.InOutCubic }
                }
            }
        }
    }
}
