import QtQuick
import Quickshell.Io
import qs.common
import qs.widgets

// The Tools card's Virus scan page (services/Tools.qml): ClamAV state and signature age, last scan result, flagged files with actions, quarantine.
// virus-menu.sh --json reads state every few seconds (never scans); scans and updates open a terminal via Run.app. Deleting asks a second click.
Column {
    id: root

    // virus-menu.sh --json: installed, version, sigdate, when, path,
    // scanning, service, threats [{path, sig, exists}], quarantine
    // [{dest, orig, size}], now, home
    property var info: ({})
    // what the last button said, for a few seconds
    property string note: ""
    // the button waiting for its second click: "delete:" + path and so on
    property string confirm: ""
    // a scan or an update was just started and the terminal may not show yet
    property bool launched: false
    property bool askingFolder: false
    property string folder: ""

    readonly property bool live: visible && Bus.showing("hub")
    readonly property bool installed: info.installed ?? true
    readonly property bool scanning: info.scanning ?? false
    readonly property var threats: (info.threats ?? []).filter(t => t.exists)
    readonly property var quarantine: info.quarantine ?? []
    readonly property bool scanned: (info.when ?? 0) > 0
    readonly property real sigAge: info.sigdate > 0 ? (info.now - info.sigdate) : -1
    readonly property int sigDays: sigAge >= 0 ? Math.floor(sigAge / 86400) : -1

    signal back

    // The signature database in colour: fresh within three days, stale in a
    // month, old after that.
    readonly property color sigColor: sigDays < 0 ? Theme.textMuted : sigDays <= 3 ? Theme.success : sigDays <= 30 ? Theme.warning : Theme.error

    // The one word and colour the header, the disc and the chip agree on.
    readonly property var verdict: !installed ? ["Not installed", Theme.error]
        : scanning ? ["Scanning", Theme.primary]
        : threats.length > 0 ? [threats.length + (threats.length === 1 ? " threat" : " threats"), Theme.error]
        : scanned ? ["Clean", Theme.success]
        : ["No scan yet", Theme.textMuted]

    // "5 min ago", "3 h ago", "2 days ago".
    function ago(secs) {
        if (secs < 90)
            return "just now";
        if (secs < 3600)
            return Math.floor(secs / 60) + " min ago";
        if (secs < 86400)
            return Math.floor(secs / 3600) + " h ago";
        const d = Math.floor(secs / 86400);
        return d === 1 ? "1 day ago" : d + " days ago";
    }

    function tilde(p) {
        const h = info.home ?? "";
        return h && (p === h || p.startsWith(h + "/")) ? "~" + p.slice(h.length) : p;
    }

    function base(p) {
        return p.slice(p.lastIndexOf("/") + 1);
    }

    function size(bytes) {
        const units = ["B", "KB", "MB", "GB"];
        let v = Math.max(0, bytes), i = 0;
        while (v >= 1024 && i < units.length - 1) {
            v /= 1024;
            i++;
        }
        return (i > 0 && v < 10 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
    }

    // A terminal job (a scan, freshclam): detached, then the state is read
    // again soon so the page notices the scan running.
    function terminal(mode, arg) {
        const argv = [Paths.script("security/virus-menu.sh"), mode];
        if (arg)
            argv.push(arg);
        Run.app(argv);
        launched = true;
        confirm = "";
        launchTimer.restart();
    }

    // A quick job on one file: its script prints {ok, msg}.
    function act(mode, arg) {
        confirm = "";
        job.command = [Paths.script("security/virus-menu.sh"), mode, arg];
        job.running = true;
    }

    // A button that asks again before it acts.
    function ask(key, mode, arg) {
        if (confirm === key)
            act(mode, arg);
        else
            confirm = key;
    }

    spacing: 12

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: state
        command: [Paths.script("security/virus-menu.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: root.scanning || root.launched ? 2500 : 6000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!state.running) state.running = true
    }

    // The terminal needs a moment to start; after that the process list
    // says whether a scan runs.
    Timer {
        id: launchTimer
        interval: 6000
        onTriggered: root.launched = false
    }

    Timer {
        id: noteTimer
        interval: 3500
        onTriggered: root.note = ""
    }

    Process {
        id: job
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.note = JSON.parse(text).msg || "";
                } catch (e) {
                    root.note = "No answer";
                }
                noteTimer.restart();
                state.running = true;
            }
        }
    }

    onLiveChanged: if (!live) {
        confirm = "";
        note = "";
        askingFolder = false;
        launched = false;
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Virus scan"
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
                color: root.verdict[1]
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.verdict[0]
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.verdict[1]
            }
        }
    }

    // ── The verdict ───────────────────────────────────────────────────────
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
            color: root.threats.length > 0 || !root.installed ? Theme.errorContainer : Theme.primaryContainer

            Icon {
                anchors.centerIn: parent
                text: !root.installed ? "\u{F0159}" : root.scanning ? "\u{F0349}" : root.threats.length > 0 ? "\u{F0026}" : "\u{F0565}"
                font.pixelSize: 24
                color: root.threats.length > 0 || !root.installed ? Theme.errorContainerContent : Theme.primaryContainerContent
            }
        }

        Column {
            anchors.left: disc.right
            anchors.leftMargin: 14
            anchors.right: sigChip.visible ? sigChip.left : parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Label {
                width: parent.width
                text: !root.installed ? "ClamAV is missing"
                    : root.scanning ? "Scanning…"
                    : root.threats.length > 0 ? root.threats.length + (root.threats.length === 1 ? " threat found" : " threats found")
                    : root.scanned ? "Nothing found"
                    : "No scan yet"
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: !root.installed ? "Scanning needs it, then a ~200 MB signature download"
                    : root.scanned ? root.tilde(root.info.path) + " · " + root.ago(root.info.now - root.info.when)
                    : "Start with your Downloads folder"
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            id: sigChip

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            visible: root.installed && root.sigDays >= 0
            width: sigRow.implicitWidth + 22
            height: 32
            radius: 16
            color: Theme.withAlpha(root.sigColor, 0.16)

            Row {
                id: sigRow

                anchors.centerIn: parent
                spacing: 5

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0150}"
                    font.pixelSize: 13
                    color: root.sigColor
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.sigDays === 0 ? "today" : root.sigDays + " d"
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
            }
        }
    }

    // ── Facts ─────────────────────────────────────────────────────────────
    Grid {
        visible: root.installed
        columns: 2
        spacing: 8

        Repeater {
            model: [
                { title: "Signatures", value: root.sigDays >= 0 ? Qt.formatDate(new Date(root.info.sigdate * 1000), "d MMM yyyy") : "unknown",
                  note: (root.sigDays > 3 ? "out of date" : "up to date") + " · ClamAV " + (root.info.version ?? ""), icon: "\u{F0150}", bad: root.sigDays > 30 },
                { title: "Last scan", value: root.scanned ? root.ago(root.info.now - root.info.when) : "never",
                  note: root.scanned ? root.tilde(root.info.path) : "nothing scanned yet", icon: "\u{F0349}", bad: false },
                { title: "Daily updates", value: root.info.service ? "On" : "Off",
                  note: root.info.service ? "ClamAV's timer, once a day" : "signatures only update by hand", icon: "\u{F06B0}", bad: false },
                { title: "Quarantine", value: root.quarantine.length === 0 ? "Empty" : root.quarantine.length + (root.quarantine.length === 1 ? " file" : " files"),
                  note: "kept, unreadable, restorable", icon: "\u{F003C}", bad: false }
            ]

            Rectangle {
                id: fact

                required property var modelData

                width: (root.width - 8) / 2
                height: 56
                radius: 16
                color: Theme.tileFill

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
                        text: fact.modelData.value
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
            }
        }
    }

    // ── Flagged files ─────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 6
        visible: root.threats.length > 0

        Label {
            text: "Found by the last scan"
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 1
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }

        Repeater {
            model: root.threats.slice(0, 3)

            Rectangle {
                id: threat

                required property var modelData

                width: root.width
                height: 54
                radius: 16
                color: Theme.tileFill

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: threatButtons.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Label {
                        width: parent.width
                        text: root.base(threat.modelData.path)
                        elide: Text.ElideMiddle
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: threat.modelData.sig + " · " + root.tilde(threat.modelData.path.slice(0, threat.modelData.path.lastIndexOf("/")))
                        elide: Text.ElideMiddle
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Row {
                    id: threatButtons

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    BarButton {
                        visible: root.confirm !== "delete:" + threat.modelData.path
                        icon: "\u{F059F}"
                        tooltip: "Look it up on VirusTotal (sends only its SHA-256)"
                        onClicked: root.act("lookup", threat.modelData.path)
                    }

                    BarButton {
                        visible: root.confirm !== "delete:" + threat.modelData.path
                        icon: "\u{F003C}"
                        tooltip: "Move to quarantine"
                        onClicked: root.act("quarantine", threat.modelData.path)
                    }

                    BarButton {
                        icon: "\u{F01B4}"
                        text: root.confirm === "delete:" + threat.modelData.path ? "Delete for good?" : ""
                        iconColor: Theme.error
                        textColor: Theme.error
                        tooltip: "Delete it"
                        onClicked: root.ask("delete:" + threat.modelData.path, "delete", threat.modelData.path)
                    }
                }
            }
        }

        Label {
            visible: root.threats.length > 3
            text: "+" + (root.threats.length - 3) + " more from that scan"
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Quarantine ────────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 6
        visible: root.quarantine.length > 0

        Label {
            text: "In quarantine"
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 1
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }

        Repeater {
            model: root.quarantine.slice(0, 2)

            Rectangle {
                id: held

                required property var modelData

                width: root.width
                height: 48
                radius: 16
                color: Theme.tileFill

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: heldButtons.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Label {
                        width: parent.width
                        text: root.base(held.modelData.orig)
                        elide: Text.ElideMiddle
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: root.size(held.modelData.size) + " · from " + root.tilde(held.modelData.orig.slice(0, held.modelData.orig.lastIndexOf("/")))
                        elide: Text.ElideMiddle
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Row {
                    id: heldButtons

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    BarButton {
                        visible: root.confirm !== "purge:" + held.modelData.dest
                        icon: "\u{F099B}"
                        text: root.confirm === "restore:" + held.modelData.dest ? "Put it back?" : ""
                        tooltip: "Restore it to where it was"
                        onClicked: root.ask("restore:" + held.modelData.dest, "restore", held.modelData.dest)
                    }

                    BarButton {
                        visible: root.confirm !== "restore:" + held.modelData.dest
                        icon: "\u{F01B4}"
                        text: root.confirm === "purge:" + held.modelData.dest ? "Delete for good?" : ""
                        iconColor: Theme.error
                        textColor: Theme.error
                        tooltip: "Delete it for good"
                        onClicked: root.ask("purge:" + held.modelData.dest, "purge", held.modelData.dest)
                    }
                }
            }
        }

        Label {
            visible: root.quarantine.length > 2
            text: "+" + (root.quarantine.length - 2) + " more in quarantine"
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Buttons ───────────────────────────────────────────────────────────
    Flow {
        width: parent.width
        spacing: 8

        Repeater {
            model: root.installed ? [
                { icon: "\u{F024B}", text: "Scan Downloads", act: () => root.terminal("scan-start", (root.info.home ?? "") + "/Downloads"), busy: true },
                { icon: "\u{F02DC}", text: "Scan home", act: () => root.terminal("scan-start", root.info.home ?? ""), busy: true },
                { icon: "\u{F0770}", text: "Scan a folder…", act: () => { root.askingFolder = !root.askingFolder; folderInput.forceActiveFocus(); }, busy: false },
                { icon: "\u{F06B0}", text: "Update signatures", act: () => root.terminal("update", ""), busy: false },
                { icon: "\u{F0150}", text: "Update daily", act: () => root.terminal("service", ""), busy: false, hide: root.info.service ?? false }
            ].filter(b => !b.hide) : [
                { icon: "\u{F01DA}", text: "Install ClamAV", act: () => root.terminal("install", ""), busy: false }
            ]

            BarButton {
                required property var modelData
                implicitHeight: 30
                icon: modelData.icon
                text: modelData.busy && (root.scanning || root.launched) ? "Scan running" : modelData.text
                dim: modelData.busy && (root.scanning || root.launched)
                onClicked: if (!(modelData.busy && (root.scanning || root.launched))) modelData.act()
            }
        }
    }

    // A path to scan, typed in; Enter starts it.
    Rectangle {
        visible: root.installed && root.askingFolder
        width: parent.width
        height: 38
        radius: 19
        color: Theme.tileFill

        TextInput {
            id: folderInput

            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            clip: true
            selectByMouse: true
            text: root.folder
            onTextChanged: root.folder = text
            onAccepted: {
                let p = text.trim();
                if (p.startsWith("~"))
                    p = (root.info.home ?? "") + p.slice(1);
                if (p !== "" && !(root.scanning || root.launched)) {
                    root.terminal("scan-start", p);
                    root.askingFolder = false;
                }
            }

            Label {
                visible: folderInput.text === ""
                text: "Full path of a folder or file, then Enter"
                font.pixelSize: 12
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    Label {
        visible: root.note !== ""
        text: root.note
        font.pixelSize: 11
        font.weight: Font.Bold
        color: Theme.primary
    }
}
