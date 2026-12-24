import QtQuick
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.desktop

// A usage gauge as an instrument: a dial with a needle, red at the top end
// (CPU, memory, temperature, disk); the battery as a cell filled to its
// charge, with a bolt while charging.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string metric: config?.metric ?? "cpu"
    readonly property UPowerDevice battery: UPower.displayDevice
    readonly property int batteryPercent: battery && battery.energyCapacity > 0 ? Math.round(battery.energy / battery.energyCapacity * 100) : Math.round((battery?.percentage ?? 0) * 100)
    readonly property bool charging: battery?.state === UPowerDeviceState.Charging

    readonly property var info: {
        switch (metric) {
        case "ram":
            return { value: SysStats.memPercent, text: SysStats.memPercent + "%", label: "Memory" };
        case "temp":
            return { value: SysStats.cpuTemp, text: SysStats.cpuTemp + "°C", label: "Temperature" };
        case "disk":
            return { value: SysStats.diskPercent, text: SysStats.diskPercent + "%", label: "Disk" };
        case "battery":
            return { value: batteryPercent, text: batteryPercent + "%", label: charging ? "Charging" : "Battery" };
        default:
            return { value: SysStats.cpu, text: SysStats.cpu + "%", label: "CPU" };
        }
    }

    WidgetCard {}

    Gauge {
        visible: root.metric !== "battery"
        anchors.centerIn: parent
        size: Math.min(root.width, root.height) * 0.86
        fraction: root.info.value / 100
        label: root.info.label
        value: root.info.text
    }

    Column {
        visible: root.metric === "battery"
        anchors.centerIn: parent
        spacing: root.height * 0.06

        BatteryCell {
            anchors.horizontalCenter: parent.horizontalCenter
            size: Math.min(root.width * 0.7, root.height * 1.1)
            fraction: root.batteryPercent / 100
            charging: root.charging
            fill: root.batteryPercent <= 15 ? Theme.error : Theme.text
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.info.text + "  ·  " + root.info.label
            font.family: Theme.font
            font.pixelSize: Math.max(11, root.height * 0.08)
            color: Theme.textMuted
        }
    }
}
