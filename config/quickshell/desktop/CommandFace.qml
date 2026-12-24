import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// Command output (after vitrum-shell, our own code): the text is a shell
// command, run every 30 s while shown and on click (10 s max); last lines in
// monospace. Styles: card, plain.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string command: (config?.text ?? "").trim()
    readonly property bool plain: (config?.style ?? "card") === "plain"
    property string output: ""
    property bool failed: false

    function run() {
        if (command === "" || proc.running)
            return;
        proc.command = ["timeout", "10", "sh", "-c", command];
        proc.running = true;
    }

    onCommandChanged: Qt.callLater(run)
    Component.onCompleted: run()

    Timer {
        interval: 30000
        running: !root.covered && root.command !== ""
        repeat: true
        onTriggered: root.run()
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: root.output = text.replace(/\s+$/, "")
        }
        onExited: code => root.failed = code !== 0
    }

    WidgetCard {
        visible: !root.plain
    }

    Column {
        x: 16
        y: 12
        width: parent.width - 32
        height: parent.height - 24
        spacing: 6
        clip: true

        Label {
            width: parent.width
            text: root.command === "" ? "A command: Super+Shift+D, then Command" : "$ " + root.command
            elide: Text.ElideRight
            font.family: Theme.monoFont
            font.pixelSize: 11
            color: root.failed ? Theme.error : root.plain ? Qt.rgba(1, 1, 1, 0.7) : Theme.textMuted
        }

        Text {
            id: out
            width: parent.width
            readonly property int fits: Math.max(1, Math.floor((root.height - 50) / 16))
            text: root.output.split("\n").slice(-fits).join("\n")
            font.family: Theme.monoFont
            font.pixelSize: 12
            lineHeight: 1.1
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
            color: root.plain ? "white" : Theme.text
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.run()
    }
}
