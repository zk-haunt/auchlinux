import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// Servers page (after impasto's; dev-servers.py): listening dev servers with
// project, runner, uptime, port and whether it's reachable from outside. Open,
// copy the address, or stop (as Ctrl+C). Every 3 s while open. Below, recently
// stopped ones: start again (command, systemd unit or adb) or forget.
Column {
    id: root

    signal back

    readonly property bool live: visible && Bus.showing("hub")
    property var servers: []
    // seen before, not listening now: { key, project, path, runner, kind, port, unit, seen }
    property var history: []
    property bool loaded: false
    property string problem: ""
    // ms now, for "3 min"
    property real now: Date.now()

    spacing: 12

    function refresh() {
        if (!lister.running)
            lister.running = true;
    }

    function ago(t) {
        if (!t)
            return "";
        const s = Math.max(0, Math.round(now / 1000 - t));
        return s < 60 ? "just now" : s < 3600 ? Math.floor(s / 60) + " min" : s < 86400 ? Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min" : Math.floor(s / 86400) + " d";
    }

    function glyph(kind) {
        return ({ node: "\u{F0399}", deno: "\u{F0399}", python: "\u{F0320}", rust: "\u{F1617}", go: "\u{F07D3}",
            ruby: "\u{F0D2D}", php: "\u{F031F}", java: "\u{F0B37}" })[kind] ?? "\u{F048B}";
    }

    function address(s) {
        return "http://localhost:" + s.port;
    }

    onLiveChanged: if (live) refresh()

    Process {
        id: lister
        command: [Paths.script("apps/dev-servers.py"), "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.now = Date.now();
                try {
                    const d = JSON.parse(text);
                    root.servers = d.servers ?? [];
                    root.history = d.history ?? [];
                    root.problem = d.servers === null ? "ss didn't answer" : "";
                } catch (e) {
                    root.problem = "The list couldn't be read";
                }
                root.loaded = true;
            }
        }
    }

    Process {
        id: stopper
        property int port: 0
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.error)
                        Notifs.osd("servers", "\u{F048B}", "Not stopped", d.error, -1);
                    else
                        Notifs.osd("servers", "\u{F048B}", "Stopped", ":" + stopper.port, -1);
                } catch (e) {}
                root.refresh();
            }
        }
    }

    // start one from the history again, or forget it
    Process {
        id: again
        property string what: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.error)
                        Notifs.osd("servers", "\u{F048B}", "Not started", d.error, -1);
                    else if (d.started)
                        Notifs.osd("servers", "\u{F048B}", "Started", again.what, -1);
                } catch (e) {}
                root.refresh();
            }
        }
    }

    function act(verb, item) {
        again.what = item.project;
        again.command = [Paths.script("apps/dev-servers.py"), verb, item.key];
        again.running = true;
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.live
        onTriggered: root.refresh()
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Servers"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.servers.length ? root.servers.length + " listening" : ""
            color: Theme.textMuted
            font.pixelSize: Theme.smallSize
        }
    }

    Label {
        visible: root.loaded && root.servers.length === 0
        width: parent.width
        wrapMode: Text.Wrap
        text: root.problem || "Nothing of yours is listening. A dev server started in a project folder (npm run dev, python -m http.server, cargo run...) shows here while it runs."
        color: Theme.textMuted
    }

    // ── The servers ───────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8

        Repeater {
            model: root.servers

            Rectangle {
                id: row

                required property var modelData

                width: parent.width
                height: 64
                radius: 16
                color: Theme.tileFill

                // what runs it
                Rectangle {
                    id: face

                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    height: 40
                    radius: 12
                    color: Theme.tileFillHigh

                    Icon {
                        anchors.centerIn: parent
                        text: root.glyph(row.modelData.kind)
                        font.pixelSize: 20
                        color: Theme.text
                    }
                }

                Column {
                    anchors.left: face.right
                    anchors.leftMargin: 12
                    anchors.right: port.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Label {
                        width: parent.width
                        text: row.modelData.project
                        elide: Text.ElideRight
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: row.modelData.runner + "  ·  " + root.ago(row.modelData.started)
                        elide: Text.ElideRight
                        font.pixelSize: Theme.smallSize
                        color: Theme.textMuted
                    }
                }

                Column {
                    id: port

                    anchors.right: tools.left
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        anchors.right: parent.right
                        text: ":" + row.modelData.port
                        font.family: Theme.monoFont
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        color: Theme.primary
                    }

                    Label {
                        anchors.right: parent.right
                        visible: row.modelData.network
                        text: "the network too"
                        font.pixelSize: 10
                        color: Theme.warning
                    }
                }

                Row {
                    id: tools

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    BarButton {
                        icon: "\u{F059F}"
                        tooltip: "Open " + root.address(row.modelData)
                        onClicked: {
                            Bus.card = "";
                            Quickshell.execDetached(["xdg-open", root.address(row.modelData)]);
                        }
                    }

                    BarButton {
                        icon: "\u{F018F}"
                        tooltip: "Copy the address"
                        onClicked: {
                            Quickshell.execDetached(["wl-copy", "--", root.address(row.modelData)]);
                            Notifs.osd("servers", "\u{F018F}", "Copied", root.address(row.modelData), -1);
                        }
                    }

                    BarButton {
                        icon: "\u{F04DB}"
                        tooltip: "Stop it (as Ctrl+C)"
                        iconColor: Theme.error
                        onClicked: {
                            stopper.port = row.modelData.port;
                            stopper.command = [Paths.script("apps/dev-servers.py"), "stop", String(row.modelData.pid), String(row.modelData.port)];
                            stopper.running = true;
                        }
                    }
                }
            }
        }
    }

    // ── Stopped lately ────────────────────────────────────────────────────
    Label {
        visible: root.history.length > 0
        topPadding: 4
        text: "Stopped lately"
        font.weight: Font.Bold
        color: Theme.textMuted
    }

    Column {
        width: parent.width
        spacing: 6
        visible: root.history.length > 0

        Repeater {
            model: root.history.slice(0, 8)

            Rectangle {
                id: old

                required property var modelData

                width: parent.width
                height: 52
                radius: Theme.box(14)
                color: Theme.withAlpha(Theme.text, 0.03)
                border.width: 1
                border.color: Theme.withAlpha(Theme.text, 0.08)

                Icon {
                    id: oldFace
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.glyph(old.modelData.kind)
                    font.pixelSize: 18
                    color: Theme.textMuted
                }

                Column {
                    anchors.left: oldFace.right
                    anchors.leftMargin: 12
                    anchors.right: oldTools.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        text: old.modelData.project + "   :" + old.modelData.port
                        elide: Text.ElideRight
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }
                    Label {
                        width: parent.width
                        text: (old.modelData.unit ? old.modelData.unit : old.modelData.runner) + "  ·  last seen " + root.ago(old.modelData.seen) + (root.ago(old.modelData.seen) === "just now" ? "" : " ago")
                        elide: Text.ElideRight
                        font.pixelSize: Theme.smallSize
                        color: Theme.textMuted
                    }
                }

                Row {
                    id: oldTools

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    BarButton {
                        icon: "\u{F040A}"
                        text: "Start"
                        tooltip: old.modelData.unit ? "Restart " + old.modelData.unit : "Run it again in " + old.modelData.path
                        onClicked: root.act("restart", old.modelData)
                    }

                    BarButton {
                        icon: "\u{F0A7A}"
                        tooltip: "Forget it"
                        onClicked: root.act("forget", old.modelData)
                    }
                }
            }
        }
    }
}
