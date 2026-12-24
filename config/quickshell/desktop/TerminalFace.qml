import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// Terminal widget: kitty draws `text`'s program as a desktop-layer panel
// (`kitten panel --edge none`) at the widget's place. Styles: glass, clear.
// Starts only on the desktop (`liveOn`); restarts after moving or resizing.
Item {
    id: root

    property var config
    property string liveOn: ""

    readonly property string command: (config?.text ?? "").trim()
    readonly property string style: config?.style ?? "glass"
    property string geometry: ""

    function measure() {
        const p = mapToItem(null, 0, 0);
        const g = Math.round(p.x) + " " + Math.round(p.y) + " " + Math.round(width) + " " + Math.round(height);
        if (g !== geometry)
            geometry = g;
    }

    onXChanged: settle.restart()
    onYChanged: settle.restart()
    onWidthChanged: settle.restart()
    onHeightChanged: settle.restart()
    Component.onCompleted: settle.restart()

    Timer {
        id: settle
        interval: 400
        onTriggered: root.measure()
    }

    Process {
        id: panel

        readonly property var g: root.geometry.split(" ").map(Number)

        running: root.liveOn !== "" && root.command !== "" && root.geometry !== "" && root.visible
        command: ["kitten", "panel", "--edge", "none", "--layer", "bottom", "--output-name", root.liveOn,
            "--margin-left", String(g[0]), "--margin-top", String(g[1]),
            "--columns", g[2] + "px", "--lines", g[3] + "px",
            "--class", "auch-terminal-widget", "--focus-policy", "not-allowed",
            "-o", "background_opacity=" + (root.style === "clear" ? "0" : "0.55"),
            "-o", "window_padding_width=10", "-o", "confirm_os_window_close=0",
            "sh", "-c", root.command]
    }

    // the placeholder: in the editor, or before a command is typed
    Rectangle {
        anchors.fill: parent
        visible: root.liveOn === "" || root.command === ""
        radius: 18
        color: Theme.withAlpha(Theme.surfaceContainerLowest, root.style === "clear" ? 0.25 : 0.55)
        border.width: 1
        border.color: Theme.withAlpha(Theme.text, 0.15)

        Column {
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 6

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "\u{F018D}"
                font.pixelSize: 26
                color: Theme.primary
            }

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.command || "Type a command for it: Super+Shift+D, then Command (btop, cava, tty-clock -c…)"
                wrapMode: Text.WordWrap
                font.family: root.command ? Theme.monoFont : Theme.font
                font.pixelSize: 12
                color: root.command ? Theme.text : Theme.textMuted
            }
        }
    }
}
