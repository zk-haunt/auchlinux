import QtQuick
import Quickshell.Services.UPower
import qs.services
import qs.desktop.sticker.kit

// A usage gauge as a sticker: a scalloped badge with a ring for how much,
// the figure, and what it is (CPU, memory, temperature, disk, battery);
// red when it's high (low, for the battery).
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string seed: config?.id ?? "stat"
    readonly property string metric: config?.metric ?? "cpu"
    readonly property UPowerDevice battery: UPower.displayDevice
    readonly property int batteryPercent: battery && battery.energyCapacity > 0 ? Math.round(battery.energy / battery.energyCapacity * 100) : Math.round((battery?.percentage ?? 0) * 100)

    readonly property var info: {
        switch (metric) {
        case "ram":
            return { value: SysStats.memPercent, text: SysStats.memPercent + "%", label: "RAM", hue: Theme.accent };
        case "temp":
            return { value: SysStats.cpuTemp, text: SysStats.cpuTemp + "°", label: "TEMP", hue: Theme.yellow };
        case "disk":
            return { value: SysStats.diskPercent, text: SysStats.diskPercent + "%", label: "DISK", hue: Theme.green };
        case "battery":
            return { value: batteryPercent, text: String(batteryPercent), label: battery?.state === UPowerDeviceState.Charging ? "CHARGING" : "BATTERY", hue: Theme.green };
        default:
            return { value: SysStats.cpu, text: String(SysStats.cpu), label: "CPU", hue: Theme.blue };
        }
    }
    readonly property bool alarm: metric === "battery" ? info.value <= 15 : info.value >= 90

    Tone {
        id: tone
        hue: root.alarm ? Theme.red : root.info.hue
    }

    Cut {
        id: badge

        width: Math.min(root.width, root.height) * 0.96
        height: width
        anchors.centerIn: parent
        shape: "cookie"
        lobes: 14
        depth: 0.04
        fill: tone.fill
        seed: root.seed

        Ring {
            anchors.fill: parent
            anchors.margins: badge.side * 0.14
            thickness: badge.side * 0.075
            start: 135
            sweep: 270
            fraction: Math.max(0, Math.min(1, root.info.value / 100))
            color: tone.deep
            track: tone.track
        }

        Column {
            anchors.centerIn: parent
            spacing: -badge.side * 0.02

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.info.text
                font.family: Theme.fontFamily
                font.pixelSize: badge.side * 0.22
                font.weight: Font.Black
                color: tone.deep
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.info.label
                font.family: Theme.fontFamily
                font.pixelSize: badge.side * 0.075
                font.weight: Font.Bold
                font.letterSpacing: badge.side * 0.008
                color: tone.deep
                opacity: 0.75
            }
        }
    }
}
