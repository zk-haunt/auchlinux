import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.bar
import "fluent.js" as F

// The spyms style's chrome (loaded by shell.qml while it's the style): the
// taskbar and its flyouts: Start (Super+D), Action Centre (Super+Shift+Z),
// notifications and calendar (Super+Z), the tray overflow (below), and the
// shared cards.
Scope {
    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property ShellScreen modelData

            Taskbar {
                id: taskbar
                modelData: perScreen.modelData
            }

            StartMenu {
                modelData: perScreen.modelData
                taskbar: taskbar
            }

            QuickSettings {
                modelData: perScreen.modelData
                taskbar: taskbar
            }

            NotifyCenter {
                modelData: perScreen.modelData
                taskbar: taskbar
            }

            TrayOverflow {
                modelData: perScreen.modelData
                taskbar: taskbar
            }

            CardHost {
                modelData: perScreen.modelData
                taskbar: taskbar
            }
        }
    }

    // The tray's icons, in a small flyout over the taskbar's chevron, as
    // Windows 11 keeps them: click, middle-click and right-click work as in
    // onmeds' bar (bar/TrayIcon.qml), the menus opening upwards.
    component TrayOverflow: Flyout {
        id: root

        readonly property int count: SystemTray.items.values.length
        readonly property int columns: Math.max(1, Math.min(5, count))

        name: "tray"
        align: "right"
        panelWidth: columns * 40 + 16
        panelHeight: grid.implicitHeight + 16

        Grid {
            id: grid

            x: 8
            y: 8
            columns: root.columns
            spacing: 0

            Repeater {
                model: SystemTray.items

                delegate: Item {
                    required property SystemTrayItem modelData

                    width: 40
                    height: 40

                    TrayIcon {
                        anchors.centerIn: parent
                        modelData: parent.modelData
                    }
                }
            }
        }
    }
}
