import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// The Tools card's Music page: now playing, then tabs (playlists, recent, up
// next, lyrics, search). Polls music-menu.sh --json every 2 s while shown;
// buttons call its actions. Held to half the screen; the tab scrolls.
Column {
    id: root

    // music-menu.sh --json
    property var info: ({})
    // position, ticked on between readings
    property real pos: 0
    property real vol: 70
    property string flash: ""
    property string tab: "lists"
    // replaced only when changed, so scrolling isn't reset
    property var lists: []
    property var recent: []
    property var songs: []
    property var qItems: []
    property var results: null
    property string query: ""
    property bool searching: false
    property string openList: ""
    // a song waiting for a playlist: { title, url } (url "now": the playing one)
    property var pending: null
    // the line being typed: "", "new", "rename" or "queue"
    property string inputMode: ""
    property bool confirmDelete: false
    // the import panel
    property bool importOpen: false
    property string importMessage: ""
    property bool importConflict: false
    property bool importBusy: false
    // lyrics: idle, loading, ok, none or offline
    property var lyr: ({ state: "idle", lines: [] })
    property string lyrKey: ""
    property bool lyrWant: false
    // script calls waiting their turn: { args, done }
    property var jobs: []
    property var jobDone: null

    readonly property bool live: visible && Bus.showing("hub")
    readonly property bool ready: info.ytdlp === true
    readonly property bool playing: info.playing === true
    readonly property bool paused: info.paused === true
    readonly property real screenH: QsWindow.window?.screen?.height > 0 ? QsWindow.window.screen.height : 1080
    readonly property real budget: Math.max(380, Math.floor(screenH / 2) - 100)
    readonly property string watchUrl: info.id ? "https://www.youtube.com/watch?v=" + info.id : ""

    signal back

    spacing: 8

    function clock(secs) {
        const s = Math.max(0, Math.floor(secs || 0));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    function songs_(n) {
        return n + (n === 1 ? " song" : " songs");
    }

    function say(text) {
        root.flash = text;
        flashTimer.restart();
    }

    // queue a script call; `done` gets the reply when ok
    function run(args, done) {
        root.jobs = root.jobs.concat([{ args: args, done: done ?? null }]);
        if (!job.running)
            root.next();
    }

    function next() {
        if (root.jobs.length === 0)
            return;
        const j = root.jobs[0];
        root.jobs = root.jobs.slice(1);
        root.jobDone = j.done;
        job.command = [Paths.script("audio/music-menu.sh")].concat(j.args);
        job.running = true;
    }

    function refresh() {
        if (!state.running)
            state.running = true;
        if (root.tab === "queue" && !queueJob.running) {
            queueJob.command = [Paths.script("audio/music-menu.sh"), "queue"];
            queueJob.running = true;
        }
    }

    // assign only when changed
    function keep(name, value) {
        if (JSON.stringify(root[name]) !== JSON.stringify(value))
            root[name] = value;
    }

    function play(url, title) {
        run(["play", url, title]);
        root.pos = 0;
    }

    function seekTo(secs) {
        if (!(root.info.duration > 0))
            return;
        root.pos = Math.max(0, Math.min(root.info.duration - 1, secs));
        run(["seek", String(Math.round(root.pos))]);
    }

    function setVolume(v) {
        root.vol = Math.max(0, Math.min(100, v));
        volSettle.restart();
    }

    function loadSongs() {
        if (root.openList === "") {
            root.songs = [];
            return;
        }
        songJob.command = [Paths.script("audio/music-menu.sh"), "pl-tracks", root.openList];
        songJob.running = true;
    }

    function addTo(list) {
        if (!root.pending)
            return;
        const p = root.pending;
        root.pending = null;
        const again = () => {
            if (root.openList === list)
                root.loadSongs();
        };
        if (p.url === "now")
            run(["pl-add-now", list], again);
        else
            run(["pl-add", list, p.title, p.url], again);
    }

    function submit(text) {
        const t = text.trim();
        if (t === "")
            return;
        const mode = root.inputMode;
        root.inputMode = "";
        if (mode === "new") {
            run(["pl-new", t], r => root.openList = r.name || t);
        } else if (mode === "rename") {
            run(["pl-rename", root.openList, t], r => root.openList = r.name || t);
        } else if (mode === "queue") {
            run(["save-queue", t]);
        }
    }

    function ask(mode, prefill) {
        root.inputMode = mode;
        root.importOpen = false;
        Qt.callLater(() => {
            const f = root.tab === "queue" ? queueField : listsField;
            f.text = prefill;
            f.focusIn();
        });
    }

    function search() {
        const q = searchField.text.trim();
        if (q === "" || searchJob.running)
            return;
        root.query = q;
        root.searching = true;
        searchJob.command = [Paths.script("audio/music-menu.sh"), "search", q];
        searchJob.running = true;
    }

    function fetchLyrics(force) {
        if (!root.playing || !root.info.title) {
            root.lyr = { state: "idle", lines: [] };
            root.lyrKey = "";
            return;
        }
        const key = root.info.id + "|" + root.info.title;
        if (!force && key === root.lyrKey)
            return;
        if (lyricsJob.running) {
            root.lyrWant = true;
            return;
        }
        root.lyrKey = key;
        root.lyr = { state: "loading", lines: [] };
        lyricsJob.command = [Paths.script("audio/music-menu.sh"), "lyrics", root.info.title, String(Math.round(root.info.duration || 0)), root.info.id || ""];
        lyricsJob.running = true;
    }

    function importList(source, name, mode) {
        if (root.importBusy || source.trim() === "")
            return;
        root.importBusy = true;
        root.importMessage = mode === "merge" ? "Merging…" : "Reading it…";
        importJob.command = [Paths.script("audio/music-menu.sh"), "pl-import", source.trim(), name.trim(), mode];
        importJob.running = true;
    }

    onInfoChanged: if (root.tab === "lyrics")
        fetchLyrics(false)

    onTabChanged: {
        if (tab === "lyrics")
            fetchLyrics(lyr.state === "offline");
        else if (tab === "queue")
            refresh();
        else if (tab === "search")
            Qt.callLater(() => searchField.focusIn());
        if (tab !== "lists")
            inputMode = "";
    }

    onOpenListChanged: {
        confirmDelete = false;
        if (openList === "")
            inputMode = "";
        loadSongs();
    }

    // hidden: start clean next time
    onLiveChanged: if (!live) {
        results = null;
        pending = null;
        inputMode = "";
        openList = "";
        songs = [];
        confirmDelete = false;
        importOpen = false;
        importMessage = "";
        tab = "lists";
        jobs = [];
        lyr = { state: "idle", lines: [] };
        lyrKey = "";
    }

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: state

        command: [Paths.script("audio/music-menu.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.info = j;
                    root.pos = j.pos;
                    root.keep("lists", j.playlists ?? []);
                    root.keep("recent", j.recent ?? []);
                    if (!volSettle.running)
                        root.vol = Math.min(130, j.volume);
                } catch (e) {}
            }
        }
    }

    Process {
        id: queueJob

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.keep("qItems", JSON.parse(text).items ?? []);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 2000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // tick the position between readings (finer for lyrics)
    Timer {
        interval: root.tab === "lyrics" ? 120 : 1000
        running: root.live && root.playing && !root.paused
        repeat: true
        onTriggered: root.pos = Math.min(root.pos + interval / 1000, root.info.duration || root.pos + 1)
    }

    Timer {
        id: flashTimer

        interval: 3500
        onTriggered: root.flash = ""
    }

    // re-read a moment after a click
    Timer {
        id: settle

        interval: 700
        onTriggered: root.refresh()
    }

    Timer {
        id: volSettle

        interval: 150
        onTriggered: root.run(["volume", String(Math.round(root.vol))])
    }

    Process {
        id: job

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.msg)
                        root.say(r.msg);
                    if (r.ok && root.jobDone)
                        root.jobDone(r);
                } catch (e) {}
            }
        }
        onRunningChanged: if (!running) {
            settle.restart();
            Qt.callLater(root.next);
        }
    }

    Process {
        id: songJob

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.keep("songs", JSON.parse(text));
                } catch (e) {}
            }
        }
    }

    Process {
        id: searchJob

        onRunningChanged: root.searching = running
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.results = JSON.parse(text);
                } catch (e) {
                    root.results = [];
                }
            }
        }
    }

    Process {
        id: lyricsJob

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (!r.ok)
                        root.lyr = { state: "offline", lines: [] };
                    else if (!r.found)
                        root.lyr = { state: "none", name: r.name, lines: [] };
                    else
                        root.lyr = { state: "ok", name: r.name, synced: r.synced, lines: r.lines };
                } catch (e) {
                    root.lyr = { state: "offline", lines: [] };
                }
            }
        }
        onRunningChanged: if (!running && root.lyrWant) {
            root.lyrWant = false;
            root.fetchLyrics(false);
        }
    }

    // after an import, open its playlist
    Process {
        id: importJob

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    root.importMessage = r.msg;
                    root.importConflict = r.exists === true;
                    if (r.ok) {
                        root.say(r.msg);
                        root.importOpen = false;
                        root.refresh();
                        if (r.name)
                            root.openList = r.name;
                    }
                } catch (e) {
                    root.importMessage = "Couldn't import it";
                    root.importConflict = false;
                }
            }
        }
        onRunningChanged: if (!running)
            root.importBusy = false
    }

    // ── Header, player, tabs ───────────────────────────────────────────────
    Column {
        id: top

        width: parent.width
        spacing: root.spacing

        Item {
            width: parent.width
            height: 30

            BarButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "\u{F0141}"
                text: "Music"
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
                    color: !root.ready ? Theme.error : root.playing ? (root.paused ? Theme.warning : Theme.success) : Theme.textMuted
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.flash !== "" ? root.flash : !root.ready ? "Needs yt-dlp" : root.playing ? (root.paused ? "Paused" : "Playing") : "Idle"
                    width: Math.min(implicitWidth, 300)
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.flash !== "" ? Theme.text : !root.ready ? Theme.error : root.playing ? (root.paused ? Theme.warning : Theme.success) : Theme.textMuted
                }
            }
        }

        Rectangle {
            visible: !root.ready && root.info.ytdlp !== undefined
            width: parent.width
            height: 86
            radius: 20
            color: Theme.tileFill

            Rectangle {
                id: missingDisc

                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 50
                height: 50
                radius: 25
                color: Theme.errorContainer

                Icon {
                    anchors.centerIn: parent
                    text: "\u{F01DA}"
                    font.pixelSize: 24
                    color: Theme.errorContainerContent
                }
            }

            Column {
                anchors.left: missingDisc.right
                anchors.leftMargin: 14
                anchors.right: installButton.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Label {
                    width: parent.width
                    text: "yt-dlp is missing"
                    elide: Text.ElideRight
                    font.pixelSize: 16
                    font.weight: Font.Bold
                }

                Label {
                    width: parent.width
                    text: "Playing from YouTube needs it; mpv is already here"
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            BarButton {
                id: installButton

                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 30
                icon: "\u{F01DA}"
                text: "Install"
                onClicked: root.run(["install"])
            }
        }

        MusicNow {
            visible: root.ready
            page: root
        }

        Row {
            visible: root.ready
            spacing: 4

            Repeater {
                model: [
                    { key: "lists", icon: "\u{F0CB8}", text: "Playlists" },
                    { key: "recent", icon: "\u{F02DA}", text: "Recent" },
                    { key: "queue", icon: "\u{F0410}", text: "Up next" },
                    { key: "lyrics", icon: "\u{F09AA}", text: "Lyrics" },
                    { key: "search", icon: "\u{F0349}", text: "Search" }
                ]

                BarButton {
                    required property var modelData

                    implicitHeight: 30
                    icon: modelData.icon
                    text: modelData.text
                    active: root.tab === modelData.key
                    onClicked: {
                        root.tab = modelData.key;
                        if (modelData.key === "lists")
                            root.openList = "";
                    }
                }
            }
        }
    }

    // ── The current tab ────────────────────────────────────────────────────
    Item {
        id: body

        visible: root.ready
        width: parent.width
        height: Math.max(120, root.budget - top.height - root.spacing * (hint.visible ? 2 : 1) - (hint.visible ? hint.height : 0))
        clip: true

        // which playlist the song goes into
        Item {
            id: chooser

            visible: root.pending !== null
            anchors.fill: parent

            Item {
                id: chooserBar

                width: parent.width
                height: 30

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.right: chooserCancel.left
                    anchors.rightMargin: 8
                    text: "Add " + (root.pending && root.pending.url !== "now" ? "“" + root.pending.title + "”" : "the song playing") + " to"
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }

                BarButton {
                    id: chooserCancel

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    icon: "\u{F0156}"
                    text: "Cancel"
                    onClicked: root.pending = null
                }
            }

            MusicField {
                id: chooserField

                y: chooserBar.height + 6
                leadIcon: "\u{F0415}"
                placeholder: "A new playlist, then Enter"
                buttonText: "Make"
                onCancelled: root.pending = null
                onAccepted: t => {
                    const n = t.trim();
                    if (n === "")
                        return;
                    chooserField.text = "";
                    root.run(["pl-new", n], r => root.addTo(r.name || n));
                }
            }

            MusicScroll {
                y: chooserBar.height + chooserField.height + 12
                width: parent.width
                height: parent.height - y
                empty: "No playlists yet: name one above"
                model: root.lists

                delegate: MusicRow {
                    required property var modelData

                    icon: "\u{F0CB8}"
                    title: modelData.name
                    note: root.songs_(modelData.count)
                    onClicked: root.addTo(modelData.name)
                }
            }
        }

        // ── Playlists ─────────────────────────────────────────────────────
        Item {
            id: listsTab

            readonly property real below: listsBar.height + 6 + (listsField.visible ? listsField.height + 6 : 0)

            visible: root.tab === "lists" && root.pending === null
            anchors.fill: parent

            Item {
                id: listsBar

                width: parent.width
                height: 30

                Row {
                    visible: root.openList === ""
                    spacing: 4

                    BarButton {
                        implicitHeight: 30
                        icon: "\u{F0415}"
                        text: "New"
                        onClicked: root.ask("new", "")
                    }

                    BarButton {
                        implicitHeight: 30
                        icon: "\u{F02FA}"
                        text: "Import"
                        tooltip: "A .m3u / .m3u8 file from another player, or a YouTube or YouTube Music playlist link"
                        active: root.importOpen
                        onClicked: {
                            root.inputMode = "";
                            root.importOpen = !root.importOpen;
                            root.importMessage = "";
                            root.importConflict = false;
                            if (root.importOpen)
                                importPanel.open();
                        }
                    }
                }

                Row {
                    visible: root.openList !== ""
                    spacing: 4

                    BarButton {
                        implicitHeight: 30
                        width: Math.min(implicitWidth, 190)
                        icon: "\u{F004D}"
                        text: root.openList
                        onClicked: root.openList = ""
                    }

                    BarButton {
                        visible: root.songs.length > 0
                        implicitHeight: 30
                        icon: "\u{F040A}"
                        tooltip: "Play"
                        onClicked: root.run(["play-list", root.openList])
                    }

                    BarButton {
                        visible: root.songs.length > 0
                        implicitHeight: 30
                        icon: "\u{F049D}"
                        tooltip: "Shuffle"
                        onClicked: root.run(["play-list", root.openList, "shuffle"])
                    }

                    BarButton {
                        visible: root.playing
                        implicitHeight: 30
                        icon: "\u{F0412}"
                        tooltip: "Add the song playing"
                        onClicked: root.run(["pl-add-now", root.openList], () => root.loadSongs())
                    }

                    BarButton {
                        implicitHeight: 30
                        icon: "\u{F03EB}"
                        tooltip: "Rename"
                        onClicked: root.ask("rename", root.openList)
                    }

                    BarButton {
                        implicitHeight: 30
                        icon: "\u{F01B4}"
                        text: root.confirmDelete ? "Delete it? (trash)" : ""
                        tooltip: "Delete the playlist (it goes to the trash)"
                        iconColor: root.confirmDelete ? Theme.error : Theme.text
                        textColor: root.confirmDelete ? Theme.error : Theme.text
                        onClicked: {
                            if (root.confirmDelete) {
                                root.run(["pl-delete", root.openList]);
                                root.openList = "";
                            } else {
                                root.confirmDelete = true;
                            }
                        }
                    }
                }
            }

            MusicField {
                id: listsField

                visible: root.inputMode === "new" || root.inputMode === "rename"
                y: listsBar.height + 6
                leadIcon: "\u{F0CB8}"
                placeholder: root.inputMode === "rename" ? "A new name, then Enter" : "A name for the playlist, then Enter"
                buttonText: "Save"
                onAccepted: t => root.submit(t)
                onCancelled: root.inputMode = ""
            }

            MusicImport {
                id: importPanel

                readonly property string clip: Quickshell.clipboardText.trim()

                visible: root.importOpen && root.openList === ""
                y: listsBar.height + 6
                width: parent.width
                // a playlist link on the clipboard, else the newest file in Downloads
                source: /^https:\/\/\S*list=/.test(clip) || /\.m3u8?$/i.test(clip) ? clip : (root.info.importable ?? "")
                message: root.importMessage
                conflict: root.importConflict
                busy: root.importBusy
                onSubmit: (source, name, mode) => root.importList(source, name, mode)
                onCancel: root.importOpen = false
            }

            MusicScroll {
                visible: root.openList === "" && !root.importOpen
                y: listsTab.below
                width: parent.width
                height: parent.height - y
                empty: "No playlists yet: make one with New, or Import another player's .m3u file or a YouTube playlist link. They are plain .m3u files in " + (root.info.dir || "~/Music/playlists") + "."
                model: root.lists

                delegate: MusicRow {
                    required property var modelData

                    icon: "\u{F0CB8}"
                    title: modelData.name
                    note: root.songs_(modelData.count) + (root.playing && root.info.playlist === modelData.name ? " · playing" : "")
                    active: root.playing && root.info.playlist === modelData.name
                    onClicked: root.openList = modelData.name
                    buttons: [
                        { icon: "\u{F049D}", act: () => root.run(["play-list", modelData.name, "shuffle"]) },
                        { icon: "\u{F040A}", act: () => root.run(["play-list", modelData.name]) }
                    ]
                }
            }

            MusicScroll {
                visible: root.openList !== ""
                y: listsTab.below
                width: parent.width
                height: parent.height - y
                empty: "Empty: search for songs and use the plus on a result to add them here"
                model: root.songs

                delegate: MusicRow {
                    required property var modelData
                    required property int index

                    icon: "\u{F0388}"
                    title: modelData.title
                    note: (index + 1) + ""
                    active: root.playing && root.info.playlist === root.openList && root.info.index === index + 1
                    onClicked: root.run(["play-list", root.openList, String(index)])
                    buttons: [
                        { icon: "\u{F0143}", act: () => root.run(["pl-move", root.openList, String(index), "up"], () => root.loadSongs()) },
                        { icon: "\u{F0140}", act: () => root.run(["pl-move", root.openList, String(index), "down"], () => root.loadSongs()) },
                        { icon: "\u{F01B4}", danger: true, act: () => root.run(["pl-remove", root.openList, String(index)], () => root.loadSongs()) },
                        { icon: "\u{F040A}", act: () => root.run(["play-list", root.openList, String(index)]) }
                    ]
                }
            }
        }

        // ── Recent plays ──────────────────────────────────────────────────
        MusicScroll {
            visible: root.tab === "recent" && root.pending === null
            anchors.fill: parent
            empty: "Nothing played yet"
            model: root.recent

            delegate: MusicRow {
                required property var modelData

                icon: "\u{F02DA}"
                title: modelData.title
                active: root.playing && root.watchUrl === modelData.url
                onClicked: root.play(modelData.url, modelData.title)
                buttons: [
                    { icon: "\u{F0412}", act: () => root.pending = { title: modelData.title, url: modelData.url } },
                    { icon: "\u{F040A}", act: () => root.play(modelData.url, modelData.title) }
                ]
            }
        }

        // ── Up next ───────────────────────────────────────────────────────
        Item {
            id: queueTab

            visible: root.tab === "queue" && root.pending === null
            anchors.fill: parent

            Row {
                id: queueBar

                spacing: 4

                BarButton {
                    implicitHeight: 30
                    icon: root.info.shuffle ? "\u{F049D}" : "\u{F049F}"
                    text: "Shuffle"
                    active: root.info.shuffle === true
                    tooltip: "Mix the order of what is queued (and back)"
                    onClicked: {
                        root.info = Object.assign({}, root.info, { shuffle: !root.info.shuffle });
                        root.run(["shuffle", root.info.shuffle ? "on" : "off"], () => root.refresh());
                    }
                }

                BarButton {
                    implicitHeight: 30
                    icon: root.info.repeat === "song" ? "\u{F0458}" : root.info.repeat === "playlist" ? "\u{F0456}" : "\u{F0457}"
                    text: root.info.repeat === "song" ? "Repeat song" : root.info.repeat === "playlist" ? "Repeat all" : "Repeat off"
                    active: root.info.repeat === "song" || root.info.repeat === "playlist"
                    tooltip: "Repeat: off, the whole queue, or this song"
                    onClicked: {
                        const n = root.info.repeat === "off" ? "playlist" : root.info.repeat === "playlist" ? "song" : "off";
                        root.info = Object.assign({}, root.info, { repeat: n });
                        root.run(["repeat", n], () => root.refresh());
                    }
                }

                BarButton {
                    visible: root.playing && root.info.id !== ""
                    implicitHeight: 30
                    icon: "\u{F0439}"
                    tooltip: "Similar songs: a YouTube mix from this one"
                    onClicked: root.run(["mix", root.info.id, root.info.title])
                }

                BarButton {
                    visible: root.playing && root.qItems.length > 1
                    implicitHeight: 30
                    icon: "\u{F0193}"
                    tooltip: "Save the queue as a playlist"
                    onClicked: root.ask("queue", root.info.playlist || "")
                }

                BarButton {
                    visible: root.playing && root.qItems.length > 1
                    implicitHeight: 30
                    icon: "\u{F0E8F}"
                    text: "Clear rest"
                    tooltip: "Take everything out of the queue except the song playing"
                    onClicked: root.run(["queue-clear"], () => root.refresh())
                }
            }

            MusicField {
                id: queueField

                visible: root.inputMode === "queue"
                y: queueBar.height + 6
                leadIcon: "\u{F0193}"
                placeholder: "A name for the playlist, then Enter"
                buttonText: "Save"
                onAccepted: t => root.submit(t)
                onCancelled: root.inputMode = ""
            }

            MusicScroll {
                y: queueBar.height + 6 + (queueField.visible ? queueField.height + 6 : 0)
                width: parent.width
                height: parent.height - y
                empty: root.playing ? "Nothing else is queued" : "Nothing is playing"
                model: root.playing ? root.qItems : []

                delegate: MusicRow {
                    required property var modelData

                    icon: modelData.current ? "\u{F0388}" : "\u{F0410}"
                    title: modelData.title
                    note: modelData.current ? "Playing now" : (modelData.index + 1) + ""
                    active: modelData.current
                    onClicked: if (!modelData.current)
                        root.run(["queue-play", String(modelData.index)], () => root.refresh())
                    buttons: [
                        { icon: "\u{F01B4}", danger: true, act: () => root.run(["queue-remove", String(modelData.index)], () => root.refresh()) },
                        { icon: "\u{F040A}", act: () => root.run(["queue-play", String(modelData.index)], () => root.refresh()) }
                    ]
                }
            }
        }

        // ── Lyrics ────────────────────────────────────────────────────────
        MusicLyrics {
            visible: root.tab === "lyrics" && root.pending === null
            anchors.fill: parent
            page: root
        }

        // ── Search ────────────────────────────────────────────────────────
        Item {
            visible: root.tab === "search" && root.pending === null
            anchors.fill: parent

            MusicField {
                id: searchField

                leadIcon: "\u{F0349}"
                placeholder: "Search YouTube, then Enter"
                buttonIcon: root.results !== null && !root.searching ? "\u{F0156}" : ""
                buttonText: root.searching ? "Searching…" : root.results !== null ? "" : "Search"
                onAccepted: root.search()
                onCancelled: {
                    root.results = null;
                    searchField.text = "";
                }
            }

            MusicScroll {
                y: searchField.height + 6
                width: parent.width
                height: parent.height - y
                empty: root.searching ? "Searching…" : root.results === null ? "Songs and videos from YouTube: play the audio, or add it to a playlist." : "Nothing found, or YouTube didn't answer"
                model: root.results ?? []

                delegate: MusicRow {
                    required property var modelData

                    title: modelData.title
                    note: (modelData.channel || "?") + " · " + (modelData.duration || "live")
                    onClicked: root.play("https://www.youtube.com/watch?v=" + modelData.id, modelData.title)
                    buttons: [
                        { icon: "\u{F0412}", act: () => root.pending = { title: modelData.title, url: "https://www.youtube.com/watch?v=" + modelData.id } },
                        { icon: "\u{F040A}", act: () => root.play("https://www.youtube.com/watch?v=" + modelData.id, modelData.title) }
                    ]
                }
            }
        }
    }

    // mpv reaches the bar and lock only through MPRIS
    Label {
        id: hint

        visible: root.ready && root.info.mpris === false
        width: parent.width
        height: 14
        text: "Bar and lock screen controls: sudo pacman -S mpv-mpris"
        elide: Text.ElideRight
        font.pixelSize: 10
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    // A list row (results, playlists, songs, recent): icon, title and note,
    // round buttons (`act`); a click is `clicked`; `active` = playing now.
    component MusicRow: Rectangle {
        id: root

        property string icon: "\u{F0388}"
        property string title: ""
        property string note: ""
        property bool active: false
        // [{ icon, act, danger }]
        property var buttons: []

        signal clicked

        width: parent ? parent.width : 0
        height: 42
        radius: 14
        color: rowMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

        Icon {
            id: lead

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font.pixelSize: 16
            color: root.active ? Theme.primary : Theme.textMuted
        }

        Column {
            anchors.left: lead.right
            anchors.leftMargin: 12
            anchors.right: tools.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Label {
                width: parent.width
                text: root.title
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: root.active ? Font.Bold : Font.Medium
                color: root.active ? Theme.primary : Theme.text
            }

            Label {
                width: parent.width
                visible: root.note !== ""
                text: root.note
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        MouseArea {
            id: rowMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }

        Row {
            id: tools

            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
                model: root.buttons

                Rectangle {
                    id: btn

                    required property var modelData

                    width: 28
                    height: 28
                    radius: 14
                    color: btnMouse.containsMouse ? Theme.withAlpha(modelData.danger ? Theme.error : Theme.primary, 0.18) : "transparent"

                    Icon {
                        anchors.centerIn: parent
                        text: btn.modelData.icon
                        font.pixelSize: 14
                        color: btn.modelData.danger ? Theme.error : Theme.text
                    }

                    MouseArea {
                        id: btnMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: btn.modelData.act()
                    }
                }
            }
        }
    }
}
