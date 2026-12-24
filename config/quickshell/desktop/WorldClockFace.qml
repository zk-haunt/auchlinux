import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Your cities' times on the desktop (services/Timeworld.qml, the clock
// card's Timeworld tab: add cities there): each city, its time, and how far
// it is from here; night ones dimmed. Styles: "card" and "plain".
Item {
    id: root

    property var config
    // the desktop under windows (services/DesktopCover.qml): paused
    property bool covered: false
    readonly property string style: config?.style ?? "card"
    readonly property bool plain: style === "plain"
    readonly property color ink: plain ? (!probe.known || probe.dark ? "white" : "#16161a") : Theme.text

    // plain: ink follows the picture (WallpaperProbe; after iNiR)
    WallpaperProbe {
        id: probe

        readonly property var monitor: QsWindow.window?.screen ?? null

        path: root.plain ? Wallpapers.picture : ""
        screen: monitor ? Qt.size(monitor.width, monitor.height) : Qt.size(1920, 1080)
        patch: Qt.rect((root.config?.x ?? 0) * screen.width, (root.config?.y ?? 0) * screen.height, root.width, root.height)
    }
    readonly property real pad: Math.max(14, Math.min(width, height) * 0.08)

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: SystemClock.Minutes
    }

    WidgetCard {
        visible: !root.plain
    }

    Column {
        x: root.pad
        y: root.pad
        width: parent.width - 2 * root.pad
        spacing: 8

        Repeater {
            model: Timeworld.cities.slice(0, Math.max(1, Math.floor((root.height - 2 * root.pad) / 44)))

            Item {
                id: city

                required property var modelData
                readonly property var at: Timeworld.wallTime(modelData.zone, clock.date.getTime())
                readonly property bool night: at ? at.getHours() < 6 || at.getHours() >= 20 : false
                readonly property real diff: at ? Math.round((at.getTime() - clock.date.getTime()) / 3600000 * 2) / 2 : 0

                width: parent.width
                height: 36
                opacity: night ? 0.7 : 1

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Label {
                        text: city.modelData.name
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: root.ink
                    }

                    Label {
                        text: (city.night ? "Night · " : "") + (city.diff === 0 ? "same time" : (city.diff > 0 ? "+" : "") + city.diff + " h")
                        font.pixelSize: 10
                        color: Theme.withAlpha(root.ink, 0.6)
                    }
                }

                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: city.at ? Qt.formatTime(city.at, Prefs.clock24h ? "HH:mm" : "h:mm") : "…"
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    font.features: { "tnum": 1 }
                    color: root.plain ? "white" : Theme.primary
                }
            }
        }
    }
}
