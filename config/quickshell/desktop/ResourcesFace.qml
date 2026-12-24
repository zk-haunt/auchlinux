import QtQuick
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.widgets

// Five mono gauges: CPU, temperature, memory, disk, battery (SysStats, every
// 3 s while shown).
Item {
    id: root

    property var config

    readonly property UPowerDevice battery: UPower.displayDevice
    readonly property int batteryPercent: battery && battery.energyCapacity > 0 ? Math.round(battery.energy / battery.energyCapacity * 100) : Math.round((battery?.percentage ?? 0) * 100)
    readonly property var gauges: [
        { label: "CPU", value: SysStats.cpu, text: SysStats.cpu + "%", color: Theme.primary },
        { label: "TMP", value: Math.min(100, SysStats.cpuTemp), text: SysStats.cpuTemp + "°", color: Theme.tertiary },
        { label: "MEM", value: SysStats.memPercent, text: SysStats.memPercent + "%", color: Theme.secondary },
        { label: "DSK", value: SysStats.diskPercent, text: SysStats.diskPercent + "%", color: Theme.textMuted }
    ].concat(battery?.isPresent ? [{ label: "BAT", value: batteryPercent, text: batteryPercent + "%", color: Theme.success }] : [])

    readonly property real pad: Math.min(width, height) * 0.06
    readonly property real gap: pad * 0.8
    readonly property real column: (width - 2 * pad - (gauges.length - 1) * gap) / gauges.length
    readonly property real type: Math.max(9, Math.min(column * 0.32, height * 0.075))

    WidgetCard.MonoBox {}

    Row {
        x: root.pad
        y: root.pad
        spacing: root.gap

        Repeater {
            model: root.gauges

            Column {
                required property var modelData

                width: root.column
                spacing: root.pad * 0.4

                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.label
                    font.family: Theme.monoFont
                    font.pixelSize: root.type
                    font.weight: Font.Bold
                    color: Theme.text
                }

                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.text
                    font.family: Theme.monoFont
                    font.pixelSize: root.type * 0.92
                    font.weight: Font.Bold
                    color: Theme.textMuted
                }

                // The trough, and what's used filling it from the bottom.
                Rectangle {
                    width: parent.width
                    height: root.height - 2 * root.pad - 2 * root.type * 1.4 - 2 * root.pad * 0.4
                    radius: Math.min(8, width / 4)
                    color: Theme.withAlpha(Theme.text, 0.14)

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: Math.max(radius * 2, parent.height * Math.max(0, Math.min(100, modelData.value)) / 100)
                        radius: parent.radius
                        color: modelData.color
                        Behavior on height {
                            NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }
    }
}
