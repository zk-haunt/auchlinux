import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.cards
import qs.desktop
import "mac.js" as M

// The tahoe style's chrome (loaded by shell.qml while it's the style): menu bar
// on top, dock below, and Spotlight (Super), Control Centre (Super+Shift+Z),
// the Notification Centre (Super+Z; below) and the shared cards (player,
// tools hub, stats, timer).
Scope {
    // Super+M and the title bar's yellow button (qs ipc call dock minimize):
    // the window in front into the dock (Minimizer.qml, on the screen in front)
    IpcHandler {
        target: "dock"

        function minimize(): void {
            Bus.macMinimize();
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property ShellScreen modelData

            MenuBar {
                id: menuBar
                modelData: perScreen.modelData
            }

            Dock {
                id: dock
                modelData: perScreen.modelData
                minimizer: minimizer
            }

            Minimizer {
                id: minimizer
                modelData: perScreen.modelData
                dock: dock
            }

            Spotlight {
                modelData: perScreen.modelData
                menuBar: menuBar
            }

            ControlCentre {
                modelData: perScreen.modelData
                menuBar: menuBar
            }

            NotificationCentre {
                modelData: perScreen.modelData
                menuBar: menuBar
            }

            AboutMac {
                modelData: perScreen.modelData
                menuBar: menuBar
            }

            CardHost {
                modelData: perScreen.modelData
                bars: [menuBar, dock]
            }
        }
    }

    // tahoe's Notification Centre (Super+Z; Bus.card "macnc"): glass cards down the
    // right under the date: notifications, then the weather and the month.
    component NotificationCentre: MPanel {
        id: root

        property var menuBar: null

        name: Style.route("notifications").card
        bars: menuBar ? [menuBar] : []
        align: "right"
        bare: true
        keyboardOnDemand: true
        panelWidth: 356
        panelHeight: stack.implicitHeight

        Column {
            id: stack

            width: root.panelWidth
            spacing: 10

            Glass {
                width: parent.width
                height: notifications.implicitHeight + 28
                radius: M.panelRadius

                NotificationList {
                    id: notifications

                    x: 14
                    y: 14
                    width: parent.width - 28
                }
            }

            WeatherFace {
                width: parent.width
                height: 120
                config: ({ type: "weather", style: "card" })
            }

            CalendarFace {
                width: parent.width
                height: 300
                config: ({ type: "calendar", style: "card" })
            }
        }
    }
}
