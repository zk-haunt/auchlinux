import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// The Tools card's Firewall page (from the Network page): ufw state, open ports, rules and an add form, connections, recent drops.
// security-menu.sh --json firewall reads it without a password; changes go through `security-menu.sh fw ...` (pkexec, values checked first).
// Removing a rule or turning the firewall off needs a second click. Lists show a few rows; "+N more" opens a fixed-height scroller.
Column {
    id: root

    // security-menu.sh --json firewall: installed, on, enabled, pkexec,
    // incoming, outgoing, routed, logging, lan, lanDev, rules, listeners,
    // exposed, connections, blocked
    property var info: ({})
    property string lastText: ""
    property bool loaded: false
    property string tab: "listening"
    property bool adding: false
    // a button waiting for its second click, and what the last change said
    property string confirm: ""
    property string note: ""
    property bool noteOk: true
    property string copied: ""
    // the rule form
    property string fProto: "both"
    property bool fLan: false
    property string fPreset: ""

    readonly property bool live: visible && Bus.showing("hub")
    readonly property bool installed: info.installed ?? true
    readonly property bool on: info.on ?? false
    readonly property bool busy: change.running
    readonly property var listeners: (info.listeners ?? []).slice().sort((a, b) => (root.rank[a.state] ?? 9) - (root.rank[b.state] ?? 9))
    readonly property var rules: info.rules ?? []
    readonly property var conns: info.connections ?? []
    readonly property var blocked: info.blocked ?? null
    readonly property int nExposed: listeners.filter(l => l.state === "exposed").length
    readonly property int nOpen: listeners.filter(l => l.state === "open").length
    readonly property int nLan: listeners.filter(l => l.state === "lan").length
    readonly property string lan: info.lan ?? ""

    // the form, checked the way the script checks it
    readonly property string typedPort: portField.text.trim()
    readonly property bool portOk: {
        const m = /^([1-9][0-9]{0,4})(?::([1-9][0-9]{0,4}))?$/.exec(typedPort);
        if (!m)
            return false;
        const a = Number(m[1]), b = m[2] === undefined ? 0 : Number(m[2]);
        return a <= 65535 && (m[2] === undefined || (a < b && b <= 65535));
    }
    readonly property string typedComment: commentField.text.trim()
    readonly property bool commentOk: typedComment === "" || /^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$/.test(typedComment)
    readonly property bool formOk: portOk && commentOk && !busy

    // How each socket stands, in words, and its colour; the order lists them in.
    readonly property var rank: ({ exposed: 0, open: 1, lan: 2, blocked: 3, builtin: 4 })
    readonly property var look: ({
            exposed: ["Exposed", Theme.error],
            open: ["Open", Theme.warning],
            lan: ["LAN only", Theme.primary],
            blocked: ["Blocked", Theme.success],
            builtin: ["Built-in", Theme.textMuted]
        })
    readonly property var presets: [
        { name: "LocalSend", port: "53317", proto: "both", warn: "" },
        { name: "KDE Connect", port: "1714:1764", proto: "both", warn: "" },
        { name: "Syncthing", port: "22000", proto: "both", warn: "" },
        { name: "SSH", port: "22", proto: "tcp", warn: "SSH lets anyone who can reach this machine try to log in. Prefer \"only from my network\"." }
    ]

    signal back

    function ago(t) {
        const s = Math.max(0, Date.now() / 1000 - t);
        if (s < 90)
            return "just now";
        if (s < 3600)
            return Math.round(s / 60) + " min ago";
        if (s < 86400)
            return Math.round(s / 3600) + " h ago";
        return Math.round(s / 86400) + " d ago";
    }

    function copy(text) {
        if (!text)
            return;
        Quickshell.clipboardText = text;
        root.copied = text;
        copiedTimer.restart();
    }

    function words(rule) {
        return [rule.from === "any" ? "from anywhere" : "only from " + rule.from,
                rule.v4 && rule.v6 ? "IPv4 + IPv6" : rule.v6 ? "IPv6" : "IPv4",
                rule.comment].filter(s => s).join(" · ");
    }

    function ruleKey(r) {
        return [r.action, r.port, r.proto, r.from].join("|");
    }

    // Run one `security-menu.sh fw ...`; its JSON line says how it went.
    function run(args) {
        if (change.running)
            return;
        root.confirm = "";
        root.note = "";
        change.command = [Paths.script("security/security-menu.sh"), "fw"].concat(args);
        change.running = true;
    }

    function addRule() {
        if (!formOk)
            return;
        root.run(["allow", typedPort, fProto, fLan && lan !== "" ? lan : "any"].concat(typedComment !== "" ? [typedComment] : []));
    }

    function removeRule(r) {
        root.run(["delete", r.action, r.port, r.proto === "tcp+udp" ? "both" : r.proto, r.from]);
    }

    function usePreset(p) {
        portField.text = p.port;
        fProto = p.proto;
        fPreset = p.name;
        if (commentField.text.trim() === "" || root.presets.some(x => x.name === commentField.text))
            commentField.text = p.name;
    }

    function startForm(port, proto) {
        root.tab = "rules";
        root.adding = true;
        portField.text = port ?? "";
        commentField.text = "";
        fProto = proto ?? "both";
        fPreset = "";
        fLan = false;
    }

    spacing: 12

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: state
        command: [Paths.script("security/security-menu.sh"), "--json", "firewall"]
        stdout: StdioCollector {
            onStreamFinished: {
                // the same answer again changes nothing (and keeps the lists where they are)
                if (text === root.lastText)
                    return;
                try {
                    root.info = JSON.parse(text);
                    root.lastText = text;
                    root.loaded = true;
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 6000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!state.running) state.running = true
    }

    onLiveChanged: if (!live) {
        confirm = "";
        note = "";
        adding = false;
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copied = ""
    }

    Timer {
        id: noteTimer
        interval: 7000
        running: root.note !== ""
        onTriggered: root.note = ""
    }

    // The buttons' script: each change prints one JSON line.
    Process {
        id: change
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.note = j.msg ?? (j.ok ? "Done" : "Failed");
                    root.noteOk = !!j.ok;
                    if (j.ok && root.adding) {
                        root.adding = false;
                        portField.text = "";
                        commentField.text = "";
                    }
                } catch (e) {
                    root.note = "No answer from the script";
                    root.noteOk = false;
                }
                state.running = true;
            }
        }
    }

    Process {
        id: opener
        stdout: StdioCollector {}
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
                color: !root.loaded || !root.installed ? Theme.textMuted : root.on ? Theme.success : Theme.error
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: !root.loaded ? "Reading…" : !root.installed ? "Not installed" : root.on ? "On" : "Off"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: !root.loaded || !root.installed ? Theme.textMuted : root.on ? Theme.success : Theme.error
            }
        }
    }

    // ── The state ─────────────────────────────────────────────────────────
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
            color: !root.loaded || !root.installed ? Theme.tileFillHigh : root.on ? Theme.primaryContainer : Theme.errorContainer

            Icon {
                anchors.centerIn: parent
                text: root.on || !root.loaded ? "\u{F0565}" : "\u{F099D}"
                font.pixelSize: 24
                color: !root.loaded || !root.installed ? Theme.textMuted : root.on ? Theme.primaryContainerContent : Theme.errorContainerContent
            }
        }

        Column {
            anchors.left: disc.right
            anchors.leftMargin: 14
            anchors.right: chip.visible ? chip.left : parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Label {
                width: parent.width
                text: !root.loaded ? "Reading the firewall…" : !root.installed ? "ufw is not installed" : root.on ? "Firewall on" : "Firewall off"
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: !root.loaded ? "" : !root.installed ? "Nothing here to manage"
                    : !root.on ? "Everything listening is reachable from the network"
                    : "Incoming " + root.info.incoming + " · outgoing " + root.info.outgoing + " · routed " + root.info.routed + " · log " + root.info.logging
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: root.loaded && root.installed && !root.on ? Theme.error : Theme.textMuted
            }
        }

        Rectangle {
            id: chip

            readonly property color tint: root.nExposed > 0 ? Theme.error : root.nOpen > 0 ? Theme.warning : Theme.success

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            visible: root.loaded && root.installed
            width: chipLabel.implicitWidth + 24
            height: 32
            radius: 16
            color: Theme.withAlpha(tint, 0.16)

            Label {
                id: chipLabel

                anchors.centerIn: parent
                text: root.nExposed > 0 ? root.nExposed + " exposed" : root.nOpen > 0 ? root.nOpen + " open" : "none open"
                font.pixelSize: 12
                font.weight: Font.Bold
                color: chip.tint
            }
        }
    }

    // ── Tabs ──────────────────────────────────────────────────────────────
    Row {
        spacing: 6
        visible: root.installed

        Repeater {
            model: [
                { key: "listening", text: "Listening " + root.listeners.length },
                { key: "rules", text: "Rules " + root.rules.length },
                { key: "active", text: "Active " + root.conns.length },
                { key: "blocked", text: "Blocked" + (root.blocked && root.blocked.count > 0 ? " " + root.blocked.count : "") }
            ]

            Choice {
                required property var modelData

                width: (root.width - 18) / 4
                text: modelData.text
                selected: root.tab === modelData.key
                onClicked: {
                    root.tab = modelData.key;
                    root.confirm = "";
                }
            }
        }
    }

    // ── Listening ─────────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.installed && root.tab === "listening"

        Label {
            width: parent.width
            leftPadding: 4
            wrapMode: Text.WordWrap
            font.pixelSize: 11
            font.weight: Font.Normal
            color: !root.on ? Theme.error : Theme.textMuted
            text: !root.on ? "The firewall is off, so each of these can be reached from the network."
                : root.listeners.length === 0 ? "Nothing listens on the network."
                : "Programs that accept connections from the network, and whether the firewall lets them in."
        }

        FirewallList {
            width: parent.width
            model: root.listeners
            rowHeight: 44
            cap: 5
            viewRows: 6

            delegate: Rectangle {
                id: sock

                required property var modelData
                readonly property var kind: root.look[modelData.state] ?? root.look.blocked

                width: ListView.view.width
                height: 44
                radius: 14
                color: sockMouse.containsMouse && modelData.state === "blocked" ? Theme.tileFillHigh : Theme.tileFill

                Rectangle {
                    id: bar

                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: 24
                    radius: 2
                    color: sock.kind[1]
                }

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: tag.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        text: sock.modelData.proc || "other user's program"
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: sock.modelData.proto + " " + sock.modelData.port + " · " + sock.modelData.addr
                            + (sock.modelData.state === "lan" ? " · from " + sock.modelData.via : sock.modelData.state === "blocked" ? " · click to allow" : "")
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        font.family: Theme.monoFont
                        color: Theme.textMuted
                    }
                }

                Rectangle {
                    id: tag

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: tagLabel.implicitWidth + 18
                    height: 24
                    radius: 12
                    color: Theme.withAlpha(sock.kind[1], 0.16)

                    Label {
                        id: tagLabel

                        anchors.centerIn: parent
                        text: sock.kind[0]
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: sock.kind[1]
                    }
                }

                MouseArea {
                    id: sockMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: sock.modelData.state === "blocked" && root.on ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (sock.modelData.state === "blocked" && root.on)
                        root.startForm(String(sock.modelData.port), sock.modelData.proto === "udp" ? "udp" : "tcp")
                }
            }
        }
    }

    // ── Rules ─────────────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.installed && root.tab === "rules" && !root.adding

        Label {
            width: parent.width
            leftPadding: 4
            visible: root.rules.length === 0
            wrapMode: Text.WordWrap
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
            text: "No rules: nothing is let in from the network."
        }

        FirewallList {
            width: parent.width
            model: root.rules
            rowHeight: 48
            cap: 4
            viewRows: 5

            delegate: Rectangle {
                id: rule

                required property var modelData
                readonly property bool allow: modelData.action === "allow" || modelData.action === "limit"
                readonly property bool asking: root.confirm === root.ruleKey(modelData)

                width: ListView.view.width
                height: 48
                radius: 14
                color: Theme.tileFill

                Icon {
                    id: ruleIcon

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: rule.allow ? "\u{F012C}" : "\u{F0156}"
                    font.pixelSize: 16
                    color: rule.allow ? Theme.success : Theme.error
                }

                Column {
                    anchors.left: ruleIcon.right
                    anchors.leftMargin: 12
                    anchors.right: drop.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        text: (rule.allow ? "" : rule.modelData.action.toUpperCase() + " ") + rule.modelData.port + " · " + rule.modelData.proto
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: root.words(rule.modelData)
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                BarButton {
                    id: drop

                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    visible: rule.modelData.simple
                    icon: "\u{F0A7A}"
                    text: rule.asking ? "Remove?" : ""
                    iconColor: rule.asking ? Theme.error : Theme.textMuted
                    textColor: Theme.error
                    tooltip: "Remove this rule"
                    onClicked: {
                        if (root.busy)
                            return;
                        if (rule.asking)
                            root.removeRule(rule.modelData);
                        else
                            root.confirm = root.ruleKey(rule.modelData);
                    }
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !rule.modelData.simple
                    text: "see ufw status"
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }

        BarButton {
            implicitHeight: 30
            visible: root.on || root.rules.length > 0
            icon: "\u{F0415}"
            text: "Add a rule"
            onClicked: root.startForm("", "both")
        }
    }

    // ── Adding a rule ─────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.installed && root.tab === "rules" && root.adding

        Flow {
            width: parent.width
            spacing: 6

            Repeater {
                model: root.presets

                Choice {
                    required property var modelData

                    text: modelData.name
                    icon: modelData.warn !== "" ? "\u{F002A}" : ""
                    selected: root.fPreset === modelData.name
                    onClicked: root.usePreset(modelData)
                }
            }
        }

        Row {
            width: parent.width
            spacing: 6

            FirewallField {
                id: portField

                width: parent.width - protoRow.width - 6
                hint: "Port or range, e.g. 8080 or 1714:1764"
                maxLength: 11
                bad: root.typedPort !== "" && !root.portOk
                onAccepted: root.addRule()
                onTextChanged: root.fPreset = root.presets.some(p => p.port === text.trim() && p.proto === root.fProto) ? root.fPreset : ""
            }

            Row {
                id: protoRow

                spacing: 6
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: ["tcp", "udp", "both"]

                    Choice {
                        required property string modelData

                        text: modelData
                        selected: root.fProto === modelData
                        onClicked: root.fProto = modelData
                    }
                }
            }
        }

        FirewallField {
            id: commentField

            width: parent.width
            hint: "Comment, optional (letters, digits, space . _ -)"
            maxLength: 40
            bad: !root.commentOk
            onAccepted: root.addRule()
        }

        Row {
            spacing: 6
            visible: root.lan !== ""

            Choice {
                text: "Only from my network " + root.lan
                icon: "\u{F0A5F}"
                selected: root.fLan
                onClicked: root.fLan = !root.fLan
            }
        }

        Label {
            width: parent.width
            leftPadding: 4
            wrapMode: Text.WordWrap
            font.pixelSize: 11
            font.weight: Font.Normal
            color: root.presets.some(p => p.name === root.fPreset && p.warn !== "") && !root.fLan ? Theme.warning
                : root.typedPort !== "" && !root.portOk ? Theme.error : Theme.textMuted
            text: {
                const p = root.presets.find(x => x.name === root.fPreset);
                if (p && p.warn !== "" && !root.fLan)
                    return p.warn;
                if (root.typedPort !== "" && !root.portOk)
                    return "A port is 1 to 65535; a range is a:b with a below b.";
                if (!root.commentOk)
                    return "A comment may hold letters, digits, space, dot, underscore and dash.";
                return root.fLan && root.lan !== "" ? "Lets only " + root.lan + " in on " + (root.typedPort || "this port") + "."
                    : "Lets anyone on the network in on " + (root.typedPort || "this port") + ".";
            }
        }

        Row {
            spacing: 8

            BarButton {
                implicitHeight: 30
                icon: "\u{F012C}"
                text: root.busy ? "Waiting for your password…" : "Add rule"
                active: root.formOk
                dim: !root.formOk
                onClicked: root.addRule()
            }

            BarButton {
                implicitHeight: 30
                icon: "\u{F0156}"
                text: "Cancel"
                onClicked: root.adding = false
            }
        }
    }

    // ── Active connections ────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.installed && root.tab === "active"

        Label {
            width: parent.width
            leftPadding: 4
            wrapMode: Text.WordWrap
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
            text: root.conns.length === 0 ? "No connection to another machine right now." : "Who this machine is talking to. Click one to copy its address."
        }

        FirewallList {
            width: parent.width
            model: root.conns
            rowHeight: 40
            rowSpacing: 5
            cap: 6
            viewRows: 7

            delegate: Rectangle {
                id: conn

                required property var modelData
                readonly property string addr: modelData.remote + ":" + modelData.port

                width: ListView.view.width
                height: 40
                radius: 12
                color: connMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: remote.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: conn.modelData.proc || "other user's program"
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }

                Label {
                    id: remote

                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width * 0.6)
                    text: root.copied === conn.addr ? "Copied" : conn.modelData.proto + " " + conn.addr
                    elide: Text.ElideMiddle
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    font.family: Theme.monoFont
                    color: Theme.textMuted
                }

                MouseArea {
                    id: connMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.copy(conn.addr)
                }
            }
        }
    }

    // ── Blocked lately ────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.installed && root.tab === "blocked"

        // not readable, or logging is off
        Rectangle {
            width: parent.width
            height: 76
            radius: 16
            color: Theme.tileFill
            visible: !root.blocked || !root.blocked.readable || !root.blocked.logging

            Label {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.right: logButton.visible ? logButton.left : parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: Text.WordWrap
                font.pixelSize: 12
                font.weight: Font.Normal
                text: !root.blocked ? "No answer from the kernel log yet."
                    : !root.blocked.readable ? "The kernel log is not readable as your user, so blocked packets can't be listed here."
                    : "Logging is off, so the firewall does not record what it blocks."
            }

            BarButton {
                id: logButton

                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: root.blocked && root.blocked.readable && !root.blocked.logging
                implicitHeight: 30
                icon: "\u{F0A62}"
                text: root.busy ? "Waiting…" : "Turn on"
                active: true
                onClicked: root.run(["logging", "low"])
            }
        }

        Column {
            width: parent.width
            spacing: 8
            visible: root.blocked && root.blocked.readable && root.blocked.logging

            Rectangle {
                width: parent.width
                height: 56
                radius: 16
                color: Theme.tileFill

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.blocked ? String(root.blocked.count) : ""
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    color: root.blocked && root.blocked.count > 0 ? Theme.warning : Theme.success
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.blocked && root.blocked.count > 0 ? "packets dropped this boot" : "nothing dropped this boot"
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            Row {
                width: parent.width
                spacing: 8
                visible: root.blocked && root.blocked.count > 0

                Repeater {
                    model: [
                        { title: "Top sources", rows: (root.blocked?.sources ?? []).map(s => [s.ip, s.count]) },
                        { title: "Top ports", rows: (root.blocked?.ports ?? []).map(p => [p.port + "/" + p.proto, p.count]) }
                    ]

                    Rectangle {
                        id: top

                        required property var modelData

                        width: (root.width - 8) / 2
                        height: topCol.implicitHeight + 20
                        radius: 16
                        color: Theme.tileFill

                        Column {
                            id: topCol

                            x: 14
                            y: 10
                            width: parent.width - 28
                            spacing: 3

                            Label {
                                text: top.modelData.title
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                font.letterSpacing: 1
                                font.capitalization: Font.AllUppercase
                                color: Theme.textMuted
                            }

                            Repeater {
                                model: top.modelData.rows

                                Item {
                                    required property var modelData

                                    width: topCol.width
                                    height: 18

                                    Label {
                                        anchors.left: parent.left
                                        anchors.right: n.left
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: parent.modelData[0]
                                        elide: Text.ElideMiddle
                                        font.pixelSize: 11
                                        font.family: Theme.monoFont
                                        font.weight: Font.Normal
                                    }

                                    Label {
                                        id: n

                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "×" + parent.modelData[1]
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        color: Theme.textMuted
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: lastCol.implicitHeight + 20
                radius: 16
                color: Theme.tileFill
                visible: root.blocked && root.blocked.count > 0

                Column {
                    id: lastCol

                    x: 14
                    y: 10
                    width: parent.width - 28
                    spacing: 3

                    Label {
                        text: "Latest"
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        font.capitalization: Font.AllUppercase
                        color: Theme.textMuted
                    }

                    Repeater {
                        model: root.blocked?.last ?? []

                        Item {
                            required property var modelData

                            width: lastCol.width
                            height: 18

                            Label {
                                id: when

                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 74
                                text: root.ago(parent.modelData.t)
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                color: Theme.textMuted
                            }

                            Label {
                                anchors.left: when.right
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.modelData.src + "  →  " + parent.modelData.port + "/" + parent.modelData.proto
                                elide: Text.ElideMiddle
                                font.pixelSize: 11
                                font.family: Theme.monoFont
                                font.weight: Font.Normal
                            }
                        }
                    }
                }
            }
        }
    }

    // ── What the last change said ─────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: noteLabel.implicitHeight + 16
        radius: 12
        visible: root.note !== ""
        color: Theme.withAlpha(root.noteOk ? Theme.success : Theme.error, 0.14)

        Label {
            id: noteLabel

            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.note
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: 11
            font.weight: Font.Bold
            color: root.noteOk ? Theme.success : Theme.error
        }
    }

    // ── Actions ───────────────────────────────────────────────────────────
    Flow {
        width: parent.width
        spacing: 8
        visible: root.installed

        BarButton {
            implicitHeight: 30
            visible: root.loaded && !root.on
            icon: "\u{F0565}"
            text: root.busy ? "Waiting for your password…" : "Turn on"
            active: true
            onClicked: root.run(["enable"])
        }

        BarButton {
            implicitHeight: 30
            visible: root.loaded && root.on
            icon: "\u{F099D}"
            text: root.busy ? "Waiting for your password…" : root.confirm === "off" ? "Really turn it off?" : "Turn off"
            iconColor: root.confirm === "off" ? Theme.error : Theme.text
            textColor: root.confirm === "off" ? Theme.error : Theme.text
            onClicked: {
                if (root.busy)
                    return;
                if (root.confirm === "off")
                    root.run(["disable"]);
                else
                    root.confirm = "off";
            }
        }

        BarButton {
            implicitHeight: 30
            visible: root.loaded && root.on
            icon: "\u{F0450}"
            text: "Reload"
            tooltip: "Read the rules again"
            onClicked: root.run(["reload"])
        }

        BarButton {
            implicitHeight: 30
            icon: "\u{F018D}"
            text: "Full ufw status"
            tooltip: "Opens a terminal that asks for your password"
            onClicked: {
                opener.command = [Paths.script("security/security-menu.sh"), "term", "ufw-status"];
                opener.running = true;
            }
        }

        BarButton {
            implicitHeight: 30
            visible: root.tab === "blocked" && root.blocked && root.blocked.count > 0
            icon: "\u{F018D}"
            text: "Blocked log"
            tooltip: "Every blocked packet this boot, in a terminal"
            onClicked: {
                opener.command = [Paths.script("security/security-menu.sh"), "term", "ufw-blocked"];
                opener.running = true;
            }
        }
    }

    // pkexec is missing: the changes open a terminal that asks for sudo
    Label {
        width: parent.width
        leftPadding: 4
        visible: root.installed && root.loaded && root.info.pkexec === false
        wrapMode: Text.WordWrap
        font.pixelSize: 10
        font.weight: Font.Normal
        color: Theme.textMuted
        text: "pkexec is not installed: changes open a terminal that asks for sudo."
    }

    // A list that never grows the page: the first `cap` rows, then "+N more" opens a scroller of `viewRows` rows (scrollbar, wheel); "Show less" folds it.
    // `delegate` draws one row from `modelData` and takes its width from ListView.view.width.
    component FirewallList: Column {
        id: root

        property var model: []
        property Component delegate: null
        property real rowHeight: 44
        property real rowSpacing: 6
        property int cap: 5
        property int viewRows: 6
        property bool expanded: false

        readonly property int total: model.length
        readonly property bool overflows: total > cap
        readonly property int rows: expanded ? Math.min(total, viewRows) : Math.min(total, cap)

        spacing: 6

        // A list that shrinks back under its cap has nothing left to open.
        onOverflowsChanged: if (!overflows)
            expanded = false

        // The page refreshes every few seconds and a new array resets the view to the top: remember where it was.
        onModelChanged: {
            keep.y = view.contentY;
            keep.restart();
        }

        Timer {
            id: keep

            property real y: 0

            interval: 0
            onTriggered: view.contentY = Math.max(0, Math.min(y, view.contentHeight - view.height))
        }

        Item {
            width: parent.width
            height: root.rows > 0 ? root.rows * root.rowHeight + (root.rows - 1) * root.rowSpacing : 0

            ListView {
                id: view

                anchors.fill: parent
                anchors.rightMargin: bar.visible ? 14 : 0
                clip: true
                spacing: root.rowSpacing
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                model: root.expanded ? root.model : root.model.slice(0, root.cap)
                delegate: root.delegate

                SmoothWheel {
                    flickable: view
                    enabled: root.expanded
                }
            }

            FirewallScrollbar {
                id: bar

                anchors.right: parent.right
                height: parent.height
                flickable: view
                visible: root.expanded && needed
            }
        }

        BarButton {
            visible: root.overflows
            implicitHeight: 28
            icon: root.expanded ? "\u{F0143}" : "\u{F0140}"
            text: root.expanded ? "Show less" : "+" + (root.total - root.cap) + " more"
            onClicked: {
                root.expanded = !root.expanded;
                view.contentY = 0;
            }
        }
    }

    // A scrollbar for a fixed-height list: thin draggable thumb, a click on the track jumps there, drawn while the list overflows.
    // Point `flickable` at the ListView and put the bar beside it.
    component FirewallScrollbar: Item {
        id: root

        required property Flickable flickable

        readonly property real range: Math.max(1, flickable.contentHeight - flickable.height)
        readonly property bool needed: flickable.contentHeight > flickable.height + 1
        readonly property bool grabbed: mouse.pressed

        width: 10
        visible: needed

        // Put the middle of the thumb at y on the track.
        function jump(y) {
            const share = Math.max(0, Math.min(1, (y - thumb.height / 2) / Math.max(1, root.height - thumb.height)));
            flickable.contentY = flickable.originY + share * range;
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 4
            height: parent.height
            radius: 2
            color: Theme.withAlpha(Theme.text, 0.10)
        }

        Rectangle {
            id: thumb

            anchors.horizontalCenter: parent.horizontalCenter
            width: root.grabbed || mouse.containsMouse ? 8 : 6
            height: Math.max(28, root.height * root.flickable.height / Math.max(1, root.flickable.contentHeight))
            y: (root.height - height) * Math.max(0, Math.min(1, (root.flickable.contentY - root.flickable.originY) / root.range))
            radius: width / 2
            color: root.grabbed ? Theme.primary : Theme.withAlpha(Theme.primary, 0.75)

            Behavior on width {
                NumberAnimation { duration: Theme.fast }
            }
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: m => root.jump(m.y)
            onPositionChanged: m => {
                if (pressed)
                    root.jump(m.y);
            }
        }
    }

    // A one-line text box for the Firewall page's rule form: a rounded tile with
    // a hint while it is empty. `bad` tints it red.
    component FirewallField: Rectangle {
        id: root

        property alias text: input.text
        property string hint: ""
        property bool bad: false
        property int maxLength: 64

        signal accepted

        height: 38
        radius: 14
        color: Theme.tileFill
        border.width: bad ? 1 : 0
        border.color: Theme.error

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            verticalAlignment: TextInput.AlignVCenter
            font.family: Theme.font
            font.pixelSize: 13
            color: Theme.text
            clip: true
            selectByMouse: true
            maximumLength: root.maxLength
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            Keys.onReturnPressed: root.accepted()
            Keys.onEnterPressed: root.accepted()
        }

        Label {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: root.hint
            font.pixelSize: 12
            color: Theme.textMuted
        }
    }
}
