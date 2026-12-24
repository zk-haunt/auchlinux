import QtQuick
import Quickshell
import qs.common
import qs.services
import qs.widgets

// Stats card processor page: load and temperature, a tile per core (load,
// clock), load averages, cpufreq policy. Clocks read only while shown.
Column {
    id: root

    readonly property real cell: (width - 3 * 8) / 4
    readonly property var mhz: SysStats.coreMhz.filter(m => m > 0)
    readonly property int avgMhz: mhz.length ? Math.round(mhz.reduce((a, b) => a + b, 0) / mhz.length) : 0

    signal back

    function ghz(m) {
        return (m / 1000).toFixed(m >= 1000 ? 2 : 1) + " GHz";
    }

    spacing: 12

    // only the visible copy of the card switches it on
    Binding {
        when: root.visible && Bus.showing("system")
        target: SysStats
        property: "coresWatched"
        value: true
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            id: backButton
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Processor"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.left: backButton.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: SysStats.cpuModel
            elide: Text.ElideLeft
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Overall ───────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 78
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: SysStats.cpu + "%"
                font.pixelSize: 30
                font.weight: Font.Bold
                color: SysStats.cpu >= 85 ? Theme.error : Theme.primary
            }

            Label {
                text: (SysStats.coreLoad.length || "?") + " threads · " + (root.avgMhz ? root.ghz(root.avgMhz) + " now" : "…") + (SysStats.maxMhz ? " · up to " + root.ghz(SysStats.maxMhz) : "")
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            visible: SysStats.cpuTemp > 0
            width: tempRow.implicitWidth + 24
            height: 34
            radius: Theme.cr(17)
            color: SysStats.cpuTemp >= 85 ? Theme.errorContainer : Theme.withAlpha(Theme.primary, 0.14)

            Row {
                id: tempRow
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F050F}"
                    font.pixelSize: 14
                    color: SysStats.cpuTemp >= 85 ? Theme.errorContainerContent : Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: SysStats.cpuTemp + "°C"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: SysStats.cpuTemp >= 85 ? Theme.errorContainerContent : Theme.text
                }
            }
        }
    }

    // ── Cores ─────────────────────────────────────────────────────────────
    Label {
        leftPadding: 4
        text: "Cores"
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.8
        font.capitalization: Font.AllUppercase
        color: Theme.primary
    }

    Grid {
        columns: 4
        spacing: 8

        Repeater {
            model: SysStats.coreLoad.length

            Rectangle {
                id: core

                required property int index
                readonly property int load: SysStats.coreLoad[index] ?? 0
                readonly property int clock: SysStats.coreMhz[index] ?? 0

                width: root.cell
                height: 58
                radius: Theme.cr(14)
                color: Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor
                clip: true

                // The load, as a fill rising from the bottom.
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: parent.height * Math.min(1, core.load / 100)
                    color: core.load >= 85 ? Theme.withAlpha(Theme.error, 0.28) : Theme.withAlpha(Theme.primary, 0.22)
                    Behavior on height {
                        NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                    }
                }

                Label {
                    x: 10
                    y: 8
                    text: "C" + core.index
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: Theme.textMuted
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: 6
                    text: core.load + "%"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: core.load >= 85 ? Theme.error : Theme.text
                }

                Label {
                    x: 10
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    text: core.clock ? root.ghz(core.clock) : ""
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }
    }

    // ── Policy ────────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 50
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Row {
            anchors.centerIn: parent
            spacing: 22

            Repeater {
                model: [
                    ["Load", SysStats.loadAverage.split("  ").join(" · ")],
                    ["Governor", SysStats.governor],
                    ["Preference", SysStats.energyPreference.replace(/_/g, " ")],
                    ["Boost", SysStats.boost === 1 ? "on" : SysStats.boost === 0 ? "off" : ""]
                ].filter(r => r[1])

                Row {
                    required property var modelData
                    spacing: 6

                    Label {
                        text: modelData[0]
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Label {
                        text: modelData[1]
                        font.pixelSize: 11
                        font.weight: Font.Bold
                    }
                }
            }
        }
    }
}
