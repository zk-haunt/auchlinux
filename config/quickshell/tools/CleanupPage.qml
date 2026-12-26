import QtQuick
import Quickshell.Io
import qs.common
import qs.widgets

// The Tools card's Clean-up page (services/Tools.qml): what can go, with sizes, and a button per kind.
// system-menu.sh --json measures it without a password. Your own files are deleted by the script after a second click;
// root jobs open a terminal showing the command. Nothing runs on a first click.
Column {
    id: root

    // system-menu.sh --json: pkg, saving, timer, keep, orphans ["name ver"],
    // journal, journalKeep, cache, cacheRows [{name, size}], trash, disks
    // [{mount, used, size}], flatpak
    property var info: ({})
    // the button waiting for its second click: "pkgs", "cache:NAME" and so on
    property string confirm: ""
    // what the last button said, for a few seconds
    property string note: ""
    property bool working: false

    readonly property bool live: visible && Bus.showing("hub")
    readonly property bool loaded: info.pkg !== undefined
    readonly property var orphans: info.orphans ?? []
    readonly property var disk: (info.disks ?? []).find(d => d.mount === "/") ?? (info.disks ?? [])[0] ?? null
    readonly property real diskFrac: disk ? disk.used / disk.size : 0
    // the same sum --status shows as "can go": old packages and the trash
    readonly property real goes: (info.saving ?? 0) + (info.trash ?? 0)
    readonly property color verdictColor: !loaded ? Theme.textMuted : goes >= 1073741824 ? Theme.warning : Theme.success
    readonly property var notes: ({
            cliphist: "This is your clipboard history: Super+V starts empty afterwards.",
            "apply-config-backups": "Snapshots taken before each sync; a new one comes next run.",
            chromium: "Close the browser first.",
            mozilla: "Close the browser first.",
            zen: "Close the browser first."
        })

    signal back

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

    // A clean-up that needs root: a terminal, detached from the shell.
    function terminal(mode) {
        confirm = "";
        Run.app([Paths.script("system/system-menu.sh"), mode]);
        note = "Opened a terminal: it asks for your password there";
        noteTimer.restart();
    }

    // One of yours (a cache folder, the trash): the script deletes it and
    // says how much it freed.
    function act(mode, arg) {
        confirm = "";
        job.command = arg ? [Paths.script("system/system-menu.sh"), mode, arg] : [Paths.script("system/system-menu.sh"), mode];
        job.running = true;
    }

    // A first click asks, the second runs.
    function ask(key, run) {
        if (confirm === key) {
            confirm = "";
            run();
        } else {
            confirm = key;
        }
    }

    spacing: 12

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: state
        command: [Paths.script("system/system-menu.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    // Measuring takes a third of a second, so a calm pace is enough.
    Timer {
        interval: 15000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!state.running) state.running = true
    }

    Timer {
        id: noteTimer
        interval: 4500
        onTriggered: root.note = ""
    }

    Process {
        id: job
        onRunningChanged: root.working = running
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    root.note = r.ok && r.freed > 0 ? r.msg + ": freed " + root.size(r.freed) : r.msg;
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
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Clean-up"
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
                color: root.verdictColor
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: !root.loaded ? "Measuring…" : root.goes >= 1073741824 ? root.size(root.goes) + " can go" : "Tidy"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.verdictColor
            }
        }
    }

    // ── The disk ──────────────────────────────────────────────────────────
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
            color: Theme.primaryContainer

            Icon {
                anchors.centerIn: parent
                text: "\u{F00E2}"
                font.pixelSize: 24
                color: Theme.primaryContainerContent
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
                text: !root.loaded ? "Measuring…" : root.goes >= 1048576 ? root.size(root.goes) + " can go" : "Nothing much to clean"
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: root.disk ? "Disk " + root.size(root.disk.used) + " of " + root.size(root.disk.size) + " used · " + root.size(root.disk.size - root.disk.used) + " free" : "Disk size unknown"
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            // How full the disk is, in the accent; red when nearly full.
            Rectangle {
                width: parent.width
                height: 5
                radius: 2.5
                color: Theme.withAlpha(Theme.text, 0.1)

                Rectangle {
                    width: parent.width * Math.min(1, root.diskFrac)
                    height: parent.height
                    radius: 2.5
                    color: root.diskFrac > 0.9 ? Theme.error : root.diskFrac > 0.8 ? Theme.warning : Theme.primary
                }
            }
        }
    }

    // ── What can go ───────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 6

        Repeater {
            model: {
                const i = root.info, o = root.orphans;
                return [
                    { icon: "\u{F03D7}", title: "Package cache", value: root.size(i.pkg ?? 0),
                      note: root.size(i.saving ?? 0) + " of old versions can go · keeps the newest " + (i.keep ?? 2),
                      button: "Clean", ask: "Free " + root.size(i.saving ?? 0) + "?", hot: (i.saving ?? 0) > 1073741824, run: () => root.terminal("run-pkgs") },
                    { icon: "\u{F01B4}", title: "Orphan packages", value: String(o.length),
                      note: o.length === 0 ? "nothing left over" : o.slice(0, 3).map(s => s.split(" ")[0]).join(", ") + (o.length > 3 ? " +" + (o.length - 3) + " more" : ""),
                      button: "Remove", ask: "Remove " + o.length + "?", hot: false, hide: o.length === 0, run: () => root.terminal("run-orphans") },
                    { icon: "\u{F0219}", title: "Journal", value: root.size(i.journal ?? 0),
                      note: "system log · trimmed to the last " + (i.journalKeep ?? "4 weeks"),
                      button: "Trim", ask: "Trim the log?", hot: false, run: () => root.terminal("run-journal") },
                    { icon: "\u{F0A0A}", title: "Trash", value: root.size(i.trash ?? 0),
                      note: "gone for good once emptied",
                      button: "Empty", ask: "Empty it?", hot: false, hide: (i.trash ?? 0) === 0, run: () => root.act("clean-trash", "") },
                    { icon: "\u{F0FB6}", title: "Flatpak", value: "",
                      note: "unused runtimes, listed before they go",
                      button: "Review", ask: "Open it?", hot: false, hide: !(i.flatpak ?? false), run: () => root.terminal("run-flatpak") }
                ].filter(r => !r.hide);
            }

            Rectangle {
                id: row

                required property var modelData
                readonly property bool asking: root.confirm === "row:" + modelData.title

                width: root.width
                height: 54
                radius: 16
                color: Theme.tileFill
                clip: true

                Icon {
                    id: rowIcon

                    x: 16
                    width: 22
                    horizontalAlignment: Text.AlignHCenter
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.icon
                    font.pixelSize: 18
                    color: row.modelData.hot ? Theme.warning : Theme.primary
                }

                Column {
                    anchors.left: rowIcon.right
                    anchors.leftMargin: 14
                    anchors.right: rowSize.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Label {
                        width: parent.width
                        text: row.modelData.title
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: row.modelData.note
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Label {
                    id: rowSize

                    anchors.right: rowButton.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.value
                    font.pixelSize: 14
                    font.weight: Font.Bold
                }

                BarButton {
                    id: rowButton

                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    text: row.asking ? row.modelData.ask : row.modelData.button
                    iconColor: row.asking ? Theme.error : Theme.text
                    textColor: row.asking ? Theme.error : Theme.text
                    dim: root.working
                    onClicked: if (!root.working) root.ask("row:" + row.modelData.title, row.modelData.run)
                }
            }
        }
    }

    // ── ~/.cache, folder by folder ────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 6
        visible: (root.info.cacheRows ?? []).length > 0

        Item {
            width: parent.width
            height: 14

            Label {
                text: "Biggest in ~/.cache"
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1
                font.capitalization: Font.AllUppercase
                color: Theme.textMuted
            }

            Label {
                anchors.right: parent.right
                text: root.size(root.info.cache ?? 0) + " in all"
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Flow {
            width: parent.width
            spacing: 8

            Repeater {
                model: (root.info.cacheRows ?? []).slice(0, 6)

                BarButton {
                    required property var modelData
                    readonly property bool asking: root.confirm === "cache:" + modelData.name

                    implicitHeight: 30
                    icon: "\u{F0A79}"
                    text: asking ? "Delete " + modelData.name + "?" : modelData.name + "  " + root.size(modelData.size)
                    iconColor: asking ? Theme.error : Theme.text
                    textColor: asking ? Theme.error : Theme.text
                    dim: root.working
                    onClicked: if (!root.working) root.ask("cache:" + modelData.name, () => root.act("clean-cache", modelData.name))
                }
            }
        }

        // What deleting the folder asked about costs, when it is worth saying.
        Label {
            visible: root.confirm.startsWith("cache:")
            width: parent.width
            wrapMode: Text.WordWrap
            text: root.confirm.startsWith("cache:") ? (root.notes[root.confirm.slice(6)] ?? "Apps rebuild their own cache.") + " Click again to delete it." : ""
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.error
        }
    }

    // ── The weekly clean-up, when it is off ───────────────────────────────
    Flow {
        width: parent.width
        spacing: 8
        visible: root.loaded && !(root.info.timer ?? true)

        BarButton {
            implicitHeight: 30
            icon: "\u{F0150}"
            text: root.confirm === "timer" ? "Turn on in a terminal?" : "Turn on weekly package clean-up"
            iconColor: root.confirm === "timer" ? Theme.error : Theme.text
            textColor: root.confirm === "timer" ? Theme.error : Theme.text
            onClicked: root.ask("timer", () => root.terminal("run-timer"))
        }
    }

    Label {
        visible: root.note !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.note
        font.pixelSize: 11
        font.weight: Font.Bold
        color: Theme.primary
    }
}
