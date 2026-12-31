import QtQuick
import qs.services
// the two looks' folders: their faces load by path below, and the shell only
// builds a folder's types (their kits too) once something imports it
import qs.desktop.sticker
import qs.desktop.analogue
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// One widget's face by type, for the desktop and the editor.
// `config`: its saved entry (WidgetStore).
Loader {
    id: root

    property var config
    // monitor on the desktop; "" in the editor (self-starting faces stay idle)
    property string liveOn: ""
    // desktop covered by windows (DesktopCover): ticking faces pause
    readonly property bool covered: liveOn !== "" && DesktopCover.isCovered(liveOn)

    // The Sticker look (desktop/sticker/, after impasto's sticker widgets,
    // andreumassanet/impasto, GPL-3.0): each kind as a die-cut sticker, a
    // lean of its own (by the widget's id), pastel fills with deep ink, and a
    // label tag beside it when the widget is wide.
    readonly property var stickerFiles: ({
        clock: "sticker/SClock.qml",
        weather: "sticker/SWeather.qml",
        calendar: "sticker/SCalendar.qml",
        stat: "sticker/SStat.qml",
        music: "sticker/SMusic.qml",
        timer: "sticker/STimer.qml"
    })
    // The Analogue look (desktop/analogue/, after impasto's analogue widgets,
    // andreumassanet/impasto, GPL-3.0): instruments on the widgets' glass. The
    // weather as a thermometer, a usage gauge as a dial with a needle (the
    // battery as a cell), the timer as an hourglass.
    readonly property var analogueFiles: ({
        weather: "analogue/AWeather.qml",
        stat: "analogue/AStat.qml",
        timer: "analogue/ATimer.qml"
    })
    // a look for its kinds; the others keep the plain face
    readonly property bool sticker: config?.style === "sticker" && stickerFiles.hasOwnProperty(config?.type ?? "")
    readonly property bool analogue: config?.style === "analogue" && analogueFiles.hasOwnProperty(config?.type ?? "")
    sourceComponent: config?.type === "habits" ? habitsFace : null
    // resolved here, not beside the user (lock/LockSurface.qml)
    source: file === "" ? "" : Qt.resolvedUrl(file)
    readonly property string file: sticker ? stickerFiles[config.type] : analogue ? analogueFiles[config.type] : ({
        clock: "ClockFace.qml",
        music: "MusicFace.qml",
        weather: "WeatherFace.qml",
        visualizer: "VisualizerFace.qml",
        stat: "StatFace.qml",
        image: "ImageFace.qml",
        user: "UserFace.qml",
        calendar: "CalendarFace.qml",
        note: "NoteFace.qml",
        quote: "QuoteFace.qml",
        shortcut: "ShortcutFace.qml",
        glance: "GlanceFace.qml",
        resources: "ResourcesFace.qml",
        controls: "ControlsFace.qml",
        terminal: "TerminalFace.qml",
        todo: "TodoFace.qml",
        timer: "TimerFace.qml",
        worldclock: "WorldClockFace.qml",
        folder: "FolderFace.qml",
        bubbles: "BubblesFace.qml",
        lyrics: "LyricsFace.qml",
        poster: "PosterFace.qml",
        moon: "MoonFace.qml",
        air: "AirFace.qml",
        stopwatch: "StopwatchFace.qml",
        command: "CommandFace.qml",
        github: "GithubFace.qml",
        buds: "BudsFace.qml",
        countdown: "CountdownFace.qml",
        water: "WaterFace.qml",
        wordclock: "WordClockFace.qml",
        plugin: "PluginFace.qml"
    })[config?.type] ?? ""
    opacity: config?.opacity ?? 1

    onLoaded: {
        item.config = Qt.binding(() => root.config);
        if ("liveOn" in item)
            item.liveOn = Qt.binding(() => root.liveOn);
        if ("covered" in item)
            item.covered = Qt.binding(() => root.covered);
    }

    Component {
        id: habitsFace
        HabitsFace {}
    }

    // Habits grid (our own code): a row per habit (text, comma-separated), two
    // weeks of squares; click to tick; streak at the end. habits.json.
    component HabitsFace: Item {
        id: root

        property var config
        property bool covered: false
        readonly property var habits: ((config?.text ?? "").trim() || "Water, Walk, Read").split(",").map(h => h.trim()).filter(h => h).slice(0, 6)
        property var done: ({})
        readonly property int days: Math.max(7, Math.min(21, Math.floor((width - 150) / 18)))
        readonly property var dates: {
            clock.date;
            const out = [];
            for (let i = days - 1; i >= 0; i--) {
                const d = new Date();
                d.setDate(d.getDate() - i);
                out.push(Qt.formatDate(d, "yyyy-MM-dd"));
            }
            return out;
        }

        function ticked(h, day) {
            return (done[h] ?? []).includes(day);
        }
        function toggle(h, day) {
            const next = Object.assign({}, done);
            const list = (next[h] ?? []).slice();
            const i = list.indexOf(day);
            if (i >= 0)
                list.splice(i, 1);
            else
                list.push(day);
            // two months is plenty
            next[h] = list.sort().slice(-62);
            done = next;
            file.setText(JSON.stringify(done));
        }
        function streak(h) {
            let n = 0;
            const today = dates[dates.length - 1];
            const d = new Date();
            // today not done yet doesn't break it
            if (!ticked(h, today))
                d.setDate(d.getDate() - 1);
            while (ticked(h, Qt.formatDate(d, "yyyy-MM-dd"))) {
                n++;
                d.setDate(d.getDate() - 1);
            }
            return n;
        }

        SystemClock {
            id: clock
            enabled: !root.covered
            precision: SystemClock.Hours
        }

        FileView {
            id: file
            path: Paths.home + "/.local/state/auch/habits.json"
            printErrors: false
            onLoaded: {
                try {
                    root.done = JSON.parse(text());
                } catch (e) {
                    root.done = {};
                }
            }
        }

        WidgetCard {}

        Column {
            anchors.centerIn: parent
            spacing: 8

            Repeater {
                model: root.habits

                Row {
                    id: habitRow

                    required property string modelData
                    spacing: 4

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 80
                        text: habitRow.modelData
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }

                    Repeater {
                        model: root.dates

                        Rectangle {
                            required property string modelData
                            required property int index
                            readonly property bool on: root.ticked(habitRow.modelData, modelData)
                            readonly property bool today: index === root.dates.length - 1
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 4
                            color: on ? Theme.primary : Theme.withAlpha(Theme.text, 0.08)
                            border.width: today ? 1.5 : 0
                            border.color: Theme.primary

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggle(habitRow.modelData, parent.modelData)
                            }
                        }
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 6
                        text: {
                            root.done;
                            const n = root.streak(habitRow.modelData);
                            return n > 0 ? n + " day" + (n === 1 ? "" : "s") : "";
                        }
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }
                }
            }
        }
    }
}
