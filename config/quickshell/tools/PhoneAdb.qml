import QtQuick
import qs.common
import qs.widgets
import Quickshell.Io
import Quickshell
import "PhoneFilesKind.js" as Kind

// ADB tab of the Phone page (PhonePage.qml): Install, Capture, Keys, Logs, Developer and Power sections.
// phone-adb.sh does the work (Power: phone-menu.sh). The page gives `serial`, `live` (tab shown) and `say` (note strip).
// Lists scroll inside a fixed height.
Column {
    id: root

    property string serial: ""
    property bool live: false
    // "install", "capture", "keys", "logs", "dev" or "power"
    property string sub: "install"

    // how tall a section is
    readonly property real room: 350

    // a line for the page's note strip; kind is "ok", "bad" or "info"
    signal say(string text, string kind)

    spacing: 8

    // a page shown again starts afresh
    onLiveChanged: if (!live) sub = "install"

    Row {
        spacing: 4

        Repeater {
            model: [
                { key: "install", icon: "\u{F09D5}", text: "Install" },
                { key: "capture", icon: "\u{F0A35}", text: "Capture" },
                { key: "keys", icon: "\u{F030C}", text: "Keys" },
                { key: "logs", icon: "\u{F00E4}", text: "Logs" },
                { key: "dev", icon: "\u{F1064}", text: "Developer" },
                { key: "power", icon: "\u{F0425}", text: "Power" }
            ]

            BarButton {
                required property var modelData

                implicitHeight: 28
                icon: modelData.icon
                text: modelData.text
                active: root.sub === modelData.key
                onClicked: root.sub = modelData.key
            }
        }
    }

    // The section shown; all six stay alive so an install or recording goes on in the background.
    Item {
        width: parent.width
        height: root.room
        clip: true

        PhoneAdbInstall {
            anchors.fill: parent
            visible: root.sub === "install"
            serial: root.serial
            active: root.live && visible
            onSay: (text, kind) => root.say(text, kind)
        }

        PhoneAdbCapture {
            anchors.fill: parent
            visible: root.sub === "capture"
            serial: root.serial
            active: root.live && visible
            onSay: (text, kind) => root.say(text, kind)
        }

        PhoneAdbKeys {
            width: parent.width
            visible: root.sub === "keys"
            serial: root.serial
            active: root.live && visible
            onSay: (text, kind) => root.say(text, kind)
        }

        PhoneAdbLogs {
            anchors.fill: parent
            visible: root.sub === "logs"
            serial: root.serial
            active: root.live && visible
            onSay: (text, kind) => root.say(text, kind)
        }

        PhoneAdbDev {
            anchors.fill: parent
            visible: root.sub === "dev"
            serial: root.serial
            active: root.live && visible
            onSay: (text, kind) => root.say(text, kind)
        }

        PhoneAdbPower {
            width: parent.width
            visible: root.sub === "power"
            serial: root.serial
            active: root.live && visible
            onSay: (text, kind) => root.say(text, kind)
        }
    }

    // Runs phone-adb.sh: call(["shot"], r => ...) hands the one JSON line it prints to the function.
    // Calls run one after another; `running` is true until the last answers. Draws nothing.
    component PhoneAdbCall: Item {
        id: root

        property string serial: ""
        // the call on now, and the ones waiting: { args, then }
        property var current: null
        property var queue: []
        readonly property bool running: current !== null || queue.length > 0

        function call(args, then) {
            root.queue = root.queue.concat([{ args: args, then: then ?? null }]);
            root.pump();
        }

        // The next call, once none is on and the last process has gone.
        function pump() {
            if (proc.running || root.current !== null || root.queue.length === 0)
                return;
            root.current = root.queue[0];
            root.queue = root.queue.slice(1);
            // The serial may be a moment from its binding while a page is being built:
            // look again once that is over, and only then say there is no phone.
            if (root.serial === "")
                Qt.callLater(root.start);
            else
                root.start();
        }

        function start() {
            if (root.current === null || proc.running)
                return;
            if (root.serial === "") {
                root.answer({ ok: false, msg: "No phone is connected" });
                return;
            }
            proc.command = [Paths.script("phone/phone-adb.sh"), root.serial].concat(root.current.args);
            proc.running = true;
        }

        function answer(r) {
            const j = root.current;
            root.current = null;
            if (j && j.then)
                j.then(r);
            root.pump();
        }

        visible: false
        width: 0
        height: 0

        Process {
            id: proc

            stdout: StdioCollector {
                onStreamFinished: {
                    let r = { ok: false, msg: "The script gave no answer" };
                    try {
                        r = JSON.parse(text);
                    } catch (e) {}
                    root.answer(r);
                }
            }
            // A script that never started has no output to finish: if nothing has
            // answered a moment after the process went, say so.
            onRunningChanged: {
                if (running)
                    return;
                lateTimer.job = root.current;
                lateTimer.restart();
                root.pump();
            }
        }

        Timer {
            id: lateTimer

            property var job: null

            interval: 250
            onTriggered: if (job !== null && root.current === job && !proc.running) root.answer({ ok: false, msg: "The script didn't run" })
        }
    }

    // A small heading in capitals, the way the Phone page titles a group.
    component PhoneAdbHead: Label {
        font.pixelSize: 9
        font.weight: Font.Bold
        font.letterSpacing: 1
        font.capitalization: Font.AllUppercase
        color: Theme.textMuted
    }

    // One line of the ADB lists: icon, title with note, end buttons; `clicked`, `selected`.
    component PhoneAdbRow: Rectangle {
        id: root

        property string icon: ""
        property string title: ""
        property string note: ""
        property color iconColor: Theme.textMuted
        property int titleElide: Text.ElideRight
        property bool selected: false
        // [{ icon, text, tip, act, danger }]
        property var buttons: []

        signal clicked

        width: parent ? parent.width : 0
        height: 42
        radius: 14
        color: selected ? Theme.withAlpha(Theme.primary, 0.16) : rowMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
        border.width: selected ? 1 : 0
        border.color: Theme.withAlpha(Theme.primary, 0.55)

        Icon {
            id: lead

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font.pixelSize: 16
            color: root.iconColor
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
                elide: root.titleElide
                font.pixelSize: 12
                font.weight: Font.Medium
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

                BarButton {
                    id: btn

                    required property var modelData

                    implicitHeight: 26
                    icon: modelData.icon ?? ""
                    text: modelData.text ?? ""
                    tooltip: modelData.tip ?? ""
                    iconColor: modelData.danger ? Theme.error : Theme.text
                    textColor: modelData.danger ? Theme.error : Theme.text
                    onClicked: btn.modelData.act()
                }
            }
        }
    }

    // One developer switch: icon, text and pills to pick its value (`current`); `picked` on a change.
    component PhoneAdbSwitch: Rectangle {
        id: root

        property string icon: ""
        property string title: ""
        property string note: ""
        // [{ text, value }]; current is the value picked now, null while unknown
        property var options: []
        property var current: null
        // a change is on its way: the pills wait
        property bool busy: false

        signal picked(var value)

        width: parent ? parent.width : 0
        height: 50
        radius: 16
        color: Theme.tileFill

        Icon {
            id: lead

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font.pixelSize: 18
            color: Theme.primary
        }

        Column {
            anchors.left: lead.right
            anchors.leftMargin: 12
            anchors.right: pills.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Label {
                width: parent.width
                text: root.title
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: root.note
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Row {
            id: pills

            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            opacity: root.busy || root.current === null ? 0.5 : 1

            Repeater {
                model: root.options

                Choice {
                    required property var modelData

                    height: 28
                    text: modelData.text
                    selected: root.current !== null && modelData.value === root.current
                    onClicked: if (!root.busy) root.picked(modelData.value)
                }
            }
        }
    }

    // Capture section: screenshot (preview, Open, Copy) and screen recording (timer, Stop, Open).
    // The recording runs on in phone-adb.sh, so the section asks its state when shown and each second while recording.
    component PhoneAdbCapture: Item {
        id: root

        property string serial: ""
        // this section is on screen, and the page is live
        property bool active: false

        // the last screenshot { path, name, size, width, height }, or null
        property var shot: null
        // what rec-status last said: state is idle, starting, recording, saving,
        // done or failed; start and secs are seconds; can lists the methods
        property var rec: ({ state: "idle", can: [] })
        property real now: Date.now() / 1000
        property bool copied: false
        // Stop was pressed and the file is being finished
        property bool stopping: false

        readonly property bool recBusy: rec.state === "starting" || rec.state === "recording" || rec.state === "saving"
        readonly property bool recording: rec.state === "recording"
        readonly property int elapsed: rec.state === "starting" || rec.state === "recording" ? Math.max(0, Math.floor(now - rec.start)) : (rec.secs ?? 0)
        readonly property bool withScrcpy: rec.method ? rec.method === "scrcpy" : (rec.can ?? []).indexOf("scrcpy") >= 0

        signal say(string text, string kind)

        // 3:07 for 187 seconds.
        function clock(secs) {
            const s = Math.max(0, Math.floor(secs || 0));
            return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
        }

        // The folder of a path, with ~ for the home folder.
        function folder(p) {
            const d = p.substring(0, p.lastIndexOf("/")), home = Paths.home;
            return home !== "" && d.startsWith(home + "/") ? "~" + d.substring(home.length) : d;
        }

        // A path as a file: URL, spaces and all.
        function fileUrl(p) {
            return "file://" + p.split("/").map(encodeURIComponent).join("/");
        }

        function poll() {
            if (pollCall.running)
                return;
            pollCall.call(["rec-status"], r => {
                // a start or a stop is on its way: the file may not be there yet
                if (root.active && r.state && !(r.state === "idle" && recCall.running)) {
                    root.rec = r;
                    if (r.state !== "recording")
                        root.stopping = false;
                }
                root.now = Date.now() / 1000;
            });
        }

        function takeShot() {
            if (shotCall.running)
                return;
            shotCall.call(["shot"], r => {
                // a picture that arrives after the section was left is not kept
                if (r.ok && root.active) {
                    root.shot = r;
                    root.copied = false;
                }
                root.say(r.msg ?? "", r.ok ? "ok" : "bad");
            });
        }

        function startRec() {
            if (root.recBusy || recCall.running)
                return;
            // the phone's own recorder is told it is starting while the script waits to see it go
            root.stopping = false;
            root.rec = { state: "starting", can: root.rec.can ?? [], start: Math.floor(Date.now() / 1000), secs: 0 };
            recCall.call(["rec-start"], r => {
                if (!r.ok)
                    root.say(r.msg ?? "", "bad");
                root.poll();
            });
        }

        function stopRec() {
            if (!root.recording || root.stopping || recCall.running)
                return;
            root.stopping = true;
            recCall.call(["rec-stop"], r => {
                if (!r.ok) {
                    root.stopping = false;
                    root.say(r.msg ?? "", "bad");
                }
                root.poll();
            });
        }

        function openFile(p) {
            actCall.call(["open-file", p], r => {
                if (!r.ok)
                    root.say(r.msg ?? "", "bad");
            });
        }

        function copyShot() {
            if (!root.shot)
                return;
            actCall.call(["copy-image", root.shot.path], r => {
                if (r.ok) {
                    root.copied = true;
                    copiedTimer.restart();
                } else {
                    root.say(r.msg ?? "", "bad");
                }
            });
        }

        onActiveChanged: {
            if (active) {
                poll();
            } else {
                // a section left starts afresh; a recording goes on, and shows again when it is back
                shot = null;
                copied = false;
                stopping = false;
                rec = { state: "idle", can: [] };
            }
        }
        onSerialChanged: if (active) poll()

        PhoneAdbCall {
            id: shotCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: recCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: pollCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: actCall

            serial: root.serial
        }

        // While a recording is on: the clock, and the script's word on it.
        Timer {
            interval: 1000
            running: root.active && root.recBusy
            repeat: true
            onTriggered: {
                root.now = Date.now() / 1000;
                root.poll();
            }
        }

        Timer {
            id: copiedTimer

            interval: 1500
            onTriggered: root.copied = false
        }

        // ── Screenshot ────────────────────────────────────────────────────────
        Rectangle {
            id: shotCard

            width: parent.width
            height: 190
            radius: 18
            color: Theme.tileFill

            // the phone's screen as it was, in a frame of its shape
            Rectangle {
                id: frame

                x: 14
                y: 14
                height: 162
                width: Math.round(Math.max(64, Math.min(132, height * (root.shot && root.shot.height > 0 ? root.shot.width / root.shot.height : 0.46))))
                radius: 14
                color: Theme.tileFillHigh

                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    visible: status === Image.Ready
                    source: root.shot ? root.fileUrl(root.shot.path) : ""
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    sourceSize.height: 300
                }

                Icon {
                    anchors.centerIn: parent
                    visible: !root.shot
                    text: "\u{F011C}"
                    font.pixelSize: 30
                    color: Theme.textMuted
                    opacity: 0.6
                }
            }

            Column {
                anchors.left: frame.right
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: 16
                spacing: 4

                PhoneAdbHead {
                    text: "Screenshot"
                }

                Label {
                    width: parent.width
                    text: shotCall.running ? "Taking it…" : root.shot ? root.shot.name : "A picture of the phone's screen"
                    elide: Text.ElideMiddle
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }

                Label {
                    width: parent.width
                    text: root.shot ? root.shot.width + " × " + root.shot.height + " · " + Kind.size(root.shot.size) + " · in " + root.folder(root.shot.path)
                        : "Saved as a PNG in your screenshots folder. The phone's screen has to be on."
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            Flow {
                anchors.left: frame.right
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                spacing: 6

                BarButton {
                    implicitHeight: 30
                    icon: "\u{F0A35}"
                    text: shotCall.running ? "Taking…" : root.shot ? "Another" : "Take screenshot"
                    dim: shotCall.running
                    active: !root.shot
                    onClicked: root.takeShot()
                }

                BarButton {
                    visible: root.shot !== null
                    implicitHeight: 30
                    icon: "\u{F03CC}"
                    text: "Open"
                    onClicked: root.openFile(root.shot.path)
                }

                BarButton {
                    visible: root.shot !== null
                    implicitHeight: 30
                    icon: root.copied ? "\u{F012C}" : "\u{F018F}"
                    text: root.copied ? "Copied" : "Copy"
                    tooltip: "The picture goes on the clipboard"
                    onClicked: root.copyShot()
                }
            }
        }

        // ── Screen recording ──────────────────────────────────────────────────
        Rectangle {
            id: recCard

            y: shotCard.height + 8
            width: parent.width
            height: 130
            radius: 18
            color: Theme.tileFill

            Rectangle {
                id: disc

                x: 14
                y: 16
                width: 46
                height: 46
                radius: 23
                color: root.recording ? Theme.errorContainer : Theme.primaryContainer

                Icon {
                    id: dot

                    anchors.centerIn: parent
                    text: root.rec.state === "done" ? "\u{F012C}" : root.rec.state === "failed" ? "\u{F0156}" : "\u{F044A}"
                    font.pixelSize: 22
                    color: root.recording ? Theme.error : root.rec.state === "failed" ? Theme.error : Theme.primaryContainerContent

                    SequentialAnimation on opacity {
                        running: root.recording
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: 700 }
                        NumberAnimation { to: 1; duration: 700 }
                    }
                }
            }

            Column {
                anchors.left: disc.right
                anchors.leftMargin: 14
                anchors.right: recButton.left
                anchors.rightMargin: 10
                y: 16
                spacing: 3

                PhoneAdbHead {
                    text: "Screen recording"
                }

                Row {
                    spacing: 8

                    Label {
                        text: root.rec.state === "starting" ? "Starting…"
                            : root.rec.state === "recording" ? root.clock(root.elapsed)
                            : root.rec.state === "saving" ? "Saving…"
                            : root.rec.state === "done" ? "Saved"
                            : root.rec.state === "failed" ? "It didn't work" : "Ready"
                        font.pixelSize: root.recording ? 22 : 15
                        font.weight: Font.Bold
                        color: root.rec.state === "failed" ? Theme.error : Theme.text
                    }

                    Label {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        visible: root.recording && (root.rec.limit ?? 0) > 0
                        text: "of " + root.clock(root.rec.limit ?? 0)
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                Label {
                    width: parent.width
                    text: root.rec.state === "failed" ? (root.rec.msg || "The recording didn't work")
                        : root.rec.state === "done" ? root.rec.name + " · " + Kind.size(root.rec.size ?? 0)
                        : root.recBusy ? (root.rec.method === "scrcpy" ? "With scrcpy: the screen, and the phone's sound on Android 11 and newer" : root.rec.method === "screenrecord" ? "With the phone's own recorder: no sound, it stops by itself at 3:00" : "")
                        : root.withScrcpy ? "With scrcpy: the screen, and the phone's sound on Android 11 and newer. Up to 30 minutes."
                        : "With the phone's own recorder: no sound, 3 minutes at most"
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: root.rec.state === "failed" ? Theme.error : Theme.textMuted
                }
            }

            BarButton {
                id: recButton

                anchors.right: parent.right
                anchors.rightMargin: 16
                y: 20
                implicitHeight: 32
                icon: root.recording ? "\u{F04DB}" : "\u{F044A}"
                text: root.stopping ? "Finishing…" : root.recording ? "Stop" : root.recBusy || recCall.running ? "Wait…" : root.rec.state === "done" || root.rec.state === "failed" ? "Record again" : "Record"
                active: !root.recBusy && !recCall.running
                dim: (root.recBusy && !root.recording) || (recCall.running && !root.recording) || root.stopping
                iconColor: root.recording ? Theme.error : Theme.text
                textColor: root.recording ? Theme.error : Theme.text
                onClicked: root.recording ? root.stopRec() : root.startRec()
            }

            // the file, once it is saved
            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                height: 40
                radius: 12
                color: Theme.tileFillHigh
                visible: root.rec.state === "done"

                Icon {
                    id: movie

                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u{F0381}"
                    font.pixelSize: 16
                    color: Theme.primary
                }

                Label {
                    anchors.left: movie.right
                    anchors.leftMargin: 10
                    anchors.right: openRec.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.rec.path ? root.folder(root.rec.path) : ""
                    elide: Text.ElideMiddle
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                BarButton {
                    id: openRec

                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    icon: "\u{F03CC}"
                    text: "Open"
                    onClicked: root.openFile(root.rec.path)
                }
            }
        }
    }

    // Developer section: animation speed, show taps, stay awake, plus adb reverse port forwarding.
    // Each switch can be put back with its other pill.
    component PhoneAdbDev: Item {
        id: root

        property string serial: ""
        // this section is on screen, and the page is live
        property bool active: false

        // what the phone said last: { anim: { mode }, touches, awake, ports: [{ phone, laptop, phonePort, laptopPort }] }
        property var dev: null
        property string failure: ""
        // the button waiting for its second click
        property string armed: ""
        readonly property bool changing: devCall.running
        readonly property var ports: dev ? dev.ports : []

        signal say(string text, string kind)

        // A change's answer carries the new state: take it, and tell the page.
        function took(r) {
            if (r.dev) {
                root.dev = r.dev;
                root.failure = "";
            } else if (!r.ok && !root.dev) {
                root.failure = r.msg ?? "";
            }
            root.say(r.msg ?? "", r.ok ? "ok" : "bad");
        }

        function load() {
            failure = "";
            devCall.call(["dev"], r => {
                if (!root.active)
                    return;
                if (r.ok) {
                    root.dev = r;
                } else {
                    root.failure = r.msg ?? "Couldn't read the phone's settings";
                }
            });
        }

        // A change to a switch: anim 1|0.5|0, touches 0|1, awake 0|1.
        function change(args) {
            devCall.call(args, r => root.took(r));
        }

        // The phone's port reaches the laptop's (the same port when that is empty).
        function forward(phone, laptop) {
            portCall.call(["reverse-add", phone, laptop], r => {
                if (r.ok) {
                    phonePort.text = "";
                    laptopPort.text = "";
                }
                root.took(r);
            });
        }

        function addPort() {
            if (portCall.running)
                return;
            const p = phonePort.text.trim();
            if (p === "") {
                root.say("Type the phone's port first", "info");
                return;
            }
            root.forward(p, laptopPort.text.trim());
        }

        function removePort(p) {
            if (portCall.running)
                return;
            portCall.call(["reverse-remove", String(p)], r => root.took(r));
        }

        onActiveChanged: {
            if (active) {
                load();
            } else {
                dev = null;
                failure = "";
                armed = "";
                phonePort.text = "";
                laptopPort.text = "";
            }
        }
        onSerialChanged: if (active) load()

        PhoneAdbCall {
            id: devCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: portCall

            serial: root.serial
        }

        Timer {
            id: armTimer

            interval: 5000
            onTriggered: root.armed = ""
        }

        // ── The switches ──────────────────────────────────────────────────────
        Column {
            id: switches

            width: parent.width
            spacing: 5

            PhoneAdbSwitch {
                icon: "\u{F04C5}"
                title: "Animation speed"
                note: root.dev && root.dev.anim.mode === "custom" ? "Now " + root.dev.anim.window + " / " + root.dev.anim.transition + " / " + root.dev.anim.animator + " · 1x puts them back" : "All three animation speeds at once · 1x puts them back"
                busy: root.changing
                options: [{ text: "1x", value: "1" }, { text: "0.5x", value: "0.5" }, { text: "Off", value: "0" }]
                current: root.dev ? root.dev.anim.mode : null
                onPicked: v => root.change(["anim", v])
            }

            PhoneAdbSwitch {
                icon: "\u{F0A4F}"
                title: "Show taps"
                note: "A dot under every finger touching the screen · Off puts it back"
                busy: root.changing
                options: [{ text: "On", value: true }, { text: "Off", value: false }]
                current: root.dev ? root.dev.touches : null
                onPicked: v => root.change(["touches", v ? "1" : "0"])
            }

            PhoneAdbSwitch {
                icon: "\u{F0176}"
                title: "Stay awake while charging"
                note: "The screen stays on when plugged in · Off puts it back"
                busy: root.changing
                options: [{ text: "On", value: true }, { text: "Off", value: false }]
                current: root.dev ? root.dev.awake : null
                onPicked: v => root.change(["awake", v ? "1" : "0"])
            }
        }

        // what went wrong reading the phone, and a way to ask again; takes no room
        // when nothing did
        Item {
            id: status

            anchors.top: switches.bottom
            anchors.topMargin: 6
            width: parent.width
            height: root.failure !== "" ? Math.max(failureText.implicitHeight, retry.height) : 0

            Label {
                id: failureText

                anchors.left: parent.left
                anchors.right: retry.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: root.failure
                wrapMode: Text.Wrap
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.error
            }

            BarButton {
                id: retry

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.failure !== ""
                implicitHeight: 24
                icon: "\u{F0450}"
                text: "Try again"
                onClicked: root.load()
            }
        }

        // ── Port forwarding ───────────────────────────────────────────────────
        Item {
            id: portsHead

            anchors.top: status.bottom
            anchors.topMargin: 10
            width: parent.width
            height: 24

            PhoneAdbHead {
                anchors.verticalCenter: parent.verticalCenter
                text: "Port forwarding"
            }

            BarButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.ports.length > 1
                implicitHeight: 24
                icon: "\u{F01B4}"
                text: root.armed === "all" ? "Sure?" : "Remove all"
                iconColor: root.armed === "all" ? Theme.error : Theme.text
                textColor: root.armed === "all" ? Theme.error : Theme.text
                onClicked: {
                    if (root.armed !== "all") {
                        root.armed = "all";
                        armTimer.restart();
                        root.say("Stop forwarding all " + root.ports.length + " ports? Add them again any time. Click again to go ahead.", "info");
                        return;
                    }
                    root.armed = "";
                    portCall.call(["reverse-clear"], r => root.took(r));
                }
            }
        }

        Label {
            id: portsHint

            anchors.top: portsHead.bottom
            width: parent.width
            text: "For a dev server on this laptop: the phone's localhost:PORT reaches the same port here."
            elide: Text.ElideRight
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        MusicScroll {
            anchors.top: portsHint.bottom
            anchors.topMargin: 6
            anchors.bottom: addRow.top
            anchors.bottomMargin: 8
            width: parent.width
            empty: root.dev ? "No ports forwarded yet." : ""
            model: root.ports

            delegate: PhoneAdbRow {
                required property var modelData

                height: 34
                radius: 12
                icon: "\u{F0E73}"
                iconColor: Theme.primary
                title: "Phone " + (modelData.phonePort ?? modelData.phone) + "  →  this laptop " + (modelData.laptopPort ?? modelData.laptop)
                buttons: [{ icon: "\u{F0156}", text: "Remove", tip: "Stop forwarding this port", danger: true, act: () => root.removePort(modelData.phonePort ?? modelData.phone) }]
            }
        }

        Row {
            id: addRow

            anchors.bottom: parent.bottom
            width: parent.width
            spacing: 8

            PhoneField {
                id: phonePort

                width: 110
                hint: "Phone port"
                onAccepted: root.addPort()
            }

            Label {
                id: arrow

                anchors.verticalCenter: parent.verticalCenter
                text: "→"
                color: Theme.textMuted
            }

            PhoneField {
                id: laptopPort

                width: parent.width - phonePort.width - arrow.width - addGo.width - 3 * parent.spacing
                hint: "Laptop port (the same if empty)"
                onAccepted: root.addPort()
            }

            BarButton {
                id: addGo

                implicitHeight: 32
                icon: "\u{F0415}"
                text: portCall.running ? "Adding…" : "Forward"
                dim: portCall.running
                onClicked: root.addPort()
            }
        }
    }

    // Install section: .apk files of ~/Downloads (or a typed path), adb install -r with a plain answer.
    // Installing asks a second click.
    component PhoneAdbInstall: Item {
        id: root

        property string serial: ""
        // this section is on screen, and the page is live
        property bool active: false

        // [{ name, path, size, mtime }] and the folder they are from
        property var files: []
        property string dir: ""
        // the path the button is waiting to install on its second click
        property string armed: ""
        property string resultText: ""
        property string resultKind: "info"
        readonly property string path: field.text.trim()
        readonly property bool busy: installCall.running

        signal say(string text, string kind)

        // "today 21:14", "yesterday 09:03", "12 Oct 23:55" (with the year when it is another one)
        function when(secs) {
            const d = new Date(secs * 1000), now = new Date();
            const time = Qt.formatTime(d, "HH:mm");
            if (d.toDateString() === now.toDateString())
                return "today " + time;
            if (d.toDateString() === new Date(now.getTime() - 86400000).toDateString())
                return "yesterday " + time;
            return Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy") + " " + time;
        }

        function fileName(p) {
            return p.substring(p.lastIndexOf("/") + 1);
        }

        // A file picked from the list, or a path put in the box.
        function choose(p) {
            field.text = p;
            armed = "";
        }

        function load() {
            listCall.call(["apks"], r => {
                if (!root.active)
                    return;
                // replaced only when it changed, so a list you have scrolled down stays where it is
                if (JSON.stringify(root.files) !== JSON.stringify(r.files ?? []))
                    root.files = r.files ?? [];
                const home = Paths.home;
                root.dir = r.dir ? (home !== "" && r.dir.startsWith(home + "/") ? "~" + r.dir.substring(home.length) : r.dir) : "";
            });
        }

        // The first click arms the button and says what it will do; the second does it.
        function install() {
            if (root.busy)
                return;
            if (root.path === "") {
                root.say("Pick an apk from the list, or type where it is", "info");
                return;
            }
            if (root.armed !== root.path) {
                root.armed = root.path;
                armTimer.restart();
                root.say("Install " + fileName(root.path) + " on the phone? Click Install again to go ahead. An app that is there already is updated and keeps its data.", "info");
                return;
            }
            root.armed = "";
            root.resultText = "";
            installCall.call(["install", root.path], r => {
                root.resultText = r.msg ?? "";
                root.resultKind = r.ok ? "ok" : "bad";
                root.say(root.resultText, root.resultKind);
            });
        }

        onActiveChanged: {
            if (active) {
                if (!busy)
                    resultText = "";
                load();
            } else if (!busy) {
                // a section left starts afresh; an install under way finishes and tells
                files = [];
                armed = "";
                resultText = "";
                field.text = "";
            }
        }
        onSerialChanged: if (active) load()

        PhoneAdbCall {
            id: listCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: installCall

            serial: root.serial
        }

        // a download that finishes while this shows turns up in the list
        Timer {
            interval: 4000
            running: root.active
            repeat: true
            onTriggered: if (!listCall.running) root.load()
        }

        Timer {
            id: armTimer

            interval: 5000
            onTriggered: root.armed = ""
        }

        // ── The files ─────────────────────────────────────────────────────────
        Item {
            id: head

            width: parent.width
            height: 26

            PhoneAdbHead {
                id: headTitle

                anchors.verticalCenter: parent.verticalCenter
                text: "Apk files"
            }

            Label {
                anchors.left: headTitle.right
                anchors.leftMargin: 8
                anchors.right: refresh.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "in " + (root.dir !== "" ? root.dir : "your Downloads") + ", newest first · click one to pick it"
                elide: Text.ElideMiddle
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            BarButton {
                id: refresh

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 26
                icon: "\u{F0450}"
                text: "Refresh"
                onClicked: root.load()
            }
        }

        MusicScroll {
            anchors.top: head.bottom
            anchors.topMargin: 6
            anchors.bottom: foot.top
            anchors.bottomMargin: 8
            width: parent.width
            empty: "No .apk files in " + (root.dir !== "" ? root.dir : "Downloads") + ". Download one, or type where it is below."
            model: root.files

            delegate: PhoneAdbRow {
                required property var modelData

                icon: "\u{F0032}"
                iconColor: Theme.success
                title: modelData.name
                titleElide: Text.ElideMiddle
                note: Kind.size(modelData.size) + " · " + root.when(modelData.mtime)
                selected: root.path === modelData.path
                onClicked: root.choose(modelData.path)
            }
        }

        // ── What it said, and the path ────────────────────────────────────────
        Column {
            id: foot

            anchors.bottom: parent.bottom
            width: parent.width
            spacing: 8

            Rectangle {
                width: parent.width
                height: stripText.implicitHeight + 18
                visible: root.busy || root.resultText !== ""
                radius: 14
                color: Theme.withAlpha(root.busy ? Theme.primary : root.resultKind === "bad" ? Theme.error : root.resultKind === "ok" ? Theme.success : Theme.warning, 0.14)

                Icon {
                    id: spin

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.busy
                    text: "\u{F0450}"
                    font.pixelSize: 15
                    color: Theme.primary

                    RotationAnimator on rotation {
                        running: spin.visible
                        from: 0
                        to: 360
                        duration: 1100
                        loops: Animation.Infinite
                    }
                }

                Label {
                    id: stripText

                    x: root.busy ? 38 : 14
                    width: parent.width - x - 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.busy ? "Installing " + root.fileName(root.path) + " on the phone… A big file takes a while." : root.resultText
                    wrapMode: Text.Wrap
                    font.pixelSize: 11
                    font.weight: Font.Normal
                }
            }

            Row {
                width: parent.width
                spacing: 8

                PhoneField {
                    id: field

                    width: parent.width - go.width - 8
                    hint: "Path to an .apk file"
                    onTextChanged: root.armed = ""
                    onAccepted: go.clicked(Qt.LeftButton)
                }

                BarButton {
                    id: go

                    readonly property bool sure: root.armed !== "" && root.armed === root.path

                    implicitHeight: 32
                    icon: "\u{F09D5}"
                    text: root.busy ? "Installing…" : sure ? "Sure?" : "Install"
                    dim: root.busy || root.path === ""
                    iconColor: sure ? Theme.error : Theme.text
                    textColor: sure ? Theme.error : Theme.text
                    onClicked: root.install()
                }
            }
        }
    }

    // Keys section: type text, press phone keys (queued, so a quick run lands in order), open a link.
    component PhoneAdbKeys: Column {
        id: root

        property string serial: ""
        // this section is on screen, and the page is live
        property bool active: false

        signal say(string text, string kind)

        function typeText(t) {
            if (t === "" || typeCall.running)
                return;
            typeCall.call(["type", t], r => {
                if (r.ok)
                    typeField.text = "";
                root.say(r.msg ?? "", r.ok ? "ok" : "bad");
            });
        }

        function openLink(u) {
            if (u === "" || linkCall.running)
                return;
            linkCall.call(["link", u], r => {
                if (r.ok)
                    linkField.text = "";
                root.say(r.msg ?? "", r.ok ? "ok" : "bad");
            });
        }

        function press(name) {
            keyCall.call(["key", name], r => {
                if (!r.ok)
                    root.say(r.msg ?? "", "bad");
            });
        }

        onActiveChanged: if (!active) {
            typeField.text = "";
            linkField.text = "";
        }

        spacing: 14

        PhoneAdbCall {
            id: typeCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: keyCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: linkCall

            serial: root.serial
        }

        // ── Type ──────────────────────────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 6

            PhoneAdbHead {
                text: "Type on the phone"
            }

            Row {
                width: parent.width
                spacing: 8

                PhoneField {
                    id: typeField

                    width: parent.width - typeGo.width - 8
                    hint: "Text for the phone's open text box"
                    onAccepted: root.typeText(text)
                }

                BarButton {
                    id: typeGo

                    implicitHeight: 32
                    icon: "\u{F030C}"
                    text: typeCall.running ? "Typing…" : "Type"
                    dim: typeField.text === "" || typeCall.running
                    onClicked: root.typeText(typeField.text)
                }
            }

            Label {
                width: parent.width
                text: "It goes where the phone's cursor is. Letters, digits and plain punctuation only: accents, emoji and other scripts have no key, so adb can't type them."
                wrapMode: Text.Wrap
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        // ── Keys ──────────────────────────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 6

            PhoneAdbHead {
                text: "Keys"
            }

            Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: [
                        { key: "back", icon: "\u{F004D}", text: "Back" },
                        { key: "home", icon: "\u{F02DC}", text: "Home" },
                        { key: "recents", icon: "\u{F0763}", text: "Recent apps" },
                        { key: "power", icon: "\u{F0425}", text: "Power", tip: "Turns the screen on or off" },
                        { key: "volup", icon: "\u{F075D}", text: "Volume up" },
                        { key: "voldown", icon: "\u{F075E}", text: "Volume down" },
                        { key: "enter", icon: "\u{F0311}", text: "Enter" },
                        { key: "delete", icon: "\u{F006E}", text: "Delete", tip: "Deletes the character before the cursor" }
                    ]

                    BarButton {
                        required property var modelData

                        implicitHeight: 30
                        icon: modelData.icon
                        text: modelData.text
                        tooltip: modelData.tip ?? ""
                        onClicked: root.press(modelData.key)
                    }
                }
            }
        }

        // ── A link ────────────────────────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 6

            PhoneAdbHead {
                text: "Open a link on the phone"
            }

            Row {
                width: parent.width
                spacing: 8

                PhoneField {
                    id: linkField

                    width: parent.width - linkGo.width - 8
                    hint: "https://… or http://…"
                    onAccepted: root.openLink(text.trim())
                }

                BarButton {
                    id: linkGo

                    implicitHeight: 32
                    icon: "\u{F03CC}"
                    text: linkCall.running ? "Sending…" : "Open"
                    dim: linkField.text.trim() === "" || linkCall.running
                    onClicked: root.openLink(linkField.text.trim())
                }
            }

            Label {
                width: parent.width
                text: "The phone's browser (or the app that handles that address) opens it. Unlock the phone to see it."
                wrapMode: Text.Wrap
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }

    // Logs section: recent logcat errors, newest first, with a filter; a crash's stack is one row (click copies).
    // Live logcat and Shell open a terminal.
    component PhoneAdbLogs: Item {
        id: root

        property string serial: ""
        // this section is on screen, and the page is live
        property bool active: false

        // [{ when, tag, level, msg, more, text, search }] and what was read
        property var rows: []
        property bool loaded: false
        property string failure: ""
        // what the filter box holds
        property alias query: filter.text
        // the row whose text was copied just now
        property int copied: -1
        readonly property bool loading: readCall.running
        readonly property var shown: {
            const q = filter.text.trim().toLowerCase();
            return q === "" ? rows : rows.filter(r => r.search.includes(q));
        }

        signal say(string text, string kind)

        function load() {
            if (readCall.running)
                return;
            failure = "";
            readCall.call(["logs"], r => {
                if (!root.active)
                    return;
                if (r.ok) {
                    root.rows = (r.rows ?? []).map(x => Object.assign({}, x, { search: (x.tag + " " + x.text).toLowerCase() }));
                    root.loaded = true;
                } else {
                    root.failure = r.msg ?? "Couldn't read the log";
                }
            });
        }

        function copy(i) {
            Quickshell.clipboardText = shown[i].text;
            copied = i;
            copiedTimer.restart();
        }

        // A terminal, in its own window: the script opens it.
        function terminal(action) {
            termCall.call([action], r => root.say(r.msg ?? "", r.ok ? "ok" : "bad"));
        }

        onActiveChanged: {
            if (active) {
                load();
            } else {
                rows = [];
                loaded = false;
                failure = "";
                filter.text = "";
            }
        }
        onSerialChanged: if (active) load()

        PhoneAdbCall {
            id: readCall

            serial: root.serial
        }

        PhoneAdbCall {
            id: termCall

            serial: root.serial
        }

        Timer {
            id: copiedTimer

            interval: 1500
            onTriggered: root.copied = -1
        }

        // ── The filter and the buttons ────────────────────────────────────────
        Row {
            id: bar

            width: parent.width
            spacing: 6

            PhoneField {
                id: filter

                width: parent.width - reload.width - live.width - shell.width - 18
                hint: "Filter by tag or message"
            }

            BarButton {
                id: reload

                implicitHeight: 32
                icon: "\u{F0450}"
                tooltip: "Read the log again"
                dim: root.loading
                onClicked: root.load()
            }

            BarButton {
                id: live

                implicitHeight: 32
                icon: "\u{F07B7}"
                text: "Live logcat"
                tooltip: "adb logcat, in a terminal window"
                onClicked: root.terminal("logcat-live")
            }

            BarButton {
                id: shell

                implicitHeight: 32
                icon: "\u{F018D}"
                text: "Shell"
                tooltip: "adb shell, in a terminal window"
                onClicked: root.terminal("shell")
            }
        }

        Label {
            id: status

            anchors.top: bar.bottom
            anchors.topMargin: 8
            width: parent.width
            text: root.failure !== "" ? root.failure
                : root.loading && !root.loaded ? "Reading the phone's log…"
                : !root.loaded ? ""
                : root.rows.length === 0 ? "No errors in the phone's recent log"
                : filter.text.trim() !== "" ? root.shown.length + " of " + root.rows.length + " errors match"
                : root.rows.length + (root.rows.length === 1 ? " recent error" : " recent errors") + ", newest first · click one to copy it"
            elide: Text.ElideRight
            font.pixelSize: 10
            font.weight: Font.Normal
            color: root.failure !== "" ? Theme.error : Theme.textMuted
        }

        MusicScroll {
            anchors.top: status.bottom
            anchors.topMargin: 6
            anchors.bottom: parent.bottom
            width: parent.width
            empty: root.loaded && root.rows.length > 0 ? "Nothing matches that" : ""
            model: root.shown

            delegate: PhoneAdbRow {
                required property var modelData
                required property int index

                icon: "\u{F00E4}"
                iconColor: modelData.level === "F" ? Theme.error : Theme.warning
                title: modelData.msg !== "" ? modelData.msg : "(no message)"
                note: root.copied === index ? "Copied"
                    : modelData.when + " · " + modelData.tag + (modelData.more > 0 ? " · +" + modelData.more + (modelData.more === 1 ? " line" : " lines") : "")
                onClicked: root.copy(index)
            }
        }
    }

    // Power section: restart, recovery, bootloader, safe mode (phone-menu.sh reboot / safe-mode).
    // Each asks a second click first.
    component PhoneAdbPower: Column {
        id: root

        property string serial: ""
        property bool active: false
        // the row waiting for its second click, for a few seconds
        property string armed: ""

        signal say(string text, string kind)

        spacing: 6

        onActiveChanged: if (!active) armed = ""

        Timer {
            id: disarm
            interval: 4000
            onTriggered: root.armed = ""
        }

        Process {
            id: job

            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const r = JSON.parse(text);
                        root.say(r.msg || "", r.ok ? "ok" : "bad");
                    } catch (e) {
                        root.say("The phone didn't answer", "bad");
                    }
                }
            }
        }

        Label {
            width: parent.width
            text: "Mirroring and the webcam stop while the phone restarts. Over Wi-Fi it comes back on a new port, and the Phone page finds it again by itself."
            wrapMode: Text.Wrap
            font.pixelSize: 11
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        Repeater {
            model: [
                { key: "restart", icon: "\u{F0709}", title: "Restart", sub: "A normal restart", args: ["reboot", "restart"] },
                { key: "recovery", icon: "\u{F0453}", title: "Recovery mode", sub: "For updates and factory resets", args: ["reboot", "recovery"] },
                { key: "bootloader", icon: "\u{F061A}", title: "Bootloader", sub: "Fastboot, for flashing", args: ["reboot", "bootloader"] },
                { key: "safe", icon: "\u{F0483}", title: "Safe mode", sub: "Downloaded apps stay off until a normal restart", args: ["safe-mode"] }
            ]

            Rectangle {
                id: row

                required property var modelData
                readonly property bool sure: root.armed === modelData.key

                width: root.width
                height: 50
                radius: 14
                color: Theme.tileFill

                Icon {
                    id: icon

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.icon
                    font.pixelSize: 17
                    color: Theme.primary
                }

                Column {
                    anchors.left: icon.right
                    anchors.leftMargin: 12
                    anchors.right: go.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        text: row.modelData.title
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Label {
                        width: parent.width
                        text: row.modelData.sub
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }

                BarButton {
                    id: go

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 28
                    text: row.sure ? "Sure?" : "Go"
                    iconColor: row.sure ? Theme.error : Theme.text
                    textColor: row.sure ? Theme.error : Theme.text
                    onClicked: {
                        if (!row.sure) {
                            root.armed = row.modelData.key;
                            disarm.restart();
                            root.say(row.modelData.title + ": the phone restarts now. Click again to go ahead.", "info");
                            return;
                        }
                        root.armed = "";
                        if (job.running)
                            return;
                        job.command = [Paths.script("phone/phone-menu.sh")].concat(row.modelData.args);
                        job.running = true;
                    }
                }
            }
        }
    }
}
