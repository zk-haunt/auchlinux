import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// Stats card processes page: all processes, sortable and searchable, yours
// or everyone's. End sends SIGTERM; a second click (Force) SIGKILL; others'
// processes can't be ended. CPU = share of one core (procs.py). Read every
// 2 s while shown.
Column {
    id: root

    // [{ pid, user, cpu, mb, name, args }]
    property var procs: []
    property string sortBy: "cpu"
    property bool mineOnly: true
    property string filter: ""
    // the row asked once: { pid, at }
    property var armed: null
    property string said: ""

    readonly property string me: Quickshell.env("USER") ?? ""
    readonly property var shown: {
        const q = filter.trim().toLowerCase();
        let list = procs.filter(p => (!mineOnly || p.user === me) && (!q || p.name.toLowerCase().includes(q) || String(p.pid) === q || p.args.toLowerCase().includes(q)));
        if (sortBy === "mem")
            list = list.sort((a, b) => b.mb - a.mb);
        else if (sortBy === "name")
            list = list.sort((a, b) => a.name.localeCompare(b.name));
        else
            list = list.sort((a, b) => b.cpu - a.cpu || b.mb - a.mb);
        return list.slice(0, 80);
    }

    signal back

    function end(p) {
        const force = armed && armed.pid === p.pid && Date.now() - armed.at < 4000 && armed.termed;
        if (armed && armed.pid === p.pid && !armed.termed) {
            killer.command = ["kill", "-TERM", String(p.pid)];
            killer.running = true;
            armed = { pid: p.pid, at: Date.now(), termed: true };
            disarm.restart();
            said = "Asked " + p.name + " (" + p.pid + ") to stop. Click Force if it stays.";
            return;
        }
        if (force) {
            killer.command = ["kill", "-KILL", String(p.pid)];
            killer.running = true;
            armed = null;
            said = "Ended " + p.name + " (" + p.pid + ").";
            return;
        }
        armed = { pid: p.pid, at: Date.now(), termed: false };
        disarm.restart();
    }

    spacing: 10

    Timer {
        id: disarm
        interval: 4000
        onTriggered: root.armed = null
    }

    Timer {
        interval: 2000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!reader.running) reader.running = true
    }

    Process {
        id: reader
        // hypr/scripts/system/procs.py: [{ pid, user, cpu (of one core, now), mb, name, args }]
        command: [Paths.script("system/procs.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.procs = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: killer
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") root.said = text.trim()
        }
        onExited: if (!reader.running) reader.running = true
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            id: backButton
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Processes"
            onClicked: root.back()
        }

        Label {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.procs.length + " running · " + root.procs.filter(p => p.user === root.me).length + " yours"
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Search and order ──────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 38
        radius: Theme.cr(19)
        color: Theme.tileFill
        border.width: search.activeFocus ? 1 : 0
        border.color: Theme.primary

        Icon {
            id: glass
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0349}"
            font.pixelSize: 15
            color: Theme.textMuted
        }

        TextInput {
            id: search
            anchors.left: glass.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 13
            clip: true
            onTextChanged: root.filter = text

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: !search.text
                text: "Find a process by name or number"
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    Flow {
        width: parent.width
        spacing: 6

        Repeater {
            model: [["cpu", "Busiest"], ["mem", "Most memory"], ["name", "By name"]]

            Choice {
                required property var modelData
                text: modelData[1]
                selected: root.sortBy === modelData[0]
                onClicked: root.sortBy = modelData[0]
            }
        }

        Choice {
            text: root.mineOnly ? "Yours" : "Everyone's"
            icon: root.mineOnly ? "\u{F0004}" : "\u{F0849}"
            selected: true
            onClicked: root.mineOnly = !root.mineOnly
        }
    }

    Label {
        width: parent.width
        visible: root.said !== ""
        text: root.said
        wrapMode: Text.WordWrap
        font.pixelSize: 11
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    // ── The list ──────────────────────────────────────────────────────────
    ListView {
        id: list

        width: parent.width
        height: Math.min(420, Math.max(1, root.shown.length) * 40)
        clip: true
        model: root.shown
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: row

            required property var modelData
            readonly property bool armedHere: root.armed?.pid === modelData.pid
            readonly property bool mine: modelData.user === root.me

            width: ListView.view.width
            height: 40
            radius: Theme.cr(12)
            color: rowHover.hovered ? Theme.tileFillHigh : "transparent"

            HoverHandler {
                id: rowHover
            }

            Column {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 12 - figures.width - endButton.width - 24
                spacing: 0

                // names and command lines come from the processes: plain text (Label)
                Label {
                    width: parent.width
                    text: row.modelData.name
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Label {
                    width: parent.width
                    text: row.modelData.pid + (row.mine ? "" : "  ·  " + row.modelData.user) + "  ·  " + row.modelData.args
                    elide: Text.ElideRight
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                    color: Theme.textMuted
                }
            }

            Row {
                id: figures
                anchors.right: endButton.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Label {
                    width: 46
                    horizontalAlignment: Text.AlignRight
                    text: row.modelData.cpu.toFixed(1) + "%"
                    font.pixelSize: 11
                    font.weight: root.sortBy === "cpu" ? Font.Bold : Font.Normal
                    color: row.modelData.cpu >= 50 ? Theme.error : Theme.text
                }

                Label {
                    width: 62
                    horizontalAlignment: Text.AlignRight
                    text: row.modelData.mb >= 1024 ? (row.modelData.mb / 1024).toFixed(1) + " GB" : Math.round(row.modelData.mb) + " MB"
                    font.pixelSize: 11
                    font.weight: root.sortBy === "mem" ? Font.Bold : Font.Normal
                }
            }

            Rectangle {
                id: endButton

                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: endLabel.implicitWidth + 20
                height: 28
                radius: Theme.cr(14)
                visible: row.mine && (rowHover.hovered || row.armedHere)
                color: row.armedHere ? Theme.error : endMouse.containsMouse ? Theme.errorContainer : Theme.tileFillHigh
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Label {
                    id: endLabel
                    anchors.centerIn: parent
                    text: !row.armedHere ? "End" : root.armed.termed ? "Force" : "Sure?"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: row.armedHere ? Theme.errorContent : Theme.text
                }

                MouseArea {
                    id: endMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.end(row.modelData)
                }
            }
        }

        SmoothWheel {
            flickable: list
        }
    }
}
