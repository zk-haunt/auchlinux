import QtQuick
import Quickshell
import qs.common
import qs.widgets

// Countdowns (our own code): text like "Trip 2026-12-20, Mum 03-14"; no
// year = yearly (birthday cake). Days left, nearest first; "today" in accent.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property var items: {
        clock.date;
        const today = new Date();
        today.setHours(0, 0, 0, 0);
        const out = [];
        for (const part of (config?.text ?? "").split(",")) {
            const m = /^\s*(.*?)\s+((\d{4})-)?(\d{1,2})-(\d{1,2})\s*$/.exec(part);
            if (!m)
                continue;
            const yearly = m[3] === undefined;
            let d = new Date(yearly ? today.getFullYear() : Number(m[3]), Number(m[4]) - 1, Number(m[5]));
            if (yearly && d < today)
                d = new Date(today.getFullYear() + 1, Number(m[4]) - 1, Number(m[5]));
            const left = Math.round((d - today) / 86400000);
            if (left < 0)
                continue;
            out.push({ name: m[1] || "?", left: left, yearly: yearly, when: Qt.formatDate(d, "d MMM") });
        }
        return out.sort((a, b) => a.left - b.left);
    }

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: SystemClock.Hours
    }

    WidgetCard {}

    Label {
        anchors.centerIn: parent
        visible: root.items.length === 0
        width: parent.width - 32
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: "Dates to count down to: Super+Shift+D, then Dates (Trip 2026-12-20, Mum 03-14)"
        font.pixelSize: 12
        color: Theme.textMuted
    }

    Column {
        x: 16
        y: 14
        width: parent.width - 32
        spacing: 10

        Repeater {
            model: root.items.slice(0, Math.max(1, Math.floor((root.height - 20) / 40)))

            Item {
                id: row

                required property var modelData
                width: parent.width
                height: 30

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label {
                        text: (row.modelData.yearly ? "🎂 " : "") + row.modelData.name
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Label {
                        text: row.modelData.when
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }
                }
                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.left === 0 ? "today" : row.modelData.left === 1 ? "tomorrow" : row.modelData.left + " days"
                    font.pixelSize: row.modelData.left === 0 ? 18 : 16
                    font.weight: Font.Bold
                    color: row.modelData.left <= 1 ? Theme.primary : Theme.text
                }
            }
        }
    }
}
