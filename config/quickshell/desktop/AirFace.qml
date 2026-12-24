import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets
import qs.services

// Air quality (our own code): US AQI ring and PM2.5/PM10 from Open-Meteo (no
// key), every 30 min for the weather's place; nothing in offline mode.
Item {
    id: root

    property var config
    property bool covered: false
    property var now: null
    readonly property real lat: Number(Weather.data?.nearest_area?.[0]?.latitude ?? NaN)
    readonly property real lon: Number(Weather.data?.nearest_area?.[0]?.longitude ?? NaN)
    readonly property int aqi: Math.round(now?.us_aqi ?? -1)
    readonly property var band: aqi < 0 ? ["…", Theme.textMuted] : aqi <= 50 ? ["Good", "#4caf50"] : aqi <= 100 ? ["Moderate", "#e6c229"]
        : aqi <= 150 ? ["Unhealthy for some", "#f08a24"] : aqi <= 200 ? ["Unhealthy", "#e53935"] : aqi <= 300 ? ["Very unhealthy", "#8e44ad"] : ["Hazardous", "#7e1f2b"]

    function ask() {
        if (!isFinite(lat) || !isFinite(lon) || fetch.running)
            return;
        fetch.command = ["sh", "-c", '[ -e "${XDG_STATE_HOME:-$HOME/.local/state}/auch/offline" ] && exit 0; curl -fsS --max-time 15 "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=$1&longitude=$2&current=us_aqi,pm2_5,pm10"', "sh", lat.toFixed(3), lon.toFixed(3)];
        fetch.running = true;
    }

    onLatChanged: Qt.callLater(ask)
    Component.onCompleted: ask()

    Timer {
        interval: 30 * 60 * 1000
        running: !root.covered
        repeat: true
        onTriggered: root.ask()
    }

    Process {
        id: fetch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.current)
                        root.now = d.current;
                } catch (e) {}
            }
        }
    }

    WidgetCard {}

    Row {
        anchors.centerIn: parent
        spacing: Math.round(root.height * 0.12)

        Item {
            width: Math.min(root.height * 0.72, root.width * 0.42)
            height: width

            Canvas {
                id: ring
                anchors.fill: parent
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const c = width / 2, r = width / 2 - 6;
                    g.lineWidth = 8;
                    g.lineCap = "round";
                    g.strokeStyle = Theme.withAlpha(Theme.text, 0.12);
                    g.beginPath();
                    g.arc(c, c, r, 0.75 * Math.PI, 2.25 * Math.PI);
                    g.stroke();
                    if (root.aqi >= 0) {
                        g.strokeStyle = root.band[1];
                        g.beginPath();
                        g.arc(c, c, r, 0.75 * Math.PI, 0.75 * Math.PI + 1.5 * Math.PI * Math.min(1, root.aqi / 300));
                        g.stroke();
                    }
                }
                Connections {
                    target: root
                    function onAqiChanged() {
                        ring.requestPaint();
                    }
                }
            }
            Label {
                anchors.centerIn: parent
                text: root.aqi >= 0 ? root.aqi : "…"
                font.pixelSize: parent.width * 0.3
                font.weight: Font.Bold
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: "Air: " + root.band[0]
                font.pixelSize: Math.max(13, root.height * 0.14)
                font.weight: Font.DemiBold
                color: root.aqi >= 0 ? root.band[1] : Theme.text
            }
            Label {
                visible: root.now !== null
                text: "PM2.5 " + Math.round(root.now?.pm2_5 ?? 0) + "  ·  PM10 " + Math.round(root.now?.pm10 ?? 0) + " µg/m³"
                font.pixelSize: Math.max(11, root.height * 0.1)
                color: Theme.textMuted
            }
            Label {
                text: !isFinite(root.lat) ? "Waiting for the weather's place" : (Weather.place || "") + "  ·  Open-Meteo"
                font.pixelSize: Math.max(10, root.height * 0.085)
                color: Theme.textMuted
            }
        }
    }
}
