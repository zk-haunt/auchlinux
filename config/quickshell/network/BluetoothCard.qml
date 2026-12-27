import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs.common
import qs.services
import qs.widgets

// The Bluetooth card (Bus.card "bluetooth"; the chevron or a right-click on
// the Bluetooth tile): on/off, connected devices with their battery, paired
// ones, then nearby ones to pair. BlueZ does the work (Quickshell.Bluetooth);
// PIN and code questions go to network/PairCard.qml, or to blueman's dialogs
// with Settings → Services → Bluetooth → "Pairing asks here" off.
Column {
    id: root

    property bool shown: false
    // Its own title row with the switch; off where a host draws those (a
    // style's quick settings page).
    property bool header: true
    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property var devices: (adapter?.devices.values ?? []).filter(d => d.paired || d.connected || named(d))
    readonly property var connected: devices.filter(d => d.connected)
    readonly property var paired: devices.filter(d => d.paired && !d.connected)
    readonly property var nearby: devices.filter(d => !d.paired && !d.connected)
        .sort((a, b) => (a.name || "").localeCompare(b.name || ""))

    // A device in reach that says what it is (many only give an address).
    function named(d) {
        const n = d.deviceName || "";
        return n !== "" && n.replace(/[-:]/g, "").toUpperCase() !== d.address.replace(/:/g, "").toUpperCase();
    }

    function icon(d) {
        const i = d.icon || "";
        if (i.includes("headset") || i.includes("headphone") || i.startsWith("audio-card"))
            return "\u{F02CB}";
        if (i.includes("speaker") || i.startsWith("audio"))
            return "\u{F04C3}";
        if (i.includes("mouse"))
            return "\u{F037D}";
        if (i.includes("keyboard"))
            return "\u{F030C}";
        if (i.includes("gaming"))
            return "\u{F0297}";
        if (i.includes("phone"))
            return "\u{F011C}";
        if (i.includes("computer"))
            return "\u{F0322}";
        if (i.includes("watch"))
            return "\u{F0589}";
        return "\u{F00AF}";
    }

    // Look for new devices only while the card shows: discovery costs power
    // and slows what's connected.
    Binding {
        when: root.adapter !== null
        target: root.adapter
        property: "discovering"
        value: root.shown && root.enabled
    }

    spacing: 12

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        visible: root.header
        width: parent.width
        height: 34

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: root.enabled ? "\u{F00AF}" : "\u{F00B2}"
                font.pixelSize: 18
                color: root.enabled ? Theme.primary : Theme.textMuted
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                Label {
                    text: "Bluetooth"
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                Label {
                    visible: root.enabled && (root.adapter?.discovering ?? false)
                    text: "Looking for devices…"
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }

        Switch {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: root.enabled
            onToggled: Toggles.flip("bluetooth")
        }
    }

    Label {
        width: parent.width
        visible: !root.adapter || !root.enabled
        topPadding: 10
        bottomPadding: 10
        horizontalAlignment: Text.AlignHCenter
        // Off is a soft rfkill block (quick-toggles.sh), so Blocked is just off.
        text: !root.adapter ? "No Bluetooth adapter." : "Bluetooth is off."
        color: Theme.textMuted
        font.weight: Font.Normal
    }

    // ── Devices ───────────────────────────────────────────────────────────
    Flickable {
        width: parent.width
        height: Math.min(lists.implicitHeight, 420)
        visible: root.enabled
        contentHeight: lists.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: lists

            width: parent.width
            spacing: 12

            Repeater {
                model: [
                    { title: "Connected", list: root.connected },
                    { title: "Paired", list: root.paired },
                    { title: "Nearby", list: root.nearby }
                ]

                delegate: Column {
                    id: group

                    required property var modelData

                    width: lists.width
                    spacing: 4
                    visible: modelData.list.length > 0 || modelData.title === "Nearby"

                    Label {
                        leftPadding: 4
                        bottomPadding: 2
                        text: group.modelData.title
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Bold
                        color: Theme.primary
                    }

                    Label {
                        leftPadding: 4
                        visible: group.modelData.title === "Nearby" && group.modelData.list.length === 0
                        text: "Nothing new in reach. Put a device in pairing mode."
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }

                    Repeater {
                        model: group.modelData.list

                        delegate: DeviceRow {
                            required property var modelData
                            device: modelData
                            width: group.width
                        }
                    }
                }
            }
        }
    }

    component DeviceRow: Rectangle {
        id: row

        property var device
        readonly property bool busy: device.state === BluetoothDeviceState.Connecting || device.state === BluetoothDeviceState.Disconnecting || device.pairing

        height: 52
        radius: Theme.cr(16)
        color: device.connected ? Theme.withAlpha(Theme.primary, 0.14) : rowMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

        // Once paired: trusted, so it reconnects by itself, and connected.
        Connections {
            target: row.device
            function onPairedChanged() {
                if (row.device.paired) {
                    row.device.trusted = true;
                    row.device.connect();
                }
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (row.busy)
                    return;
                if (row.device.connected)
                    row.device.disconnect();
                else if (row.device.paired)
                    row.device.connect();
                else
                    row.device.pair();
            }
        }

        Icon {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon(row.device)
            font.pixelSize: 18
            color: row.device.connected ? Theme.primary : Theme.text
        }

        Column {
            x: 46
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - actions.width - 20
            spacing: 1

            Label {
                width: parent.width
                text: row.device.name || row.device.deviceName || row.device.address
                elide: Text.ElideRight
                font.pixelSize: 13
                font.weight: row.device.connected ? Font.Bold : Font.DemiBold
            }

            Label {
                width: parent.width
                text: row.device.pairing ? "Pairing… (confirm on the device if it asks)"
                    : row.device.state === BluetoothDeviceState.Connecting ? "Connecting…"
                    : row.device.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                    : row.device.connected ? "Connected" + (row.device.batteryAvailable ? " · battery " + Math.round(row.device.battery * 100) + "%" : "")
                    : row.device.paired ? "Paired · click to connect"
                    : "Click to pair"
                elide: Text.ElideRight
                font.pixelSize: Theme.smallSize
                font.weight: Font.Normal
                color: row.device.connected ? Theme.primary : Theme.textMuted
            }
        }

        Row {
            id: actions

            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            // The battery, as a small gauge.
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: row.device.connected && row.device.batteryAvailable
                width: 26
                height: 12
                radius: Theme.cr(3)
                color: "transparent"
                border.width: 1.5
                border.color: Theme.textMuted

                Rectangle {
                    x: 2
                    y: 2
                    width: (parent.width - 4) * Math.max(0, Math.min(1, row.device.battery))
                    height: parent.height - 4
                    radius: Theme.cr(1.5)
                    color: row.device.battery <= 0.15 ? Theme.error : Theme.primary
                }
            }

            BarButton {
                visible: row.device.pairing
                implicitHeight: 30
                text: "Cancel"
                onClicked: row.device.cancelPair()
            }

            BarButton {
                visible: row.device.paired && !row.busy
                implicitHeight: 30
                icon: "\u{F01B4}"
                tooltip: "Forget this device (pair again to use it)"
                onClicked: row.device.forget()
            }
        }
    }
}
