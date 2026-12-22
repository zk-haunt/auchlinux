import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Runs a status script every `interval` seconds and keeps its JSON
// ({"text", "class", "tooltip"}, Waybar's format). Draws nothing.
// `auch-shell.sh refresh <name>` re-runs it; it pauses while `active` is false.
Scope {
    id: root

    required property string name
    property list<string> command
    property int interval: 60
    property bool active: true

    // from the script's last line
    property string text: ""
    property var classes: []
    property string rawTooltip: ""
    // the whole object, for a script's own fields
    property var json: ({})

    readonly property bool hasOutput: text !== ""
    readonly property string icon: Markup.iconOf(text)
    readonly property string value: Markup.valueOf(text)
    // the first number in the text: what a badge shows
    readonly property string count: (value.match(/\d+/) ?? [""])[0]
    readonly property string tooltip: Markup.pango(rawTooltip)

    function hasClass(c) {
        return classes.indexOf(c) >= 0;
    }

    function parse(line) {
        line = line.trim();
        if (line === "")
            return;
        let d;
        try {
            d = JSON.parse(line);
        } catch (e) {
            d = { text: line };
        }
        text = d.text ?? "";
        classes = Array.isArray(d.class) ? d.class : (d.class ? [d.class] : []);
        rawTooltip = d.tooltip ?? "";
        json = d;
    }

    function refresh() {
        if (active)
            proc.running = true;
    }

    onActiveChanged: if (active) refresh()

    Process {
        id: proc
        command: Array.from(root.command)
        stdout: SplitParser {
            onRead: data => root.parse(data)
        }
    }

    Timer {
        running: root.active && root.interval > 0
        interval: Math.max(1, root.interval) * 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: proc.running = true
    }

    Connections {
        target: Bus
        function onRefresh(name) {
            if (name === root.name)
                root.refresh();
        }
    }
}
