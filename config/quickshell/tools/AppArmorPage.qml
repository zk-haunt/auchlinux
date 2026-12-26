import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// The Tools card's AppArmor page (services/Tools.qml): state, mode, loaded rules, confined programs, what it blocked this boot.
// security-menu.sh --json apparmor reads it without a password every few seconds; the two root-only views open in a terminal.
// A click on an event copies it.
Column {
    id: root

    // security-menu.sh --json apparmor: on, loaded, mode, profileFiles,
    // loadedThisBoot, programs [{pid, profile, mode, comm}], enforcing,
    // complaining, events [{t, kind, profile, op, name, comm}], denied, allowed
    property var info: ({})
    property bool loaded: false
    property string copied: ""
    // how many rows of each list show
    readonly property int programRows: 3
    readonly property int eventRows: 3

    readonly property bool live: visible && Bus.showing("hub")
    readonly property bool on: info.on === true
    readonly property bool rules: info.loaded === true
    readonly property bool logOnly: info.mode === "complain"
    readonly property var programs: info.programs ?? []
    readonly property var events: info.events ?? []
    readonly property int denied: Number(info.denied) || 0
    readonly property int allowed: Number(info.allowed) || 0

    // The state in words, with its colour: the header chip and the hero use it.
    readonly property var state: !loaded ? ["Reading…", Theme.textMuted]
        : !on ? ["Off", Theme.textMuted]
        : !rules ? ["No rules", Theme.warning]
        : denied > 0 ? [logOnly ? "Would block" : "Blocking", Theme.warning]
        : [logOnly ? "Log only" : "Enforcing", Theme.success]

    signal back

    function when(t) {
        const d = new Date(t * 1000), now = new Date();
        const hm = Qt.formatTime(d, "HH:mm");
        return d.toDateString() === now.toDateString() ? hm : Qt.formatDate(d, "d MMM") + " " + hm;
    }

    function copy(text) {
        Quickshell.clipboardText = text;
        root.copied = text;
        copiedTimer.restart();
    }

    function term(kind) {
        termJob.command = [Paths.script("security/security-menu.sh"), "term", kind];
        termJob.running = true;
    }

    spacing: 12

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: stateJob
        command: [Paths.script("security/security-menu.sh"), "--json", "apparmor"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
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
        onTriggered: if (!stateJob.running) stateJob.running = true
    }

    // The terminal buttons: the script opens kitty and prints {"ok":true}.
    Process {
        id: termJob
    }

    // Looked at: the reports so far stop counting on the bar's tools button
    // (security-menu.sh seen; services/SecurityWatch.qml raises it).
    onLiveChanged: if (live)
        seenJob.running = true

    Process {
        id: seenJob
        command: [Paths.script("security/security-menu.sh"), "seen", "apparmor"]
        onExited: Bus.refresh("sec")
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copied = ""
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "AppArmor"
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
                color: root.state[1]
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.state[0]
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.state[1]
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
            color: root.on && root.rules ? Theme.primaryContainer : Theme.surfaceContainerHigh

            Icon {
                anchors.centerIn: parent
                text: !root.on ? "\u{F09A6}" : root.logOnly ? "\u{F0780}" : "\u{F0565}"
                font.pixelSize: 24
                color: root.on && root.rules ? Theme.primaryContainerContent : Theme.textMuted
            }
        }

        Column {
            anchors.left: disc.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Label {
                width: parent.width
                text: !root.loaded ? "Reading…" : !root.on ? "Not switched on" : !root.rules ? "On, no rules loaded"
                    : root.logOnly ? "Rules only log" : "Rules are enforced"
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: !root.loaded ? "" : !root.on ? "The AppArmor test boot entry turns it on"
                    : !root.rules ? "apparmor.service isn't running: nothing is checked"
                    : root.logOnly ? "Default mode from boot: only rules marked enforce block"
                    : "Default mode from boot: what a rule doesn't allow is blocked"
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    // ── Numbers ───────────────────────────────────────────────────────────
    Row {
        spacing: 8
        visible: root.on

        Repeater {
            model: [
                { title: "Rules loaded", value: String(Number(root.info.loadedThisBoot) || 0), note: (Number(root.info.profileFiles) || 0) + " files in /etc", icon: "\u{F0627}", bad: false },
                { title: "Under a rule", value: String(root.programs.length), note: (Number(root.info.enforcing) || 0) + " enforce · " + (Number(root.info.complaining) || 0) + " log", icon: "\u{F0A5F}", bad: false },
                { title: "This boot", value: root.info.blind === true ? "Hidden" : root.denied + root.allowed === 0 ? "Quiet" : root.denied + " denied",
                  note: root.info.blind === true ? "in auditd's log" : root.allowed + " would-block", icon: "\u{F0626}", bad: root.denied > 0 }
            ]

            Rectangle {
                id: tile

                required property var modelData

                width: (root.width - 16) / 3
                height: 76
                radius: 16
                color: Theme.tileFill

                Column {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 24
                    spacing: 2

                    Label {
                        text: tile.modelData.title
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        font.capitalization: Font.AllUppercase
                        color: Theme.textMuted
                    }

                    Label {
                        width: parent.width
                        text: tile.modelData.value
                        elide: Text.ElideRight
                        font.pixelSize: 17
                        font.weight: Font.Bold
                        color: tile.modelData.bad ? Theme.error : Theme.text
                    }

                    Label {
                        width: parent.width
                        text: tile.modelData.note
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }
        }
    }

    // ── Programs under a rule ─────────────────────────────────────────────
    Rectangle {
        visible: root.on && root.rules
        width: parent.width
        height: progCol.implicitHeight + 28
        radius: 18
        color: Theme.tileFill

        Column {
            id: progCol

            x: 16
            y: 14
            width: parent.width - 32
            spacing: 7

            Label {
                text: "Programs under a rule"
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1
                font.capitalization: Font.AllUppercase
                color: Theme.textMuted
            }

            Label {
                visible: root.programs.length === 0
                text: "None right now. Most programs run unconfined."
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Repeater {
                model: root.programs.slice(0, root.programRows)

                Item {
                    id: prog

                    required property var modelData

                    width: progCol.width
                    height: 22

                    Rectangle {
                        id: modeChip

                        anchors.verticalCenter: parent.verticalCenter
                        width: 52
                        height: 18
                        radius: 9
                        color: Theme.withAlpha(prog.modelData.mode === "enforce" ? Theme.success : Theme.warning, 0.16)

                        Label {
                            anchors.centerIn: parent
                            text: prog.modelData.mode === "enforce" ? "enforce" : prog.modelData.mode
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: prog.modelData.mode === "enforce" ? Theme.success : Theme.warning
                        }
                    }

                    Label {
                        anchors.left: modeChip.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: prog.modelData.comm + "  ·  " + prog.modelData.profile + "  ·  pid " + prog.modelData.pid
                        elide: Text.ElideMiddle
                        font.pixelSize: 11
                        font.weight: Font.Normal
                    }
                }
            }

            Label {
                visible: root.programs.length > root.programRows
                text: "+" + (root.programs.length - root.programRows) + " more"
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    // ── What it blocked ───────────────────────────────────────────────────
    Rectangle {
        visible: root.on && root.rules
        width: parent.width
        height: evCol.implicitHeight + 28
        radius: 18
        color: Theme.tileFill

        Column {
            id: evCol

            x: 16
            y: 14
            width: parent.width - 32
            spacing: 5

            Label {
                text: "Blocked or would have been, this boot"
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1
                font.capitalization: Font.AllUppercase
                color: Theme.textMuted
            }

            Label {
                visible: root.events.length === 0
                width: parent.width
                // auditd takes the reports and journald isn't copying them
                text: root.info.blind === true
                    ? "Hidden from here: auditd keeps AppArmor's reports in its own log, which needs the password (All events, below). Run scripts/install/harden-system.sh once and the journal keeps a copy, so this list and the alerts see them."
                    : "Nothing. No rule has stopped anything since boot."
                wrapMode: Text.WordWrap
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Repeater {
                model: root.events.slice(0, root.eventRows)

                Rectangle {
                    id: ev

                    required property var modelData
                    readonly property string line: modelData.kind + " " + modelData.op + " " + (modelData.name || "") + " by " + modelData.comm + " (" + modelData.profile + ")"

                    width: evCol.width
                    height: 36
                    radius: 10
                    color: evMouse.containsMouse ? Theme.tileFillHigh : "transparent"

                    Rectangle {
                        id: evChip

                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 54
                        height: 18
                        radius: 9
                        color: Theme.withAlpha(ev.modelData.kind === "DENIED" ? Theme.error : Theme.warning, 0.16)

                        Label {
                            anchors.centerIn: parent
                            text: ev.modelData.kind === "DENIED" ? "denied" : ev.modelData.kind === "ALLOWED" ? "would" : ev.modelData.kind.toLowerCase()
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: ev.modelData.kind === "DENIED" ? Theme.error : Theme.warning
                        }
                    }

                    Column {
                        anchors.left: evChip.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0

                        Label {
                            width: parent.width
                            text: root.copied === ev.line ? "Copied" : ev.modelData.op + "  " + (ev.modelData.name || ev.modelData.comm)
                            elide: Text.ElideMiddle
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        Label {
                            width: parent.width
                            text: root.when(ev.modelData.t) + "  ·  " + ev.modelData.comm + "  ·  " + ev.modelData.profile
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: evMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copy(ev.line)
                    }
                }
            }

            Label {
                visible: root.events.length > root.eventRows
                text: "+" + (root.events.length - root.eventRows) + " more"
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    // ── Actions ───────────────────────────────────────────────────────────
    // Both need root, so they open a terminal that asks for the password.
    Flow {
        width: parent.width
        spacing: 8

        Repeater {
            model: [
                { icon: "\u{F0498}", text: "All events (password)", act: () => root.term("aa-events") },
                { icon: "\u{F099D}", text: "Loaded rules (password)", act: () => root.term("aa-rules") },
                { icon: "\u{F0450}", text: "Refresh", act: () => { if (!stateJob.running) stateJob.running = true; } }
            ]

            BarButton {
                required property var modelData
                implicitHeight: 30
                icon: modelData.icon
                text: modelData.text
                onClicked: modelData.act()
            }
        }
    }
}
