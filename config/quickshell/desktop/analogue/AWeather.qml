import QtQuick
import qs.common
import qs.services
import qs.widgets
import qs.desktop

// The weather as an instrument: a thermometer filled to the temperature
// (from -10° to 40°), the sky's glyph, the figure, what it's
// doing, and where with the day's high and low.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property real lo: -10
    readonly property real hi: 40

    WidgetCard {}

    Thermometer {
        id: glass
        x: root.height * 0.1
        anchors.verticalCenter: parent.verticalCenter
        size: root.height * 0.8
        fraction: Weather.ready ? (Weather.temp - root.lo) / (root.hi - root.lo) : 0
    }

    Column {
        anchors.left: glass.right
        anchors.leftMargin: root.height * 0.1
        anchors.right: parent.right
        anchors.rightMargin: root.height * 0.1
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Row {
            spacing: root.height * 0.06

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.ready ? Weather.icon : "\u{F0595}"
                font.family: Theme.iconFont
                font.pixelSize: root.height * 0.2
                color: Theme.text
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.ready ? Weather.temp + "°" : "…"
                font.family: Theme.font
                font.pixelSize: root.height * 0.3
                font.weight: Font.Light
                color: Theme.text
            }
        }
        Text {
            width: parent.width
            text: Weather.ready ? Weather.condition : "No weather yet"
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: Math.max(11, root.height * 0.09)
            font.weight: Font.DemiBold
            color: Theme.text
        }
        Text {
            width: parent.width
            visible: Weather.ready
            text: (Weather.place ? Weather.place + "  ·  " : "") + "↑" + Weather.high + "°  ↓" + Weather.low + "°"
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: Math.max(10, root.height * 0.075)
            color: Theme.textMuted
        }
    }
}
