import QtQuick
import Quickshell
import Quickshell.Networking
import qs.common
import qs.services
import qs.widgets

// The Wi-Fi card (Bus.card "wifi"; the chevron or a right-click on the Wi-Fi
// tile): on/off, the network you're on, and the ones in reach, saved ones
// first, then by strength. A click connects; a new secured network asks for
// its password here. NetworkManager does the work and keeps the passwords.
// While a password is typed the list holds still (a rebuilt list lost what
// was typed); scanning goes on.
Column {
    id: root

    property bool shown: false
    // Its own title row with the switch; off where a host draws those (a
    // style's quick settings page).
    property bool header: true
    readonly property var device: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wired: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property bool enabled: Networking.wifiEnabled
    // the networks in reach, strongest first, as the scans find them
    readonly property var live: (device?.networks.values ?? [])
        .filter(n => n.name)
        .sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength))
    // the list shown: the live one, held while a password is typed (set, not
    // bound). Names only: a network gone from a scan is deleted, and holding
    // it gave null rows and a crash. Each row finds its network by name.
    property var networks: []
    // The network asking for its password, by name, what has been typed for
    // it (kept here, so a row made anew still has it), and what went wrong.
    property string asking: ""
    property string typed: ""
    property string failed: ""
    property string failReason: ""

    onLiveChanged: if (asking === "") networks = live.map(n => n.name)
    onAskingChanged: if (asking === "") networks = live.map(n => n.name)
    Component.onCompleted: networks = live.map(n => n.name)

    function bars(n) {
        const s = n.signalStrength;
        const lock = n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe;
        const level = s >= 0.75 ? 4 : s >= 0.5 ? 3 : s >= 0.25 ? 2 : 1;
        return lock ? ["", "\u{F0921}", "\u{F0924}", "\u{F0927}", "\u{F092A}"][level]
            : ["", "\u{F091F}", "\u{F0922}", "\u{F0925}", "\u{F0928}"][level];
    }

    function secured(n) {
        return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe;
    }

    function pick(n) {
        failed = "";
        if (!n || n.connected || !n.connect)
            return;
        if (n.known || !secured(n)) {
            asking = "";
            n.connect();
        } else {
            typed = "";
            asking = asking === n.name ? "" : n.name;
        }
    }

    // Look for networks only while the card shows.
    Binding {
        when: root.device !== null
        target: root.device
        property: "scannerEnabled"
        value: root.shown && root.enabled
    }

    onShownChanged: if (!shown) {
        asking = "";
        typed = "";
        failed = "";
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
                text: root.enabled ? "\u{F0928}" : "\u{F05AA}"
                font.pixelSize: 18
                color: root.enabled ? Theme.primary : Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: "Wi-Fi"
                font.pixelSize: 15
                font.weight: Font.Bold
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            BarButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 30
                icon: "\u{F062E}"
                tooltip: "Connection details, VPN and DNS (the network menu)"
                onClicked: {
                    Bus.card = "";
                    Run.app([Paths.script("network/net-menu.sh")]);
                }
            }

            Switch {
                anchors.verticalCenter: parent.verticalCenter
                checked: root.enabled
                onToggled: Toggles.flip("wifi")
            }
        }
    }

    // Wired, when a cable is in.
    Rectangle {
        width: parent.width
        height: 44
        radius: Theme.cr(14)
        visible: root.wired !== null
        color: Theme.tileFill

        Row {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0200}"
                font.pixelSize: 16
                color: Theme.primary
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: "Ethernet · connected" + (root.wired?.linkSpeed > 0 ? " · " + root.wired.linkSpeed + " Mb/s" : "")
                font.weight: Font.DemiBold
            }
        }
    }

    Label {
        width: parent.width
        visible: !root.enabled
        topPadding: 10
        bottomPadding: 10
        horizontalAlignment: Text.AlignHCenter
        text: Networking.wifiHardwareEnabled ? "Wi-Fi is off." : "Wi-Fi is switched off by the hardware switch or airplane mode."
        color: Theme.textMuted
        font.weight: Font.Normal
    }

    Label {
        width: parent.width
        visible: root.enabled && root.networks.length === 0
        topPadding: 10
        bottomPadding: 10
        horizontalAlignment: Text.AlignHCenter
        text: root.device ? "Looking for networks…" : "No Wi-Fi device."
        color: Theme.textMuted
        font.weight: Font.Normal
    }

    // ── Networks ──────────────────────────────────────────────────────────
    ListView {
        id: list

        width: parent.width
        height: Math.min(contentHeight, 380)
        visible: root.enabled && root.networks.length > 0
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: root.networks

        delegate: Rectangle {
            id: row

            required property var modelData
            // the network of that name now, or what's left of it (gone from
            // the scan while the list was held)
            readonly property var liveNet: root.live.find(x => x.name === modelData) ?? null
            readonly property var net: liveNet ?? ({ name: modelData, connected: false, known: false, signalStrength: 0, security: WifiSecurityType.Open, state: ConnectionState.Disconnected, stateChanging: false })
            readonly property bool busy: net.state === ConnectionState.Connecting || net.stateChanging
            readonly property bool open: root.asking === net.name

            width: ListView.view.width
            height: 52 + (open ? passwordBox.height + 10 : 0) + (root.failed === net.name ? 18 : 0)
            radius: Theme.cr(16)
            color: net.connected ? Theme.withAlpha(Theme.primary, 0.14) : rowMouse.containsMouse || open ? Theme.tileFillHigh : Theme.tileFill
            Behavior on height {
                NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
            }

            Connections {
                target: row.liveNet
                function onConnectionFailed(reason) {
                    root.failed = row.net.name;
                    if (reason !== ConnectionFailReason.NoSecrets && reason !== ConnectionFailReason.WifiAuthTimeout)
                        root.typed = "";
                    root.failReason = reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout
                        ? "Wrong password? Try again." : "Couldn't connect (" + ConnectionFailReason.toString(reason) + ").";
                    if (root.secured(row.net) && reason === ConnectionFailReason.NoSecrets)
                        root.asking = row.net.name;
                }
            }

            MouseArea {
                id: rowMouse
                width: parent.width
                height: 52
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.pick(row.net)
            }

            Icon {
                x: 14
                y: 26 - height / 2
                text: root.bars(row.net)
                font.pixelSize: 18
                color: row.net.connected ? Theme.primary : Theme.text
            }

            Column {
                x: 46
                y: 26 - height / 2
                width: parent.width - x - actions.width - 20
                spacing: 1

                Label {
                    width: parent.width
                    text: row.net.name
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.weight: row.net.connected ? Font.Bold : Font.DemiBold
                }

                Label {
                    width: parent.width
                    text: row.busy ? "Connecting…"
                        : row.net.connected ? "Connected"
                        : (row.net.known ? "Saved · " : "") + (root.secured(row.net) ? WifiSecurityType.toString(row.net.security).replace("Wpa", "WPA").replace("Psk", "") : "Open")
                    elide: Text.ElideRight
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: row.net.connected ? Theme.primary : Theme.textMuted
                }
            }

            Row {
                id: actions

                anchors.right: parent.right
                anchors.rightMargin: 10
                y: 26 - height / 2
                spacing: 4

                BarButton {
                    visible: row.net.connected
                    implicitHeight: 30
                    text: "Disconnect"
                    onClicked: row.liveNet?.disconnect()
                }

                // a join code a phone's camera reads (the tools card's QR page)
                BarButton {
                    visible: row.net.known && root.secured(row.net)
                    implicitHeight: 30
                    icon: "\u{F0497}"
                    tooltip: "Share: a QR code a phone joins with"
                    onClicked: {
                        Bus.qrWifi = row.net.name;
                        Bus.cardPage = "qr";
                        Bus.card = "hub";
                    }
                }

                BarButton {
                    visible: row.net.known
                    implicitHeight: 30
                    icon: "\u{F01B4}"
                    tooltip: "Forget this network and its password"
                    onClicked: row.liveNet?.forget()
                }
            }

            // The password, for a secured network not used before.
            Rectangle {
                id: passwordBox

                x: 12
                y: 52
                width: parent.width - 24
                height: 40
                radius: Theme.cr(12)
                visible: row.open
                color: Theme.surfaceContainer
                border.width: 1
                border.color: password.activeFocus ? Theme.primary : Theme.islandBorder

                TextInput {
                    id: password

                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: show.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    echoMode: show.revealed ? TextInput.Normal : TextInput.Password
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text
                    clip: true
                    text: row.open ? root.typed : ""
                    onTextEdited: {
                        root.typed = text;
                        // the "too short" note goes as soon as it's long enough
                        if (root.failed === row.net.name && text.length >= 8)
                            root.failed = "";
                    }
                    // opened, or this row made anew while it was open
                    onVisibleChanged: if (visible) {
                        text = root.typed;
                        forceActiveFocus();
                    }
                    // (a moment later: a row just made isn't in the window yet)
                    Component.onCompleted: if (row.open) Qt.callLater(() => password.forceActiveFocus())
                    // either Enter, the number pad's too
                    Keys.onReturnPressed: join.tryJoin()
                    Keys.onEnterPressed: join.tryJoin()
                    Keys.onEscapePressed: root.asking = ""

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !password.text
                        text: "Password"
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                BarButton {
                    id: show

                    property bool revealed: false

                    anchors.right: join.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    icon: revealed ? "\u{F0209}" : "\u{F0208}"
                    onClicked: revealed = !revealed
                }

                BarButton {
                    id: join

                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    text: "Connect"
                    active: password.text.length >= 8
                    activeFill: Theme.primary
                    activeContent: Theme.primaryContent
                    onClicked: tryJoin()
                    // Too short says so under the network instead of doing
                    // nothing (a Wi-Fi password is 8 characters or more)
                    function tryJoin() {
                        if (password.text.length < 8) {
                            root.failReason = password.text.length === 0 ? "Type the password first" : "Too short: a Wi-Fi password has at least 8 characters";
                            root.failed = row.net.name;
                            return;
                        }
                        root.failed = "";
                        row.liveNet?.connectWithPsk(password.text);
                        // kept until it's known to be right: a wrong one opens
                        // the box again with it, to fix
                        root.asking = "";
                    }
                }
            }

            Label {
                x: 46
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                visible: root.failed === row.net.name
                text: root.failReason
                font.pixelSize: Theme.smallSize
                font.weight: Font.DemiBold
                color: Theme.error
            }
        }
    }
}
