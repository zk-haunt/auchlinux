import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.bar
import qs.cards
import qs.common
import qs.services
import qs.timer

// The cards pacman shares with onmeds, each in a black panel under the status
// bar (anything asking for one by name opens it here): calendar at the left;
// notifications, player and the tray's spare icons at the right; tools hub,
// stats and timer in the middle. They keep the wallpaper palette.
Scope {
    id: root

    required property ShellScreen modelData
    property var bars: []
    readonly property int padding: 18

    NPanel {
        id: calendarPanel
        modelData: root.modelData
        bars: root.bars
        name: "calendar"
        align: "left"
        keyboardOnDemand: true
        panelWidth: calendar.implicitWidth + 2 * root.padding
        panelHeight: calendar.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (calendarPanel.live)
        Loader {
            id: calendar
            x: root.padding
            y: root.padding
            active: calendarPanel.live

            sourceComponent: WeatherCalendar {}
        }
    }

    NPanel {
        id: notificationsPanel
        modelData: root.modelData
        bars: root.bars
        name: "notifications"
        align: "right"
        keyboardOnDemand: true
        panelWidth: 400
        panelHeight: notifications.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (notificationsPanel.live)
        Loader {
            id: notifications
            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            active: notificationsPanel.live

            sourceComponent: NotificationList {}
        }
    }

    NPanel {
        id: playerPanel
        modelData: root.modelData
        bars: root.bars
        name: "media"
        align: "right"
        keyboardOnDemand: true
        panelWidth: 440
        panelHeight: player.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (playerPanel.live)
        Loader {
            id: player
            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            active: playerPanel.live

            sourceComponent: Music {}
        }
    }

    NPanel {
        id: hubCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "hub"
        align: "center"
        keyboardOnDemand: true
        panelWidth: hubCard.width + 2 * root.padding
        panelHeight: hubCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (hubCardPanel.live)
        Loader {
            id: hubCard
            x: root.padding
            y: root.padding
            width: 520
            active: hubCardPanel.live

            sourceComponent: ToolHub {}
        }
    }

    NPanel {
        id: statsCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "system"
        align: "center"
        keyboardOnDemand: true
        panelWidth: statsCard.width + 2 * root.padding
        panelHeight: statsCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (statsCardPanel.live)
        Loader {
            id: statsCard
            x: root.padding
            y: root.padding
            width: 520
            active: statsCardPanel.live

            sourceComponent: SystemStats {}
        }
    }

    NPanel {
        id: timerCardPanel
        modelData: root.modelData
        bars: root.bars
        name: "timer"
        align: "center"
        keyboardOnDemand: true
        panelWidth: timerCard.width + 2 * root.padding
        panelHeight: timerCard.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (timerCardPanel.live)
        Loader {
            id: timerCard
            x: root.padding
            y: root.padding
            width: 420
            active: timerCardPanel.live

            sourceComponent: TimerCard {}
        }
    }

    NPanel {
        id: trayPanel

        modelData: root.modelData
        bars: root.bars
        name: "tray"
        align: "right"
        panelWidth: 260
        panelHeight: trayBody.implicitHeight + 2 * root.padding

        // made while the panel is open, and two minutes after (trayPanel.live)
        Loader {
            id: trayBody
            x: root.padding
            y: root.padding
            width: parent.width - 2 * root.padding
            active: trayPanel.live

            sourceComponent: Column {
                spacing: 12

                Text {
                    width: parent.width
                    text: "Ctrl+click an icon to put it on the bar."
                    wrapMode: Text.Wrap
                    font.family: "Space Grotesk"
                    font.pixelSize: 12
                    color: trayPanel.c.muted
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: SystemTray.items.values

                        TrayIcon {
                            shown: !BarItems.trayPinned(modelData.id)
                            tint: Prefs.trayTint ? trayPanel.c.text : "transparent"
                            onPinToggled: BarItems.trayToggle(modelData.id)
                        }
                    }
                }
            }
        }
    }
}
