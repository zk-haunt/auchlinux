import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// The Tools card's Logs page (services/Tools.qml): this boot's new errors (known noise counted apart), failed services, error sources, kernel and sign-in numbers.
// security-menu.sh --json logs reads the journal without a password every few seconds. Views open in a terminal;
// a click on an error copies it, on a failed service opens its status.
Column {
    id: root

    // security-menu.sh --json logs: new, noise, prevNew, prevNoise, failed
    // [unit], kernel, failedSignins, errors [{t, unit, prio, msg, noise}],
    // byUnit [{unit, count, last}]
    property var info: ({})
    property bool loaded: false
    property string copied: ""
    readonly property int errorRows: 4
    readonly property int unitRows: 2

    readonly property bool live: visible && Bus.showing("hub")
    readonly property var failed: info.failed ?? []
    readonly property int fresh: Number(info.new) || 0
    readonly property var errors: (info.errors ?? []).filter(e => !e.noise)
    readonly property var byUnit: info.byUnit ?? []

    readonly property var state: !loaded ? ["Reading…", Theme.textMuted]
        : failed.length > 0 ? [failed.length + " failed", Theme.error]
        : fresh > 0 ? [fresh + " new", Theme.warning]
        : ["Clean", Theme.success]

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

    function term(kind, arg) {
        termJob.command = [Paths.script("security/security-menu.sh"), "term", kind].concat(arg ? [arg] : []);
        termJob.running = true;
    }

    spacing: 12

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: stateJob
        command: [Paths.script("security/security-menu.sh"), "--json", "logs"]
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
        interval: 8000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!stateJob.running) stateJob.running = true
    }

    // The buttons: the script opens kitty and prints {"ok":true}.
    Process {
        id: termJob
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
            text: "Logs"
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
            color: root.failed.length > 0 ? Theme.errorContainer : root.fresh > 0 ? Theme.tertiaryContainer : Theme.primaryContainer

            Icon {
                anchors.centerIn: parent
                text: root.failed.length > 0 ? "\u{F0159}" : root.fresh > 0 ? "\u{F0026}" : "\u{F0EC6}"
                font.pixelSize: 24
                color: root.failed.length > 0 ? Theme.errorContainerContent : root.fresh > 0 ? Theme.tertiaryContainerContent : Theme.primaryContainerContent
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
                text: !root.loaded ? "Reading…" : root.failed.length > 0 ? root.failed.length + (root.failed.length > 1 ? " services failed" : " service failed")
                    : root.fresh > 0 ? root.fresh + (root.fresh > 1 ? " new errors" : " new error") : "Nothing new this boot"
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: !root.loaded ? "" : (Number(root.info.noise) || 0) + " known noise hidden · last boot "
                    + (Number(root.info.prevNew) || 0) + " new"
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

        Repeater {
            model: [
                { title: "Failed services", value: String(root.failed.length), note: root.failed.length ? root.failed[0] : "all running", bad: root.failed.length > 0 },
                { title: "Kernel warnings", value: String(Number(root.info.kernel) || 0), note: "this boot", bad: false },
                { title: "Failed sign-ins", value: String(Number(root.info.failedSignins) || 0), note: "last 7 days", bad: (Number(root.info.failedSignins) || 0) > 10 }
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

    // ── Failed services and where the errors come from ────────────────────
    Rectangle {
        visible: root.failed.length > 0 || root.byUnit.length > 0
        width: parent.width
        height: srcCol.implicitHeight + 28
        radius: 18
        color: Theme.tileFill

        Column {
            id: srcCol

            x: 16
            y: 14
            width: parent.width - 32
            spacing: 7

            Label {
                text: root.failed.length > 0 ? "Failed services · click for status" : "Errors by source"
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1
                font.capitalization: Font.AllUppercase
                color: Theme.textMuted
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.failed.length > 0 ? root.failed.slice(0, 4).map(u => ({ name: u, count: 0, bad: true }))
                        : root.byUnit.slice(0, 5).map(u => ({ name: u.unit, count: u.count, bad: false }))

                    Rectangle {
                        id: chip

                        required property var modelData

                        width: Math.min(srcCol.width, chipRow.implicitWidth + 20)
                        height: 26
                        radius: 13
                        color: Theme.withAlpha(modelData.bad ? Theme.error : Theme.text, chipMouse.containsMouse ? 0.2 : 0.1)

                        Row {
                            id: chipRow

                            anchors.centerIn: parent
                            spacing: 6

                            Label {
                                text: chip.modelData.name.replace(" (user)", "")
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: chip.modelData.bad ? Theme.error : Theme.text
                            }

                            Label {
                                visible: chip.modelData.count > 0
                                text: "×" + chip.modelData.count
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                color: Theme.textMuted
                            }
                        }

                        MouseArea {
                            id: chipMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.term(chip.modelData.name.includes(" (user)") ? "user-unit" : "unit", chip.modelData.name.replace(" (user)", ""))
                        }
                    }
                }
            }
        }
    }

    // ── The errors, newest first ──────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: errCol.implicitHeight + 28
        radius: 18
        color: Theme.tileFill

        Column {
            id: errCol

            x: 16
            y: 14
            width: parent.width - 32
            spacing: 5

            Label {
                text: "Errors this boot · newest first"
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1
                font.capitalization: Font.AllUppercase
                color: Theme.textMuted
            }

            Label {
                visible: root.errors.length === 0
                width: parent.width
                text: root.loaded ? "No new errors. Known noise is left out." : "…"
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Repeater {
                model: root.errors.slice(0, root.errorRows)

                Rectangle {
                    id: err

                    required property var modelData
                    readonly property bool severe: modelData.prio <= 2
                    readonly property string line: root.when(modelData.t) + " " + modelData.unit + ": " + modelData.msg

                    width: errCol.width
                    height: 38
                    radius: 10
                    color: errMouse.containsMouse ? Theme.tileFillHigh : "transparent"

                    Rectangle {
                        id: sev

                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 46
                        height: 18
                        radius: 9
                        color: Theme.withAlpha(err.severe ? Theme.error : Theme.warning, 0.16)

                        Label {
                            anchors.centerIn: parent
                            text: err.modelData.prio === 0 ? "emerg" : err.modelData.prio === 1 ? "alert" : err.modelData.prio === 2 ? "crit" : "error"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: err.severe ? Theme.error : Theme.warning
                        }
                    }

                    Column {
                        anchors.left: sev.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0

                        Label {
                            width: parent.width
                            text: root.copied === err.line ? "Copied" : err.modelData.msg
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        Label {
                            width: parent.width
                            text: root.when(err.modelData.t) + "  ·  " + err.modelData.unit
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: errMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copy(err.line)
                    }
                }
            }

            Label {
                visible: root.errors.length > root.errorRows
                text: "+" + (root.errors.length - root.errorRows) + " more"
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    // ── Views ─────────────────────────────────────────────────────────────
    // Each opens the full log in a terminal; the audit one asks for a password.
    Flow {
        width: parent.width
        spacing: 8

        Repeater {
            model: [
                { icon: "\u{F0026}", text: "All errors", act: () => root.term("errors") },
                { icon: "\u{F061A}", text: "Kernel", act: () => root.term("kernel") },
                { icon: "\u{F02DA}", text: "Last boot", act: () => root.term("previous") },
                { icon: "\u{F0342}", text: "Sign-ins", act: () => root.term("signins") },
                { icon: "\u{F0BEE}", text: "Failed sign-ins", act: () => root.term("signfails") },
                { icon: "\u{F099D}", text: "Audit (password)", act: () => root.term("audit") },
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
