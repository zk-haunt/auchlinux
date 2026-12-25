import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// Network page (Tools card): connection and quality, speed now and lately,
// addresses, encrypted DNS, firewall, VPN, and check buttons. State from
// net-menu.sh --json (no network request) every few seconds; speed from the
// interface counters each second. A click on a detail copies it.
Column {
    id: root

    // net-menu.sh --json: dev, name, type, signal, freq, rate, security, ip,
    // ip6, mac, gateway, dns, provider, dot, vpn, connectivity, firewall,
    // firewallText
    property var info: ({})
    // bytes a second now, and the last minutes of it, newest last
    property real rxRate: 0
    property real txRate: 0
    property real rxTotal: 0
    property real txTotal: 0
    property var rxHistory: []
    property var txHistory: []
    property var last: null
    // what the buttons found out
    property string publicIp: ""
    property bool askingIp: false
    property var pings: null
    property bool pinging: false
    property string checked: ""
    property bool checking: false
    property bool confirmRestart: false
    property bool restarting: false
    property string copied: ""

    readonly property bool live: visible && Bus.showing("hub")
    readonly property int samples: 60
    readonly property bool online: (info.dev ?? "") !== ""
    readonly property bool wireless: (info.type ?? "").includes("wireless")
    readonly property int signal: Number(info.signal) || 0
    readonly property real peak: Math.max(1024, ...rxHistory, ...txHistory)

    signal back
    // another page of the card (the firewall's)
    signal openPage(string name)

    // Bytes as "340 KB" or "1.2 GB", in 1024s.
    function size(bytes) {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let v = Math.max(0, bytes), i = 0;
        while (v >= 1024 && i < units.length - 1) {
            v /= 1024;
            i++;
        }
        return (i > 0 && v < 10 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
    }

    function copy(text) {
        if (!text)
            return;
        Quickshell.clipboardText = text;
        root.copied = text;
        copiedTimer.restart();
    }

    // What NetworkManager last found, in words, and its colour.
    readonly property var reach: ({
            full: ["Online", Theme.success],
            limited: ["Limited", Theme.warning],
            portal: ["Sign-in page", Theme.warning],
            none: ["Offline", Theme.error]
        })[info.connectivity ?? ""] ?? [online ? "Connected" : "Offline", online ? Theme.textMuted : Theme.error]

    spacing: 12

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: state
        command: [Paths.script("network/net-menu.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 5000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!state.running) state.running = true
    }

    FileView {
        id: rxFile
        path: root.online ? "/sys/class/net/" + root.info.dev + "/statistics/rx_bytes" : ""
        printErrors: false
    }

    FileView {
        id: txFile
        path: root.online ? "/sys/class/net/" + root.info.dev + "/statistics/tx_bytes" : ""
        printErrors: false
    }

    Timer {
        interval: 1000
        running: root.live && root.online
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            rxFile.reload();
            txFile.reload();
            const rx = Number(rxFile.text()) || 0, tx = Number(txFile.text()) || 0, now = Date.now();
            if (rx <= 0 && tx <= 0)
                return;
            if (root.last && now > root.last.t && rx >= root.last.rx && tx >= root.last.tx) {
                const secs = (now - root.last.t) / 1000;
                root.rxRate = (rx - root.last.rx) / secs;
                root.txRate = (tx - root.last.tx) / secs;
                root.rxHistory = root.rxHistory.concat(root.rxRate).slice(-root.samples);
                root.txHistory = root.txHistory.concat(root.txRate).slice(-root.samples);
            }
            root.last = { t: now, rx: rx, tx: tx };
            root.rxTotal = rx;
            root.txTotal = tx;
        }
    }

    // A page shown again starts its line afresh; the answers go too.
    onLiveChanged: if (live) {
        DataUsage.refresh();
    } else {
        last = null;
        rxHistory = [];
        txHistory = [];
        rxRate = 0;
        txRate = 0;
        confirmRestart = false;
        pings = null;
        checked = "";
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copied = ""
    }

    // The buttons' scripts: each prints one JSON line.
    Process {
        id: ipJob
        command: [Paths.script("network/net-menu.sh"), "public-ip"]
        onRunningChanged: root.askingIp = running
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.publicIp = JSON.parse(text).ip || "no answer";
                } catch (e) {
                    root.publicIp = "no answer";
                }
            }
        }
    }

    Process {
        id: pingJob
        command: [Paths.script("network/net-menu.sh"), "ping"]
        onRunningChanged: root.pinging = running
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.pings = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: checkJob
        command: [Paths.script("network/net-menu.sh"), "check"]
        onRunningChanged: root.checking = running
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.checked = JSON.parse(text).state;
                } catch (e) {}
                state.running = true;
            }
        }
    }

    Process {
        id: restartJob
        command: [Paths.script("network/net-menu.sh"), "restart"]
        onRunningChanged: {
            root.restarting = running;
            if (!running)
                state.running = true;
        }
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Network"
            onClicked: root.back()
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: root.reach[1]
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.reach[0]
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.reach[1]
            }
        }
    }

    // ── The connection ────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 86
        radius: 20
        color: Theme.tileFill

        Rectangle {
            id: disc

            x: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 50
            height: 50
            radius: 25
            color: root.online ? Theme.primaryContainer : Theme.errorContainer

            Icon {
                anchors.centerIn: parent
                text: !root.online ? "\u{F05AA}" : !root.wireless ? "\u{F0200}"
                    : root.signal >= 75 ? "\u{F0928}" : root.signal >= 50 ? "\u{F0925}" : root.signal >= 25 ? "\u{F0922}" : "\u{F091F}"
                font.pixelSize: 24
                color: root.online ? Theme.primaryContainerContent : Theme.errorContainerContent
            }
        }

        Column {
            anchors.left: disc.right
            anchors.leftMargin: 14
            anchors.right: signalChip.visible ? signalChip.left : parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Label {
                width: parent.width
                text: root.online ? (root.info.name || root.info.dev) : "Not connected"
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: !root.online ? "No default route: nothing reaches the internet"
                    : [root.wireless ? "Wi-Fi" : "Wired", root.info.dev,
                       root.info.freq ? (Number(String(root.info.freq).split(" ")[0]) >= 5000 ? "5 GHz" : "2.4 GHz") : "",
                       root.info.rate || "", (root.info.security || "").replace(/ /g, "/")].filter(s => s).join(" · ")
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            id: signalChip

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            visible: root.online && root.wireless && root.signal > 0
            width: signalRow.implicitWidth + 22
            height: 32
            radius: 16
            color: Theme.withAlpha(root.signal >= 50 ? Theme.success : root.signal >= 30 ? Theme.warning : Theme.error, 0.16)

            Row {
                id: signalRow

                anchors.centerIn: parent
                spacing: 5

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F05A9}"
                    font.pixelSize: 13
                    color: root.signal >= 50 ? Theme.success : root.signal >= 30 ? Theme.warning : Theme.error
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.signal + "%"
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
            }
        }
    }

    // ── Traffic ───────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 118
        radius: 18
        color: Theme.tileFill
        visible: root.online

        Row {
            x: 16
            y: 12
            spacing: 26

            Repeater {
                model: [["\u{F01DA}", "Down", root.rxRate, Theme.primary], ["\u{F0552}", "Up", root.txRate, Theme.tertiary]]

                Row {
                    required property var modelData
                    spacing: 9

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[0]
                        font.pixelSize: 18
                        color: modelData[3]
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Label {
                            text: root.last ? root.size(modelData[2]) + "/s" : "…"
                            font.pixelSize: 14
                            font.weight: Font.Bold
                        }

                        Label {
                            text: modelData[1]
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                            font.capitalization: Font.AllUppercase
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }

        Column {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 13
            spacing: 2

            Label {
                anchors.right: parent.right
                text: "since it connected"
                font.pixelSize: 9
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Label {
                anchors.right: parent.right
                text: "↓ " + root.size(root.rxTotal) + "   ↑ " + root.size(root.txTotal)
                font.pixelSize: 11
                font.weight: Font.Bold
            }
        }

        // the last minutes: down in accent, up in tertiary, scaled to the peak
        Item {
            id: chart

            function line(history) {
                const step = width / (root.samples - 1), n = history.length;
                return history.map((v, i) => Qt.point(width - (n - 1 - i) * step, height - Math.min(1, v / root.peak) * height));
            }

            x: 16
            y: 58
            width: parent.width - 32
            height: parent.height - 70

            Rectangle {
                y: parent.height
                width: parent.width
                height: 1
                color: Theme.withAlpha(Theme.text, 0.08)
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: Theme.primary
                    strokeWidth: 2
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline {
                        path: chart.line(root.rxHistory)
                    }
                }

                ShapePath {
                    strokeColor: Theme.tertiary
                    strokeWidth: 2
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline {
                        path: chart.line(root.txHistory)
                    }
                }
            }
        }
    }

    // ── Data used ─────────────────────────────────────────────────────────
    // Data used: today, 7 days, month (services/DataUsage.qml, while the
    // shell runs), and today per network (to watch a metered hotspot).
    Rectangle {
        id: used

        readonly property real most: Math.max(1, ...DataUsage.days.map(d => d.rx + d.tx))
        readonly property var kindIcon: ({ wifi: "\u{F05A9}", usb: "\u{F0553}", wired: "\u{F0200}" })

        width: parent.width
        height: usedColumn.implicitHeight + 24
        radius: 18
        color: Theme.tileFill
        visible: DataUsage.days.length > 0

        Column {
            id: usedColumn

            x: 16
            y: 12
            width: parent.width - 32
            spacing: 10

            Item {
                width: parent.width
                height: usedToday.implicitHeight

                Column {
                    id: usedToday
                    spacing: 1

                    Label {
                        text: "↓ " + DataUsage.size(DataUsage.today.rx) + "   ↑ " + DataUsage.size(DataUsage.today.tx)
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }

                    Label {
                        text: "Data used today"
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        font.capitalization: Font.AllUppercase
                        color: Theme.textMuted
                    }
                }

                Column {
                    anchors.right: parent.right
                    spacing: 1

                    Label {
                        anchors.right: parent.right
                        text: DataUsage.size(DataUsage.month.rx + DataUsage.month.tx)
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        anchors.right: parent.right
                        text: "this month"
                        font.pixelSize: 9
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }

            // the last 7 days, today on the right: down in the accent, up above it
            Row {
                width: parent.width
                height: 54
                spacing: 6

                Repeater {
                    model: DataUsage.days

                    Item {
                        id: dayBar

                        required property var modelData
                        required property int index
                        readonly property real total: modelData.rx + modelData.tx
                        readonly property bool isToday: index === DataUsage.days.length - 1

                        width: (parent.width - 6 * 6) / 7
                        height: parent.height

                        Column {
                            anchors.bottom: dayName.top
                            anchors.bottomMargin: 3
                            width: parent.width

                            Rectangle {
                                width: parent.width
                                height: Math.max(dayBar.modelData.tx > 0 ? 2 : 0, (dayBar.height - 16) * dayBar.modelData.tx / used.most)
                                topLeftRadius: 4
                                topRightRadius: 4
                                color: Theme.tertiary
                            }

                            Rectangle {
                                width: parent.width
                                height: Math.max(2, (dayBar.height - 16) * dayBar.modelData.rx / used.most)
                                topLeftRadius: dayBar.modelData.tx > 0 ? 0 : 4
                                topRightRadius: dayBar.modelData.tx > 0 ? 0 : 4
                                color: dayBar.total > 0 ? Theme.primary : Theme.withAlpha(Theme.text, 0.1)
                            }
                        }

                        Label {
                            id: dayName
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: dayBar.isToday ? "Today" : new Date(dayBar.modelData.date + "T12:00:00").toLocaleDateString(Qt.locale(), "ddd")
                            font.pixelSize: 9
                            font.weight: dayBar.isToday ? Font.Bold : Font.Normal
                            color: dayBar.isToday ? Theme.text : Theme.textMuted
                        }

                        MouseArea {
                            id: dayHover
                            anchors.fill: parent
                            hoverEnabled: true
                        }

                        Tooltip {
                            target: dayBar
                            hovered: dayHover.containsMouse
                            text: new Date(dayBar.modelData.date + "T12:00:00").toLocaleDateString(Qt.locale(), "dddd d MMM") + ": ↓ " + DataUsage.size(dayBar.modelData.rx) + "  ↑ " + DataUsage.size(dayBar.modelData.tx)
                        }
                    }
                }
            }

            // today per network
            Repeater {
                model: DataUsage.today.nets ?? []

                Row {
                    required property var modelData
                    width: usedColumn.width
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: used.kindIcon[modelData.kind] ?? "\u{F0200}"
                        font.pixelSize: 14
                        color: Theme.textMuted
                    }

                    // the network's name comes from outside: plain text (Label)
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 30 - netAmount.implicitWidth
                        text: modelData.name + (modelData.kind === "usb" ? "  (phone, USB)" : "")
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.Normal
                    }

                    Label {
                        id: netAmount
                        anchors.verticalCenter: parent.verticalCenter
                        text: "↓ " + DataUsage.size(modelData.rx) + "  ↑ " + DataUsage.size(modelData.tx)
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }
                }
            }
        }
    }

    // ── Details ───────────────────────────────────────────────────────────
    Grid {
        visible: root.online
        columns: 2
        spacing: 8

        Repeater {
            model: [
                { title: "Address", value: (root.info.ip || "").split("/")[0], note: root.info.ip6 ? "IPv6 too" : "IPv4", copy: (root.info.ip || "").split("/")[0], icon: "\u{F0A5F}" },
                { title: "Gateway", value: root.info.gateway || "none", note: root.pings?.gateway ? root.pings.gateway + " ms away" : "your router", copy: root.info.gateway, icon: "\u{F0484}" },
                { title: "DNS", value: root.info.provider || "none", note: (root.info.dot ? "encrypted" : "NOT encrypted") + (root.info.dns ? " · " + root.info.dns : ""), copy: root.info.dns, icon: root.info.dot ? "\u{F0483}" : "\u{F099D}", bad: !root.info.dot },
                { title: "Firewall", value: root.info.firewall === "critical" ? "Off" : root.info.firewall ? "On" : "Unknown", note: (root.info.firewallText || "").replace(/^(on|off) · /, ""), copy: "", icon: root.info.firewall === "critical" ? "\u{F0B5F}" : "\u{F0565}", bad: root.info.firewall === "critical" },
                { title: "VPN", value: root.info.vpn || "None", note: root.info.vpn ? "WireGuard, up" : "no tunnel up", copy: root.info.vpn, icon: "\u{F0582}" },
                { title: "Hardware address", value: root.info.mac || "", note: root.info.dev || "", copy: root.info.mac, icon: "\u{F0EAF}" }
            ]

            Rectangle {
                id: fact

                required property var modelData

                width: (root.width - 8) / 2
                height: 56
                radius: 16
                color: factMouse.containsMouse && modelData.copy ? Theme.tileFillHigh : Theme.tileFill

                Icon {
                    id: factIcon

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: fact.modelData.icon
                    font.pixelSize: 17
                    color: fact.modelData.bad ? Theme.error : Theme.primary
                }

                Column {
                    anchors.left: factIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        text: fact.modelData.title
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        font.capitalization: Font.AllUppercase
                        color: Theme.textMuted
                    }

                    Label {
                        width: parent.width
                        text: root.copied !== "" && root.copied === fact.modelData.copy ? "Copied" : fact.modelData.value
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: fact.modelData.bad ? Theme.error : Theme.text
                    }

                    Label {
                        width: parent.width
                        text: fact.modelData.note
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                MouseArea {
                    id: factMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: fact.modelData.copy ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.copy(fact.modelData.copy)
                }
            }
        }
    }

    // ── Checks ────────────────────────────────────────────────────────────
    Flow {
        width: parent.width
        spacing: 8

        Repeater {
            model: [
                { icon: "\u{F0A60}", text: root.askingIp ? "Asking…" : root.publicIp ? "Public IP: " + root.publicIp : "Public IP", act: () => root.publicIp && root.publicIp !== "no answer" ? root.copy(root.publicIp) : ipJob.running = true },
                { icon: "\u{F04C5}", text: root.pinging ? "Pinging…" : root.pings ? "Internet " + (root.pings.internet ? root.pings.internet + " ms" : "no answer") : "Ping", act: () => pingJob.running = true, hide: !root.online },
                { icon: "\u{F0450}", text: root.checking ? "Checking…" : root.checked ? "Check: " + root.checked : "Check connectivity", act: () => checkJob.running = true },
                { icon: "\u{F05A9}", text: "Wi-Fi networks", act: () => Bus.show("wifi") },
                { icon: "\u{F0565}", text: "Firewall", act: () => root.openPage("firewall") }
            ].filter(b => !b.hide)

            BarButton {
                required property var modelData
                implicitHeight: 30
                icon: modelData.icon
                text: modelData.text
                onClicked: modelData.act()
            }
        }

        BarButton {
            implicitHeight: 30
            icon: "\u{F0709}"
            text: root.restarting ? "Restarting…" : root.confirmRestart ? "Restart now? Streams stall a few seconds" : "Restart networking"
            iconColor: root.confirmRestart ? Theme.error : Theme.text
            textColor: root.confirmRestart ? Theme.error : Theme.text
            onClicked: {
                if (root.restarting)
                    return;
                if (root.confirmRestart) {
                    root.confirmRestart = false;
                    restartJob.running = true;
                } else {
                    root.confirmRestart = true;
                }
            }
        }
    }
}
