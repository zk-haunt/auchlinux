import QtQuick
import Quickshell

// The aluminium style's chrome (loaded by shell.qml while it's the style):
// status bar on top, taskbar below, and their panels: launcher (Super), quick
// settings (Super+Shift+Z), clipboard (Super+V) and the cards shared with
// onmeds (calendar, notifications, player, tools hub, stats, timer).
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

            Taskbar {
                id: taskbar
                modelData: perScreen.modelData
            }

            Launcher {
                modelData: perScreen.modelData
                taskbar: taskbar
            }

            GClipboard {
                modelData: perScreen.modelData
                taskbar: taskbar
            }

            QuickSettings {
                modelData: perScreen.modelData
                statusBar: statusBar
            }

            CardHost {
                modelData: perScreen.modelData
                bars: [statusBar, taskbar]
            }
        }
    }
}
