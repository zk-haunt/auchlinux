import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// Sticky note widget (~/Documents/sticky-notes): first line as title, live
// updates; config.path or the newest note. Click opens it to edit.
// Styles: card, paper.
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "card"
    readonly property bool paper: style === "paper"
    readonly property string notesDir: Quickshell.env("AUCH_NOTES_DIR") || Quickshell.env("HOME") + "/Documents/sticky-notes"
    property string newest: ""
    readonly property string path: config?.path || newest

    property string content: ""
    property bool missing: false
    // The first line that isn't empty, without a heading's #s, is the title.
    readonly property var lines: content.split("\n")
    readonly property int titleLine: lines.findIndex(l => l.trim() !== "")
    readonly property string title: titleLine < 0 ? "" : lines[titleLine].replace(/^\s*#+\s*/, "").trim()
    readonly property string body: titleLine < 0 ? "" : lines.slice(titleLine + 1).join("\n").replace(/^\s*\n/, "").replace(/\s+$/, "")

    readonly property color ink: paper ? Theme.tertiaryContainerContent : Theme.text
    readonly property real titleSize: Math.max(13, Math.min(22, width * 0.06))
    readonly property real bodySize: Math.max(11, Math.min(16, width * 0.045))

    onPathChanged: if (!path) content = ""

    FileView {
        id: file
        path: root.path
        watchChanges: root.path !== ""
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.content = text();
            root.missing = false;
        }
        onLoadFailed: {
            root.content = "";
            root.missing = true;
        }
    }

    // newest note, checked every 30 s
    Process {
        id: latest
        command: ["sh", "-c", "ls -1t -- \"$1\"/*.md 2>/dev/null | head -n1", "sh", root.notesDir]
        stdout: StdioCollector {
            onStreamFinished: root.newest = text.trim()
        }
    }

    Timer {
        running: !(root.config?.path)
        interval: 30000
        repeat: true
        triggeredOnStart: true
        onTriggered: latest.running = true
    }

    WidgetCard {
        visible: !root.paper
    }

    Rectangle {
        anchors.fill: parent
        visible: root.paper
        radius: 10
        color: Theme.tertiaryContainer

        // A strip of tape across the top.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.top
            width: parent.width * 0.3
            height: Math.max(10, parent.height * 0.07)
            rotation: -2
            antialiasing: true
            color: Qt.rgba(1, 1, 1, 0.35)
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: Math.max(14, Math.min(root.width, root.height) * 0.08)
        spacing: root.titleSize * 0.5
        visible: root.body !== ""

        Row {
            width: parent.width
            spacing: 8

            Icon {
                id: noteIcon
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.paper
                text: "\u{F039E}"
                font.pixelSize: root.titleSize
                color: Theme.primary
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - (noteIcon.visible ? noteIcon.width + parent.spacing : 0)
                text: root.title
                elide: Text.ElideRight
                font.pixelSize: root.titleSize
                font.weight: Font.Bold
                color: root.paper ? root.ink : Theme.primary
            }
        }

        Label {
            width: parent.width
            height: parent.height - y
            text: root.body
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            verticalAlignment: Text.AlignTop
            lineHeight: 1.15
            font.pixelSize: root.bodySize
            font.weight: Font.Normal
            color: root.ink
        }
    }

    // A one-line note.
    Label {
        anchors.fill: parent
        anchors.margins: Math.max(18, Math.min(root.width, root.height) * 0.12)
        visible: root.title !== "" && root.body === ""
        text: root.title
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.Fit
        minimumPixelSize: 12
        font.pixelSize: Math.min(44, root.height * 0.24)
        font.weight: Font.Bold
        color: root.ink
    }

    Column {
        anchors.centerIn: parent
        visible: root.title === ""
        spacing: 6

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "\u{F039E}"
            font.pixelSize: Math.min(root.width, root.height) * 0.18
            color: root.paper ? root.ink : Theme.textMuted
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: !root.path ? "No notes yet" : root.missing ? "Can't open the note" : "An empty note"
            font.weight: Font.Normal
            color: root.paper ? root.ink : Theme.textMuted
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.path !== ""
        cursorShape: Qt.PointingHandCursor
        onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/apps/notes-menu.sh", "pin", root.path])
    }
}
