import QtQuick
import Quickshell
import qs.common
import qs.widgets

// Word clock (after QLOCKTWO and ii-p3drovfx, our own code): "IT IS TWENTY
// FIVE PAST TEN" to five minutes. Styles: card, plain.
Item {
    id: root

    property var config
    property bool covered: false
    readonly property bool plain: (config?.style ?? "card") === "plain"
    readonly property var grid: [
        "ITLISASTIME", "ACQUARTERDC", "TWENTYFIVEX", "HALFSTENFTO", "PASTERUNINE",
        "ONESIXTHREE", "FOURFIVETWO", "EIGHTELEVEN", "SEVENTWELVE", "TENSEOCLOCK"
    ]
    // each word: [row, from, to]
    readonly property var words: ({
        it: [0, 0, 1], is: [0, 3, 4], a: [1, 0, 0], quarter: [1, 2, 8], twenty: [2, 0, 5], fiveM: [2, 6, 9],
        half: [3, 0, 3], tenM: [3, 5, 7], to: [3, 9, 10], past: [4, 0, 3], oclock: [9, 5, 10],
        h1: [5, 0, 2], h2: [6, 8, 10], h3: [5, 6, 10], h4: [6, 0, 3], h5: [6, 4, 7], h6: [5, 3, 5],
        h7: [8, 0, 4], h8: [7, 0, 4], h9: [4, 7, 10], h10: [9, 0, 2], h11: [7, 5, 10], h12: [8, 5, 10]
    })
    readonly property var lit: {
        const d = clock.date;
        const m5 = Math.round(d.getMinutes() / 5) * 5;
        let h = d.getHours() % 12 || 12;
        const on = ["it", "is"];
        const add = w => on.push(w);
        if (m5 === 0 || m5 === 60) {
            add("oclock");
        } else {
            const mm = m5 > 30 ? 60 - m5 : m5;
            if (mm === 5) add("fiveM");
            else if (mm === 10) add("tenM");
            else if (mm === 15) { add("a"); add("quarter"); }
            else if (mm === 20) add("twenty");
            else if (mm === 25) { add("twenty"); add("fiveM"); }
            else if (mm === 30) add("half");
            add(m5 > 30 ? "to" : "past");
        }
        if (m5 > 30)
            h = h % 12 + 1;
        add("h" + h);
        const cells = {};
        for (const w of on) {
            const [r, a, b] = root.words[w];
            for (let c = a; c <= b; c++)
                cells[r * 11 + c] = true;
        }
        return cells;
    }

    SystemClock {
        id: clock
        enabled: !root.covered
        precision: SystemClock.Minutes
    }

    WidgetCard {
        visible: !root.plain
    }

    Grid {
        anchors.centerIn: parent
        columns: 11
        readonly property real cell: Math.min((root.width - 28) / 11, (root.height - 28) / 10)

        Repeater {
            model: 110

            Text {
                required property int index
                readonly property bool on: root.lit[index] === true
                width: parent.cell
                height: parent.cell
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.grid[Math.floor(index / 11)].charAt(index % 11)
                font.family: Theme.font
                font.pixelSize: parent.cell * 0.62
                font.weight: on ? Font.Bold : Font.Normal
                color: on ? (root.plain ? "white" : Theme.primary) : Theme.withAlpha(root.plain ? "#ffffff" : Theme.text, 0.14)
                Behavior on color {
                    ColorAnimation { duration: 400 }
                }
            }
        }
    }
}
