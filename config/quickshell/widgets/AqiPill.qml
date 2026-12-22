import QtQuick
import qs.common
import qs.services

// The air quality as a pill, "AQI 371" in its level's colour; no room while
// there's none. `named` adds the level ("· Very poor").
Rectangle {
    id: root

    property real size: 11
    property bool named: false

    visible: Weather.airReady
    width: visible ? label.implicitWidth + Math.round(size * 1.2) : 0
    height: Math.round(size * 1.75)
    radius: Theme.pill(height)
    color: Weather.aqiColour

    Label {
        id: label
        anchors.centerIn: parent
        text: "AQI " + Weather.aqi + (root.named ? " · " + Weather.aqiName : "")
        font.pixelSize: root.size
        font.weight: Font.Bold
        color: Weather.aqiText
    }
}
