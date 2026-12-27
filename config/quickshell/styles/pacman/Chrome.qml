import QtQuick
import Quickshell
import QtQuick.Effects
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.services
import "nd.js" as N

// The pacman style's chrome (loaded by shell.qml while it's the style): black
// status bar on top, floating dock below, the app drawer (Super), quick
// settings (Super+Shift+Z), the cards shared with onmeds, its own volume bar
// at the left, and the Glyph lights under the dock (below).
Scope {
    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property ShellScreen modelData

            StatusBar {
                id: statusBar
                modelData: perScreen.modelData
            }

            Dock {
                id: dock
                modelData: perScreen.modelData
            }

            Launcher {
                modelData: perScreen.modelData
                dock: dock
            }

            QuickSettings {
                modelData: perScreen.modelData
                statusBar: statusBar
            }

            CardHost {
                modelData: perScreen.modelData
                bars: [statusBar, dock]
            }

            // Its own on-screen display: the vertical bar at the left.
            VolumeBar {
                modelData: perScreen.modelData
            }

            // The Glyph lights under the dock, for notifications.
            Glyph {
                modelData: perScreen.modelData
            }
        }
    }

    // The Glyph lights (after a Nothing phone's back): five segments under the
    // dock, dark until a notification arrives (Notifs.arrived, so do not disturb
    // keeps them dark), then the app's pattern flashes once: white, or red three
    // times for a critical one. Prefs.glyphLights (Settings → Appearance → Dock).
    // Focused monitor only, never takes a click. Known apps have their own
    // pattern; others get one from their name.
    component Glyph: PanelWindow {
        id: root

        required property ShellScreen modelData

        readonly property var c: N.palette(Theme.dark)
        readonly property var widths: [44, 92, 156, 92, 44]

        // A pattern: steps of [which segments are lit, how long in ms].
        readonly property var patterns: ({
                pulse: [["11111", 140], ["00000", 120], ["11111", 140]],
                sweep: [["10000", 70], ["01000", 70], ["00100", 70], ["00010", 70], ["00001", 90]],
                bloom: [["00100", 110], ["01110", 110], ["11111", 220]],
                blink: [["10001", 100], ["00000", 90], ["10001", 110]],
                beat: [["00100", 90], ["00000", 90], ["00100", 260]],
                chase: [["11000", 80], ["01100", 80], ["00110", 80], ["00011", 80], ["00110", 80], ["01100", 80], ["11000", 100]]
            })
        readonly property var known: ({
                discord: "bloom",
                vesktop: "bloom",
                spotify: "sweep",
                telegram: "blink",
                "telegram desktop": "blink",
                signal: "blink",
                messages: "blink",
                thunderbird: "pulse",
                evolution: "pulse",
                steam: "chase"
            })

        property var steps: []
        property int at: -1
        property string lit: "00000"
        property bool critical: false

        function patternFor(n) {
            const name = String(n?.appName || n?.desktopEntry || "").toLowerCase();
            if (known[name])
                return patterns[known[name]];
            const names = Object.keys(patterns);
            let h = 0;
            for (let i = 0; i < name.length; i++)
                h = (h * 31 + name.charCodeAt(i)) >>> 0;
            return patterns[names[h % names.length]];
        }

        function play(n) {
            if (!Prefs.glyphLights)
                return;
            if (Quickshell.screens.length > 1 && Hyprland.focusedMonitor?.name !== root.modelData.name)
                return;
            root.critical = (n?.urgency ?? 0) === 2;
            const one = root.critical ? root.patterns.pulse : root.patternFor(n);
            // Each step, then dark between repeats and at the end.
            let all = [];
            for (let r = 0; r < (root.critical ? 3 : 1); r++)
                all = all.concat(one, [["00000", 180]]);
            root.steps = all;
            root.at = -1;
            step.interval = 1;
            step.restart();
        }

        screen: modelData
        visible: step.running || root.lit !== "00000" || strip.opacity > 0
        anchors.bottom: true
        implicitWidth: strip.implicitWidth + 60
        implicitHeight: 26
        exclusiveZone: 0
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "auch-glyph"
        WlrLayershell.layer: WlrLayer.Overlay

        Connections {
            target: Notifs
            function onArrived(n) {
                root.play(n);
            }
        }

        Timer {
            id: step

            onTriggered: {
                root.at++;
                if (root.at >= root.steps.length) {
                    root.lit = "00000";
                    return;
                }
                root.lit = root.steps[root.at][0];
                interval = root.steps[root.at][1];
                restart();
            }
        }

        Row {
            id: strip

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            spacing: 10
            opacity: root.lit !== "00000" || step.running ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: 200 }
            }
            // The glow around lit segments, as light through frosted plastic.
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowBlur: 0.7
                shadowVerticalOffset: 0
                shadowColor: root.critical ? N.red : root.c.text
            }

            Repeater {
                model: root.widths

                Rectangle {
                    required property int index
                    required property int modelData

                    width: modelData
                    height: 4
                    radius: 2
                    color: root.critical ? N.red : root.c.text
                    opacity: root.lit[index] === "1" ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: 60 }
                    }
                }
            }
        }
    }
}
