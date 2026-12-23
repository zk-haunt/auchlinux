import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common
import qs.services
import qs.widgets

// Terminal lock look (draws only; after phoenix-mirror): boot lines type in,
// then a prompt with the password as # marks; "access denied" / "checking...".
// Sleep, restart and power off as commands (the last two need the password).
Item {
    id: look

    required property Item surface
    readonly property var ctx: surface.context
    readonly property int typed: ctx.text.length
    readonly property string mono: Theme.monoFont
    readonly property color green: "#5fd38d"
    readonly property color dim: "#5f8f6f"
    readonly property color red: "#ff6b6b"
    property bool denied: false
    property string host: ""
    // boot lines and progress
    readonly property var boot: [
        "auch login daemon " + Qt.formatDate(new Date(), "yyyy.MM.dd"),
        "[  ok  ] screens dimmed",
        "[  ok  ] notifications held",
        "[  ok  ] keys handed to the lock",
        "[ wait ] password"
    ]
    property int shownLines: 0
    property bool cursorOn: true

    FileView {
        path: "/etc/hostname"
        printErrors: false
        onLoaded: look.host = text().trim()
    }

    Connections {
        target: look.ctx
        function onFailed() {
            look.denied = true;
            deniedTimer.restart();
        }
    }

    Timer {
        id: deniedTimer
        interval: 2200
        onTriggered: look.denied = false
    }

    // a line every 120 ms
    Timer {
        interval: 120
        running: look.visible && look.shownLines < look.boot.length
        repeat: true
        onTriggered: look.shownLines++
    }

    Timer {
        interval: 530
        running: look.visible
        repeat: true
        onTriggered: look.cursorOn = !look.cursorOn
    }

    onVisibleChanged: if (visible) shownLines = 0

    // near-black glass, scan lines, dark edge
    Rectangle {
        anchors.fill: parent
        color: "#050806"
        opacity: 0.93
    }

    Canvas {
        anchors.fill: parent
        onPaint: {
            const g = getContext("2d");
            g.clearRect(0, 0, width, height);
            g.fillStyle = "rgba(0, 0, 0, 0.35)";
            for (let y = 0; y < height; y += 3)
                g.fillRect(0, y, width, 1);
        }
    }

    component Line: Text {
        font.family: look.mono
        font.pixelSize: 17
        color: look.green
        textFormat: Text.PlainText
    }

    Column {
        x: Math.round(look.width * 0.12)
        y: Math.round(look.height * 0.16)
        spacing: 6

        Repeater {
            model: look.boot.slice(0, look.shownLines)

            Line {
                required property string modelData
                text: modelData
                color: modelData.startsWith("[ wait ]") ? "#e8c46a" : look.dim
            }
        }

        Item {
            width: 1
            height: 18
        }

        Line {
            visible: look.shownLines >= look.boot.length
            text: "[ auch ]  session locked  " + Qt.formatTime(look.surface.now, Prefs.clock24h ? "HH:mm" : "h:mm ap")
            font.pixelSize: 30
            font.bold: true
        }

        Line {
            visible: look.shownLines >= look.boot.length
            text: "user: " + look.surface.user + (look.host ? "    host: " + look.host : "") + (look.surface.layout ? "    keys: " + look.surface.layout : "")
                + (Battery.present ? "    power: " + Battery.percent + "%" + (UPower.onBattery ? "" : " (charging)") : "")
            color: look.dim
        }

        Item {
            width: 1
            height: 18
        }

        // prompt: # marks, block cursor
        Row {
            visible: look.shownLines >= look.boot.length
            spacing: 0

            Line {
                text: (look.ctx.action === "poweroff" ? "poweroff" : look.ctx.action === "reboot" ? "reboot" : "unlock") + " $ password: "
            }
            Line {
                text: "#".repeat(Math.min(look.typed, 48))
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 11
                height: 20
                color: look.green
                opacity: look.cursorOn && look.surface.typing && !look.ctx.busy ? 1 : 0
            }
        }

        Line {
            visible: look.shownLines >= look.boot.length && (look.denied || look.ctx.busy || look.surface.note !== "")
            text: look.ctx.busy ? "checking…" : look.denied ? "access denied" : look.surface.note.toLowerCase()
            color: look.denied || look.surface.noteIsError ? look.red : look.dim
        }
    }

    // ── the commands, bottom left ─────────────────────────────────────────
    Row {
        x: Math.round(look.width * 0.12)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 56
        spacing: 26

        Repeater {
            model: [["sleep", "systemctl suspend"], ["reboot", "reboot"], ["poweroff", "poweroff"]]

            Text {
                id: cmd

                required property var modelData
                readonly property bool chosen: look.ctx.action === modelData[0] || (modelData[0] === "sleep" && look.ctx.sleepArmed)

                text: "> " + modelData[1]
                font.family: look.mono
                font.pixelSize: 14
                font.underline: cmdMouse.containsMouse
                color: chosen ? look.red : cmdMouse.containsMouse ? look.green : look.dim

                MouseArea {
                    id: cmdMouse
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (cmd.modelData[0] === "sleep")
                            look.ctx.suspend();
                        else
                            look.ctx.choose(cmd.modelData[0]);
                        look.surface.wake();
                    }
                }
            }
        }
    }
}
