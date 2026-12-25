import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets
import QtQuick.Effects

// Recognise music page (Tools card): Listen, source and duration, the match
// as a card, and the history. State from music-recognize.sh --json (a run from
// the keybind shows too); listen/stop/forget print one JSON line. Play or add
// to a playlist via music-menu.sh (searches "artist title", takes the first).
// Only a fingerprint goes to Shazam, never the audio.
Column {
    id: root

    // music-recognize.sh --json: songrec, pactl, source, secs, devices,
    // run, history, error, log
    property var info: ({})
    // seconds since the epoch, ticked while the page shows
    property real nowSec: Date.now() / 1000
    // Listen was pressed and the run has not written its state yet
    property bool starting: false
    // the match the card shows: an index into the history
    property int sel: 0
    property string topTime: ""
    property bool expanded: false
    property bool confirmClear: false
    property bool choosing: false
    property var playlists: []
    property string flash: ""
    property bool working: false
    property string copied: ""
    property var queue: []
    // what the search is for: { song, list } ("" list: play it)
    property var want: null

    readonly property bool live: visible && Bus.showing("hub")
    readonly property var run: info.run ?? null
    readonly property var history: info.history ?? []
    readonly property var devices: info.devices ?? ({})
    readonly property bool haveSongrec: info.songrec !== false
    readonly property bool havePactl: info.pactl !== false
    readonly property string source: info.source === "mic" ? "mic" : "desktop"
    readonly property int secs: info.secs ?? 25
    readonly property bool deviceOk: (devices[source] ?? ({ ok: true })).ok === true
    readonly property bool listening: starting || run?.state === "listening"
    // a result stays on the page for two minutes, then it is old news
    readonly property string phase: listening ? "listening"
        : run && run.state !== "listening" && nowSec - (run.at ?? 0) < 120 ? run.state : "idle"
    readonly property int remaining: {
        const r = run;
        if (!listening)
            return 0;
        if (!r || r.state !== "listening")
            return secs;
        return Math.max(0, Math.ceil(r.started + r.secs - nowSec));
    }
    readonly property var song: history[Math.min(sel, history.length - 1)] ?? null
    readonly property int cap: 3
    readonly property bool ready: haveSongrec && havePactl

    signal back

    spacing: 12

    // "just now", "5 min ago", "3 h ago", "2 days ago"
    function ago(time) {
        const t = Date.parse(time);
        if (isNaN(t))
            return "";
        const m = Math.floor((nowSec * 1000 - t) / 60000);
        if (m < 1)
            return "just now";
        if (m < 60)
            return m + " min ago";
        if (m < 1440)
            return Math.floor(m / 60) + " h ago";
        return Math.floor(m / 1440) + (m < 2880 ? " day ago" : " days ago");
    }

    function label(s) {
        return s ? [s.artist, s.title].filter(x => x).join(" - ") : "";
    }

    function say(text) {
        flash = text;
        flashTimer.restart();
    }

    function refresh() {
        if (!stateJob.running)
            stateJob.running = true;
    }

    // Queue one call of music-recognize.sh; they run one after the other.
    function act(args) {
        queue = queue.concat([args]);
        if (!actJob.running)
            next();
    }

    function next() {
        if (queue.length === 0)
            return;
        const a = queue[0];
        queue = queue.slice(1);
        actJob.command = [Paths.script("audio/music-recognize.sh")].concat(a);
        actJob.running = true;
    }

    function listen() {
        if (listening || !ready || !deviceOk)
            return;
        starting = true;
        startTimer.restart();
        act(["listen"]);
    }

    function stop() {
        starting = false;
        act(["stop"]);
    }

    // The playlists are read when the chooser opens.
    function choose() {
        choosing = !choosing;
        if (choosing && !listJob.running)
            listJob.running = true;
    }

    // Find the song on YouTube; the first result plays or goes in a playlist.
    function find(s, list) {
        if (!s || searchJob.running || musicJob.running)
            return;
        want = { song: s, list: list };
        choosing = false;
        say("Searching…");
        searchJob.command = [Paths.script("audio/music-menu.sh"), "search", label(s)];
        searchJob.running = true;
    }

    function copy(text) {
        if (!text)
            return;
        Quickshell.clipboardText = text;
        copied = text;
        copiedTimer.restart();
    }

    onHistoryChanged: {
        const top = history.length ? history[0].time ?? "" : "";
        if (top !== topTime) {
            topTime = top;
            sel = 0;
        }
        if (sel >= history.length)
            sel = 0;
        if (history.length <= cap)
            expanded = false;
    }

    onLiveChanged: if (!live) {
        confirmClear = false;
        choosing = false;
        starting = false;
    }

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: stateJob
        command: [Paths.script("audio/music-recognize.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                    if (root.info.run?.state === "listening")
                        root.starting = false;
                } catch (e) {}
            }
        }
    }

    // fast while it listens, so the answer shows as it comes
    Timer {
        interval: root.listening ? 1500 : 5000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer {
        interval: 500
        running: root.live
        repeat: true
        onTriggered: root.nowSec = Date.now() / 1000
    }

    // a Listen that never became a run (the script said no) lets go
    Timer {
        id: startTimer
        interval: 6000
        onTriggered: root.starting = false
    }

    Timer {
        id: settle
        interval: 700
        onTriggered: root.refresh()
    }

    Timer {
        id: flashTimer
        interval: 5000
        onTriggered: root.flash = ""
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copied = ""
    }

    // ── The buttons' scripts ──────────────────────────────────────────────
    Process {
        id: actJob
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (!r.ok) {
                        root.starting = false;
                        if (r.msg)
                            root.say(r.msg);
                    }
                } catch (e) {}
                settle.restart();
                root.next();
            }
        }
    }

    Process {
        id: listJob
        command: [Paths.script("audio/music-menu.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.playlists = (JSON.parse(text).playlists ?? []).map(p => p.name);
                } catch (e) {}
            }
        }
    }

    Process {
        id: searchJob
        onRunningChanged: root.working = running || musicJob.running
        stdout: StdioCollector {
            onStreamFinished: {
                let id = "";
                try {
                    id = JSON.parse(text)[0].id ?? "";
                } catch (e) {}
                const w = root.want;
                if (!w || !/^[A-Za-z0-9_-]{11}$/.test(id)) {
                    root.say("Nothing found on YouTube");
                    return;
                }
                const url = "https://www.youtube.com/watch?v=" + id;
                const name = root.label(w.song);
                musicJob.command = w.list === ""
                    ? [Paths.script("audio/music-menu.sh"), "play", url, name]
                    : [Paths.script("audio/music-menu.sh"), "pl-add", w.list, name, url];
                musicJob.running = true;
            }
        }
    }

    Process {
        id: musicJob
        onRunningChanged: root.working = running || searchJob.running
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.say(JSON.parse(text).msg || "Done");
                } catch (e) {
                    root.say("No answer from the music player");
                }
            }
        }
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Recognise music"
            onClicked: root.back()
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: !root.ready ? Theme.error : root.listening ? Theme.primary : root.phase === "found" ? Theme.success
                    : root.phase === "failed" ? Theme.error : Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: !root.haveSongrec ? "songrec missing" : !root.havePactl ? "pactl missing" : root.listening ? "Listening"
                    : root.phase === "found" ? "Heard" : root.phase === "failed" ? "Failed" : "Ready"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: !root.ready ? Theme.error : root.listening ? Theme.primary : Theme.textMuted
            }
        }
    }

    // ── Listen ────────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: Math.max(116, listenCol.implicitHeight + 32)
        radius: 22
        color: Theme.tileFill

        // The button: a disc that rings out while it listens.
        Item {
            id: button

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 88
            height: 88

            Repeater {
                model: 2

                Rectangle {
                    id: ring

                    required property int index

                    anchors.centerIn: parent
                    width: 58
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.primary
                    opacity: 0

                    SequentialAnimation {
                        running: root.listening && root.live
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) {
                            ring.opacity = 0;
                            ring.width = 58;
                        }

                        PauseAnimation {
                            duration: ring.index * 900
                        }

                        ParallelAnimation {
                            NumberAnimation {
                                target: ring
                                property: "width"
                                from: 58
                                to: 86
                                duration: 1800
                                easing.type: Easing.OutQuad
                            }

                            NumberAnimation {
                                target: ring
                                property: "opacity"
                                from: 0.7
                                to: 0
                                duration: 1800
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: 58
                height: 58
                radius: 29
                color: !root.ready || !root.deviceOk ? Theme.tileFillHigh : root.listening ? Theme.primary
                    : discMouse.containsMouse ? Theme.withAlpha(Theme.primary, 0.85) : Theme.primaryContainer

                Behavior on color {
                    ColorAnimation { duration: Theme.fast }
                }

                Icon {
                    anchors.centerIn: parent
                    visible: !root.listening
                    text: "\u{F036C}"
                    font.pixelSize: 26
                    color: !root.ready || !root.deviceOk ? Theme.textMuted : Theme.primaryContainerContent
                }

                Label {
                    anchors.centerIn: parent
                    visible: root.listening
                    text: root.remaining
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    color: Theme.primaryContent
                }

                MouseArea {
                    id: discMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.listening ? root.stop() : root.listen()
                }
            }
        }

        Column {
            id: listenCol

            anchors.left: button.right
            anchors.leftMargin: 6
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Label {
                width: parent.width
                text: !root.haveSongrec ? "songrec isn't installed"
                    : !root.havePactl ? "pactl is missing"
                    : !root.deviceOk ? "No " + (root.source === "mic" ? "microphone" : "audio output") + " found"
                    : root.listening ? "Listening…"
                    : root.phase === "found" ? "Found it"
                    : root.phase === "nomatch" ? (root.run.msg === "Stopped" ? "Stopped" : "No match")
                    : root.phase === "failed" ? "That didn't work"
                    : "What's playing?"
                elide: Text.ElideRight
                font.pixelSize: 17
                font.weight: Font.Bold
                color: !root.ready || root.phase === "failed" ? Theme.error : Theme.text
            }

            Label {
                width: parent.width
                text: !root.haveSongrec ? "It listens to the sound and asks Shazam what it is."
                    : !root.havePactl ? "It comes with pipewire-pulse."
                    : !root.deviceOk ? "Pick the other source, or plug one in."
                    : root.listening ? root.remaining + " s left. Only a fingerprint of the sound goes to Shazam."
                    : root.phase === "found" ? (root.song ? root.label(root.song) : "")
                    : root.phase === "nomatch" ? (root.run.msg === "Stopped" ? "Listening was ended." : "Nothing it heard was in Shazam. Play it louder, or change the source.")
                    : root.phase === "failed" ? (root.run.msg || root.info.error || "songrec stopped early.")
                    : (root.source === "mic" ? "From the microphone" : "From what this laptop plays") + ", up to " + root.secs + " s."
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Label {
                width: parent.width
                visible: root.phase === "failed" && (root.info.log ?? "") !== ""
                text: root.copied === root.info.log ? "Log path copied" : "Log: " + root.info.log
                elide: Text.ElideMiddle
                font.pixelSize: 10
                font.weight: Font.Normal
                color: logMouse.containsMouse ? Theme.text : Theme.textMuted

                MouseArea {
                    id: logMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.copy(root.info.log)
                }
            }

            Row {
                spacing: 8

                BarButton {
                    visible: root.haveSongrec
                    implicitHeight: 30
                    active: !root.listening
                    icon: root.listening ? "\u{F04DB}" : "\u{F036C}"
                    text: root.listening ? "Stop" : "Listen"
                    dim: !root.listening && (!root.ready || !root.deviceOk)
                    onClicked: root.listening ? root.stop() : root.listen()
                }

                BarButton {
                    visible: !root.haveSongrec
                    implicitHeight: 30
                    active: true
                    icon: "\u{F01DA}"
                    text: "Install songrec"
                    tooltip: "In a terminal: sudo pacman -S songrec"
                    onClicked: root.act(["install"])
                }
            }
        }
    }

    // ── Source and time ───────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 32

        Row {
            spacing: 6

            Repeater {
                model: [["desktop", "\u{F04C3}", "This laptop"], ["mic", "\u{F036C}", "Microphone"]]

                Choice {
                    required property var modelData
                    icon: modelData[1]
                    text: modelData[2]
                    selected: root.source === modelData[0]
                    onClicked: Prefs.musicSource = modelData[0]
                }
            }
        }

        Row {
            anchors.right: parent.right
            spacing: 6

            Repeater {
                model: [10, 15, 25, 40, 60]

                Choice {
                    required property int modelData
                    text: modelData + "s"
                    selected: root.secs === modelData
                    onClicked: Prefs.musicSeconds = modelData
                }
            }
        }
    }

    // ── The match ─────────────────────────────────────────────────────────
    Rectangle {
        visible: root.song !== null
        width: parent.width
        height: matchCol.implicitHeight + 28
        radius: 22
        color: Theme.tileFill

        RecognizeCover {
            id: art

            x: 14
            y: 14
            width: 72
            height: 72
            radius: 14
            file: root.song?.file ?? ""
            link: root.song?.cover ?? ""
        }

        Column {
            id: matchCol

            x: 14
            y: 14
            width: parent.width - 28
            spacing: 10

            Item {
                width: parent.width
                height: 72

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 86
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Label {
                        width: parent.width
                        text: root.song?.title ?? ""
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: root.song?.artist ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.primary
                    }

                    Label {
                        width: parent.width
                        text: [root.song?.album ?? "", root.ago(root.song?.time ?? "")].filter(s => s).join(" · ")
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 8

                BarButton {
                    implicitHeight: 30
                    dim: root.working
                    icon: "\u{F040A}"
                    text: "Play in Music"
                    onClicked: root.find(root.song, "")
                }

                BarButton {
                    implicitHeight: 30
                    dim: root.working
                    active: root.choosing
                    icon: "\u{F0412}"
                    text: "Add to playlist"
                    onClicked: root.choose()
                }

                BarButton {
                    implicitHeight: 30
                    visible: (root.song?.url ?? "").startsWith("https://")
                    icon: "\u{F03CC}"
                    text: "Shazam"
                    onClicked: Qt.openUrlExternally(root.song.url)
                }

                BarButton {
                    implicitHeight: 30
                    icon: "\u{F018F}"
                    text: root.copied !== "" && root.copied === root.label(root.song) ? "Copied" : "Copy"
                    onClicked: root.copy(root.label(root.song))
                }
            }

            Flow {
                visible: root.choosing
                width: parent.width
                spacing: 6

                Label {
                    visible: root.playlists.length === 0
                    text: listJob.running ? "Reading your playlists…" : "No playlists yet: make one in Music."
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                Repeater {
                    model: root.playlists

                    Choice {
                        required property string modelData
                        icon: "\u{F0CB8}"
                        text: modelData
                        onClicked: root.find(root.song, modelData)
                    }
                }
            }

            Label {
                width: parent.width
                visible: root.flash !== ""
                text: root.flash
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Medium
                color: Theme.primary
            }
        }
    }

    // ── History ───────────────────────────────────────────────────────────
    Item {
        visible: root.history.length > 0
        width: parent.width
        height: 22

        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: "History · " + root.history.length
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 1
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }

        BarButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 24
            icon: "\u{F01B4}"
            text: root.confirmClear ? "Clear all? Click again" : "Clear history"
            iconColor: root.confirmClear ? Theme.error : Theme.textMuted
            textColor: root.confirmClear ? Theme.error : Theme.textMuted
            onClicked: {
                if (root.confirmClear) {
                    root.confirmClear = false;
                    root.expanded = false;
                    root.act(["forget", "all"]);
                } else {
                    root.confirmClear = true;
                }
            }
        }
    }

    // a few rows; "+N more" turns them into a scrolling list of a fixed height
    Column {
        visible: root.history.length > 0 && !root.expanded
        width: parent.width
        spacing: 4

        Repeater {
            model: root.history.slice(0, root.cap)

            RecognizeRow {
                required property var modelData
                required property int index

                song: modelData
                ago: root.ago(modelData.time ?? "")
                selected: root.sel === index
                onClicked: root.sel = index
                onRemove: root.act(["forget", String(index)])
            }
        }

        BarButton {
            visible: root.history.length > root.cap
            implicitHeight: 28
            icon: "\u{F0140}"
            text: "+" + (root.history.length - root.cap) + " more"
            onClicked: root.expanded = true
        }
    }

    Item {
        visible: root.history.length > 0 && root.expanded
        width: parent.width
        height: 4 * 44 + 3 * 4

        ListView {
            id: list

            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: bar.left
            anchors.rightMargin: 6
            clip: true
            spacing: 4
            model: root.expanded ? root.history : []
            boundsBehavior: Flickable.StopAtBounds

            delegate: RecognizeRow {
                required property var modelData
                required property int index

                width: ListView.view.width
                song: modelData
                ago: root.ago(modelData.time ?? "")
                selected: root.sel === index
                onClicked: root.sel = index
                onRemove: root.act(["forget", String(index)])
            }

            SmoothWheel {
                flickable: list
            }
        }

        RecognizeScrollbar {
            id: bar

            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            flickable: list
        }
    }

    BarButton {
        visible: root.history.length > root.cap && root.expanded
        implicitHeight: 28
        icon: "\u{F0143}"
        text: "Show less"
        onClicked: root.expanded = false
    }

    Rectangle {
        visible: root.history.length === 0
        width: parent.width
        height: 56
        radius: 16
        color: Theme.tileFill

        Label {
            anchors.centerIn: parent
            text: "Nothing recognised yet"
            font.pixelSize: 12
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // Rounded cover: the cached file, else Shazam's link, else a music note.
    component RecognizeCover: Item {
        id: root

        property string file: ""
        property string link: ""
        property real radius: 10

        readonly property string source: file !== "" ? "file://" + file : link.startsWith("https://") ? link : ""

        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: Theme.primaryContainer

            Icon {
                anchors.centerIn: parent
                text: "\u{F0388}"
                font.pixelSize: Math.max(12, root.height * 0.36)
                color: Theme.primaryContainerContent
            }
        }

        Image {
            id: art

            anchors.fill: parent
            source: root.source
            sourceSize: Qt.size(Math.max(1, Math.round(root.width * 2)), Math.max(1, Math.round(root.height * 2)))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }

        Rectangle {
            id: mask

            anchors.fill: parent
            radius: root.radius
            visible: false
            layer.enabled: true
        }

        MultiEffect {
            anchors.fill: parent
            source: art
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            opacity: art.status === Image.Ready ? 1 : 0
        }
    }

    // A history row: cover, title, artist and when. A click shows it above;
    // the cross on hover removes it.
    component RecognizeRow: Rectangle {
        id: root

        property var song: ({})
        property string ago: ""
        property bool selected: false

        signal clicked
        signal remove

        width: parent ? parent.width : 0
        height: 44
        radius: 14
        color: selected ? Theme.withAlpha(Theme.primary, 0.16) : hover.hovered ? Theme.tileFillHigh : Theme.tileFill

        HoverHandler {
            id: hover
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }

        RecognizeCover {
            id: cover

            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            radius: 8
            file: root.song.file ?? ""
            link: root.song.cover ?? ""
        }

        Column {
            anchors.left: cover.right
            anchors.leftMargin: 10
            anchors.right: cross.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Label {
                width: parent.width
                text: root.song.title ?? ""
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: root.selected ? Font.Bold : Font.Medium
                color: root.selected ? Theme.primary : Theme.text
            }

            Label {
                width: parent.width
                text: [root.song.artist ?? "", root.ago].filter(s => s).join(" · ")
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            id: cross

            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 26
            height: 26
            radius: 13
            opacity: hover.hovered ? 1 : 0
            color: crossMouse.containsMouse ? Theme.withAlpha(Theme.error, 0.18) : "transparent"

            Icon {
                anchors.centerIn: parent
                text: "\u{F0156}"
                font.pixelSize: 13
                color: crossMouse.containsMouse ? Theme.error : Theme.textMuted
            }

            MouseArea {
                id: crossMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.remove()
            }
        }
    }

    // The opened history's scrollbar: drag the thumb or click the track;
    // always drawn while the list overflows.
    component RecognizeScrollbar: Item {
        id: root

        required property Flickable flickable

        readonly property real range: Math.max(1, flickable.contentHeight - flickable.height)
        readonly property bool needed: flickable.contentHeight > flickable.height + 1
        readonly property bool grabbed: mouse.pressed

        width: 10
        visible: needed

        function jump(y) {
            const share = Math.max(0, Math.min(1, (y - thumb.height / 2) / Math.max(1, root.height - thumb.height)));
            flickable.contentY = flickable.originY + share * range;
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 4
            height: parent.height
            radius: 2
            color: Theme.withAlpha(Theme.text, 0.10)
        }

        Rectangle {
            id: thumb

            anchors.horizontalCenter: parent.horizontalCenter
            width: root.grabbed || mouse.containsMouse ? 8 : 6
            height: Math.max(28, root.height * root.flickable.height / Math.max(1, root.flickable.contentHeight))
            y: (root.height - height) * Math.max(0, Math.min(1, (root.flickable.contentY - root.flickable.originY) / root.range))
            radius: width / 2
            color: root.grabbed ? Theme.primary : Theme.withAlpha(Theme.primary, 0.75)

            Behavior on width {
                NumberAnimation { duration: Theme.fast }
            }
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: m => root.jump(m.y)
            onPositionChanged: m => {
                if (pressed)
                    root.jump(m.y);
            }
        }
    }
}
