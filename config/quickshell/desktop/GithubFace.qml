import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// GitHub contributions grid (after serpantinum, our own code) for the user in
// the text, via github-contrib.py (public page, no key). Every 6 h, cached in
// ~/.cache/auch/; nothing in offline mode.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property string user: (config?.text ?? "").trim()
    readonly property bool userOk: /^[A-Za-z0-9-]{1,39}$/.test(user)
    property var days: []        // [[date, level 0-4, count]]
    readonly property int weeks: Math.max(4, Math.floor((width - 24) / 13))
    readonly property var shown: days.slice(-weeks * 7 + (7 - (new Date().getDay() + 1)) % 7)
    readonly property int total: days.slice(-365).reduce((s, d) => s + d[2], 0)

    function ask() {
        // (the name tested here: userOk may not have caught up with it yet)
        if (!/^[A-Za-z0-9-]{1,39}$/.test(user) || fetch.running)
            return;
        fetch.command = [Paths.script("apps/github-contrib.py"), user];
        fetch.running = true;
    }

    onUserChanged: {
        days = [];
        ask();
    }
    Component.onCompleted: ask()

    Timer {
        interval: 6 * 3600 * 1000
        running: !root.covered
        repeat: true
        onTriggered: root.ask()
    }

    Process {
        id: fetch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim());
                    if (Array.isArray(d))
                        root.days = d;
                } catch (e) {}
            }
        }
    }

    WidgetCard {}

    Label {
        x: 14
        y: 10
        text: !root.userOk ? "A GitHub user: Super+Shift+D, then User" : root.days.length ? root.user + "  ·  " + root.total + " contributions in a year" : root.user + "  ·  …"
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: Theme.text
    }

    // weeks as columns, Sunday at the top
    Grid {
        x: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        rows: 7
        flow: Grid.TopToBottom
        spacing: 3

        Repeater {
            model: root.shown

            Rectangle {
                required property var modelData
                width: 10
                height: 10
                radius: 2
                color: modelData[1] === 0 ? Theme.withAlpha(Theme.text, 0.08) : Theme.withAlpha(Theme.primary, 0.25 + 0.75 * modelData[1] / 4)
            }
        }
    }
}
