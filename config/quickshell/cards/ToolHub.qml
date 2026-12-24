import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.timer
// imported so tools/ pages loaded by file find their own parts
import qs.tools
import qs.widgets

// Tool hub (was sec-picker.sh): a tile per tool, icon coloured by state,
// summary from its --status. Click opens its page (back returns) or its
// menu. Statuses re-read on each open.
Column {
    id: root

    readonly property bool open: Bus.card === "hub"
    readonly property real half: (width - 10) / 2
    // "" (tools) or a page, and the tools/ file for each
    property string page: ""
    readonly property var pageFiles: ({
            network: "NetworkPage",
            music: "MusicPage",
            apparmor: "AppArmorPage",
            logs: "LogsPage",
            lynis: "LynisPage",
            virus: "VirusPage",
            cleanup: "CleanupPage",
            report: "ReportPage",
            phone: "PhonePage",
            shares: "SharesPage",
            recognize: "RecognizePage",
            firewall: "FirewallPage",
            equalizer: "EqualizerPage",
            qr: "QrPage",
            links: "LinksPage",
            servers: "ServersPage"
        })
    readonly property var pages: Object.keys(pageFiles)
    // pages opened from another page go back to it
    readonly property var parents: ({ firewall: "network" })

    onOpenChanged: {
        page = open && pages.includes(Bus.cardPage) ? Bus.cardPage : "";
        entered = page;
    }
    // created already open (on demand): run the opening work
    Component.onCompleted: if (open) {
        page = pages.includes(Bus.cardPage) ? Bus.cardPage : "";
        entered = page;
    }
    // opened from outside: back returns there (Bus.back()), else to the tools
    property string entered: ""

    Binding {
        target: Bus
        property: "hubPaged"
        value: root.open && root.page !== ""
    }

    Connections {
        target: Bus
        function onCardPageChanged() {
            if (root.open && root.pages.includes(Bus.cardPage)) {
                root.page = Bus.cardPage;
                root.entered = Bus.cardPage;
            }
        }
    }

    // tools (services/Tools.qml): name, status, open command, or a shell card;
    // Settings > Appearance > Tools hides any
    readonly property var entries: Tools.inCard

    // green ok, yellow look, red act, lavender running, grey idle
    function colour(name, cls) {
        if (cls === "critical")
            return Theme.error;
        if (cls === "warning" || (name === "AppArmor" && cls === "complain"))
            return Theme.warning;
        if ((name === "AppArmor" && cls === "enforce") || (name === "Network" && cls === "ok") || (name === "Virus scan" && cls === "ok"))
            return Theme.success;
        if (["active", "connected", "some"].includes(cls))
            return Theme.primary;
        if (["none", "missing"].includes(cls) || (name === "AppArmor" && ["off", "idle"].includes(cls)))
            return Theme.withAlpha(Theme.textMuted, 0.5);
        return Theme.text;
    }

    // state per tool, and the ones counted on the Tools button (numbered in
    // card order to match the badges)
    property var flags: ({})
    readonly property var alertNames: entries.filter(e => ["warning", "critical"].includes(flags[e.name] ?? "")).map(e => e.name)

    function setFlag(name, cls) {
        if ((flags[name] ?? "") === cls)
            return;
        const f = Object.assign({}, flags);
        f[name] = cls;
        flags = f;
    }

    function openTool(entry) {
        if (entry.page)
            root.page = entry.page;
        else
            Tools.open(entry);
    }

    spacing: 12

    // title, and the desktop's dark/light switch (wall-menu.sh mode)
    Item {
        visible: root.page === ""
        width: parent.width
        height: modeButton.implicitHeight

        Label {
            leftPadding: 4
            anchors.verticalCenter: parent.verticalCenter
            text: "Tools" + (root.alertNames.length ? " · " + root.alertNames.length + " to look at" : "")
            font.pixelSize: 14
            font.weight: Font.Bold
        }

        BarButton {
            id: modeButton

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 26
            icon: Toggles.dark ? "\u{F0594}" : "\u{F0599}"
            text: Toggles.dark ? "Dark" : "Light"
            iconColor: Theme.textMuted
            textColor: Theme.textMuted
            tooltip: Toggles.dark ? "Dark mode (click for light)" : "Light mode (click for dark)"
            onClicked: Toggles.flip("dark")
        }
    }

    Grid {
        visible: root.page === ""
        columns: 2
        spacing: 8

        Repeater {
            model: root.entries

            Rectangle {
                id: tool

                required property var modelData
                property string cls: ""
                property string icon: ""
                property string summary: ""
                // 1, 2, … on the tiles the Tools button counts; 0 = none
                readonly property int alertNo: root.alertNames.indexOf(modelData.name) + 1

                onClsChanged: root.setFlag(modelData.name, cls)

                width: root.half
                height: 50
                radius: Theme.cr(16)
                color: mouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                border.width: Theme.tileEdge
                border.color: Theme.tileEdgeColor

                Behavior on color {
                    ColorAnimation { duration: Theme.fast }
                }

                // shell cards (timer) and script-less tools read status from the shell
                readonly property bool shellCard: tool.modelData.card !== undefined || tool.modelData.status === undefined
                readonly property string liveSummary: !shellCard ? "" : tool.modelData.card === "timer" ? TimerState.summary
                    : (tool.modelData.summary ?? "")
                readonly property bool liveActive: shellCard && tool.modelData.card === "timer" && TimerState.anyRunning

                Process {
                    id: status
                    command: tool.shellCard ? [] : [Paths.script(tool.modelData.status[0])].concat(tool.modelData.status.slice(1))
                    stdout: StdioCollector {
                        onStreamFinished: {
                            try {
                                const d = JSON.parse(text.trim().split("\n").pop());
                                tool.cls = Array.isArray(d.class) ? (d.class[0] ?? "") : (d.class ?? "");
                                tool.icon = Markup.iconOf(d.text ?? "") || (tool.modelData.glyph ?? "");
                                tool.summary = d.summary ?? Markup.valueOf(d.text ?? "");
                            } catch (e) {}
                        }
                    }
                }

                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open && !tool.shellCard)
                            status.running = true;
                    }
                }

                Component.onCompleted: if (!tool.shellCard) status.running = true

                Icon {
                    id: glyph
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    text: tool.icon || tool.modelData.icon || "\u{F0625}"
                    font.pixelSize: 17
                    color: tool.shellCard ? (tool.liveActive ? Theme.primary : Theme.text) : root.colour(tool.modelData.name, tool.cls)
                }

                // the badge: which of the Tools button's count this tile is
                Rectangle {
                    visible: tool.alertNo > 0
                    x: glyph.x + glyph.width - 7
                    y: glyph.y - 7
                    width: Math.max(15, badgeText.implicitWidth + 7)
                    height: 15
                    radius: Theme.cr(7.5)
                    color: tool.cls === "critical" ? Theme.error : Theme.warning
                    border.width: 2
                    border.color: mouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    Label {
                        id: badgeText
                        anchors.centerIn: parent
                        text: tool.alertNo
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        color: tool.cls === "critical" ? Theme.errorContent : Theme.surface
                    }
                }

                Column {
                    anchors.left: glyph.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        text: tool.modelData.name
                        elide: Text.ElideRight
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: tool.shellCard ? tool.liveSummary : tool.summary || "…"
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openTool(tool.modelData)
                }
            }
        }
    }

    // ── Tool pages ──
    // made on first open, kept; hiding stops their polling (`live`)
    Repeater {
        model: root.pages

        Loader {
            id: slot

            required property string modelData
            readonly property bool shown: root.page === modelData
            property bool opened: false

            width: parent.width
            visible: shown
            active: shown || opened
            source: "../tools/" + root.pageFiles[modelData] + ".qml"
            onShownChanged: if (shown) opened = true
            Component.onCompleted: if (shown) opened = true

            // back, or on to another page (only some pages have openPage)
            Connections {
                target: slot.item
                ignoreUnknownSignals: true
                function onBack() {
                    const parent = root.parents[slot.modelData];
                    if (parent)
                        root.page = parent;
                    else if (slot.modelData === root.entered && Bus.trail.length > 0)
                        Bus.back();
                    else
                        root.page = "";
                }
                function onOpenPage(name) {
                    root.page = name;
                }
            }
        }
    }
}
