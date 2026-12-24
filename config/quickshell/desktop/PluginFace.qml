import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// Plugin widget (services/Plugins.qml): its QML (given pluginDir, config,
// covered) or a command's output every plugin.json "every" s while shown.
// Styles: card, plain.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property var plugin: Plugins.byId(config?.plugin ?? "")
    readonly property bool usable: plugin !== null && !plugin.error && !(Prefs.pluginsOff ?? []).includes(plugin.id)
    readonly property bool plain: (config?.style ?? "card") === "plain"
    readonly property string qmlFile: usable && plugin.qml ? "file://" + plugin.dir + "/" + plugin.qml : ""
    readonly property string command: usable && !plugin.qml ? (plugin.command ?? "") : ""
    property string output: ""
    property bool failed: false

    function run() {
        if (command === "" || proc.running)
            return;
        proc.command = ["timeout", "10"].concat(Plugins.inDir(plugin, command));
        proc.running = true;
    }

    onCommandChanged: Qt.callLater(run)

    Timer {
        interval: Math.max(5, Number(root.plugin?.every ?? 60)) * 1000
        running: !root.covered && root.command !== ""
        repeat: true
        triggeredOnStart: true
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
        visible: !root.plain && root.qmlFile === ""
    }

    // its own QML
    Loader {
        id: own
        anchors.fill: parent
        active: root.qmlFile !== ""
        source: root.qmlFile
        onLoaded: {
            if ("pluginDir" in item)
                item.pluginDir = Qt.binding(() => root.plugin?.dir ?? "");
            if ("config" in item)
                item.config = Qt.binding(() => root.config);
            if ("covered" in item)
                item.covered = Qt.binding(() => root.covered);
        }
    }

    // a command's output, or why nothing shows
    Column {
        visible: root.qmlFile === "" || own.status === Loader.Error
        x: 16
        y: 12
        width: parent.width - 32
        height: parent.height - 24
        spacing: 6
        clip: true

        Label {
            width: parent.width
            text: root.plugin?.name ?? (config?.plugin ?? "A plugin")
            elide: Text.ElideRight
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: root.plain ? Qt.rgba(1, 1, 1, 0.7) : Theme.textMuted
        }

        Text {
            width: parent.width
            readonly property int fits: Math.max(1, Math.floor((root.height - 50) / 16))
            text: root.plugin === null ? "Not found: its folder isn't in ~/.config/auch/plugins"
                : root.plugin.error ? root.plugin.error
                : !root.usable ? "Switched off (Settings → Apps → Plugins)"
                : own.status === Loader.Error ? "Its QML didn't load: run the shell from a terminal to see why"
                : root.output.split("\n").slice(-fits).join("\n")
            font.family: root.usable && own.status !== Loader.Error ? Theme.monoFont : Theme.font
            font.pixelSize: 12
            lineHeight: 1.1
            wrapMode: root.usable ? Text.NoWrap : Text.Wrap
            elide: Text.ElideRight
            color: root.failed || !root.usable ? Theme.error : root.plain ? "white" : Theme.text
        }
    }
}
