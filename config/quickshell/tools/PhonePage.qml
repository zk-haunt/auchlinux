import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets
import "PhoneFilesKind.js" as Kind

// The Tools card's Phone page (Tools.qml): connection state, how to connect, and tabs Overview, Monitor (PhoneMonitor.qml),
// Files (PhoneFiles.qml), Apps, Privacy, Data, Wi-Fi, ADB (PhoneAdb.qml). Needs adb, but only phone-menu.sh --json (state every few
// seconds) and one script subcommand per button run, each printing a JSON line (also phone-monitor.sh, phone-files.sh, phone-adb.sh).
Column {
    id: root

    // phone-menu.sh --json: state (none, usb-noadb, unauthorized, device, offline…),
    // serial, usb, wifi, lastWifi, mirroring, floating, webcam, maker, model,
    // android, sdk, patch, build, battery{level,charge,temp},
    // storage{totalKb,usedKb,pct}, unencrypted, clam, name
    property var info: ({})
    property string tab: "overview"
    // the last answer of a button, shown under the header
    property string note: ""
    property string noteKind: "info"
    // the button waiting for its second click
    property string confirm: ""
    property string copied: ""
    property string wifiMore: ""
    property var found: null
    property bool finding: false
    // the pairing popup's IP:port, found on the network while "Pair a new
    // phone" is open; "" until then
    property string pairFound: ""
    // how "Pair a phone" pairs: "qr" (the phone scans a code; the default)
    // or "code" (the popup's address and six-digit code)
    property string pairWay: "qr"
    // the QR code's picture while one is up, and what went wrong with it
    property string qrImage: ""
    property string qrNote: ""
    // which steps "Connect a phone" shows: "wifi" (the default) or "usb"
    property string connectWay: "wifi"

    // apps
    property var apps: []
    property string appsGroup: "third"

    // ── "What is this?" (AI) ──────────────────────────────────────────────
    // An app's package and label go to Gemini if a key is saved (Settings → Services → AI), else the chat model;
    // answers are cached in ~/.cache/auch/phone-ai.json.
    // pkg → { text, verdict: "yes" | "caution" | "no" | "" }
    property var aiNotes: ({})
    property string aiOpen: ""
    property string aiAsking: ""
    readonly property bool aiReady: Prefs.phoneAi && Prefs.aiPolicy !== "no"
        && (AiChat.keysSaved.gemini || (AiChat.model !== "" && (Prefs.aiPolicy !== "local" || AiChat.provider === "ollama")))

    function explain(app) {
        if (aiOpen === app.pkg) {
            aiOpen = "";
            return;
        }
        aiOpen = app.pkg;
        if (aiNotes[app.pkg] || aiProc.running)
            return;
        const gemini = AiChat.keysSaved.gemini && Prefs.aiPolicy !== "local";
        const req = {
            provider: gemini ? "gemini" : AiChat.provider,
            model: gemini ? "gemini-2.5-flash-lite" : AiChat.model,
            base_url: AiChat.openaiUrl,
            temperature: 0.2,
            system: "You explain Android packages to someone cleaning up their own phone. Be brief, plain and accurate; say so when you are not sure.",
            tools: false,
            messages: [{ role: "user", content: "Android package " + app.pkg + " (shown as \"" + app.name + "\"). In two or three short sentences: what it is, who makes it and what breaks without it. Then a last line that is exactly one of: Safe to remove: Yes / Safe to remove: Caution / Safe to remove: No (for an ordinary phone; disabling is reversible)." }]
        };
        aiAsking = app.pkg;
        aiReply = "";
        aiProc.running = true;
        aiProc.write(JSON.stringify(req) + "\n");
    }

    property string aiReply: ""

    function aiDone(err) {
        const pkg = aiAsking;
        let text = err ? "Couldn't ask: " + err : aiReply.trim();
        let verdict = "";
        const m = /safe to remove:\s*(yes|caution|no)/i.exec(text);
        if (m) {
            verdict = m[1].toLowerCase();
            text = text.replace(/\**\s*safe to remove:.*$/i, "").trim() + "\nSafe to remove: " + m[1][0].toUpperCase() + m[1].slice(1).toLowerCase();
        }
        const n = Object.assign({}, aiNotes);
        n[pkg] = { text: text.replace(/[*_`#]/g, ""), verdict: verdict };
        aiNotes = n;
        aiAsking = "";
        if (!err)
            aiCache.setText(JSON.stringify(n));
    }

    Process {
        id: aiProc
        command: [AiChat.script, "chat"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let r = {};
                try {
                    r = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (r.text)
                    root.aiReply += r.text;
                else if (r.error)
                    root.aiDone(r.error);
                else if (r.done)
                    root.aiDone("");
            }
        }
    }

    // Saved networks (phone-wifi.sh, through phone-menu.sh wifi-save and
    // wifi-restore): how far it got, in the note while it runs
    property string wifiProgress: ""
    readonly property bool wifiNetsBusy: job.running && (job.kind === "wifi-save" || job.kind === "wifi-restore")

    onWifiNetsBusyChanged: if (!wifiNetsBusy) wifiProgress = ""

    FileView {
        id: wifiProgressFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/auch-phone-wifi"
        printErrors: false
        onLoaded: if (root.wifiNetsBusy) root.wifiProgress = text().trim()
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.wifiNetsBusy
        onTriggered: wifiProgressFile.reload()
    }

    FileView {
        id: aiCache
        path: Paths.home + "/.cache/auch/phone-ai.json"
        printErrors: false
        onLoaded: {
            try {
                root.aiNotes = JSON.parse(aiCache.text());
            } catch (e) {}
        }
    }
    property bool appsLoading: false
    property int appsPage: 0
    // privacy
    property var priv: null
    property bool privLoading: false
    // the Safety tab (phone-menu.sh safety-json): who could be watching
    property var safety: null
    property bool safetyLoading: false
    // the Connections tab (conns-json): who the phone talks to; whois answers
    // by address ({ ip: { org, country } }), those being asked, and those waiting
    property var conns: null
    property bool connsLoading: false
    property bool connsLocal: false
    property var whois: ({})
    property var whoisAsking: ({})
    property var whoisWaiting: []
    // the Nuke tab (tweaks-json): adb-phone's Nuke Phone, one step at a time
    property var tweaks: null
    property bool tweaksLoading: false
    // the phone's data: read, shown, never saved
    property string dataKind: ""
    property var dataRows: []
    property string dataTitle: ""
    property bool dataLoading: false
    property int dataPage: 0

    // it shows: in the tools card, or in the panel on the right (PhonePanel.qml
    // sets its own)
    property bool live: visible && Bus.showing("hub")
    readonly property string link: info.state ?? "none"
    readonly property bool device: link === "device"
    readonly property bool busy: job.running
    // a page of the app list, and how tall the list may be before it scrolls
    // (the panel on the right gives it more room)
    readonly property int perApps: 40
    property real listRoom: 7 * 42
    // rows a page of the Data tab (the Phone app window shows more)
    property int perData: 8
    // the Data tab's search: rows with these letters only
    property string dataFilter: ""
    readonly property var dataShown: {
        const f = dataFilter.trim().toLowerCase();
        return f ? dataRows.filter(r => r.toLowerCase().includes(f)) : dataRows;
    }
    onDataFilterChanged: dataPage = 0
    readonly property var battery: info.battery ?? ({ level: -1, charge: "", temp: 0 })
    readonly property var storage: info.storage ?? ({ totalKb: 0, usedKb: 0, pct: 0 })
    readonly property color batteryColor: battery.level < 0 ? Theme.textMuted : battery.level <= 15 ? Theme.error : battery.level <= 30 ? Theme.warning : Theme.success
    // the name the owner gave the phone, else its maker and model
    readonly property string phoneName: info.name || [info.maker, info.model].filter(s => s).join(" ")
    // Disconnect was pressed: the page doesn't connect the phone again by
    // itself until a connect button is, or the page is opened again
    property bool autoPaused: false
    // the offer to move a phone on the cable to Wi-Fi was waved away (or
    // done) while the page shows
    property bool goWifiDone: false
    readonly property var views: ["overview", "monitor", "files", "apps", "privacy", "safety", "net", "tweaks", "data", "wifi", "adb"]
    readonly property string view: device ? tab : "wifi"

    // The state in words, and its colour.
    readonly property var reach: device ? (info.mirroring ? ["Mirroring", Theme.success] : info.webcam ? ["Webcam on", Theme.success] : ["Connected", Theme.success])
        : link === "unauthorized" ? ["Allow on the phone", Theme.warning]
        : link === "usb-noadb" ? ["Can't reach it", Theme.warning]
        : link === "none" ? ["No phone", Theme.textMuted]
        : ["Phone is " + link, Theme.warning]

    signal back

    spacing: 12

    function copy(text) {
        if (!text)
            return;
        Quickshell.clipboardText = text;
        root.copied = text;
        copiedTimer.restart();
    }

    function say(text, kind) {
        note = text;
        noteKind = kind || "info";
        noteTimer.restart();
    }

    // A risky button asks twice: the first click arms it for a few seconds (and
    // may explain), the second does it.
    function sure(key, explain) {
        if (confirm === key) {
            confirm = "";
            return true;
        }
        confirm = key;
        confirmTimer.restart();
        if (explain)
            say(explain, "info");
        return false;
    }

    // The age of the security patch in whole months, or -1.
    function patchAge(patch) {
        const t = Date.parse(patch);
        return isNaN(t) ? -1 : Math.floor((Date.now() - t) / (30.44 * 86400000));
    }

    function run(args, kind) {
        if (job.running)
            return;
        if (["wifi-disconnect", "wifi-forget"].includes(args[0]))
            root.autoPaused = true;
        else if (["wifi-connect", "wifi-pair", "wifi-reconnect", "wifi-switch", "wifi-switch-tls"].includes(args[0]))
            root.autoPaused = false;
        job.kind = kind;
        job.command = [Paths.script("phone/phone-menu.sh")].concat(args);
        job.running = true;
    }

    // A new QR code for the phone to scan (the old one, if any, is dropped).
    function qrStart() {
        root.qrImage = "";
        root.qrNote = "";
        if (!qrStartJob.running)
            qrStartJob.running = true;
    }

    // The pairing panel's QR code is up exactly while it shows.
    function qrFollow() {
        if (root.live && root.wifiMore === "pair" && root.pairWay === "qr" && !root.device) {
            if (root.qrImage === "")
                qrStart();
        } else if (root.qrImage !== "") {
            root.qrImage = "";
            qrStopJob.running = true;
        }
    }

    onWifiMoreChanged: qrFollow()
    onPairWayChanged: qrFollow()

    function finished(kind, r) {
        say(r.msg || "", r.ok ? "ok" : "bad");
        if (kind === "go-wifi" && r.ok) {
            goWifiDone = true;
            say((r.msg || "Connected over Wi-Fi") + ". You can unplug the cable: it stays connected.", "ok");
        }
        if (r.suggest)
            addrInput.text = r.suggest;
        if (r.need === "pair")
            wifiMore = "pair";
        if (kind === "app")
            loadApps();
        else if (kind === "privacy")
            loadPrivacy();
        else if (kind === "safety")
            loadSafety();
        else if (kind === "tweaks")
            loadTweaks();
        stateJob.running = true;
    }

    function load(proc, args) {
        if (proc.running)
            return false;
        proc.command = [Paths.script("phone/phone-menu.sh")].concat(args);
        proc.running = true;
        return true;
    }

    function loadApps() {
        if (load(appsJob, ["apps-json", appsGroup]))
            appsLoading = true;
    }

    function loadPrivacy() {
        if (load(privJob, ["privacy-json"]))
            privLoading = true;
    }

    function loadSafety() {
        if (load(safetyJob, ["safety-json"]))
            safetyLoading = true;
    }

    function loadConns() {
        if (Object.keys(whois).length === 0 && !whoisKnownJob.running)
            whoisKnownJob.running = true;
        if (load(connsJob, ["conns-json"]))
            connsLoading = true;
    }

    // one address's owner, asked once (phone-menu.sh who-is keeps the answer)
    function lookup(ip) {
        if (whois[ip] || whoisAsking[ip] || whoisWaiting.includes(ip))
            return;
        whoisWaiting = whoisWaiting.concat([ip]);
        nextWhois();
    }
    function nextWhois() {
        if (whoisJob.running || whoisWaiting.length === 0)
            return;
        const ip = whoisWaiting[0];
        whoisWaiting = whoisWaiting.slice(1);
        const a = Object.assign({}, whoisAsking);
        a[ip] = true;
        whoisAsking = a;
        whoisJob.ip = ip;
        whoisJob.command = [Paths.script("phone/phone-menu.sh"), "who-is", ip];
        whoisJob.running = true;
    }

    function loadTweaks() {
        if (load(tweaksJob, ["tweaks-json"]))
            tweaksLoading = true;
    }

    function loadData(kind) {
        if (dataJob.running)
            return;
        dataKind = kind;
        dataRows = [];
        dataPage = 0;
        dataSearch.text = "";
        dataLoading = true;
        load(dataJob, ["data-json", kind]);
    }

    // Opening a section loads what it lists.
    function enter() {
        if (!live || !device)
            return;
        if (tab === "apps" && apps.length === 0)
            loadApps();
        else if (tab === "privacy")
            loadPrivacy();
        else if (tab === "safety" && !safety)
            loadSafety();
        else if (tab === "net")
            loadConns();
        else if (tab === "tweaks")
            loadTweaks();
    }

    onTabChanged: {
        confirm = "";
        enter();
    }
    onDeviceChanged: {
        enter();
        qrFollow();
    }

    // A page shown again starts afresh. The phone's data is forgotten at once,
    // and the adb server is let go when nothing else needs it.
    onLiveChanged: if (live) {
        takeMove();
        if (Prefs.phoneAi)
            AiChat.checkKeys();
    } else {
        tab = "overview";
        confirm = "";
        note = "";
        wifiMore = "";
        found = null;
        apps = [];
        priv = null;
        safety = null;
        conns = null;
        tweaks = null;
        whoisWaiting = [];
        dataKind = "";
        dataRows = [];
        appsPage = 0;
        autoPaused = false;
        goWifiDone = false;
        qrFollow();
        // moving to the window or back: the page it goes to needs the server
        if (Tools.phoneMoving === "")
            releaseJob.running = true;
    }
    // a window or panel made for the move starts live: no change to see
    Component.onCompleted: if (live) takeMove()

    // ── As a window, or back in its place ─────────────────────────────────
    // (Tools.phoneToWindow: the button after "Connected" in the header, Ctrl+D)
    // in apps/PhoneApp.qml's window
    property bool inWindow: false
    // the window is where it always opens (Settings → Appearance): no back
    readonly property bool canMove: !inWindow || Prefs.phonePlace !== "window"

    function takeMove() {
        if (Tools.phoneMoving === "")
            return;
        tab = Tools.phoneMoving;
        Tools.phoneMoving = "";
    }

    function move() {
        if (inWindow)
            Tools.phoneFromWindow(tab);
        else
            Tools.phoneToWindow(tab);
    }

    Shortcut {
        sequence: "Ctrl+D"
        enabled: root.live && root.canMove
        onActivated: root.move()
    }

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: stateJob
        command: [Paths.script("phone/phone-menu.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 5000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!stateJob.running) stateJob.running = true
    }

    Process {
        id: releaseJob
        command: [Paths.script("phone/phone-menu.sh"), "release"]
    }

    Process {
        id: appsJob
        onRunningChanged: if (!running) root.appsLoading = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok && r.group === root.appsGroup)
                        root.apps = r.apps;
                    else if (!r.ok)
                        root.say(r.msg, "bad");
                } catch (e) {}
            }
        }
    }

    Process {
        id: privJob
        onRunningChanged: if (!running) root.privLoading = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok)
                        root.priv = r;
                } catch (e) {}
            }
        }
    }

    Process {
        id: connsJob
        onRunningChanged: if (!running) root.connsLoading = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (!r.ok) {
                        root.say(r.msg || "Couldn't read the connections", "bad");
                        return;
                    }
                    root.conns = r;
                    // looked up by themselves when that's on (Prefs.phoneWhoisAuto)
                    if (Prefs.phoneWhoisAuto)
                        for (const c of r.conns)
                            if (c.where === "internet")
                                root.lookup(c.ip);
                } catch (e) {}
            }
        }
    }
    // a fresh list every few seconds while the tab shows
    Timer {
        interval: 6000
        repeat: true
        running: root.live && root.view === "net"
        onTriggered: root.loadConns()
    }
    Process {
        id: whoisJob
        property string ip: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const a = Object.assign({}, root.whoisAsking);
                delete a[whoisJob.ip];
                root.whoisAsking = a;
                try {
                    const r = JSON.parse(text);
                    const w = Object.assign({}, root.whois);
                    w[whoisJob.ip] = r.ok ? { org: r.org, country: r.country } : { org: "", country: "", failed: r.msg || "No answer" };
                    root.whois = w;
                } catch (e) {}
                Qt.callLater(root.nextWhois);
            }
        }
    }
    Process {
        id: whoisKnownJob
        command: [Paths.script("phone/phone-menu.sh"), "whois-known"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.whois = Object.assign(JSON.parse(text).known ?? {}, root.whois);
                } catch (e) {}
            }
        }
    }
    Process {
        id: tweaksJob
        onRunningChanged: if (!running) root.tweaksLoading = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok)
                        root.tweaks = r;
                    else
                        root.say(r.msg || "Couldn't read it", "bad");
                } catch (e) {}
            }
        }
    }

    Process {
        id: safetyJob
        onRunningChanged: if (!running) root.safetyLoading = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok)
                        root.safety = r;
                    else
                        root.say(r.msg || "Couldn't read it", "bad");
                } catch (e) {}
            }
        }
    }

    Process {
        id: dataJob
        onRunningChanged: if (!running) root.dataLoading = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok) {
                        root.dataRows = r.rows;
                        root.dataTitle = r.title;
                    } else {
                        root.dataKind = "";
                        root.say(r.msg, "bad");
                    }
                } catch (e) {}
            }
        }
    }

    // A phone paired before connects by itself: every few seconds while the
    // page shows and no phone is there (phone-menu.sh wifi-auto: its last
    // address, else whichever phone announces Wireless debugging here). Quiet
    // unless it connects.
    Timer {
        interval: 6000
        repeat: true
        triggeredOnStart: true
        running: root.live && !root.device && root.wifiMore !== "pair" && !root.autoPaused
        onTriggered: if (!autoJob.running && !job.running) autoJob.running = true
    }

    Process {
        id: autoJob
        command: [Paths.script("phone/phone-menu.sh"), "wifi-auto"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok) {
                        root.say(r.msg, "ok");
                        stateJob.running = true;
                    }
                } catch (e) {}
            }
        }
    }

    // Pairing by QR code (phone-menu.sh qr-start, qr-wait, qr-stop): the
    // phone scans it in Wireless debugging, Pair device with QR code; the
    // script sees it announce itself, pairs and connects. A code lasts three
    // minutes, then a new one takes its place.
    Process {
        id: qrStartJob
        command: [Paths.script("phone/phone-menu.sh"), "qr-start"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok)
                        root.qrImage = r.image;
                    else
                        root.qrNote = r.msg;
                } catch (e) {}
            }
        }
    }

    Process {
        id: qrStopJob
        command: [Paths.script("phone/phone-menu.sh"), "qr-stop"]
    }

    Timer {
        interval: 2000
        repeat: true
        running: root.live && root.wifiMore === "pair" && root.pairWay === "qr" && root.qrImage !== "" && !root.device
        onTriggered: if (!qrWaitJob.running) qrWaitJob.running = true
    }

    Process {
        id: qrWaitJob
        command: [Paths.script("phone/phone-menu.sh"), "qr-wait"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.state === "waiting" || root.qrImage === "")
                        return;
                    if (r.state === "expired" || r.state === "none") {
                        root.qrStart();
                    } else if (r.state === "failed") {
                        root.qrImage = "";
                        root.qrNote = r.msg;
                    } else {
                        // connected, or paired and wanting the address
                        root.qrImage = "";
                        root.wifiMore = "";
                        root.say(r.msg, r.state === "connected" ? "ok" : "info");
                        stateJob.running = true;
                    }
                } catch (e) {}
            }
        }
    }

    // While "Pair a new phone" is open: the phone's pairing popup announces
    // itself on the network, so its address fills in and only the code is
    // left to type (some networks block that: then it's typed).
    Timer {
        interval: 2500
        repeat: true
        triggeredOnStart: true
        running: root.live && root.wifiMore === "pair" && root.pairWay === "code" && !root.device
        onTriggered: if (!pairFindJob.running) pairFindJob.running = true
        onRunningChanged: if (!running) root.pairFound = ""
    }

    Process {
        id: pairFindJob
        command: [Paths.script("phone/phone-menu.sh"), "wifi-pair-find"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const f = JSON.parse(text).found[0] ?? "";
                    // fill it in unless something else was typed there
                    if (f !== "" && f !== root.pairFound && (pairAddr.text === "" || pairAddr.text === root.pairFound)) {
                        pairAddr.text = f;
                        pairCode.forceInput();
                    }
                    root.pairFound = f;
                } catch (e) {}
            }
        }
    }

    Process {
        id: findJob
        command: [Paths.script("phone/phone-menu.sh"), "wifi-find"]
        onRunningChanged: root.finding = running
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.found = JSON.parse(text).found;
                    if (root.found.length === 0)
                        root.say("No phone is announcing Wireless debugging here. Is it switched on in Developer options? Some networks block it: type the address instead.", "info");
                } catch (e) {}
            }
        }
    }

    // The buttons' scripts: each prints one JSON line.
    Process {
        id: job

        property string kind: ""

        stdout: StdioCollector {
            onStreamFinished: {
                let r = { ok: false, msg: "The script gave no answer" };
                try {
                    r = JSON.parse(text);
                } catch (e) {}
                root.finished(job.kind, r);
            }
        }
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copied = ""
    }

    Timer {
        id: confirmTimer
        interval: 5000
        onTriggered: root.confirm = ""
    }

    Timer {
        id: noteTimer
        interval: 12000
        onTriggered: root.note = ""
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Phone"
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
                color: root.reach[1]
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.reach[0]
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.reach[1]
            }

            // the page as a window of its own, or back in its place (lit in
            // the window), as the AI sidebar's top corner button
            Rectangle {
                id: moveButton

                visible: root.canMove
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                radius: Theme.pill(height)
                color: root.inWindow ? Theme.secondaryContainer : moveArea.containsMouse ? Theme.tileFillHigh : "transparent"

                Icon {
                    anchors.centerIn: parent
                    text: "\u{F03CC}"
                    font.pixelSize: 14
                    color: root.inWindow ? Theme.secondaryContainerContent : moveArea.containsMouse ? Theme.text : Theme.textMuted
                }

                MouseArea {
                    id: moveArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.move()
                }

                Tooltip {
                    target: moveButton
                    hovered: moveArea.containsMouse
                    text: !root.inWindow ? "As a window (Ctrl+D)"
                        : Prefs.phonePlace === "center" ? "Back in the tools card (Ctrl+D)" : "Back on the right (Ctrl+D)"
                }
            }
        }
    }

    // ── The phone ─────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 86
        radius: 20
        color: Theme.tileFill

        Rectangle {
            id: disc

            x: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 50
            height: 50
            radius: 25
            color: root.device ? Theme.primaryContainer : root.link === "none" ? Theme.tileFillHigh : Theme.errorContainer

            Icon {
                anchors.centerIn: parent
                text: root.link === "unauthorized" ? "\u{F08EE}" : root.link === "none" ? "\u{F0950}" : root.info.mirroring ? "\u{F0989}" : "\u{F011C}"
                font.pixelSize: 24
                color: root.device ? Theme.primaryContainerContent : root.link === "none" ? Theme.textMuted : Theme.errorContainerContent
            }
        }

        Column {
            anchors.left: disc.right
            anchors.leftMargin: 14
            anchors.right: disconnectButton.visible ? disconnectButton.left : batteryChip.visible ? batteryChip.left : parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Label {
                width: parent.width
                text: root.device ? (root.phoneName || "Android phone")
                    : root.link === "unauthorized" ? "Waiting for you to allow it"
                    : root.link === "usb-noadb" ? "Phone found, adb can't reach it"
                    : root.link === "none" ? "No phone connected" : "Phone is " + root.link
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: root.device ? ["Android " + (root.info.android || "?"), root.info.wifi ? "Wi-Fi" : "USB", root.info.name ? [root.info.maker, root.info.model].filter(s => s).join(" ") : ""].filter(s => s).join(" · ")
                    : root.link === "unauthorized" ? "Unlock the phone and tap Allow on the USB debugging prompt"
                    : root.link === "usb-noadb" ? "Unplug and replug it, unlocked"
                    : root.link === "none" ? "Turn on Wireless debugging on the phone, or plug it in with USB debugging on" : "Unplug and replug it, or restart the phone"
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        // over Wi-Fi: let it go (a cable is let go by unplugging it)
        BarButton {
            id: disconnectButton

            anchors.right: batteryChip.visible ? batteryChip.left : parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            visible: root.device && root.info.wifi
            implicitHeight: 32
            icon: "\u{F05AA}"
            text: "Disconnect"
            tooltip: "Disconnect from the phone. Wireless debugging stays on: Reconnect, or open this page again, to connect"
            onClicked: root.run(["wifi-disconnect"], "wifi")
        }

        Rectangle {
            id: batteryChip

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            visible: root.device && root.battery.level >= 0
            width: batteryRow.implicitWidth + 22
            height: 32
            radius: 16
            color: Theme.withAlpha(root.batteryColor, 0.16)

            Row {
                id: batteryRow

                anchors.centerIn: parent
                spacing: 5

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0079}"
                    font.pixelSize: 13
                    color: root.batteryColor
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.battery.level + "%" + (root.battery.charge === "charging" ? " ⚡" : "")
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
            }
        }
    }

    // ── A phone on the cable: offer Wi-Fi ─────────────────────────────────
    // One tap turns Wireless debugging on through the cable (already trusted, no code) and connects over Wi-Fi;
    // after that the phone reconnects by itself (phone-menu.sh wifi-switch-tls).
    Rectangle {
        width: parent.width
        height: offerRow.implicitHeight + 24
        radius: 18
        // Android 11 and newer: older phones have no encrypted Wireless
        // debugging (the Wi-Fi tab still offers them the old way)
        visible: root.device && root.info.usb && !root.info.wifi && root.info.sdk >= 30 && !root.goWifiDone
        color: Theme.withAlpha(Theme.primary, 0.12)

        Row {
            id: offerRow

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 28
            spacing: 12

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F05A9}"
                font.pixelSize: 22
                color: Theme.primary
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 34 - goWifiButton.width - laterButton.width - 36
                spacing: 2

                Label {
                    width: parent.width
                    text: "Use it over Wi-Fi from now on"
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }

                Label {
                    width: parent.width
                    text: "No code: the cable has already let this laptop in. If the phone asks to allow wireless debugging on this network, tap Allow."
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            BarButton {
                id: goWifiButton

                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 30
                icon: "\u{F05A9}"
                text: root.busy && job.kind === "go-wifi" ? "Switching…" : "Switch"
                active: true
                onClicked: root.run(["wifi-switch-tls"], "go-wifi")
            }

            BarButton {
                id: laterButton

                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 30
                icon: "\u{F0156}"
                tooltip: "Not now"
                onClicked: root.goWifiDone = true
            }
        }
    }

    // ── What a button just said ───────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: noteText.implicitHeight + 18
        visible: root.note !== "" || root.busy
        radius: 14
        color: Theme.withAlpha(root.noteKind === "bad" ? Theme.error : root.noteKind === "ok" ? Theme.success : Theme.warning, 0.14)

        Label {
            id: noteText

            x: 14
            width: parent.width - 28
            anchors.verticalCenter: parent.verticalCenter
            text: root.busy ? (root.wifiNetsBusy && root.wifiProgress !== "" ? root.wifiProgress : "Working…") : root.note
            wrapMode: Text.Wrap
            font.pixelSize: 11
            font.weight: Font.Normal
        }
    }

    // ── Gemini for the "?" answers: where to get a key, and a field for it ──
    Rectangle {
        width: parent.width
        height: geminiCol.implicitHeight + 20
        radius: 14
        color: Theme.tileFill
        border.width: 1
        border.color: Theme.withAlpha(Theme.primary, 0.35)
        visible: root.device && Prefs.phoneAi && Prefs.phoneGeminiHint && !AiChat.keysSaved.gemini && Prefs.aiPolicy !== "local"
            && ["apps", "safety", "tweaks"].includes(root.view)

        Column {
            id: geminiCol

            x: 12
            y: 10
            width: parent.width - 24
            spacing: 8

            Item {
                width: parent.width
                height: geminiText.implicitHeight

                Label {
                    id: geminiText
                    width: parent.width - 30
                    wrapMode: Text.Wrap
                    text: "The ? answers come from " + (AiChat.model ? "the AI sidebar's model (" + AiChat.model + ")" : "the AI sidebar's model") + ". Gemini answers better and is free: get a key at aistudio.google.com/api-keys (sign in with Google, Create API key), then paste it here. It goes into the keyring, not a file; only an app's name is ever sent."
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                BarButton {
                    anchors.right: parent.right
                    implicitHeight: 24
                    icon: "\u{F0156}"
                    tooltip: "Hide this (Settings → Services → API keys has it too)"
                    onClicked: Prefs.phoneGeminiHint = false
                }
            }

            Row {
                width: parent.width
                spacing: 6

                BarButton {
                    id: getKey
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 30
                    icon: "\u{F0339}"
                    text: "Get a key"
                    tooltip: "Opens aistudio.google.com/api-keys in your browser"
                    onClicked: Quickshell.execDetached(["xdg-open", "https://aistudio.google.com/api-keys"])
                }

                PhoneField {
                    id: geminiKey
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - getKey.width - saveKey.width - 12
                    hint: "Paste the key, then Enter"
                    echoMode: TextInput.Password
                    onAccepted: saveKey.clicked(Qt.LeftButton)
                }

                BarButton {
                    id: saveKey
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 30
                    icon: "\u{F0193}"
                    text: "Save"
                    active: geminiKey.text.trim() !== ""
                    onClicked: {
                        const k = geminiKey.text.trim();
                        if (!k)
                            return;
                        AiChat.setKey("gemini", k);
                        geminiKey.text = "";
                        root.say("Gemini key saved in the keyring: the ? answers come from Gemini now", "ok");
                    }
                }
            }
        }
    }

    // ── Sections ──────────────────────────────────────────────────────────
    // A tidy grid of equal cells (after adb-phone's two rows of tabs): one row
    // in the wide app window, two in the panel and the tools card.
    Rectangle {
        width: parent.width
        height: tabGrid.implicitHeight + 8
        radius: 14
        color: Theme.tileFill
        visible: root.device

        Grid {
            id: tabGrid

            readonly property var tabs: [["overview", "Overview"], ["monitor", "Monitor"], ["files", "Files"], ["apps", "Apps"], ["privacy", "Privacy"], ["safety", "Safety"],
                ["net", "Connections"], ["tweaks", "Nuke"], ["data", "Data"], ["wifi", "Wi-Fi"], ["adb", "ADB"]]
            readonly property real cell: (width - (columns - 1) * spacing) / columns

            x: 4
            y: 4
            width: parent.width - 8
            columns: width >= 900 ? tabs.length : 6
            spacing: 2

            Repeater {
                model: tabGrid.tabs

                Rectangle {
                    id: tabCell

                    required property var modelData
                    readonly property bool on: root.tab === modelData[0]

                    width: tabGrid.cell
                    height: 28
                    radius: 10
                    color: on ? Theme.primaryContainer : tabMouse.containsMouse ? Theme.tileFillHigh : "transparent"

                    Behavior on color {
                        ColorAnimation { duration: Theme.fast }
                    }

                    Label {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        text: tabCell.modelData[1]
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: tabCell.on ? Font.Bold : Font.Normal
                        color: tabCell.on ? Theme.primaryContainerContent : Theme.text
                    }

                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.tab = tabCell.modelData[0]
                    }
                }
            }
        }
    }

    // How to connect one: the steps, with the one that is next lit.
    Rectangle {
        width: parent.width
        height: stepsColumn.implicitHeight + 28
        radius: 18
        color: Theme.tileFill
        // out of the way while a phone is being paired
        visible: !root.device && root.wifiMore !== "pair"

        Column {
            id: stepsColumn

            x: 16
            y: 14
            width: parent.width - 32
            spacing: 8

            // the title, and over Wi-Fi or with a cable
            Item {
                width: parent.width
                height: 22

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Connect a phone"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                    font.capitalization: Font.AllUppercase
                    color: Theme.textMuted
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Repeater {
                        model: [["wifi", "\u{F05A9}", "Wi-Fi"], ["usb", "\u{F0553}", "Cable"]]

                        BarButton {
                            required property var modelData
                            implicitHeight: 22
                            icon: modelData[1]
                            text: modelData[2]
                            active: root.connectWay === modelData[0]
                            onClicked: root.connectWay = modelData[0]
                        }
                    }
                }
            }

            Repeater {
                // done: how many steps are certainly behind us (a phone paired
                // over Wi-Fi before has only Wireless debugging left to do)
                readonly property int done: root.connectWay === "wifi" ? (root.info.lastWifi ? 3 : 0) : root.link === "unauthorized" ? 3 : root.link === "none" ? 0 : 2
                // the step to do now is lit
                readonly property bool lit: root.connectWay === "wifi" ? done > 0 : root.link !== "none"
                id: steps
                model: root.connectWay === "wifi" ? [
                    ["Turn on Developer options", "Settings, About phone, tap Build number 7 times"],
                    ["Turn on Wireless debugging", "Developer options; same Wi-Fi as this laptop. Its Quick Settings tile is quicker"],
                    ["Pair it once", "Pair a phone, below: the phone scans a QR code"],
                    ["Then it connects by itself", "Whenever this page is open and Wireless debugging is on"]
                ] : [
                    ["Turn on Developer options", "Settings, About phone, tap Build number 7 times"],
                    ["Switch on USB debugging", "Settings, Developer options, USB debugging"],
                    ["Plug the phone in", "A data cable, with the phone unlocked"],
                    ["Allow this laptop", "Tap Allow on \"Allow USB debugging?\" and tick Always allow"]
                ]

                Row {
                    id: step

                    required property var modelData
                    required property int index

                    width: stepsColumn.width
                    spacing: 12

                    Rectangle {
                        width: 22
                        height: 22
                        radius: 11
                        color: step.index < steps.done ? Theme.success : step.index === steps.done && steps.lit ? Theme.warning : Theme.tileFillHigh

                        Label {
                            anchors.centerIn: parent
                            text: step.index < steps.done ? "✓" : step.index + 1
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: step.index <= steps.done && steps.lit ? Theme.primaryContent : Theme.text
                        }
                    }

                    Column {
                        width: parent.width - 34
                        spacing: 1

                        Label {
                            width: parent.width
                            text: step.modelData[0]
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }

                        Label {
                            width: parent.width
                            text: step.modelData[1]
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }
    }

    // ── Overview ──────────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.view === "overview"

        Grid {
            columns: 2
            spacing: 8

            Repeater {
                model: {
                    const age = root.patchAge(root.info.patch || "");
                    return [
                        { title: "Battery", value: root.battery.level >= 0 ? root.battery.level + "%" : "unknown", note: [root.battery.charge, root.battery.temp ? Math.round(root.battery.temp) + "°C" : ""].filter(s => s).join(" · ") || "no reading", copy: "", icon: "\u{F0079}", bad: root.battery.level >= 0 && root.battery.level <= 15 },
                        { title: "Android", value: (root.info.android || "?") + " · API " + (root.info.sdk || "?"), note: root.info.build || "", copy: root.info.build, icon: "\u{F0032}", bad: false },
                        { title: "Security patch", value: root.info.patch || "unknown", note: age < 0 ? "" : age < 1 ? "this month" : age >= 12 ? age + " months old: out of date" : age + " months old", copy: root.info.patch, icon: "\u{F0483}", bad: age >= 12 },
                        { title: "Connection", value: root.info.wifi ? "Wi-Fi" : "USB cable", note: root.info.unencrypted ? "unencrypted: others on the network can read it" : root.info.wifi ? "encrypted" : (root.info.serial || ""), copy: root.info.serial, icon: root.info.wifi ? "\u{F05A9}" : "\u{F0950}", bad: root.info.unencrypted }
                    ];
                }

                Rectangle {
                    id: fact

                    required property var modelData

                    width: (root.width - 8) / 2
                    height: 56
                    radius: 16
                    color: factMouse.containsMouse && modelData.copy ? Theme.tileFillHigh : Theme.tileFill

                    Icon {
                        id: factIcon

                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: fact.modelData.icon
                        font.pixelSize: 17
                        color: fact.modelData.bad ? Theme.error : Theme.primary
                    }

                    Column {
                        anchors.left: factIcon.right
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Label {
                            text: fact.modelData.title
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                            font.capitalization: Font.AllUppercase
                            color: Theme.textMuted
                        }

                        Label {
                            width: parent.width
                            text: root.copied !== "" && root.copied === fact.modelData.copy ? "Copied" : fact.modelData.value
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: fact.modelData.bad ? Theme.error : Theme.text
                        }

                        Label {
                            width: parent.width
                            text: fact.modelData.note
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: fact.modelData.bad ? Theme.error : Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: factMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: fact.modelData.copy ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.copy(fact.modelData.copy)
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 68
            radius: 16
            color: Theme.tileFill

            Icon {
                id: storageIcon

                x: 14
                y: 14
                text: "\u{F02CA}"
                font.pixelSize: 17
                color: root.storage.pct >= 90 ? Theme.error : Theme.primary
            }

            Column {
                anchors.left: storageIcon.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: 10
                spacing: 1

                Label {
                    text: "Storage"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                    font.capitalization: Font.AllUppercase
                    color: Theme.textMuted
                }

                Label {
                    width: parent.width
                    text: root.storage.totalKb > 0 ? Kind.size(root.storage.usedKb * 1024) + " used of " + Kind.size(root.storage.totalKb * 1024) + " · " + root.storage.pct + "%" : "unknown"
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
            }

            WavyBar {
                x: 14
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                width: parent.width - 28
                height: 10
                value: root.storage.pct / 100
                color: root.storage.pct >= 90 ? Theme.error : Theme.primary
            }
        }

        Flow {
            width: parent.width
            spacing: 8

            Repeater {
                model: (root.info.mirroring ? [
                    { icon: "\u{F04DB}", text: "Stop mirroring", args: ["do", "mirror-stop"], bad: true },
                    { icon: root.info.floating ? "\u{F0570}" : "\u{F0293}", text: root.info.floating ? "Tile the window" : "Float the window", args: ["do", "mirror-layout"] }
                ] : [
                    { icon: "\u{F0989}", text: "Mirror screen", args: ["do", "mirror"] },
                    { icon: "\u{F0D90}", text: "Mirror, phone screen off", args: ["do", "mirror-off"] }
                ]).concat(root.info.webcam ? [
                    { icon: "\u{F04DB}", text: "Stop webcam", args: ["do", "cam-stop"], bad: true }
                ] : [
                    { icon: "\u{F0102}", text: "Webcam, front", args: ["do", "cam-front"] },
                    { icon: "\u{F0106}", text: "Webcam, back", args: ["do", "cam-back"] }
                ]).concat([
                    { icon: "\u{F05F6}", text: "Device monitor", tab: "monitor" },
                    { icon: "\u{F0483}", text: "Scan its downloads for viruses", args: ["files-scan"], kind: "scan", dim: !root.info.clam, needs: "Needs ClamAV: install it from Virus scan in the Tools card." }
                ])

                BarButton {
                    required property var modelData
                    implicitHeight: 30
                    icon: modelData.icon
                    text: modelData.text
                    iconColor: modelData.bad ? Theme.error : Theme.text
                    textColor: modelData.bad ? Theme.error : Theme.text
                    dim: modelData.dim ?? false
                    onClicked: {
                        if (modelData.tab)
                            root.tab = modelData.tab;
                        else if (modelData.dim)
                            root.say(modelData.needs, "info");
                        else
                            root.run(modelData.args, modelData.kind ?? "do");
                    }
                }
            }
        }
    }

    // ── Apps ──────────────────────────────────────────────────────────────
    Column {
        id: appsView

        // the search, or one of its words for a kind of app (appsHint lists them)
        readonly property var shown: {
            const q = appsQuery.text.trim().toLowerCase();
            const kinds = {
                "google": a => /^com\.google\.|^com\.android\.(chrome|vending)$/.test(a.pkg),
                "google apps": a => /^com\.google\.|^com\.android\.(chrome|vending)$/.test(a.pkg),
                "services": a => /service|provider|framework|overlay|\.ims|telephony/i.test(a.pkg + " " + a.name),
                "disabled": a => a.state === "disabled",
                "removed": a => a.state === "removed",
                "protected": a => a.protected,
                "background": a => a.background,
                "web apps": a => a.pkg.startsWith("org.chromium.webapk"),
                "third party": a => !/^com\.(google|android)\.|^android$/.test(a.pkg)
            };
            if (kinds[q])
                return root.apps.filter(kinds[q]);
            return q ? root.apps.filter(a => a.name.toLowerCase().includes(q) || a.pkg.toLowerCase().includes(q)) : root.apps;
        }
        readonly property int pages: Math.max(1, Math.ceil(shown.length / root.perApps))

        width: parent.width
        spacing: 8
        visible: root.view === "apps"

        Row {
            spacing: 6

            Repeater {
                model: [["third", "Third-party", "\u{F003B}"], ["google", "Google", "\u{F02AD}"], ["all", "All apps", "\u{F03D7}"]]

                BarButton {
                    required property var modelData
                    implicitHeight: 28
                    icon: modelData[2]
                    text: modelData[1]
                    active: root.appsGroup === modelData[0]
                    onClicked: {
                        root.appsGroup = modelData[0];
                        root.apps = [];
                        root.appsPage = 0;
                        root.loadApps();
                    }
                }
            }

            // every app's name, by the names the phone shows, as two text
            // files in ~/Downloads (phone-menu.sh apps-save: phone-apps.sh)
            BarButton {
                visible: root.device
                implicitHeight: 28
                icon: "\u{F0193}"
                text: job.running && job.kind === "apps-save" ? "Saving…" : "Save the list"
                tooltip: "Every app's name, one a line, into ~/Downloads: installedapps.txt (yours) and system.txt (the phone's own)"
                onClicked: {
                    if (job.running)
                        return;
                    root.say("Asking the phone for every app's name…", "info");
                    root.run(["apps-save"], "apps-save");
                }
            }
        }

        PhoneField {
            id: appsQuery

            width: parent.width
            hint: "Search " + root.apps.length + " apps, or: google, services, disabled, removed, background, web apps"
            onTextChanged: {
                root.appsPage = 0;
                appsFlick.contentY = 0;
            }
        }

        Label {
            visible: root.appsLoading || appsView.shown.length === 0
            text: root.appsLoading ? "Asking the phone for its apps…" : "No apps in that list"
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Flickable {
            id: appsFlick

            width: parent.width
            height: Math.min(appsColumn.implicitHeight, root.listRoom)
            contentWidth: width
            contentHeight: appsColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            SmoothWheel {
                flickable: appsFlick
                enabled: appsFlick.contentHeight > appsFlick.height
            }

        Column {
            id: appsColumn

            width: parent.width
            spacing: 4

            Repeater {
                model: appsView.shown.slice(root.appsPage * root.perApps, (root.appsPage + 1) * root.perApps)

                Rectangle {
                    id: appRow

                    required property var modelData
                    readonly property var buttons: modelData.state === "active" ? (modelData.protected ? [] : [["disable", "Disable"], ["remove", "Remove"]])
                        : modelData.state === "disabled" ? [["enable", "Enable"]] : [["restore", "Restore"]]
                    // the AI's word on it, open under the row
                    readonly property bool explained: root.aiOpen === modelData.pkg
                    readonly property var note: root.aiNotes[modelData.pkg] ?? null

                    width: parent.width
                    height: 38 + (explained ? aiText.implicitHeight + 14 : 0)
                    radius: 12
                    color: Theme.tileFill
                    clip: true

                    Behavior on height {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }

                    // what the AI said (plain text), and its verdict's colour
                    Label {
                        id: aiText

                        x: 12
                        y: 40
                        width: parent.width - 24
                        visible: appRow.explained
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text: appRow.note ? appRow.note.text : "Asking…"
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: !appRow.note ? Theme.textMuted
                            : appRow.note.verdict === "yes" ? Theme.success
                            : appRow.note.verdict === "no" ? Theme.error
                            : appRow.note.verdict === "caution" ? Theme.warning : Theme.text
                    }

                    Icon {
                        id: appIcon

                        x: 12
                        y: 19 - height / 2
                        text: appRow.modelData.protected && appRow.modelData.state === "active" ? "\u{F033E}"
                            : appRow.modelData.state === "active" ? "\u{F012C}" : appRow.modelData.state === "disabled" ? "\u{F073A}" : "\u{F01B4}"
                        font.pixelSize: 15
                        color: appRow.modelData.state === "active" ? (appRow.modelData.protected ? Theme.textMuted : Theme.success) : Theme.warning
                    }

                    Column {
                        anchors.left: appIcon.right
                        anchors.leftMargin: 10
                        anchors.right: appButtons.left
                        anchors.rightMargin: 8
                        y: 4
                        spacing: 0

                        Label {
                            width: parent.width
                            text: appRow.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }

                        Label {
                            width: parent.width
                            text: appRow.modelData.pkg + (appRow.modelData.state !== "active" ? " · " + appRow.modelData.state : appRow.modelData.protected ? " · the phone needs it" : "")
                            elide: Text.ElideRight
                            font.pixelSize: 9
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    Row {
                        id: appButtons

                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        y: 6
                        spacing: 4

                        // ? : what it is and whether it's safe to remove (AI;
                        // Settings → Services → Explain phone apps)
                        BarButton {
                            visible: root.aiReady
                            implicitHeight: 26
                            icon: "\u{F02D7}"
                            active: appRow.explained
                            tooltip: "What is this? (AI)"
                            onClicked: root.explain(appRow.modelData)
                        }

                        // may it run in the background (off battery optimisation)
                        BarButton {
                            visible: appRow.modelData.state === "active" && !appRow.modelData.protected
                            implicitHeight: 26
                            icon: appRow.modelData.background ? "\u{F0084}" : "\u{F007A}"
                            iconColor: appRow.modelData.background ? Theme.success : Theme.textMuted
                            tooltip: appRow.modelData.background
                                ? "Runs in the background freely (no battery optimisation). Click: optimise it again"
                                : "Battery optimised. Click: let it run in the background (for an alarm, a messenger, a VPN)"
                            onClicked: root.run(["app-do", appRow.modelData.pkg, appRow.modelData.background ? "bg-limit" : "bg-allow"], "app")
                        }

                        Repeater {
                            model: appRow.buttons

                            BarButton {
                                id: appBtn

                                required property var modelData
                                readonly property string key: appRow.modelData.pkg + ":" + modelData[0]

                                implicitHeight: 26
                                text: root.confirm === key ? "Sure?" : modelData[1]
                                iconColor: root.confirm === key ? Theme.error : Theme.text
                                textColor: root.confirm === key ? Theme.error : Theme.text
                                onClicked: {
                                    const risky = modelData[0] === "disable" || modelData[0] === "remove";
                                    const google = appRow.modelData.pkg.startsWith("com.google.");
                                    const what = modelData[0] === "remove" ? "Remove " + appRow.modelData.name + " for this user? Restore brings it back." : "Disable " + appRow.modelData.name + "? Enable brings it back.";
                                    if (!risky || root.sure(key, what + (google ? " Google apps can take others down with them (Maps, Pay, Messages lean on them): Disable is the safer choice." : "")))
                                        root.run(["app-do", appRow.modelData.pkg, modelData[0]], "app");
                                }
                            }
                        }
                    }
                }
            }
        }

        }

        Item {
            width: parent.width
            height: 28
            visible: appsView.shown.length > root.perApps

            BarButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 26
                icon: "\u{F0141}"
                dim: root.appsPage === 0
                onClicked: {
                    root.appsPage = Math.max(0, root.appsPage - 1);
                    appsFlick.contentY = 0;
                }
            }

            Label {
                anchors.centerIn: parent
                text: (root.appsPage + 1) + " of " + appsView.pages + " · " + appsView.shown.length + " apps"
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            BarButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 26
                icon: "\u{F0142}"
                dim: root.appsPage >= appsView.pages - 1
                onClicked: {
                    root.appsPage = Math.min(appsView.pages - 1, root.appsPage + 1);
                    appsFlick.contentY = 0;
                }
            }
        }
    }

    // ── Privacy ───────────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.view === "privacy"

        Label {
            width: parent.width
            text: root.priv ? (root.priv.on > 0 ? root.priv.on + " of " + root.priv.items.length + " telemetry settings are still on. Each change saves the old value first." : "Every telemetry setting on this phone is private.") : root.privLoading ? "Reading the settings…" : ""
            wrapMode: Text.Wrap
            font.pixelSize: 11
            font.weight: Font.Normal
            color: root.priv && root.priv.on > 0 ? Theme.warning : Theme.textMuted
        }

        Column {
            width: parent.width
            spacing: 3

            Repeater {
                model: root.priv ? root.priv.items : []

                Rectangle {
                    id: privRow

                    required property var modelData
                    required property int index

                    width: parent.width
                    height: 32
                    radius: 11
                    color: Theme.tileFill

                    Icon {
                        id: privIcon

                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: privRow.modelData.state === "private" ? "\u{F012C}" : privRow.modelData.state === "on" ? "\u{F002A}" : "\u{F0625}"
                        font.pixelSize: 15
                        color: privRow.modelData.state === "private" ? Theme.success : privRow.modelData.state === "on" ? Theme.warning : Theme.textMuted
                    }

                    Label {
                        anchors.left: privIcon.right
                        anchors.leftMargin: 10
                        anchors.right: privButton.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: privRow.modelData.name + (privRow.modelData.state === "missing" ? " · not on this phone" : "")
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: privRow.modelData.state === "missing" ? Theme.textMuted : Theme.text
                    }

                    BarButton {
                        id: privButton

                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: 24
                        visible: privRow.modelData.state === "on" || (privRow.modelData.state === "private" && privRow.modelData.undo)
                        text: privRow.modelData.state === "on" ? "Make private" : "Put back"
                        onClicked: root.run(["privacy-set", String(privRow.index)], "privacy")
                    }

                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        visible: privRow.modelData.state === "private" && !privRow.modelData.undo
                        text: "private"
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }
        }

        Flow {
            width: parent.width
            spacing: 8
            visible: root.priv !== null

            BarButton {
                implicitHeight: 30
                icon: "\u{F0483}"
                visible: !!root.priv && root.priv.on > 0
                text: root.confirm === "priv-all" ? "Make " + root.priv.on + " private now?" : "Make all private"
                iconColor: root.confirm === "priv-all" ? Theme.error : Theme.text
                textColor: root.confirm === "priv-all" ? Theme.error : Theme.text
                onClicked: if (root.sure("priv-all", "Each original value is saved, so this can be undone.")) root.run(["privacy-all"], "privacy")
            }

            BarButton {
                implicitHeight: 30
                icon: "\u{F0450}"
                visible: !!root.priv && root.priv.restorable
                text: root.confirm === "priv-back" ? "Put everything back now?" : "Put back everything changed here"
                iconColor: root.confirm === "priv-back" ? Theme.error : Theme.text
                textColor: root.confirm === "priv-back" ? Theme.error : Theme.text
                onClicked: if (root.sure("priv-back", "Every setting changed from here returns to its original value.")) root.run(["privacy-restore"], "privacy")
            }
        }
    }

    // ── Safety: is someone watching through this phone? ──────────────────
    // (after ppkcomputers/adb-phone's Secure, Cam/Mic and Install tabs and its
    // how-to videos, MIT; our own code). Read in one go, changed only on a
    // second click; each list opens its screen on the phone too.
    Column {
        width: parent.width
        spacing: 10
        visible: root.view === "safety"

        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: root.safetyLoading ? "Looking through the phone (every app you installed: about ten seconds)…"
                : "What someone watching through this phone would need. An app you don't know in one of these lists is a reason to look closer; nothing changes until you click twice."
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        // the checklist (after adb-phone's Install tab): the basics, each with
        // its screen on the phone
        Column {
            width: parent.width
            spacing: 4
            visible: (root.safety?.checks ?? []).length > 0

            Label {
                text: "The basics"
                font.pixelSize: 13
                font.weight: Font.Bold
            }

            Repeater {
                model: root.safety?.checks ?? []

                Rectangle {
                    id: checkRow

                    required property var modelData
                    readonly property color tint: modelData.state === "good" ? Theme.success : modelData.state === "bad" ? Theme.error
                        : modelData.state === "info" ? Theme.warning : Theme.textMuted

                    width: parent.width
                    height: 34
                    radius: 11
                    color: Theme.tileFill

                    Icon {
                        id: checkIcon
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: checkRow.modelData.state === "good" ? "\u{F012C}" : checkRow.modelData.state === "bad" ? "\u{F0026}" : checkRow.modelData.state === "info" ? "\u{F02FC}" : "\u{F02D7}"
                        font.pixelSize: 15
                        color: checkRow.tint
                    }

                    Column {
                        anchors.left: checkIcon.right
                        anchors.leftMargin: 10
                        anchors.right: checkOpen.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0

                        Label {
                            width: parent.width
                            text: checkRow.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: 11
                        }
                        Label {
                            width: parent.width
                            text: checkRow.modelData.seen
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: checkRow.modelData.state === "good" ? Theme.textMuted : checkRow.tint
                        }
                    }

                    BarButton {
                        id: checkOpen
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: 24
                        icon: "\u{F011C}"
                        text: "Open"
                        tooltip: "Open this setting on the phone"
                        onClicked: root.run(["safety-do", "open", checkRow.modelData.open], "")
                    }
                }
            }
        }

        Repeater {
            model: root.safety ? [
                { key: "admins", title: "Device admins", open: "admins", act: "", actText: "",
                  note: "Can lock or wipe the phone and refuse to be removed. Find My Device is expected; anything else you don't know is a red flag." },
                { key: "access", title: "Read the screen (accessibility)", open: "access", act: "no-access", actText: "Switch off",
                  note: "Sees everything on screen and can tap for you. Screen readers and some password managers need it; so does spyware." },
                { key: "listeners", title: "Read every notification", open: "listeners", act: "no-listen", actText: "Take away",
                  note: "Messages, codes and chats as they arrive. Watches, Wear apps and automation apps use it." },
                { key: "installers", title: "May install other apps", open: "installers", act: "no-install", actText: "Take away",
                  note: "How a sideloaded app gets onto the phone. Your browser or file manager here usually means you allowed it once." },
                { key: "sensors", title: "Camera, microphone, location", open: "permissions", act: "revoke", actText: "Take all away",
                  note: "Apps you installed that may use them. Background location: even while the app is closed." }
            ] : []

            Column {
                id: safeSection

                required property var modelData
                readonly property var rows: root.safety[modelData.key] ?? []

                width: parent.width
                spacing: 4

                Item {
                    width: parent.width
                    height: 28

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: safeSection.modelData.title + "  ·  " + safeSection.rows.length
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: safeSection.rows.some(r => !r.expected) && safeSection.modelData.key !== "sensors" ? Theme.warning : Theme.text
                    }

                    BarButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: 24
                        icon: "\u{F011C}"
                        text: "On the phone"
                        tooltip: "Open this list on the phone"
                        onClicked: root.run(["safety-do", "open", safeSection.modelData.open], "")
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: safeSection.modelData.note
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                Label {
                    visible: safeSection.rows.length === 0
                    text: "None"
                    font.pixelSize: 11
                    color: Theme.success
                }

                Repeater {
                    model: safeSection.rows

                    Rectangle {
                        id: safeRow

                        required property var modelData
                        readonly property string key: safeSection.modelData.key + ":" + modelData.what + ":" + modelData.pkg

                        width: parent.width
                        height: 34 + (root.aiOpen === modelData.pkg ? safeAi.implicitHeight + 10 : 0)
                        radius: 11
                        color: Theme.tileFill

                        // the AI's word on it (the Apps tab's "?")
                        Label {
                            id: safeAi
                            x: 12
                            y: 36
                            width: parent.width - 24
                            visible: root.aiOpen === safeRow.modelData.pkg
                            wrapMode: Text.WordWrap
                            textFormat: Text.PlainText
                            readonly property var note: root.aiNotes[safeRow.modelData.pkg] ?? null
                            text: note ? note.text : "Asking…"
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            color: !note ? Theme.textMuted : note.verdict === "yes" ? Theme.success : note.verdict === "no" ? Theme.error : note.verdict === "caution" ? Theme.warning : Theme.text
                        }

                        BarButton {
                            id: safeAsk
                            anchors.right: safeAct.visible ? safeAct.left : parent.right
                            anchors.rightMargin: 4
                            y: 5
                            implicitHeight: 24
                            visible: root.aiReady && safeRow.modelData.pkg !== ""
                            width: visible ? implicitWidth : 0
                            icon: "\u{F02D7}"
                            active: root.aiOpen === safeRow.modelData.pkg
                            tooltip: "What is this? (AI)"
                            onClicked: root.explain(safeRow.modelData)
                        }

                        Column {
                            x: 12
                            y: 3
                            width: parent.width - 24 - safeAct.width - safeAsk.width
                            spacing: 0

                            Label {
                                width: parent.width
                                text: safeRow.modelData.name + (safeRow.modelData.expected ? "  · expected" : "")
                                    + (safeSection.modelData.key === "sensors" ? "  ·  " + [safeRow.modelData.camera ? "camera" : "", safeRow.modelData.mic ? "microphone" : "",
                                        safeRow.modelData.background ? "location, also in the background" : safeRow.modelData.location ? "location" : ""].filter(x => x).join(", ") : "")
                                elide: Text.ElideRight
                                font.pixelSize: 11
                                color: safeRow.modelData.background ? Theme.warning : Theme.text
                            }
                            Label {
                                width: parent.width
                                text: safeRow.modelData.pkg
                                elide: Text.ElideRight
                                font.pixelSize: 9
                                font.weight: Font.Normal
                                color: Theme.textMuted
                            }
                        }

                        BarButton {
                            id: safeAct

                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            y: 5
                            implicitHeight: 24
                            visible: safeSection.modelData.act !== ""
                            text: root.confirm === safeRow.key ? "Sure?" : safeSection.modelData.actText
                            textColor: root.confirm === safeRow.key ? Theme.error : Theme.text
                            onClicked: if (root.sure(safeRow.key, "Click again to do it. You can turn it back on in the phone's settings."))
                                root.run(["safety-do", safeSection.modelData.act, safeSection.modelData.key === "access" || safeSection.modelData.key === "listeners" ? safeRow.modelData.what : safeRow.modelData.pkg], "safety")
                        }
                    }
                }
            }
        }

        // what only the phone can show (adb-phone's how-to videos: Messages'
        // paired computers, unknown trackers, device admins)
        Rectangle {
            width: parent.width
            height: onlyPhone.implicitHeight + 24
            radius: 14
            color: Theme.tileFill

            Column {
                id: onlyPhone

                x: 12
                y: 12
                width: parent.width - 24
                spacing: 8

                Label {
                    text: "Only the phone can show"
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }

                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Messages on another computer: Google Messages → your picture → Device pairing lists every computer that reads your texts. A tracker following you (an AirTag or a Tile): Safety and emergency → Unknown tracker alerts, on, with a manual scan."
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    BarButton {
                        implicitHeight: 28
                        icon: "\u{F0366}"
                        text: "Open Messages"
                        onClicked: root.run(["safety-do", "open", "messages"], "")
                    }
                    BarButton {
                        implicitHeight: 28
                        icon: "\u{F0483}"
                        text: "Safety centre"
                        onClicked: root.run(["safety-do", "open", "safety"], "")
                    }
                    BarButton {
                        implicitHeight: 28
                        icon: "\u{F0565}"
                        text: "Scan its apps for viruses"
                        tooltip: "Every app you installed copied here and scanned with ClamAV, in a terminal"
                        onClicked: root.run(["apps-scan"], "")
                    }
                }
            }
        }

        BarButton {
            implicitHeight: 30
            icon: "\u{F0450}"
            text: root.safety ? "Look again" : "Look"
            visible: !root.safetyLoading
            onClicked: root.loadSafety()
        }
    }

    // ── Connections: who the phone talks to ──────────────────────────────
    // (after adb-phone's Connections tab, MIT; our own code). Read over the
    // cable every few seconds; nothing is sent anywhere unless you ask who
    // has an address (whois, once, kept), or turn on looking up all of them.
    Column {
        width: parent.width
        spacing: 8
        visible: root.view === "net"

        readonly property var shown: (root.conns?.conns ?? []).filter(c => root.connsLocal || c.where === "internet")

        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: !root.conns ? (root.connsLoading ? "Reading the phone's connections…" : "")
                : root.conns.conns.length + " connections open, " + root.conns.internet + " to the internet. Read from the phone over the cable; an address is looked up (whois) only when you ask."
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Flow {
            width: parent.width
            spacing: 6

            BarButton {
                implicitHeight: 28
                icon: Prefs.phoneWhoisAuto ? "\u{F0521}" : "\u{F0522}"
                text: "Look up every address"
                active: Prefs.phoneWhoisAuto
                tooltip: "On: each internet address is asked about (whois) as it shows up, once; the registries then learn which servers the phone talks to. Off: only the one you click."
                onClicked: {
                    Prefs.phoneWhoisAuto = !Prefs.phoneWhoisAuto;
                    if (Prefs.phoneWhoisAuto && root.conns)
                        for (const c of root.conns.conns)
                            if (c.where === "internet")
                                root.lookup(c.ip);
                }
            }
            BarButton {
                implicitHeight: 28
                icon: "\u{F0A65}"
                text: "Your network too"
                active: root.connsLocal
                tooltip: "Also the connections to this phone itself and to your own network (the router, the laptop)"
                onClicked: root.connsLocal = !root.connsLocal
            }
            BarButton {
                implicitHeight: 28
                icon: "\u{F0450}"
                text: "Refresh"
                onClicked: root.loadConns()
            }
        }

        Label {
            visible: !!root.conns && parent.shown.length === 0
            text: "Nothing to the internet right now"
            font.pixelSize: 11
            color: Theme.success
        }

        Repeater {
            model: parent.shown

            Rectangle {
                id: connRow

                required property var modelData
                readonly property var answer: root.whois[modelData.ip] ?? null

                width: parent.width
                height: 40
                radius: 11
                color: Theme.tileFill

                Column {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 24 - connAsk.width
                    spacing: 1

                    Label {
                        width: parent.width
                        text: connRow.modelData.name + (connRow.modelData.shared > 0 ? " (+" + connRow.modelData.shared + " sharing it)" : "")
                            + "  →  " + connRow.modelData.ip + ":" + connRow.modelData.port
                            + (connRow.modelData.count > 1 ? "  ×" + connRow.modelData.count : "")
                        elide: Text.ElideRight
                        font.pixelSize: 11
                    }
                    Label {
                        width: parent.width
                        text: connRow.modelData.where !== "internet" ? connRow.modelData.where + "  ·  " + connRow.modelData.proto
                            : connRow.answer ? (connRow.answer.failed ? connRow.answer.failed : connRow.answer.org + (connRow.answer.country ? "  ·  " + connRow.answer.country : ""))
                            : root.whoisAsking[connRow.modelData.ip] ? "asking whois…"
                            : connRow.modelData.proto + (connRow.modelData.state ? " · " + connRow.modelData.state : "") + (connRow.modelData.pkg ? "  ·  " + connRow.modelData.pkg : "")
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: connRow.answer && !connRow.answer.failed ? Theme.primary : Theme.textMuted
                    }
                }

                BarButton {
                    id: connAsk

                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 24
                    visible: connRow.modelData.where === "internet" && !connRow.answer && !root.whoisAsking[connRow.modelData.ip]
                    width: visible ? implicitWidth : 0
                    text: "Who is this?"
                    onClicked: root.lookup(connRow.modelData.ip)
                }
            }
        }
    }

    // ── Nuke: adb-phone's "Nuke Phone", one step at a time ───────────────
    // (MIT; our own code) for any Android phone. Switches keep the old value
    // and put it back; one-off steps ask twice.
    Column {
        width: parent.width
        spacing: 8
        visible: root.view === "tweaks"

        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tweaksLoading && !root.tweaks ? "Reading the phone…"
                : "adb-phone's \"Nuke Phone\" button, taken apart: each step on its own, with what it costs. A switch saves the old value and Put back restores it (so does Privacy's \"Put back everything\"); a one-off step asks twice."
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Repeater {
            model: root.tweaks?.items ?? []

            Rectangle {
                id: tweakRow

                required property var modelData
                readonly property bool once: modelData.kind === "once"
                readonly property bool on: modelData.state === "on"
                // the ones that cost something you'd notice ask twice
                readonly property bool risky: ["location", "adaptive", "phantom", "gpu", "clearcache", "stopall", "thumbs"].includes(modelData.id)
                readonly property string key: "tweak:" + modelData.id

                width: parent.width
                height: tweakCol.implicitHeight + 16
                radius: 12
                color: Theme.tileFill

                Column {
                    id: tweakCol

                    x: 12
                    y: 8
                    width: parent.width - 24 - tweakBtn.width
                    spacing: 2

                    Label {
                        width: parent.width
                        text: tweakRow.modelData.name + (tweakRow.once ? "" : tweakRow.on ? "  ·  on" : "")
                            + (tweakRow.modelData.id === "thumbs" && root.tweaks ? "  ·  " + root.tweaks.thumbs.count + " folders, " + Kind.size(root.tweaks.thumbs.kb * 1024) : "")
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: tweakRow.on ? Theme.primary : Theme.text
                        elide: Text.ElideRight
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: tweakRow.modelData.what
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: "The catch: " + tweakRow.modelData.catch
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: tweakRow.risky ? Theme.warning : Theme.textMuted
                    }
                }

                BarButton {
                    id: tweakBtn

                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 26
                    text: root.confirm === tweakRow.key ? "Sure?" : tweakRow.once ? "Run" : tweakRow.on ? "Put back" : "Turn on"
                    active: tweakRow.on
                    textColor: root.confirm === tweakRow.key ? Theme.error : tweakRow.on ? Theme.primaryContainerContent : Theme.text
                    onClicked: {
                        if (tweakRow.risky && !tweakRow.on && !root.sure(tweakRow.key, "Click again: " + tweakRow.modelData.catch))
                            return;
                        root.run(["tweaks-do", tweakRow.modelData.id], "tweaks");
                    }
                }
            }
        }

        // the preinstalled extras: the maker's, Google's optional ones, the partners'
        Label {
            visible: !!root.tweaks
            width: parent.width
            wrapMode: Text.Wrap
            text: !root.tweaks ? "" : root.tweaks.extras.length === 0 ? "Preinstalled extras: none found on this phone."
                : "Preinstalled extras on this phone (" + (root.tweaks.maker ? root.tweaks.maker.charAt(0).toUpperCase() + root.tweaks.maker.slice(1) : "its maker") + "'s, Google's optional ones, partners'): disable the ones you don't use; Enable brings one back. ! loses something you'd miss. The Apps tab's ? says what one is."
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Repeater {
            model: root.tweaks?.extras ?? []

            Rectangle {
                id: extraRow

                required property var modelData
                readonly property string key: "extra:" + modelData.pkg

                width: parent.width
                height: 34 + (root.aiOpen === modelData.pkg ? extraAi.implicitHeight + 10 : 0)
                radius: 11
                color: Theme.tileFill

                // the AI's word on it (the Apps tab's "?")
                Label {
                    id: extraAi
                    x: 12
                    y: 36
                    width: parent.width - 24
                    visible: root.aiOpen === extraRow.modelData.pkg
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    readonly property var note: root.aiNotes[extraRow.modelData.pkg] ?? null
                    text: note ? note.text : "Asking…"
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: !note ? Theme.textMuted : note.verdict === "yes" ? Theme.success : note.verdict === "no" ? Theme.error : note.verdict === "caution" ? Theme.warning : Theme.text
                }

                BarButton {
                    id: extraAsk
                    anchors.right: extraBtn.left
                    anchors.rightMargin: 4
                    y: 5
                    implicitHeight: 24
                    visible: root.aiReady && extraRow.modelData.pkg !== ""
                    width: visible ? implicitWidth : 0
                    icon: "\u{F02D7}"
                    active: root.aiOpen === extraRow.modelData.pkg
                    tooltip: "What is this? (AI)"
                    onClicked: root.explain(extraRow.modelData)
                }

                Column {
                    x: 12
                    y: 3
                    width: parent.width - 24 - extraBtn.width - extraAsk.width
                    spacing: 0

                    Label {
                        width: parent.width
                        text: (extraRow.modelData.risky ? "! " : "") + extraRow.modelData.name + "  ·  " + ({ maker: "the maker's", google: "Google's", partner: "a partner's" })[extraRow.modelData.from]
                            + (extraRow.modelData.disabled ? "  ·  disabled" : "")
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        color: extraRow.modelData.risky ? Theme.warning : extraRow.modelData.disabled ? Theme.textMuted : Theme.text
                    }
                    Label {
                        width: parent.width
                        text: extraRow.modelData.pkg
                        elide: Text.ElideRight
                        font.pixelSize: 9
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                BarButton {
                    id: extraBtn

                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    y: 5
                    implicitHeight: 24
                    text: root.confirm === extraRow.key ? "Sure?" : extraRow.modelData.disabled ? "Enable" : "Disable"
                    textColor: root.confirm === extraRow.key ? Theme.error : Theme.text
                    onClicked: {
                        if (!extraRow.modelData.disabled && extraRow.modelData.risky && !root.sure(extraRow.key, "Click again: this one is something you may miss"))
                            return;
                        root.run(["app-do", extraRow.modelData.pkg, extraRow.modelData.disabled ? "enable" : "disable"], "tweaks");
                    }
                }
            }
        }

        BarButton {
            implicitHeight: 30
            icon: "\u{F0450}"
            text: "Look again"
            visible: !root.tweaksLoading
            onClicked: root.loadTweaks()
        }
    }

    // ── Monitor ───────────────────────────────────────────────────────────
    // The phone live: CPU, memory, battery, temperatures, network, the busiest
    // apps (PhoneMonitor.qml, phone-monitor.sh; its terminal
    // version opens from its own row).
    PhoneMonitor {
        width: parent.width
        visible: root.view === "monitor"
        serial: root.info.serial ?? ""
        live: root.live && root.view === "monitor"
        onSay: (text, kind) => root.say(text, kind)
    }

    // ── Files ─────────────────────────────────────────────────────────────
    // A file manager between the phone and this laptop (PhoneFiles.qml,
    // phone-files.sh). A copy goes on while the tab is away.
    PhoneFiles {
        width: parent.width
        visible: root.view === "files"
        serial: root.info.serial ?? ""
        live: root.live && root.view === "files"
        onSay: (text, kind) => root.say(text, kind)
    }

    // ── The phone's own data ──────────────────────────────────────────────
    Column {
        id: dataView

        readonly property int pages: Math.max(1, Math.ceil(root.dataShown.length / root.perData))

        width: parent.width
        spacing: 8
        visible: root.view === "data"

        Label {
            width: parent.width
            text: root.info.unencrypted ? "This is the unencrypted Wi-Fi link, so the phone's data is not read over it. Plug in the cable, or switch to encrypted Wi-Fi."
                : "What an app with the right permissions could read from this phone. It is read over the cable, shown here, saved nowhere, and forgotten when you leave the page."
            wrapMode: Text.Wrap
            font.pixelSize: 11
            font.weight: Font.Normal
            color: root.info.unencrypted ? Theme.warning : Theme.textMuted
        }

        Flow {
            width: parent.width
            spacing: 6

            Repeater {
                model: [["accounts", "Accounts", "\u{F01EE}"], ["contacts", "Contacts", "\u{F0009}"], ["calls", "Call log", "\u{F03F2}"], ["sms", "Messages", "\u{F0366}"]]

                BarButton {
                    required property var modelData
                    implicitHeight: 28
                    icon: modelData[2]
                    text: modelData[1]
                    active: root.dataKind === modelData[0]
                    dim: !!root.info.unencrypted
                    onClicked: root.loadData(modelData[0])
                }
            }
        }

        // search the list: a name, a number, words of a message
        PhoneField {
            id: dataSearch
            visible: root.dataKind !== "" && root.dataRows.length > 0
            width: parent.width
            hint: "Search " + (root.dataKind === "sms" ? "messages" : root.dataKind === "calls" ? "calls" : root.dataKind) + "…"
            onTextChanged: root.dataFilter = text
        }

        Label {
            visible: root.dataKind !== ""
            text: root.dataLoading ? "Reading from the phone…" : root.dataRows.length === 0 ? "Nothing came back: it is empty, or this Android doesn't allow reading it over USB"
                : (root.dataFilter.trim() ? root.dataShown.length + " of " : "") + root.dataRows.length + " found · " + root.dataTitle + " · click a row to copy it"
            wrapMode: Text.Wrap
            width: parent.width
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Column {
            width: parent.width
            spacing: 2

            Repeater {
                model: root.dataShown.slice(root.dataPage * root.perData, (root.dataPage + 1) * root.perData)

                Rectangle {
                    id: dataRow

                    required property string modelData

                    width: parent.width
                    height: 28
                    radius: 9
                    color: dataMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    Label {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        text: root.copied === dataRow.modelData ? "Copied" : dataRow.modelData
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: Font.Normal
                    }

                    MouseArea {
                        id: dataMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copy(dataRow.modelData)
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: 28
            visible: root.dataShown.length > root.perData

            BarButton {
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 26
                icon: "\u{F0141}"
                dim: root.dataPage === 0
                onClicked: root.dataPage = Math.max(0, root.dataPage - 1)
            }

            Label {
                anchors.centerIn: parent
                text: (root.dataPage + 1) + " of " + dataView.pages
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            BarButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 26
                icon: "\u{F0142}"
                dim: root.dataPage >= dataView.pages - 1
                onClicked: root.dataPage = Math.min(dataView.pages - 1, root.dataPage + 1)
            }
        }
    }

    // ── Wi-Fi ─────────────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8
        visible: root.view === "wifi"

        // Connected over Wi-Fi: how, and how safe.
        Rectangle {
            width: parent.width
            height: 50
            radius: 16
            visible: root.device && root.info.wifi
            color: Theme.tileFill

            Icon {
                id: wifiIcon

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F05A9}"
                font.pixelSize: 17
                color: root.info.unencrypted ? Theme.warning : Theme.primary
            }

            Column {
                anchors.left: wifiIcon.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Label {
                    width: parent.width
                    text: "Over Wi-Fi · " + (root.info.serial || "")
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }

                Label {
                    width: parent.width
                    text: root.info.unencrypted ? "Unencrypted: anyone on this network can read what goes over it" : "Encrypted (wireless debugging)"
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: root.info.unencrypted ? Theme.warning : Theme.textMuted
                }
            }
        }

        Flow {
            width: parent.width
            spacing: 8

            Repeater {
                model: [
                    { icon: "\u{F05AA}", text: "Disconnect", args: ["wifi-disconnect"], kind: "wifi", show: root.device && root.info.wifi },
                    { icon: "\u{F01B4}", text: "Forget this phone", args: ["wifi-forget"], kind: "wifi", risky: "wifi-forget", ask: "The laptop disconnects and drops the saved address. To unpair completely, the phone forgets the laptop too: Wireless debugging, Paired devices, this laptop, Forget.", show: (root.device && root.info.wifi) || (!root.device && !!root.info.lastWifi) },
                    { icon: "\u{F05A9}", text: "Switch to Wi-Fi (encrypted)", args: ["wifi-switch-tls"], kind: "wifi", show: root.device && !root.info.wifi && root.info.sdk >= 30 },
                    { icon: "\u{F05AA}", text: root.info.sdk >= 30 ? "Switch to Wi-Fi, old way" : "Switch to Wi-Fi", args: ["wifi-switch"], kind: "wifi", risky: "wifi-switch", ask: "This one is unencrypted: anyone on this Wi-Fi can read the screen, messages and files while it is on. Click again to go ahead.", warn: true, show: root.device && !root.info.wifi },
                    { icon: "\u{F05A9}", text: "Reconnect to " + (root.info.lastWifi || ""), args: ["wifi-reconnect"], kind: "wifi", show: !root.device && !!root.info.lastWifi }
                ].filter(b => b.show)

                BarButton {
                    required property var modelData
                    implicitHeight: 30
                    icon: modelData.icon
                    text: modelData.risky && root.confirm === modelData.risky ? "Sure?" : modelData.text
                    iconColor: modelData.warn || root.confirm === modelData.risky ? Theme.warning : Theme.text
                    textColor: modelData.warn || root.confirm === modelData.risky ? Theme.warning : Theme.text
                    onClicked: if (!modelData.risky || root.sure(modelData.risky, modelData.ask)) root.run(modelData.args, modelData.kind)
                }
            }

            BarButton {
                implicitHeight: 30
                icon: "\u{F0349}"
                text: root.finding ? "Looking…" : "Find phones"
                visible: !(root.device && root.info.wifi)
                onClicked: if (!findJob.running) findJob.running = true
            }

            BarButton {
                implicitHeight: 30
                icon: "\u{F0306}"
                text: "Pair a phone"
                active: root.wifiMore === "pair"
                onClicked: root.wifiMore = root.wifiMore === "pair" ? "" : "pair"
            }

            BarButton {
                implicitHeight: 30
                icon: "\u{F0102}"
                text: "Webcam over Wi-Fi"
                visible: !root.info.webcam
                active: root.wifiMore === "cam"
                onClicked: root.wifiMore = root.wifiMore === "cam" ? "" : "cam"
            }
        }

        // Phones announcing Wireless debugging on this network.
        Flow {
            width: parent.width
            spacing: 8
            visible: root.found !== null && root.found.length > 0

            Repeater {
                model: root.found ?? []

                BarButton {
                    required property string modelData
                    implicitHeight: 30
                    icon: "\u{F011C}"
                    text: modelData
                    onClicked: root.run(["wifi-connect", modelData], "wifi")
                }
            }
        }

        Row {
            width: parent.width
            spacing: 8
            visible: !(root.device && root.info.wifi) && root.wifiMore !== "pair"

            PhoneField {
                id: addrInput

                width: parent.width - addrGo.width - 8
                hint: "IP:port from the Wireless debugging screen"
                onAccepted: addrGo.clicked(Qt.LeftButton)
            }

            BarButton {
                id: addrGo
                implicitHeight: 32
                icon: "\u{F05A9}"
                text: "Connect"
                onClicked: if (addrInput.text.trim() !== "") root.run(["wifi-connect", addrInput.text.trim()], "wifi")
            }
        }

        Label {
            width: parent.width
            visible: !root.device
            text: "Android 11 and newer pair over Wi-Fi by QR code, no cable ever. Older phones need the cable once."
            wrapMode: Text.Wrap
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        // Pairing by QR code: the phone scans it, the rest happens by itself.
        Row {
            width: parent.width
            spacing: 14
            visible: root.wifiMore === "pair" && root.pairWay === "qr"

            // dark modules on white, as a scanner wants, whatever the theme
            Rectangle {
                width: 168
                height: 168
                radius: 14
                color: "white"

                Image {
                    anchors.fill: parent
                    anchors.margins: 6
                    visible: root.qrImage !== ""
                    source: root.qrImage !== "" ? "file://" + root.qrImage : ""
                    cache: false
                    smooth: false
                    fillMode: Image.PreserveAspectFit
                }

                Label {
                    anchors.centerIn: parent
                    visible: root.qrImage === ""
                    text: root.qrNote !== "" ? "No code" : "…"
                    color: "#555555"
                }
            }

            Column {
                width: parent.width - 182
                spacing: 8

                Label {
                    width: parent.width
                    text: "On the phone: Developer options, Wireless debugging, Pair device with QR code, and point it at this."
                    wrapMode: Text.Wrap
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Label {
                    width: parent.width
                    text: root.qrNote !== "" ? root.qrNote : qrWaitJob.running ? "Looking for the phone…" : "Waiting for the phone to scan it. It pairs and connects by itself."
                    wrapMode: Text.Wrap
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: root.qrNote !== "" ? Theme.warning : Theme.textMuted
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    BarButton {
                        implicitHeight: 28
                        icon: "\u{F0450}"
                        text: "New code"
                        onClicked: root.qrStart()
                    }

                    BarButton {
                        implicitHeight: 28
                        icon: "\u{F0306}"
                        text: "Use a pairing code instead"
                        onClicked: root.pairWay = "code"
                    }
                }
            }
        }

        // Pairing by code: the popup's own address and code.
        Column {
            width: parent.width
            spacing: 6
            visible: root.wifiMore === "pair" && root.pairWay === "code"

            Label {
                width: parent.width
                text: root.pairFound !== "" ? "Found the pairing popup at " + root.pairFound + ": type its six-digit code and Pair." : "On the phone: Developer options, Wireless debugging, Pair device with pairing code. Keep that popup open: its address fills in here by itself (or type it, IP:port, or just the port), then type the code and Pair."
                wrapMode: Text.Wrap
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Row {
                width: parent.width
                spacing: 8

                PhoneField {
                    id: pairAddr

                    width: parent.width - pairCode.width - pairGo.width - 16
                    hint: "Popup's IP:port (fills in)"
                }

                PhoneField {
                    id: pairCode

                    width: 96
                    hint: "6-digit code"
                    onAccepted: pairGo.clicked(Qt.LeftButton)
                }

                BarButton {
                    id: pairGo
                    implicitHeight: 32
                    text: "Pair"
                    onClicked: root.run(["wifi-pair", pairAddr.text.trim(), pairCode.text.trim()], "wifi")
                }
            }

            BarButton {
                implicitHeight: 28
                icon: "\u{F0432}"
                text: "Scan a QR code instead"
                onClicked: root.pairWay = "qr"
            }
        }

        // The IP Webcam app, same network, no cable.
        Column {
            width: parent.width
            spacing: 6
            visible: root.wifiMore === "cam" && !root.info.webcam

            Label {
                width: parent.width
                text: "Start the IP Webcam app on the phone and type the address it shows. Unencrypted: anyone on this network can watch."
                wrapMode: Text.Wrap
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.warning
            }

            Row {
                width: parent.width
                spacing: 8

                PhoneField {
                    id: camAddr

                    width: parent.width - camGo.width - 8
                    hint: "192.168.1.42:8080"
                    onAccepted: camGo.clicked(Qt.LeftButton)
                }

                BarButton {
                    id: camGo
                    implicitHeight: 32
                    icon: "\u{F0102}"
                    text: "Start"
                    onClicked: root.run(["cam-wifi", camAddr.text.trim()], "cam")
                }
            }
        }

        // The phone's own saved Wi-Fi networks: names and passwords into a
        // file in ~/Documents (only you can read it), say before a reset, and
        // back onto the phone after it (phone-wifi.sh). Saving taps through
        // the phone's Settings (each network, Share), so it asks first.
        Column {
            width: parent.width
            topPadding: 8
            spacing: 6
            visible: root.device

            Label {
                text: "Saved networks"
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: "The phone's Wi-Fi names and passwords into a file in Documents that only you can read, say before a reset, and back onto the phone after it."
                wrapMode: Text.Wrap
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Flow {
                width: parent.width
                spacing: 8

                BarButton {
                    implicitHeight: 30
                    icon: "\u{F0193}"
                    text: job.running && job.kind === "wifi-save" ? "Saving…" : root.confirm === "wifi-save" ? "Sure?" : "Save Wi-Fi passwords"
                    iconColor: root.confirm === "wifi-save" ? Theme.warning : Theme.text
                    textColor: root.confirm === "wifi-save" ? Theme.warning : Theme.text
                    onClicked: if (root.sure("wifi-save", "It goes through Settings on the phone, network by network (Share shows each password), for a minute or so: keep it unlocked and leave it be. It may ask for your fingerprint. Click again to start.")) root.run(["wifi-save"], "wifi-save")
                }

                BarButton {
                    implicitHeight: 30
                    icon: "\u{F006F}"
                    text: job.running && job.kind === "wifi-restore" ? "Putting back…" : "Put them back"
                    onClicked: root.run(["wifi-restore"], "wifi-restore")
                }
            }
        }
    }

    // ── ADB ───────────────────────────────────────────────────────────────
    // Install, capture, keys, logs, developer switches and power
    // (PhoneAdb.qml, phone-adb.sh).
    PhoneAdb {
        width: parent.width
        visible: root.view === "adb"
        serial: root.info.serial ?? ""
        live: root.live && root.view === "adb"
        onSay: (text, kind) => root.say(text, kind)
    }
}
