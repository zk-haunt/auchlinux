import QtQuick
import QtQuick.Shapes
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.widgets

// Usage gauge (config.metric: cpu, memory, temperature, disk, battery):
//   ring  filling ring (square)     bar  name, number, bar
// SysStats, every 3 s while shown.
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "ring"
    readonly property string metric: config?.metric ?? "cpu"
    readonly property UPowerDevice battery: UPower.displayDevice
    readonly property int batteryPercent: battery && battery.energyCapacity > 0 ? Math.round(battery.energy / battery.energyCapacity * 100) : Math.round((battery?.percentage ?? 0) * 100)

    readonly property var info: {
        switch (metric) {
        case "ram":
            return { value: SysStats.memPercent, text: SysStats.memPercent + "%", label: "Memory", icon: "\u{F035B}",
                detail: SysStats.memUsed.toFixed(1) + " / " + SysStats.memTotal.toFixed(0) + " GB" };
        case "temp":
            return { value: SysStats.cpuTemp, text: SysStats.cpuTemp + "°", label: "Temperature", icon: "\u{F050F}",
                detail: "CPU" + (SysStats.gpuTemp ? " · GPU " + SysStats.gpuTemp + "°" : "") };
        case "disk":
            return { value: SysStats.diskPercent, text: SysStats.diskPercent + "%", label: "Disk", icon: "\u{F02CA}",
                detail: SysStats.gib(SysStats.diskUsed).toFixed(0) + " / " + SysStats.gib(SysStats.diskSize).toFixed(0) + " GB" };
        case "battery":
            return { value: batteryPercent, text: batteryPercent + "%", label: "Battery", icon: "\u{F0079}",
                detail: battery?.state === UPowerDeviceState.Charging ? "Charging" : UPower.onBattery ? "On battery" : "Plugged in" };
        default:
            return { value: SysStats.cpu, text: SysStats.cpu + "%", label: "CPU", icon: "\u{F0EE0}",
                detail: SysStats.cpuTemp ? SysStats.cpuTemp + "°C" : "" };
        }
    }
    // Red when it's high (low, for the battery).
    readonly property bool alarm: metric === "battery" ? info.value <= 15 : info.value >= 90
    readonly property color accent: alarm ? Theme.error : Theme.primary

    WidgetCard {
        radius: root.style === "ring" ? width / 2 : Math.min(28, height / 4)
    }

    // ── ring ──────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.style === "ring"

        Shape {
            id: ring

            readonly property real r: Math.min(width, height) / 2 - stroke
            readonly property real stroke: Math.max(6, Math.min(width, height) * 0.07)

            anchors.fill: parent
            anchors.margins: Math.min(root.width, root.height) * 0.06
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.tileFillHigh
                strokeWidth: ring.stroke
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.width / 2
                    centerY: ring.height / 2
                    radiusX: ring.r
                    radiusY: ring.r
                    startAngle: 135
                    sweepAngle: 270
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.accent
                strokeWidth: ring.stroke
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.width / 2
                    centerY: ring.height / 2
                    radiusX: ring.r
                    radiusY: ring.r
                    startAngle: 135
                    sweepAngle: Math.max(1, 270 * Math.min(100, Math.max(0, root.info.value)) / 100)
                    Behavior on sweepAngle {
                        NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.info.icon
                font.pixelSize: root.height * 0.12
                color: root.accent
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.info.text
                font.pixelSize: root.height * 0.2
                font.weight: Font.Bold
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.info.label
                font.pixelSize: Math.max(9, root.height * 0.075)
                font.weight: Font.DemiBold
                color: Theme.textMuted
            }
        }
    }

    // ── bar ───────────────────────────────────────────────────────────────
    Column {
        anchors.fill: parent
        anchors.margins: Math.min(18, root.height * 0.12)
        visible: root.style === "bar"
        spacing: root.height * 0.04

        Row {
            spacing: 8

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: root.info.icon
                font.pixelSize: Math.max(12, root.height * 0.11)
                color: root.accent
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.info.label
                font.pixelSize: Math.max(11, root.height * 0.1)
                font.weight: Font.DemiBold
                color: Theme.textMuted
            }
        }

        Label {
            text: root.info.text
            font.pixelSize: root.height * 0.3
            font.weight: Font.Bold
        }

        Rectangle {
            width: parent.width
            height: Math.max(6, root.height * 0.06)
            radius: height / 2
            color: Theme.tileFillHigh

            Rectangle {
                width: parent.width * Math.min(1, Math.max(0, root.info.value / 100))
                height: parent.height
                radius: parent.radius
                color: root.accent
                Behavior on width {
                    NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
                }
            }
        }

        Label {
            text: root.info.detail
            font.pixelSize: Math.max(10, root.height * 0.085)
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }
}
