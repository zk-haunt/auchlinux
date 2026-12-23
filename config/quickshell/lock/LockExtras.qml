import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Glance card (after Caelestia): weather (cached, never fetched here),
// battery, waiting notifications per Prefs.lockNotifications:
// "count" (default), "full" (app and title), "off".
Rectangle {
    id: card

    readonly property var waiting: Notifs.groups
    readonly property string mode: ["off", "count", "full"].includes(Prefs.lockNotifications) ? Prefs.lockNotifications : "count"
    readonly property bool showNotifs: mode !== "off" && Notifs.count > 0

    visible: Weather.ready || Battery.present || showNotifs
    width: 420
    height: column.implicitHeight + 28
    radius: 24
    color: Qt.rgba(0, 0, 0, 0.32)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.14)

    Column {
        id: column

        x: 18
        y: 14
        width: parent.width - 36
        spacing: 10

        // ── Weather ──
        Row {
            visible: Weather.ready
            width: parent.width
            spacing: 14

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.icon
                font.pixelSize: 30
                color: "white"
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Label {
                    text: Weather.temp + Weather.unit + "  " + Weather.condition
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: "white"
                }

                Label {
                    text: "High " + Weather.high + "° · low " + Weather.low + "°" + (Weather.place ? "  ·  " + Weather.place : "")
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: Qt.rgba(1, 1, 1, 0.7)
                }
            }

            Item {
                width: 1
                height: 1
            }

            Repeater {
                model: Weather.days

                Column {
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.day
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Qt.rgba(1, 1, 1, 0.6)
                    }

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.icon
                        font.pixelSize: 16
                        color: "white"
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.max + "° " + modelData.min + "°"
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Qt.rgba(1, 1, 1, 0.8)
                    }
                }
            }
        }

        // ── Battery ──
        Row {
            visible: Battery.present
            spacing: 8

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: Battery.charging ? "\u{F0084}" : "\u{F0079}"
                font.pixelSize: 16
                color: Battery.percent < 15 && !Battery.charging ? "#ffb4ab" : "white"
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Battery.percent + "%" + (Battery.full ? "  ·  full" : Battery.seconds > 60 ? "  ·  " + Battery.timeText(Battery.seconds) + (Battery.charging ? " to full" : " left") : "")
                font.pixelSize: 13
                font.weight: Font.Normal
                color: "white"
            }
        }

        // ── Notifications ──
        Column {
            visible: card.showNotifs
            width: parent.width
            spacing: 4

            Row {
                spacing: 8

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F009A}"
                    font.pixelSize: 16
                    color: "white"
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    // plain text only (Label)
                    text: Notifs.count + (Notifs.count === 1 ? " notification" : " notifications") + "  ·  "
                        + card.waiting.slice(0, 4).map(g => g.app + (g.items.length > 1 ? " " + g.items.length : "")).join(", ")
                        + (card.waiting.length > 4 ? "…" : "")
                    width: column.width - 24
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.weight: Font.Normal
                    color: "white"
                }
            }

            // "full": newest first
            Repeater {
                model: card.mode === "full" ? Notifs.list.slice(0, 3) : []

                Label {
                    required property var modelData
                    width: column.width
                    leftPadding: 24
                    text: (modelData.appName || "") + ": " + (modelData.summary || "")
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: Qt.rgba(1, 1, 1, 0.75)
                }
            }
        }
    }
}
