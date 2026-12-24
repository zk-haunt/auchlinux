import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.battery
import qs.common
import qs.services
import qs.widgets

// Stats card: CPU, GPU, thermal, RAM, swap, disk tiles with wavy levels,
// battery, power profiles. Each tile opens its page (Cpu/Gpu/Thermal/Memory/
// Swap/Disk/BatteryDetails); Processes opens ProcessDetails. Closing returns
// to this overview.
Column {
    id: root

    readonly property UPowerDevice battery: UPower.displayDevice
    readonly property real third: (width - 2 * 10) / 3
    // "stats" or a page: cpu, gpu, thermal, ram, swap, disk, battery
    property string page: "stats"

    function profileName(p) {
        return p === PowerProfile.Performance ? "Performance" : p === PowerProfile.PowerSaver ? "Powersave" : "Balanced";
    }

    spacing: 14

    // closing returns to the overview
    readonly property bool shown: Bus.showing("system")
    onShownChanged: if (!shown) page = "stats"

    Column {
        id: overview

        width: parent.width
        spacing: 14
        visible: root.page === "stats"

        Grid {
            columns: 3
            spacing: 10

            StatTile {
                width: root.third
                icon: "\u{F035B}"
                name: "CPU"
                clickable: true
                onClicked: root.page = "cpu"
                percent: SysStats.cpu
                detail: (SysStats.cpuTemp ? SysStats.cpuTemp + "°C · " : "") + "load " + SysStats.loadAverage.split("  ")[0]
                hot: percent >= 85 || SysStats.cpuTemp >= 85
            }

            StatTile {
                width: root.third
                icon: "\u{F0379}"
                name: "GPU"
                clickable: true
                onClicked: root.page = "gpu"
                percent: Math.max(0, SysStats.gpuBusy)
                detail: SysStats.gpuTemp ? SysStats.gpuTemp + "°C" : "no sensor"
                hot: percent >= 85 || SysStats.gpuTemp >= 85
            }

            StatTile {
                width: root.third
                icon: "\u{F050F}"
                name: "Thermal"
                clickable: true
                onClicked: root.page = "thermal"
                // Shown against 100 °C, so the line reads like the others.
                percent: Math.min(100, SysStats.boardTemp)
                detail: SysStats.boardTemp + "°C board"
                hot: SysStats.boardTemp >= 80
            }

            StatTile {
                width: root.third
                icon: "\u{F061A}"
                name: "RAM"
                clickable: true
                onClicked: root.page = "ram"
                percent: SysStats.memPercent
                detail: SysStats.memUsed.toFixed(1) + " / " + SysStats.memTotal.toFixed(1) + " GB"
                hot: percent >= 90
            }

            StatTile {
                width: root.third
                icon: "\u{F04E1}"
                name: "Swap"
                clickable: true
                onClicked: root.page = "swap"
                percent: SysStats.swapPercent
                detail: SysStats.swapUsed.toFixed(1) + " / " + SysStats.swapTotal.toFixed(1) + " GB"
            }

            StatTile {
                width: root.third
                icon: "\u{F02CA}"
                name: "Disk"
                clickable: true
                onClicked: root.page = "disk"
                percent: SysStats.diskPercent
                detail: SysStats.gib(SysStats.diskUsed).toFixed(0) + " / " + SysStats.gib(SysStats.diskSize).toFixed(0) + " GB"
                hot: percent >= 90
            }
        }

        // ── Processes (ProcessDetails.qml) ───────────────────────────────────
        Rectangle {
            width: parent.width
            height: 40
            radius: Theme.cr(20)
            color: procsMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            Row {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0E9C}"
                    font.pixelSize: 16
                    color: Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Processes"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "find one, see what it uses, end it"
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            Icon {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0142}"
                font.pixelSize: 16
                color: Theme.textMuted
            }

            MouseArea {
                id: procsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.page = "procs"
            }
        }

        // ── Battery ───────────────────────────────────────────────────────────
        Rectangle {
            id: batteryTile

            readonly property int percent: root.battery && root.battery.energyCapacity > 0 ? Math.round(root.battery.energy / root.battery.energyCapacity * 100) : Math.round((root.battery?.percentage ?? 0) * 100)
            readonly property bool charging: root.battery?.state === UPowerDeviceState.Charging
            readonly property bool pluggedIn: !UPower.onBattery
            readonly property real seconds: charging ? (root.battery?.timeToFull ?? 0) : (root.battery?.timeToEmpty ?? 0)
            readonly property string timeLeft: seconds > 0 ? `${Math.floor(seconds / 3600)}h ${String(Math.floor(seconds % 3600 / 60)).padStart(2, "0")}m` : ""
            readonly property bool low: percent <= 15 && !pluggedIn

            width: parent.width
            height: 60
            radius: Theme.cr(20)
            color: Theme.tileFill
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor
            clip: true
            visible: root.battery?.isPresent ?? false

            // The whole tile opens the battery page.
            MouseArea {
                id: batteryMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.page = "battery"
            }

            Rectangle {
                width: parent.width * batteryTile.percent / 100
                height: parent.height
                radius: parent.radius
                color: batteryTile.low ? Theme.errorContainer : Theme.primaryContainer
                Behavior on width {
                    NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
                }
            }

            Row {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: batteryTile.charging ? "\u{F0084}" : batteryTile.pluggedIn ? "\u{F06A5}" : "\u{F0079}"
                    font.pixelSize: 24
                    color: batteryTile.low ? Theme.errorContainerContent : Theme.primaryContainerContent
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        text: batteryTile.percent + "%"
                        font.pixelSize: 18
                        font.weight: Font.Bold
                        color: batteryTile.low ? Theme.errorContainerContent : Theme.primaryContainerContent
                    }

                    Label {
                        text: batteryTile.charging ? (batteryTile.timeLeft ? batteryTile.timeLeft + " to full" : "Charging")
                            : batteryTile.pluggedIn ? (batteryTile.percent >= 99 ? "Full · on AC" : "Plugged in · not charging")
                            : (batteryTile.timeLeft ? batteryTile.timeLeft + " left" : "On battery")
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: batteryTile.low ? Theme.errorContainerContent : Theme.primaryContainerContent
                    }
                }
            }

            Column {
                anchors.right: parent.right
                anchors.rightMargin: 42
                anchors.verticalCenter: parent.verticalCenter
                visible: (root.battery?.changeRate ?? 0) > 0.1

                Label {
                    anchors.right: parent.right
                    text: (root.battery?.changeRate ?? 0).toFixed(1) + " W"
                    font.weight: Font.Bold
                }

                Label {
                    anchors.right: parent.right
                    text: batteryTile.charging ? "charging" : "drawing"
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: batteryMouse.pressed ? Theme.pressLayer : Theme.hoverLayer
                opacity: batteryMouse.containsMouse ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: Theme.fast }
                }
            }

            Icon {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0142}"
                font.pixelSize: 15
                color: batteryTile.low ? Theme.errorContainerContent : Theme.primaryContainerContent
            }
        }

        // ── Power profiles ────────────────────────────────────────────────────
        Label {
            text: "Power profiles"
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.8
            font.capitalization: Font.AllUppercase
            color: Theme.primary
        }

        Row {
            spacing: 10

            Repeater {
                model: [
                    { profile: PowerProfile.Performance, name: "Performance", icon: "\u{F0E7}" },
                    { profile: PowerProfile.Balanced, name: "Balanced", icon: "\u{F24E}" },
                    { profile: PowerProfile.PowerSaver, name: "Powersave", icon: "\u{F06C}" }
                ]

                Rectangle {
                    id: profileCard

                    required property var modelData
                    readonly property bool active: PowerProfiles.profile === modelData.profile
                    readonly property bool available: modelData.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile

                    width: root.third
                    height: 56
                    radius: Theme.cr(18)
                    color: active ? Theme.withAlpha(Theme.primary, 0.16) : Theme.tileFill
                    border.color: active ? Theme.withAlpha(Theme.primary, 0.6) : "transparent"
                    border.width: 1
                    opacity: available ? 1 : 0.4

                    Behavior on color {
                        ColorAnimation { duration: Theme.normal }
                    }

                    Rectangle {
                        id: iconBox
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 34
                        radius: Theme.cr(11)
                        color: profileCard.active ? Theme.primary : Theme.tileFillHigh
                        border.width: Theme.tileEdge
                        border.color: Theme.tileEdgeColor

                        Icon {
                            anchors.centerIn: parent
                            text: profileCard.modelData.icon
                            font.pixelSize: 15
                            color: profileCard.active ? Theme.primaryContent : Theme.textMuted
                        }
                    }

                    Column {
                        anchors.left: iconBox.right
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Label {
                            text: profileCard.modelData.name
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.capitalization: Font.AllUppercase
                        }

                        Label {
                            text: profileCard.active ? "Active" : "Stdby"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                            font.capitalization: Font.AllUppercase
                            color: profileCard.active ? Theme.primary : Theme.textMuted
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: profileCard.available
                        cursorShape: Qt.PointingHandCursor
                        onClicked: PowerProfiles.profile = profileCard.modelData.profile
                    }
                }
            }
        }

        // ── CPU boost ──
        // per power profile (services/CpuBoost.qml): on in Performance, off in the
        // others until changed; hidden without boost
        Rectangle {
            id: boostRow

            // "on", "off", "setup" (helper missing), "unsupported", or ""
            readonly property string boost: CpuBoost.state
            readonly property bool on: CpuBoost.on

            width: parent.width
            height: 56
            radius: Theme.cr(18)
            visible: boost !== "" && boost !== "unsupported"
            color: on ? Theme.withAlpha(Theme.primary, 0.16) : Theme.tileFill
            border.color: on ? Theme.withAlpha(Theme.primary, 0.6) : "transparent"
            border.width: 1
            opacity: CpuBoost.busy ? 0.6 : CpuBoost.onBattery ? 0.75 : 1

            Behavior on color {
                ColorAnimation { duration: Theme.normal }
            }

            Rectangle {
                id: boostIcon
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                height: 34
                radius: Theme.cr(11)
                color: boostRow.on ? Theme.primary : Theme.tileFillHigh
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Icon {
                    anchors.centerIn: parent
                    // A rocket while it boosts, a snowflake while it keeps cool.
                    text: boostRow.boost === "setup" ? "\u{F0493}" : boostRow.on ? "\u{F0463}" : "\u{F0717}"
                    font.pixelSize: 15
                    color: boostRow.on ? Theme.primaryContent : Theme.textMuted
                }
            }

            Column {
                anchors.left: boostIcon.right
                anchors.leftMargin: 10
                anchors.right: boostSwitch.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Label {
                    text: "CPU boost"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.capitalization: Font.AllUppercase
                }

                Label {
                    width: parent.width
                    // the switch is the setting for the profile you're in
                    text: boostRow.boost === "setup" ? "Needs a one-time setup: scripts/install/cpu-boost-setup.sh"
                        : CpuBoost.needsUpdate ? "Needs a one-time update: scripts/install/cpu-boost-setup.sh again"
                        : CpuBoost.onBattery ? "Off on battery · never boosts unplugged, in any profile"
                        : boostRow.on ? "On in " + root.profileName(PowerProfiles.profile) + " · faster bursts, runs warmer"
                        : "Off in " + root.profileName(PowerProfiles.profile) + " · cooler, quieter, longer on battery"
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    color: boostRow.on ? Theme.primary : Theme.textMuted
                }
            }

            // On / off.
            Rectangle {
                id: boostSwitch
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: boostRow.boost !== "setup"
                width: 40
                height: 22
                radius: Theme.cr(11)
                color: boostRow.on ? Theme.primary : Theme.tileFillHigh
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Rectangle {
                    width: 16
                    height: 16
                    radius: Theme.cr(8)
                    anchors.verticalCenter: parent.verticalCenter
                    x: boostRow.on ? parent.width - width - 3 : 3
                    color: boostRow.on ? Theme.primaryContent : Theme.textMuted

                    Behavior on x {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }
                }
            }

            // no password (polkit rule); if not set up, it says how
            MouseArea {
                anchors.fill: parent
                // unplugged it stays off: nothing to switch
                enabled: !CpuBoost.busy && !CpuBoost.onBattery
                cursorShape: Qt.PointingHandCursor
                onClicked: CpuBoost.toggle()
            }

            // Look again whenever the card opens: the setup may have run since.
            Connections {
                target: root
                function onShownChanged() {
                    if (root.shown)
                        CpuBoost.refresh();
                }
            }
        }

        // ── Battery saver ──
        // unplugged: Powersave, boost off; plugged: back. Only its on/off here.
        Rectangle {
            id: saverRow

            readonly property bool on: BatterySaver.enabled

            width: parent.width
            height: 56
            radius: Theme.cr(18)
            color: BatterySaver.active ? Theme.withAlpha(Theme.tertiary, 0.16) : Theme.tileFill
            border.color: BatterySaver.active ? Theme.withAlpha(Theme.tertiary, 0.6) : "transparent"
            border.width: 1

            Behavior on color {
                ColorAnimation { duration: Theme.normal }
            }

            Rectangle {
                id: saverIcon
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                height: 34
                radius: Theme.cr(11)
                color: saverRow.on ? Theme.tertiary : Theme.tileFillHigh
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Icon {
                    anchors.centerIn: parent
                    text: "\u{F032A}"
                    font.pixelSize: 15
                    color: saverRow.on ? Theme.tertiaryContent : Theme.textMuted
                }
            }

            Column {
                anchors.left: saverIcon.right
                anchors.leftMargin: 10
                anchors.right: saverSwitch.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Label {
                    text: "Battery saver"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.capitalization: Font.AllUppercase
                }

                // On, it waits for the battery: on AC the profile is yours.
                Label {
                    width: parent.width
                    text: !saverRow.on ? "Off · unplugging changes nothing"
                        : BatterySaver.active ? "Saving now · Powersave until you plug in, then " + root.profileName(BatterySaver.saved?.profile) + " again"
                        : PowerProfiles.profile === PowerProfile.PowerSaver ? "Auto · on battery it stays on Powersave"
                        : "Auto · on battery: Powersave, back to " + root.profileName(PowerProfiles.profile) + " on AC"
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    color: BatterySaver.active ? Theme.tertiary : Theme.textMuted
                }
            }

            Rectangle {
                id: saverSwitch
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 22
                radius: Theme.cr(11)
                color: saverRow.on ? Theme.tertiary : Theme.tileFillHigh
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Rectangle {
                    width: 16
                    height: 16
                    radius: Theme.cr(8)
                    anchors.verticalCenter: parent.verticalCenter
                    x: saverRow.on ? parent.width - width - 3 : 3
                    color: saverRow.on ? Theme.tertiaryContent : Theme.textMuted

                    Behavior on x {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: BatterySaver.setEnabled(!BatterySaver.enabled)
            }
        }
    }

    BatteryDetails {
        width: parent.width
        visible: root.page === "battery"
        onBack: root.page = "stats"
    }

    CpuDetails {
        width: parent.width
        visible: root.page === "cpu"
        onBack: root.page = "stats"
    }

    GpuDetails {
        width: parent.width
        visible: root.page === "gpu"
        onBack: root.page = "stats"
    }

    ThermalDetails {
        width: parent.width
        visible: root.page === "thermal"
        onBack: root.page = "stats"
    }

    MemoryDetails {
        width: parent.width
        visible: root.page === "ram"
        onBack: root.page = "stats"
    }

    SwapDetails {
        width: parent.width
        visible: root.page === "swap"
        onBack: root.page = "stats"
    }

    DiskDetails {
        width: parent.width
        visible: root.page === "disk"
        onBack: root.page = "stats"
    }

    ProcessDetails {
        width: parent.width
        visible: root.page === "procs"
        onBack: root.page = "stats"
    }

    // Stats tile: icon and %, name and detail, wavy level; error colour when
    // `hot`; `clickable` adds hover and `clicked`.
    component StatTile: Rectangle {
        id: tile

        property string icon
        property string name
        property string detail
        property int percent: 0
        property bool hot: percent >= 85
        property bool clickable: false

        signal clicked

        height: 92
        radius: Theme.cr(18)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
            opacity: tile.clickable && mouse.containsMouse ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        Icon {
            x: 14
            y: 14
            text: tile.icon
            font.pixelSize: 15
            color: tile.hot ? Theme.error : Theme.primary
        }

        Label {
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 12
            text: tile.percent + "%"
            font.pixelSize: 15
            font.weight: Font.Bold
            color: tile.hot ? Theme.error : Theme.primary
        }

        Label {
            x: 14
            y: 36
            text: tile.name
            font.pixelSize: 13
            font.weight: Font.Bold
        }

        // A chevron says the tile opens a page.
        Icon {
            anchors.right: parent.right
            anchors.rightMargin: 12
            y: 38
            visible: tile.clickable
            text: "\u{F0142}"
            font.pixelSize: 13
            color: Theme.textMuted
        }

        Label {
            x: 14
            y: 53
            width: parent.width - 28
            text: tile.detail
            elide: Text.ElideRight
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        WavyBar {
            x: 12
            y: 72
            width: parent.width - 24
            value: tile.percent / 100
            color: tile.hot ? Theme.error : Theme.primary
            animate: Bus.showing("system")
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: tile.clickable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }
}
