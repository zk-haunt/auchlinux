import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// tahoe's About This Computer (logo menu; Bus.card "macabout"; after macOS
// Tahoe's About This Mac and the Golden Gate KDE theme): picture, name, chip,
// graphics, memory, disk, display, software (fastfetch --format json on open).
MPanel {
    id: root

    property var menuBar: null
    // fastfetch's modules: { Host, CPU, GPU, Memory, Disk, OS, Kernel, Display, WM, Uptime }
    property var info: ({})

    function gb(bytes) {
        return bytes >= 1e12 ? (bytes / 1e12).toFixed(1) + " TB" : Math.round(bytes / 1e9) + " GB";
    }

    readonly property var rows: {
        const i = info, out = [];
        if (i.CPU)
            out.push(["Chip", i.CPU.cpu + (i.CPU.cores ? " · " + i.CPU.cores.physical + " cores" : "")]);
        if (i.GPU?.length)
            out.push(["Graphics", i.GPU.map(g => g.name + (g.vendor ? "" : "")).join(", ")]);
        if (i.Memory)
            out.push(["Memory", Math.round(i.Memory.total / 1073741824) + " GB"]);
        const root_ = (i.Disk ?? []).find(d => d.mountpoint === "/");
        if (root_)
            out.push(["Startup disk", gb(root_.bytes.free) + " free of " + gb(root_.bytes.total)]);
        if (i.Display?.length) {
            const d = i.Display[0].output;
            out.push(["Display", d.width + " × " + d.height + " · " + Math.round(d.refreshRate) + " Hz"]);
        }
        if (i.OS)
            out.push(["Software", "auchlinux on " + i.OS.prettyName + (i.WM ? " · " + i.WM.prettyName + " " + i.WM.version : "")]);
        if (i.Kernel)
            out.push(["Kernel", i.Kernel.release]);
        if (i.Uptime) {
            const s = Math.floor(i.Uptime.uptime / 1000), d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
            out.push(["Up for", (d ? d + " d " : "") + (h ? h + " h " : "") + m + " min"]);
        }
        return out;
    }

    name: "macabout"
    bars: menuBar ? [menuBar] : []
    align: "center"
    top: Math.round(modelData.height * 0.16)
    radius: 26
    panelWidth: 420

    onOpenChanged: if (open && !reader.running) reader.running = true

    Process {
        id: reader
        command: ["fastfetch", "-c", "none", "-s", "host:cpu:gpu:memory:disk:os:kernel:display:uptime:wm", "--format", "json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = {};
                    for (const m of JSON.parse(text))
                        if (m.result)
                            o[m.type] = m.result;
                    root.info = o;
                } catch (e) {}
            }
        }
    }

    Column {
        width: parent.width
        topPadding: 26
        bottomPadding: 20
        spacing: 16

        IconImage {
            anchors.horizontalCenter: parent.horizontalCenter
            implicitSize: 112
            source: Quickshell.iconPath("computer-laptop", Quickshell.iconPath("computer", "preferences-system"))
        }

        Column {
            width: parent.width
            spacing: 4

            // the model, as the firmware names it: plain text (Label)
            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.info.Host?.name || "This computer"
                elide: Text.ElideRight
                font.pixelSize: 22
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.info.Host?.vendor ? root.info.Host.vendor + (root.info.Host.family ? " · " + root.info.Host.family : "") : ""
                elide: Text.ElideRight
                font.pixelSize: 12
                color: Theme.textMuted
            }
        }

        Grid {
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 2
            columnSpacing: 12
            rowSpacing: 6

            Repeater {
                model: root.rows.length ? [].concat(...root.rows) : []

                Label {
                    required property string modelData
                    required property int index
                    readonly property bool label: index % 2 === 0
                    width: label ? 110 : 250
                    horizontalAlignment: label ? Text.AlignRight : Text.AlignLeft
                    text: modelData
                    wrapMode: label ? Text.NoWrap : Text.WordWrap
                    font.pixelSize: 12
                    font.weight: label ? Font.DemiBold : Font.Normal
                    color: label ? Theme.text : Theme.textMuted
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            Repeater {
                model: [
                    ["More Info…", () => { Bus.card = ""; Bus.settingsPage = "about"; Bus.settingsOpen = true; }],
                    ["Storage", () => { Bus.show("system"); }],
                    ["Displays", () => { Bus.card = ""; Bus.settingsPage = "display"; Bus.settingsOpen = true; }]
                ]

                Rectangle {
                    id: button

                    required property var modelData

                    width: buttonLabel.implicitWidth + 28
                    height: 30
                    radius: 15
                    color: buttonMouse.pressed ? Theme.withAlpha(Theme.text, 0.18) : buttonMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.12) : Theme.withAlpha(Theme.text, 0.08)

                    Label {
                        id: buttonLabel
                        anchors.centerIn: parent
                        text: button.modelData[0]
                        font.pixelSize: 12
                    }

                    MouseArea {
                        id: buttonMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: button.modelData[1]()
                    }
                }
            }
        }

        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: "auchlinux · free software, GPL-3.0"
            font.pixelSize: 10
            color: Theme.withAlpha(Theme.textMuted, 0.8)
        }
    }
}
