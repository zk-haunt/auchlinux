import QtQuick
import Quickshell.Io
import qs.common
import qs.widgets
import "PhoneFilesKind.js" as Kind

// Files tab of the Tools card's Phone page: a file manager between the phone and this laptop.
// A switch shows the phone's shared storage or a laptop folder; tick, copy/send, rename, delete (second click), open, New photos (~/Pictures/Phone).
// All through phone-files.sh SERIAL ACTION (quick answers, plus a detached worker polled for a progress bar); never adb directly.
// The page gives `serial`, `live` (tab shown) and `say` (note strip).
Item {
    id: root

    // the adb serial of the phone
    property string serial: ""
    // true while the tab shows: reads and polls only then
    property bool live: false

    // a message for the page's note strip: kind "ok", "bad" or "info"
    signal say(string text, string kind)

    // the side shown: "phone" or "laptop"
    property string side: "phone"
    // the running (or just finished) job as the script reports it
    property var job: null
    // "delete" or "photos" after their first click
    property string confirm: ""
    // "mkdir" or "rename" while the name box shows
    property string mode: ""
    // what photos-scan said: { count, bytes, first, mark, dest }
    property var photos: null
    // the end of the last job told about (the script keeps it until it is acked)
    property string lastEnd: ""
    // the phone's quick places have come (they are asked again, a few times at
    // most, when the first answer was empty: the phone was not answering yet)
    property bool placesReady: false
    property int placesTries: 0

    readonly property alias phonePane: phone
    readonly property alias laptopPane: laptop
    readonly property bool isPhone: side === "phone"
    readonly property var pane: isPhone ? phone : laptop
    readonly property bool working: job !== null && job.state === "running"
    readonly property real progress: !working ? 0 : job.totalBytes > 0 ? Math.min(1, job.bytes / job.totalBytes) : job.total > 0 ? Math.min(1, job.done / job.total) : 0

    implicitHeight: 396
    height: implicitHeight

    function script(args) {
        return [Paths.script("phone/phone-files.sh"), root.serial].concat(args);
    }

    function setSide(s) {
        root.side = s;
        root.confirm = "";
        root.mode = "";
    }

    // A long action: the script starts a worker and answers at once; the
    // status timer shows how it goes.
    function start(args) {
        if (startJob.running || root.working)
            return;
        startJob.command = root.script(args);
        startJob.running = true;
    }

    // A quick one, and what to do with its answer.
    property var after: null
    function quick(args, done) {
        if (quickJob.running)
            return;
        root.after = done;
        quickJob.command = root.script(args);
        quickJob.running = true;
    }

    function poll() {
        if (root.serial !== "" && !statusJob.running)
            statusJob.running = true;
    }

    function scanPhotos() {
        if (root.serial !== "" && root.live && !scanJob.running)
            scanJob.running = true;
    }

    // The script's report of the job: running, or finished one way or another.
    function gotStatus(text) {
        let r = null;
        try {
            r = JSON.parse(text);
        } catch (e) {}
        if (r === null)
            return;
        if (r.state === "running") {
            root.job = r;
        } else if (r.state === "idle") {
            root.job = null;
        } else {
            root.finished(r);
        }
    }

    // A job ended (done, failed or stopped): say so once, forget it in the
    // script, and bring the lists up to date.
    function finished(r) {
        root.job = null;
        ackJob.running = true;
        const id = r.kind + "|" + r.t + "|" + r.msg;
        if (id === root.lastEnd)
            return;
        root.lastEnd = id;
        root.say(r.msg || "", r.state === "cancelled" ? "info" : r.ok ? "ok" : "bad");
        const k = r.kind;
        if (k === "copy-to-laptop" || k === "photos") {
            laptop.reload();
            if (k === "copy-to-laptop" && r.ok)
                phone.clearPicked();
        } else if (k === "send-to-phone") {
            phone.reload();
            if (r.ok)
                laptop.clearPicked();
        } else if (k === "delete-phone") {
            phone.clearPicked();
            phone.reload();
        } else if (k === "delete-laptop") {
            laptop.clearPicked();
            laptop.reload();
        }
        if (k === "photos")
            root.scanPhotos();
    }

    // Copy (phone side) or Send (laptop side) what is ticked to the other side's open folder.
    function transfer() {
        const names = root.pane.pickedNames();
        if (names.length === 0)
            return;
        root.confirm = "";
        if (root.isPhone)
            root.start(["copy-to-laptop", laptop.path, phone.path].concat(names));
        else
            root.start(["send-to-phone", phone.path, laptop.path].concat(names));
    }

    // One of the standard folders of the side shown: those are neither deleted
    // nor renamed (the script refuses them as well).
    function isStandard(name) {
        if (root.isPhone)
            return Kind.phoneProtected(phone.path + "/" + name, "/sdcard");
        return root.pane.atRoot && ["Downloads", "Documents", "Pictures", "Music", "Videos", "Desktop", "Templates", "Public"].indexOf(name) >= 0;
    }

    // Delete asks twice: the first click arms it for a few seconds.
    function remove() {
        const names = root.pane.pickedNames();
        if (names.length === 0)
            return;
        const keep = names.find(n => root.isStandard(n));
        if (keep !== undefined) {
            root.say("“" + keep + "” is one of the " + (root.isPhone ? "phone's" : "laptop's") + " own folders: it stays", "bad");
            return;
        }
        if (root.confirm !== "delete") {
            root.confirm = "delete";
            confirmTimer.restart();
            root.say(root.isPhone ? "Delete " + Kind.items(names.length) + " from the phone for good? The phone has no trash. Click Delete again to go ahead."
                : "Move " + Kind.items(names.length) + " to the Trash? Click Delete again to go ahead.", "info");
            return;
        }
        root.confirm = "";
        root.start([root.isPhone ? "delete-phone" : "delete-laptop", root.pane.path].concat(names));
    }

    function stop() {
        if (root.working)
            stopJob.running = true;
    }

    function open(name) {
        if (root.isPhone && name)
            root.start(["open", phone.path, name]);
    }
    function openPicked() {
        const e = phone.onlyPicked();
        if (e !== null && !e.d)
            root.open(e.n);
    }

    function askName(kind) {
        root.confirm = "";
        if (kind === "rename") {
            const e = root.pane.onlyPicked();
            if (e === null)
                return;
            if (root.isStandard(e.n)) {
                root.say("“" + e.n + "” is one of the " + (root.isPhone ? "phone's" : "laptop's") + " own folders: it keeps its name", "bad");
                return;
            }
            root.mode = "rename";
            // the part before the extension is selected, to type over it
            const dot = e.n.lastIndexOf(".");
            bar.ask(e.n, !e.d && dot > 0 ? dot : -1);
        } else {
            root.mode = "mkdir";
            bar.ask("", -1);
        }
    }
    function named(text) {
        const t = text.trim();
        if (t === "")
            return;
        const p = root.pane;
        const kind = root.isPhone ? "phone" : "laptop";
        if (root.mode === "mkdir") {
            root.quick(["mkdir-" + kind, p.path, t], r => {
                if (r.ok) {
                    root.mode = "";
                    p.reload();
                }
            });
        } else if (root.mode === "rename") {
            const e = p.onlyPicked();
            if (e === null)
                return;
            root.quick(["rename-" + kind, p.path, e.n, t], r => {
                if (r.ok) {
                    root.mode = "";
                    p.clearPicked();
                    p.reload();
                }
            });
        }
    }

    // New photos: the first time (no mark yet) it asks, since that is everything.
    function newPhotos() {
        if (root.working || startJob.running)
            return;
        if (root.photos === null) {
            root.say("Looking for new photos on the phone…", "info");
            root.scanPhotos();
            return;
        }
        if (root.photos.count === 0) {
            root.say("No new photos since the last time", "info");
            root.scanPhotos();
            return;
        }
        if (root.photos.first && root.confirm !== "photos") {
            root.confirm = "photos";
            confirmTimer.restart();
            root.say("First time: this copies all " + Kind.count(root.photos.count) + " photos and videos (" + Kind.size(root.photos.bytes) + ") of the phone's Camera folder into " + root.photos.dest
                + ". Click again to go ahead, or tick the ones you want in its Camera folder instead.", "info");
            return;
        }
        root.confirm = "";
        root.start(["photos"]);
    }

    function checkPlaces() {
        if (root.live && !root.placesReady && root.placesTries < 3 && !placesJob.running) {
            root.placesTries++;
            placesJob.running = true;
        }
    }

    // the first things a shown tab asks: the places, a job that may be going on, the new photos
    function begin() {
        if (!root.live || root.serial === "")
            return;
        root.placesReady = false;
        root.placesTries = 0;
        placesJob.running = true;
        root.poll();
        scanTimer.restart();
    }

    onLiveChanged: {
        if (live) {
            root.begin();
        } else {
            placesJob.running = false;
            scanJob.running = false;
            scanTimer.stop();
            root.job = null;
            root.photos = null;
            root.confirm = "";
            root.mode = "";
            root.side = "phone";
        }
    }
    onSerialChanged: {
        root.job = null;
        root.photos = null;
        root.begin();
    }

    // ── What the script says ──────────────────────────────────────────────
    Process {
        id: placesJob

        command: root.script(["places"])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (!r.ok)
                        return;
                    phone.places = r.phone.places;
                    laptop.places = r.laptop.places;
                    laptop.rootPath = r.laptop.root;
                    root.placesReady = r.phone.places.length > 0;
                } catch (e) {}
            }
        }
    }

    Process {
        id: startJob

        stdout: StdioCollector {
            onStreamFinished: {
                let r = { ok: false, msg: "The script gave no answer" };
                try {
                    r = JSON.parse(text);
                } catch (e) {}
                if (r.ok) {
                    root.job = { state: "running", label: "Starting", name: "", done: 0, total: 0, bytes: 0, totalBytes: 0 };
                    root.poll();
                } else {
                    root.say(r.msg, "bad");
                }
            }
        }
    }

    Process {
        id: statusJob

        command: root.script(["status"])
        stdout: StdioCollector {
            onStreamFinished: root.gotStatus(text)
        }
    }

    Process {
        id: ackJob

        command: root.script(["ack"])
    }

    Process {
        id: stopJob

        command: root.script(["cancel"])
    }

    Process {
        id: quickJob

        stdout: StdioCollector {
            onStreamFinished: {
                let r = { ok: false, msg: "The script gave no answer" };
                try {
                    r = JSON.parse(text);
                } catch (e) {}
                root.say(r.msg, r.ok ? "ok" : "bad");
                if (root.after)
                    root.after(r);
            }
        }
    }

    Process {
        id: scanJob

        command: root.script(["photos-scan"])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    root.photos = r.ok ? r : null;
                } catch (e) {}
            }
        }
    }

    // the progress of a running job, a few times a second
    Timer {
        interval: 600
        repeat: true
        running: root.live && root.working
        onTriggered: root.poll()
    }

    // the new photos are counted once the first folder has come
    Timer {
        id: scanTimer

        interval: 900
        onTriggered: root.scanPhotos()
    }

    Timer {
        id: confirmTimer

        interval: 5000
        onTriggered: root.confirm = ""
    }

    // a new selection is not the one the first click was about
    Connections {
        target: phone
        function onPickedCountChanged() {
            if (root.confirm === "delete")
                root.confirm = "";
        }
    }

    Connections {
        target: laptop
        function onPickedCountChanged() {
            if (root.confirm === "delete")
                root.confirm = "";
        }
    }

    // ── The switch, New photos, Refresh ───────────────────────────────────
    Item {
        id: top

        width: parent.width
        height: 30

        PhoneFilesSwitch {
            width: 236
            height: parent.height
            value: root.side
            options: [
                { key: "phone", label: "Phone", icon: "\u{F011C}", badge: phone.pickedCount > 0 ? String(phone.pickedCount) : "" },
                { key: "laptop", label: "This laptop", icon: "\u{F0322}", badge: laptop.pickedCount > 0 ? String(laptop.pickedCount) : "" }
            ]
            onPicked: key => root.setSide(key)
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            BarButton {
                implicitHeight: 30
                icon: "\u{F0100}"
                // how many are new (not when it is everything: there is no mark yet)
                text: "New photos" + (root.photos !== null && !root.photos.first && root.photos.count > 0 ? " · " + Kind.count(root.photos.count) : "")
                active: root.confirm === "photos" || (root.photos !== null && !root.photos.first && root.photos.count > 0)
                dim: root.working
                tooltip: root.photos === null ? "Copy the camera photos taken since the last time to ~/Pictures/Phone"
                    : root.photos.count === 0 ? "No new photos" : Kind.count(root.photos.count) + " to copy to " + root.photos.dest
                onClicked: root.newPhotos()
            }

            BarButton {
                implicitHeight: 30
                icon: "\u{F0450}"
                tooltip: "Read the folder again"
                onClicked: {
                    root.pane.reload();
                    root.scanPhotos();
                }
            }
        }
    }

    // ── The two sides, one shown ──────────────────────────────────────────
    Item {
        y: 36
        width: parent.width
        height: root.height - y - bar.height - 6

        PhoneFilesPane {
            id: phone

            anchors.fill: parent
            visible: root.isPhone
            side: "phone"
            serial: root.serial
            live: root.live && root.serial !== ""
            startPath: "/sdcard/Download"
            onSay: (text, kind) => root.say(text, kind)
            onOpenFile: name => root.open(name)
            onListedOk: root.checkPlaces()
        }

        PhoneFilesPane {
            id: laptop

            anchors.fill: parent
            visible: !root.isPhone
            side: "laptop"
            serial: root.serial
            live: root.live && root.serial !== ""
            startPath: Paths.home + "/Downloads"
            onSay: (text, kind) => root.say(text, kind)
        }
    }

    // ── What to do with the ticks ─────────────────────────────────────────
    PhoneFilesBar {
        id: bar

        anchors.bottom: parent.bottom
        width: parent.width
        mode: root.mode
        working: root.working
        progress: root.progress
        workText: root.working ? root.job.label + (root.job.name ? " · " + root.job.name : "") : ""
        workNote: root.working && root.job.totalBytes > 0 ? Kind.size(Math.min(root.job.bytes, root.job.totalBytes)) + " of " + Kind.size(root.job.totalBytes) : ""
        picked: root.pane.pickedCount
        pickedText: root.pane.pickedCount + " selected" + (root.pane.pickedBytes > 0 ? " · " + Kind.size(root.pane.pickedBytes) + (root.pane.pickedFolders > 0 ? " + folders" : "") : "")
        summary: root.pane.loading || root.pane.error !== "" || root.pane.entries.length === 0 ? ""
            : root.pane.filterText !== "" ? Kind.count(root.pane.shown.length) + " of " + Kind.items(root.pane.entries.length)
            : Kind.items(root.pane.entries.length) + (root.pane.entryBytes > 0 ? " · " + Kind.size(root.pane.entryBytes) : "")
        destText: root.isPhone ? "Copies go to " + Kind.shown(laptop.path, laptop.rootPath, laptop.rootPath, false) + " ›"
            : "Sends go to " + Kind.shown(phone.path, phone.rootPath, phone.rootPath, true) + (phone.path === phone.rootPath ? "" : " on the phone") + " ›"
        doText: root.isPhone ? "Copy" : "Send"
        doIcon: root.isPhone ? "\u{F01DA}" : "\u{F0552}"
        canOpen: root.isPhone && phone.pickedCount === 1 && phone.onlyPicked() !== null && !phone.onlyPicked().d
        canRename: root.pane.pickedCount === 1
        canMake: !root.pane.loading && root.pane.error === ""
        armed: root.confirm === "delete"
        onTransfer: root.transfer()
        onOpenIt: root.openPicked()
        onRename: root.askName("rename")
        onRemove: root.remove()
        onClear: root.pane.clearPicked()
        onNewFolder: root.askName("mkdir")
        onStop: root.stop()
        onDestClicked: root.setSide(root.isPhone ? "laptop" : "phone")
        onNamed: text => root.named(text)
        onNameCancelled: root.mode = ""
    }

    // Files dragged in go to the phone's open folder, one folder at a time, from inside home (the script refuses the rest).
    DropArea {
        id: drop

        anchors.fill: parent
        onEntered: d => d.accepted = d.hasUrls
        onDropped: d => {
            const files = (d.urls ?? []).map(u => decodeURIComponent(String(u).replace(/^file:\/\//, ""))).filter(p => p.startsWith("/"));
            if (files.length === 0)
                return;
            const dirOf = p => p.replace(/\/[^\/]*$/, "") || "/";
            const dir = dirOf(files[0]);
            const names = files.filter(p => dirOf(p) === dir).map(p => p.slice(dir.length + 1));
            root.start(["send-to-phone", phone.path, dir].concat(names));
            if (names.length < files.length)
                root.say("Sending the ones from " + (dir.split("/").pop() || dir) + ": drop the others again (one folder at a time)", "info");
            d.accept(Qt.CopyAction);
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: drop.containsDrag
        radius: 18
        color: Theme.withAlpha(Theme.primary, 0.12)
        border.width: 2
        border.color: Theme.primary

        Column {
            anchors.centerIn: parent
            spacing: 6

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "\u{F0552}"
                font.pixelSize: 34
                color: Theme.primary
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Drop to send to the phone"
                font.pixelSize: 14
                font.weight: Font.Bold
                color: Theme.primary
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: phone.path || "its storage"
                textFormat: Text.PlainText
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }

    // One side of the Files tab (phone storage or laptop): path pieces, Up, filter, quick places, sortable list with ticks.
    // The tab keeps one of each; phone-files.sh list-phone / list-laptop reads a folder.
    component PhoneFilesPane: Item {
        id: root

        required property string side
        property string serial: ""
        property bool live: false

        // where this side starts, and its quick places [{ name, path }]
        property string startPath: ""
        property string rootPath: isPhone ? "/sdcard" : Paths.home
        property string rootLabel: isPhone ? "Phone" : "Home"
        property var places: []

        // the folder shown, what is in it ({ n, d, s, t, l, k }), the last failure
        property string path: ""
        property var entries: []
        property bool loading: false
        property string error: ""
        // what is ticked (a key per name, see pk) and the line the last tick was on
        property var picked: ({})
        property int pickedCount: 0
        property int anchorAt: -1
        property string sortKey: "name"
        property bool sortDesc: false
        // a folder has been read at least once since the tab opened
        property bool everRead: false
        // a read asked for while one was still running
        property bool again: false
        property bool pendingQuiet: false

        // the filter box's text, and the list (to read where it is scrolled)
        property alias filter: filterBox.text
        readonly property Flickable view: scroller.view

        readonly property bool isPhone: side === "phone"
        readonly property bool atRoot: path === rootPath
        readonly property string filterText: filterBox.text.trim().toLowerCase()

        // the entries that match the filter, in the order chosen; a folder is
        // never below a file
        readonly property var shown: {
            const q = root.filterText;
            const list = q === "" ? root.entries.slice() : root.entries.filter(e => e.l.includes(q));
            const dir = root.sortDesc ? -1 : 1;
            const key = root.sortKey;
            list.sort((x, y) => {
                if (x.d !== y.d)
                    return x.d ? -1 : 1;
                let c = 0;
                if (!x.d && key === "date")
                    c = (x.t - y.t) * dir;
                else if (!x.d && key === "size")
                    c = (x.s - y.s) * dir;
                if (c !== 0)
                    return c;
                const byName = x.k < y.k ? -1 : x.k > y.k ? 1 : 0;
                return key === "name" ? byName * dir : byName;
            });
            return list;
        }
        // the ticks of the heading: 0 none, 1 all that shows, 2 some
        readonly property int tickLevel: {
            let n = 0;
            for (const e of root.shown) {
                if (root.isPicked(e.n))
                    n++;
            }
            return n === 0 ? 0 : n === root.shown.length ? 1 : 2;
        }
        // bytes of the ticked files (a folder's size is not known)
        readonly property real pickedBytes: {
            let s = 0;
            for (const e of root.entries) {
                if (root.isPicked(e.n) && !e.d)
                    s += e.s;
            }
            return s;
        }
        // how many of the ticked ones are folders (their size is not known)
        readonly property int pickedFolders: {
            let n = 0;
            for (const e of root.entries) {
                if (root.isPicked(e.n) && e.d)
                    n++;
            }
            return n;
        }
        readonly property real entryBytes: {
            let s = 0;
            for (const e of root.entries) {
                if (!e.d)
                    s += e.s;
            }
            return s;
        }

        signal say(string text, string kind)
        // a file was double-clicked
        signal openFile(string name)
        // a folder was read
        signal listedOk

        // A tick is kept under "k" and the name, so that no name is ever a property
        // of the object itself ("constructor", "__proto__" are file names too).
        function pk(name) {
            return "k" + name;
        }
        function isPicked(name) {
            return root.picked[root.pk(name)] === true;
        }
        // The ticked names, in the order the folder lists them.
        function pickedNames() {
            return root.entries.filter(e => root.isPicked(e.n)).map(e => e.n);
        }
        // the one ticked entry, when exactly one is
        function onlyPicked() {
            const l = root.entries.filter(e => root.isPicked(e.n));
            return l.length === 1 ? l[0] : null;
        }

        function setPicked(map) {
            root.picked = map;
            root.pickedCount = Object.keys(map).length;
        }
        // tick exactly these names
        function pickNames(names) {
            const next = {};
            for (const n of names)
                next[root.pk(n)] = true;
            root.setPicked(next);
        }
        function clearPicked() {
            root.anchorAt = -1;
            root.setPicked({});
        }
        // a tick on the line at `index` of the shown list; Shift extends from the last tick
        function toggleAt(index, shift) {
            const list = root.shown;
            if (index < 0 || index >= list.length)
                return;
            const next = Object.assign({}, root.picked);
            if (shift && root.anchorAt >= 0 && root.anchorAt < list.length) {
                const a = Math.min(root.anchorAt, index), b = Math.max(root.anchorAt, index);
                for (let i = a; i <= b; i++)
                    next[root.pk(list[i].n)] = true;
            } else if (next[root.pk(list[index].n)]) {
                delete next[root.pk(list[index].n)];
            } else {
                next[root.pk(list[index].n)] = true;
            }
            root.anchorAt = index;
            root.setPicked(next);
        }
        // everything that shows, or nothing when it all is ticked already
        function toggleAll() {
            const next = root.tickLevel === 1 ? {} : Object.assign({}, root.picked);
            if (root.tickLevel !== 1) {
                for (const e of root.shown)
                    next[root.pk(e.n)] = true;
            }
            root.anchorAt = -1;
            root.setPicked(next);
        }

        function sortBy(key) {
            root.anchorAt = -1;
            if (root.sortKey === key) {
                root.sortDesc = !root.sortDesc;
            } else {
                root.sortKey = key;
                root.sortDesc = key !== "name";
            }
        }

        // Open a folder: the list is emptied at once (no stale line to click)
        // while the new one is read.
        function go(p) {
            root.path = p;
            root.error = "";
            root.entries = [];
            root.clearPicked();
            filterBox.text = "";
            root.sortKey = Kind.newestFirst(p) ? "date" : "name";
            root.sortDesc = root.sortKey === "date";
            // reading, even when the read of the folder before this one is still being waited for
            root.loading = true;
            root.read(false);
        }
        // Read the same folder again, keeping what shows (and where it is scrolled).
        function reload() {
            root.read(true);
        }
        function read(quiet) {
            if (!root.live || root.serial === "" || root.path === "")
                return;
            if (listJob.running) {
                root.again = true;
                root.pendingQuiet = quiet;
                return;
            }
            if (!quiet)
                root.loading = true;
            listJob.want = root.path;
            listJob.quiet = quiet;
            listJob.command = [Paths.script("phone/phone-files.sh"), root.serial, root.isPhone ? "list-phone" : "list-laptop", root.path];
            listJob.running = true;
        }

        function listed(text) {
            let r = null;
            try {
                r = JSON.parse(text);
            } catch (e) {}
            // the reader moved on to another folder while this one was read
            if (listJob.want !== root.path)
                return;
            root.loading = false;
            if (r === null) {
                root.error = "The script gave no answer";
                root.entries = [];
                return;
            }
            if (!r.ok) {
                if (r.missing && !root.atRoot) {
                    if (root.everRead)
                        root.say("That folder is gone: here is the one above it", "info");
                    root.go(Kind.parent(root.path, root.rootPath));
                    return;
                }
                root.error = r.msg || "Couldn't read the folder";
                root.entries = [];
                return;
            }
            root.error = "";
            root.everRead = true;
            // the script's own spelling of the path (links resolved); no new read for it
            if (r.root)
                root.rootPath = r.root;
            if (r.path)
                root.path = r.path;
            const keepY = listJob.quiet ? scroller.view.contentY : 0;
            const list = r.entries;
            for (const e of list) {
                e.l = e.n.toLowerCase();
                e.k = Kind.sortKey(e.l);
            }
            root.entries = list;
            root.listedOk();
            // ticks of what is gone are dropped
            if (root.pickedCount > 0) {
                const next = {};
                for (const e of list) {
                    if (root.isPicked(e.n))
                        next[root.pk(e.n)] = true;
                }
                root.setPicked(next);
            }
            if (listJob.quiet)
                Qt.callLater(() => scroller.view.contentY = Math.max(0, Math.min(keepY, scroller.view.contentHeight - scroller.view.height)));
            else
                settle.restart();
        }

        // Everything is forgotten when the tab is left.
        function forget() {
            listJob.running = false;
            root.again = false;
            root.loading = false;
            root.error = "";
            root.path = "";
            root.entries = [];
            root.places = [];
            root.everRead = false;
            root.clearPicked();
            filterBox.text = "";
        }
        function start() {
            if (root.path === "" && root.startPath !== "")
                root.go(root.startPath);
            else
                root.read(false);
        }

        // a filter makes another list: the line a range starts from is not the same
        onFilterTextChanged: root.anchorAt = -1

        onLiveChanged: if (live) start(); else forget()
        onSerialChanged: {
            if (live) {
                forget();
                start();
            }
        }
        // The second click of a double click on a folder must not land on a line of the folder it opened.
        Timer {
            id: settle

            interval: 350
        }

        Process {
            id: listJob

            property string want: ""
            property bool quiet: false

            onExited: {
                if (root.again) {
                    root.again = false;
                    root.read(root.pendingQuiet && listJob.want === root.path);
                }
            }

            stdout: StdioCollector {
                onStreamFinished: root.listed(text)
            }
        }

        // ── Path, Up, filter ──────────────────────────────────────────────────
        Item {
            id: pathRow

            width: parent.width
            height: 28

            BarButton {
                id: up

                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 28
                icon: "\u{F005D}"
                dim: root.atRoot
                tooltip: "The folder above"
                onClicked: if (!root.atRoot) root.go(Kind.parent(root.path, root.rootPath))
            }

            PhoneFilesCrumbs {
                anchors.left: up.right
                anchors.leftMargin: 4
                anchors.right: filterBox.left
                anchors.rightMargin: 8
                height: parent.height
                items: Kind.crumbs(root.path, root.rootPath, root.rootLabel)
                onPicked: p => root.go(p)
            }

            PhoneField {
                id: filterBox

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 150
                height: 28
                cancellable: true
                leadIcon: "\u{F0349}"
                hint: "Filter"
                clearable: true
                onCancelled: text = ""
            }
        }

        // ── Quick places ──────────────────────────────────────────────────────
        Flow {
            id: placesRow

            y: 34
            width: parent.width
            height: 22
            spacing: 4
            clip: true

            Repeater {
                model: root.places

                PhoneFilesChip {
                    required property var modelData

                    text: modelData.name
                    active: root.path === modelData.path
                    onClicked: root.go(modelData.path)
                }
            }
        }

        // ── Headings: tick all, then sort ─────────────────────────────────────
        Item {
            id: headings

            y: 62
            width: scroller.view.width
            height: 22

            PhoneFilesTick {
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                level: root.tickLevel
                enabled: root.shown.length > 0
                onToggled: root.toggleAll()
            }

            PhoneFilesSort {
                x: 60
                width: 80
                height: parent.height
                text: "Name"
                active: root.sortKey === "name"
                desc: root.sortDesc
                onClicked: root.sortBy("name")
            }

            PhoneFilesSort {
                x: parent.width - 152
                width: 58
                height: parent.height
                rightSide: true
                text: "Size"
                active: root.sortKey === "size"
                desc: root.sortDesc
                onClicked: root.sortBy("size")
            }

            PhoneFilesSort {
                x: parent.width - 86
                width: 76
                height: parent.height
                rightSide: true
                text: "Date"
                active: root.sortKey === "date"
                desc: root.sortDesc
                onClicked: root.sortBy("date")
            }
        }

        // ── The list ──────────────────────────────────────────────────────────
        MusicScroll {
            id: scroller

            anchors.top: headings.bottom
            anchors.topMargin: 4
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            model: root.shown
            opacity: root.loading ? 0.35 : 1

            Component.onCompleted: view.spacing = 2

            delegate: PhoneFilesRow {
                picked: root.isPicked(modelData.n)
                waiting: root.loading || settle.running
                onToggled: shift => root.toggleAt(index, shift)
                onOpened: {
                    if (modelData.d)
                        root.go(root.path + "/" + modelData.n);
                    else
                        root.openFile(modelData.n);
                }
            }

            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        // what the empty list says: reading, failed, or nothing here
        Item {
            anchors.fill: scroller
            visible: root.loading || root.error !== "" || root.shown.length === 0

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 28
                width: parent.width - 40
                spacing: 8

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.error !== "" ? "\u{F0026}" : root.loading ? "\u{F0450}" : "\u{F0770}"
                    font.pixelSize: 26
                    color: root.error !== "" ? Theme.warning : Theme.textMuted
                }

                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.error !== "" ? root.error : root.loading ? (root.isPhone ? "Asking the phone for the folder…" : "Reading the folder…")
                        : root.filterText !== "" ? "Nothing here matches “" + filterBox.text.trim() + "”" : "This folder is empty"
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: root.error !== "" ? Theme.warning : Theme.textMuted
                }

                BarButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.error !== ""
                    implicitHeight: 28
                    icon: "\u{F0450}"
                    text: "Try again"
                    onClicked: root.go(root.path)
                }
            }
        }
    }

    // Strip under the list: transfer progress with Stop, a name box (new folder / rename),
    // actions for ticked lines, or the folder size and New folder when nothing is ticked.
    component PhoneFilesBar: Item {
        id: root

        // "mkdir" or "rename" while the name box shows
        property string mode: ""
        property bool working: false
        property real progress: 0
        property string workText: ""
        property string workNote: ""
        property int picked: 0
        property string pickedText: ""
        property string summary: ""
        // where a copy goes: "to ~/Downloads"; a click goes to that side
        property string destText: ""
        property string doText: "Copy"
        property string doIcon: "\u{F01DA}"
        property bool canOpen: false
        property bool canRename: false
        // a folder is there to make a new folder in (not while it is being read or could not be)
        property bool canMake: true
        // Delete has been clicked once and waits for the second
        property bool armed: false

        signal transfer
        signal openIt
        signal rename
        signal remove
        signal clear
        signal newFolder
        signal stop
        signal destClicked
        signal named(string text)
        signal nameCancelled

        // show the name box with `text` in it; `upTo` characters are selected to type over
        function ask(text, upTo) {
            nameBox.text = text;
            nameBox.focusIn(upTo);
        }

        implicitHeight: 36

        // ── a transfer is running ─────────────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: root.working

            Column {
                anchors.left: parent.left
                anchors.right: stopButton.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                Item {
                    width: parent.width
                    height: 14

                    Label {
                        anchors.left: parent.left
                        anchors.right: workNote.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.workText
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Label {
                        id: workNote

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.workNote
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                WavyBar {
                    width: parent.width
                    height: 10
                    value: root.progress
                    animate: root.working
                }
            }

            BarButton {
                id: stopButton

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 28
                icon: "\u{F04DB}"
                text: "Stop"
                iconColor: Theme.error
                textColor: Theme.error
                onClicked: root.stop()
            }
        }

        // ── a name to type ────────────────────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: !root.working && root.mode !== ""

            PhoneField {
                id: nameBox

                anchors.left: parent.left
                anchors.right: nameOk.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                cancellable: true
                leadIcon: root.mode === "rename" ? "\u{F03EB}" : "\u{F0257}"
                hint: root.mode === "rename" ? "The new name" : "Name of the new folder"
                onAccepted: root.named(text)
                onCancelled: root.nameCancelled()
            }

            BarButton {
                id: nameOk

                anchors.right: nameCancel.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 28
                icon: "\u{F012C}"
                text: root.mode === "rename" ? "Rename" : "Make"
                active: true
                onClicked: root.named(nameBox.text)
            }

            BarButton {
                id: nameCancel

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 28
                icon: "\u{F0156}"
                onClicked: root.nameCancelled()
            }
        }

        // ── ticked lines, or nothing ticked ───────────────────────────────────
        Item {
            anchors.fill: parent
            visible: !root.working && root.mode === ""

            Column {
                anchors.left: parent.left
                anchors.right: actions.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Label {
                    width: parent.width
                    text: root.picked > 0 ? root.pickedText : root.summary
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }

                Label {
                    width: parent.width
                    text: root.destText
                    elide: Text.ElideMiddle
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: destMouse.containsMouse ? Theme.primary : Theme.textMuted

                    MouseArea {
                        id: destMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.destClicked()
                    }
                }
            }

            Row {
                id: actions

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                BarButton {
                    visible: root.picked > 0
                    implicitHeight: 28
                    icon: root.doIcon
                    text: root.doText
                    active: true
                    onClicked: root.transfer()
                }

                BarButton {
                    visible: root.picked > 0 && root.canOpen
                    implicitHeight: 28
                    icon: "\u{F03CC}"
                    text: "Open"
                    tooltip: "Copy it here and open it with this laptop's app for it"
                    onClicked: root.openIt()
                }

                BarButton {
                    visible: root.picked > 0 && root.canRename
                    implicitHeight: 28
                    icon: "\u{F03EB}"
                    text: "Rename"
                    onClicked: root.rename()
                }

                BarButton {
                    visible: root.picked > 0
                    implicitHeight: 28
                    icon: "\u{F01B4}"
                    text: root.armed ? "Sure?" : "Delete"
                    iconColor: root.armed ? Theme.error : Theme.text
                    textColor: root.armed ? Theme.error : Theme.text
                    onClicked: root.remove()
                }

                BarButton {
                    visible: root.picked > 0
                    implicitHeight: 28
                    icon: "\u{F0156}"
                    tooltip: "Untick everything"
                    onClicked: root.clear()
                }

                BarButton {
                    visible: root.picked === 0 && root.canMake
                    implicitHeight: 28
                    icon: "\u{F0257}"
                    text: "New folder"
                    onClicked: root.newFolder()
                }
            }
        }
    }

    // Top switch: phone or laptop. `options` is [{ key, label, icon, badge }]; badge = ticks on that side.
    component PhoneFilesSwitch: Rectangle {
        id: root

        property string value: ""
        property var options: []

        signal picked(string key)

        readonly property real cell: (width - 6) / Math.max(1, options.length)
        readonly property int at: {
            for (let i = 0; i < options.length; i++) {
                if (options[i].key === value)
                    return i;
            }
            return 0;
        }

        implicitWidth: options.length * 116 + 6
        implicitHeight: 30
        radius: height / 2
        color: Theme.tileFill

        // the lit one slides to the chosen side
        Rectangle {
            x: 3 + root.at * root.cell
            y: 3
            width: root.cell
            height: root.height - 6
            radius: height / 2
            color: Theme.primaryContainer

            Behavior on x {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        Repeater {
            model: root.options

            Item {
                id: cell

                required property var modelData
                required property int index
                readonly property bool on: modelData.key === root.value

                x: 3 + index * root.cell
                y: 3
                width: root.cell
                height: root.height - 6

                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: cell.modelData.icon
                        font.pixelSize: 14
                        color: cell.on ? Theme.primaryContainerContent : Theme.text
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: cell.modelData.label
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: cell.on ? Theme.primaryContainerContent : Theme.text
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (cell.modelData.badge ?? "") !== ""
                        width: Math.max(16, badgeText.implicitWidth + 9)
                        height: 16
                        radius: 8
                        color: Theme.primary

                        Label {
                            id: badgeText

                            anchors.centerIn: parent
                            text: cell.modelData.badge ?? ""
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Theme.primaryContent
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(cell.modelData.key)
                }
            }
        }
    }

    // One folder line: tick, icon, name, size, date. Click opens a folder or ticks a file (Shift = range);
    // double click opens a file here. `modelData` is { n, d, s, t }.
    component PhoneFilesRow: Rectangle {
        id: root

        required property var modelData
        required property int index

        property bool picked: false
        // the folder is being read: nothing here answers a click yet
        property bool waiting: false

        readonly property var kind: Kind.kind(modelData.n, modelData.d)
        readonly property color tone: {
            switch (kind.tone) {
            case "folder":
                return Theme.primary;
            case "image":
            case "video":
                return Theme.tertiary;
            case "audio":
                return Theme.secondary;
            case "pdf":
                return Theme.error;
            case "archive":
            case "app":
                return Theme.warning;
            default:
                return Theme.textMuted;
            }
        }

        // ticked (Shift: a range), or a folder/file opened
        signal toggled(bool shift)
        signal opened

        width: parent ? parent.width : 0
        height: 30
        radius: 10
        color: root.picked ? Theme.withAlpha(Theme.primary, 0.18) : rowMouse.containsMouse && !root.waiting ? Theme.tileFillHigh : Theme.tileFill

        Behavior on color {
            ColorAnimation { duration: Theme.fast }
        }

        MouseArea {
            id: rowMouse

            anchors.fill: parent
            enabled: !root.waiting
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: m => {
                if (root.modelData.d)
                    root.opened();
                else
                    root.toggled((m.modifiers & Qt.ShiftModifier) !== 0);
            }
            onDoubleClicked: if (!root.modelData.d) root.opened()
        }

        PhoneFilesTick {
            id: tick

            x: 2
            anchors.verticalCenter: parent.verticalCenter
            level: root.picked ? 1 : 0
            enabled: !root.waiting
            onToggled: shift => root.toggled(shift)
        }

        Icon {
            id: lead

            x: 34
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            text: root.kind.icon
            font.pixelSize: 15
            color: root.tone
        }

        Label {
            anchors.left: lead.right
            anchors.leftMargin: 8
            anchors.right: sizeText.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.modelData.n
            elide: Text.ElideMiddle
            font.pixelSize: 12
            font.weight: root.modelData.d ? Font.DemiBold : Font.Normal
        }

        // folders have no size of their own: an arrow says they open
        Label {
            id: sizeText

            anchors.right: dateText.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 58
            horizontalAlignment: Text.AlignRight
            visible: !root.modelData.d
            text: Kind.size(root.modelData.s)
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Icon {
            anchors.right: sizeText.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.modelData.d
            text: "\u{F0142}"
            font.pixelSize: 14
            color: Theme.textMuted
        }

        Label {
            id: dateText

            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 76
            horizontalAlignment: Text.AlignRight
            text: {
                const d = new Date(root.modelData.t * 1000);
                return Qt.formatDateTime(d, d.getFullYear() === new Date().getFullYear() ? "d MMM, HH:mm" : "d MMM yyyy");
            }
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // Tick box of a row or header. `level`: 0 empty, 1 ticked, 2 some; `toggled` reports Shift.
    component PhoneFilesTick: Item {
        id: root

        property int level: 0

        signal toggled(bool shift)

        implicitWidth: 30
        implicitHeight: 28

        Rectangle {
            anchors.centerIn: parent
            width: 18
            height: 18
            radius: 6
            color: root.level > 0 ? Theme.primary : tickMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.08) : "transparent"
            border.width: root.level > 0 ? 0 : 1.5
            border.color: Theme.withAlpha(Theme.text, tickMouse.containsMouse ? 0.65 : 0.38)

            Behavior on color {
                ColorAnimation { duration: Theme.fast }
            }

            Icon {
                anchors.centerIn: parent
                visible: root.level > 0
                text: root.level === 2 ? "\u{F0374}" : "\u{F012C}"
                font.pixelSize: 13
                color: Theme.primaryContent
            }
        }

        MouseArea {
            id: tickMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: m => root.toggled((m.modifiers & Qt.ShiftModifier) !== 0)
        }
    }

    // A quick place of the Files tab (Download, Camera, Pictures…): a small pill
    // that is lit while its folder is the one shown.
    component PhoneFilesChip: Rectangle {
        id: root

        property string text: ""
        property bool active: false

        signal clicked

        width: label.implicitWidth + 14
        height: 22
        radius: height / 2
        color: root.active ? Theme.primaryContainer : chipMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

        Behavior on color {
            ColorAnimation { duration: Theme.fast }
        }

        Label {
            id: label

            anchors.centerIn: parent
            text: root.text
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: root.active ? Theme.primaryContainerContent : Theme.text
        }

        MouseArea {
            id: chipMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    // Path as clickable pieces (Phone > DCIM > Camera); a long path is cut at its start.
    component PhoneFilesCrumbs: Item {
        id: root

        // [{ label, path }], the root first
        property var items: []

        signal picked(string path)

        implicitHeight: 28
        clip: true

        // the path goes on to the left
        Label {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: strip.x < -1
            text: "…"
            font.pixelSize: 12
            color: Theme.textMuted
        }

        // newest folder first, right to left: what does not fit falls off the left
        Row {
            id: strip

            x: Math.min(0, root.width - strip.width)
            height: parent.height
            layoutDirection: Qt.RightToLeft

            Repeater {
                model: root.items.slice().reverse()

                Row {
                    id: piece

                    required property var modelData
                    required property int index
                    readonly property bool last: index === 0
                    readonly property bool first: index === root.items.length - 1

                    height: root.height
                    // a piece that does not fit whole is not drawn (it keeps its room, so nothing moves)
                    opacity: strip.x + piece.x >= -1 ? 1 : 0

                    Icon {
                        visible: !piece.first
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        text: "\u{F0142}"
                        font.pixelSize: 13
                        color: Theme.textMuted
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: crumb.implicitWidth + 14
                        height: 24
                        radius: 12
                        color: crumbMouse.containsMouse ? Theme.tileFillHigh : "transparent"

                        Label {
                            id: crumb

                            anchors.centerIn: parent
                            text: piece.modelData.label
                            font.pixelSize: 12
                            font.weight: piece.last ? Font.Bold : Font.Medium
                            color: piece.last ? Theme.text : Theme.textMuted
                        }

                        MouseArea {
                            id: crumbMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.picked(piece.modelData.path)
                        }
                    }
                }
            }
        }
    }

    // A column heading of the Files tab's list (Name, Size, Date): a click sorts
    // by it, and the one sorted by shows which way (an arrow).
    component PhoneFilesSort: Item {
        id: root

        property string text: ""
        property bool active: false
        // newest / biggest / Z first
        property bool desc: false
        property bool rightSide: false

        signal clicked

        implicitHeight: 22

        Row {
            anchors.left: root.rightSide ? undefined : parent.left
            anchors.right: root.rightSide ? parent.right : undefined
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.active
                text: root.desc ? "\u{F0140}" : "\u{F0143}"
                font.pixelSize: 12
                color: Theme.primary
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1
                font.capitalization: Font.AllUppercase
                color: root.active ? Theme.primary : headMouse.containsMouse ? Theme.text : Theme.textMuted
            }
        }

        MouseArea {
            id: headMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }
}
