import QtQuick
import QtQuick.Effects
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Pixel's "At a glance": big date, weather under it (aluminium style).
Item {
    id: root

    property var config
    // the desktop under windows (services/DesktopCover.qml): paused
    property bool covered: false

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: SystemClock.Minutes
    }

    Column {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        spacing: root.height * 0.04
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.5
            shadowColor: Qt.rgba(0, 0, 0, Theme.dark ? 0.5 : 0.25)
            shadowVerticalOffset: 1
        }

        Label {
            width: parent.width
            text: Qt.formatDate(clock.date, "dddd, MMMM d")
            elide: Text.ElideRight
            font.family: "Google Sans Flex"
            font.pixelSize: root.height * 0.3
            font.variableAxes: ({ "ROND": 100, "wght": 420 })
            color: Theme.text
        }

        Row {
            visible: Weather.ready
            spacing: root.height * 0.07

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                name: Weather.symbol
                size: root.height * 0.26
                color: Theme.primary
            }

            // From the weather service: plain text (Label).
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.temp + "° · " + Weather.condition
                font.family: "Google Sans Flex"
                font.pixelSize: root.height * 0.17
                font.variableAxes: ({ "ROND": 100, "wght": 450 })
                color: Theme.text
            }
        }
    }
}
