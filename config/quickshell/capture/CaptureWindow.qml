import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets
import Quickshell.Io

// The capture card's window (Bus.card "capture": Capture in the tools card,
// the Snip tile): its own window so its keys work. A DropWindow, so it comes
// out as the bar's corners say; a click outside closes it. Gone at once on
// close (no fade): a screenshot follows right after.
DropWindow {
    id: root

    readonly property int padding: 18

    open: Bus.card === "capture" && onScreen
    cardView: view
    instantClose: true

    WlrLayershell.namespace: "auch-capture"

    onOpenChanged: if (open) keys.forceActiveFocus()

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "capture") Bus.card = ""
    }

    Rectangle {
        id: view

        property bool open: root.open
        // hanging from the strip: the frame's surface is its own
        property bool bare: false

        width: 480
        height: card.implicitHeight + root.padding * 2
        radius: Theme.box(28)
        color: bare ? "transparent" : Theme.cardFill
        border.color: bare ? "transparent" : Theme.islandBorder
        border.width: 1
        // Gone at once on close (no fade): a screenshot follows right after.
        opacity: bare || open ? 1 : 0
        transform: Translate {
            y: view.bare || view.open ? 0 : -10
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            enabled: view.open
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Item {
            id: keys

            anchors.fill: parent
            focus: root.open
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape)
                    Bus.card = "";
                else if (!card.key(event))
                    return;
                event.accepted = true;
            }

            CaptureCard {
                id: card

                x: root.padding
                y: root.padding
                width: parent.width - root.padding * 2
                shown: root.open
            }
        }
    }

    // The capture card: a screenshot or a recording, with an optional delay;
    // it closes before anything is taken.
    //   Screenshot  area or window, frozen area, this screen, all screens: copied,
    //               then satty to mark up (Save keeps it in ~/Pictures/Screenshots);
    //               Text (OCR), QR code, Google Lens (the picture goes to Google)
    //   Record      area or screen, sound (none, system, mic, both), full or half
    //               size, to ~/Videos/Recordings; the bar's red pill stops it
    //   Recent      last recordings and instant replays: play, folder, Trash
    //   Tab  screenshot / record    1-7  take that one    Esc  close
    component CaptureCard: Column {
        id: root

        property bool shown: false
        property string tab: "shot"     // "shot" or "record"
        property int delay: 0
        property string audio: "none"
        property bool half: false

        readonly property var shots: [
            { mode: "s", icon: "\u{F0A6D}", label: "Area or window", hint: "drag, loop, or click a window" },
            { mode: "sf", icon: "\u{F018F}", label: "Quick copy", hint: "an area, to the clipboard" },
            { mode: "m", icon: "\u{F0E51}", label: "This screen", hint: "where you are" },
            { mode: "p", icon: "\u{F037A}", label: "All screens", hint: "every monitor" },
            { mode: "sc", icon: "\u{F113D}", label: "Text", hint: "copy the words" },
            { mode: "sq", icon: "\u{F0432}", label: "QR code", hint: "copy what it says" },
            { mode: "lens", icon: "\u{F0977}", label: "Google Lens", hint: "search what's in it" }
        ]
        readonly property var records: [
            { area: true, icon: "\u{F0A6D}", label: "Area", hint: "drag a box" },
            { area: false, icon: "\u{F0379}", label: "Screen", hint: "everything" }
        ]

        function take(i) {
            if (tab === "shot" && i < shots.length)
                Recorder.screenshot(shots[i].mode, delay);
            else if (tab === "record" && i < records.length && !Recorder.recording)
                Recorder.record(records[i].area, audio, half, delay);
        }

        // keys from the window above; true when used
        function key(event) {
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                tab = tab === "shot" ? "record" : "shot";
            else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_7)
                take(event.key - Qt.Key_1);
            else
                return false;
            return true;
        }

        onShownChanged: if (shown) {
            Recorder.check();
            recent.reload();
        }
        onTabChanged: if (tab === "record") recent.reload()

        // ── The last recordings ───────────────────────────────────────────────
        // [{ path, name, size, when }], newest first: recordings and replays (replay.sh)
        property var recordings: []
        // the one whose Trash button was clicked once
        property string trashArmed: ""

        readonly property string replays: Recorder.recordings.replace(/\/Recordings$/, "") + "/Replays"

        function sizeText(bytes) {
            return bytes >= 1073741824 ? (bytes / 1073741824).toFixed(1) + " GB" : bytes >= 1048576 ? Math.round(bytes / 1048576) + " MB" : Math.max(1, Math.round(bytes / 1024)) + " KB";
        }

        function whenText(secs) {
            const d = new Date(secs * 1000), now = new Date();
            const day = d.toDateString() === now.toDateString() ? "Today" : Qt.formatDate(d, "d MMM");
            return day + "  " + Qt.formatTime(d, "HH:mm");
        }

        function play(path) {
            Bus.card = "";
            Quickshell.execDetached(["xdg-open", path]);
        }

        function trash(path) {
            if (trashArmed !== path) {
                trashArmed = path;
                disarm.restart();
                return;
            }
            trashArmed = "";
            Quickshell.execDetached(["gio", "trash", "--", path]);
            reloadSoon.restart();
        }

        Timer {
            id: disarm
            interval: 4000
            onTriggered: root.trashArmed = ""
        }

        Timer {
            id: reloadSoon
            interval: 600
            onTriggered: recent.reload()
        }

        Process {
            id: recent

            function reload() {
                running = false;
                running = true;
            }

            command: ["sh", "-c", 'for d in "$1" "$2"; do [ -d "$d" ] && find "$d" -maxdepth 1 -type f \\( -iname "*.mp4" -o -iname "*.mkv" -o -iname "*.webm" -o -iname "*.mov" \\) -printf "%T@\\t%s\\t%p\\n"; done | sort -rn | head -n 6', "sh", Recorder.recordings, root.replays]
            stdout: StdioCollector {
                onStreamFinished: {
                    root.recordings = text.split("\n").filter(l => l !== "").map(l => {
                        const f = l.split("\t");
                        return { path: f[2], name: f[2].split("/").pop(), size: Number(f[1]), when: Number(f[0]) };
                    });
                }
            }
        }

        spacing: 14

        // back to the card it was opened from (the Snip tile in Controls)
        BackRow {
            allowed: root.shown
        }

        // ── Header: which, and the folder ─────────────────────────────────────
        Item {
            width: parent.width
            height: 34

            Row {
                spacing: 6

                BarButton {
                    implicitHeight: 34
                    icon: "\u{F0100}"
                    text: "Screenshot"
                    active: root.tab === "shot"
                    activeFill: Theme.primary
                    activeContent: Theme.primaryContent
                    onClicked: root.tab = "shot"
                }

                BarButton {
                    implicitHeight: 34
                    icon: "\u{F0EC2}"
                    text: "Record"
                    active: root.tab === "record"
                    activeFill: Theme.primary
                    activeContent: Theme.primaryContent
                    onClicked: root.tab = "record"
                }
            }

            BarButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 32
                icon: "\u{F024B}"
                tooltip: root.tab === "shot" ? "Open the screenshots folder" : "Open the recordings folder"
                onClicked: {
                    Bus.card = "";
                    Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && exec dolphin "$1"', "sh",
                        root.tab === "shot" ? Recorder.screenshots : Recorder.recordings]);
                }
            }
        }

        // ── Recording now ─────────────────────────────────────────────────────
        Rectangle {
            width: parent.width
            height: 60
            radius: 18
            visible: root.tab === "record" && Recorder.recording
            color: Theme.errorContainer

            Row {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    radius: 6
                    color: Theme.error

                    SequentialAnimation on opacity {
                        running: Recorder.recording && root.shown
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 700 }
                        NumberAnimation { to: 1; duration: 700 }
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        text: "Recording · " + Recorder.clock(Recorder.seconds)
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: Theme.errorContainerContent
                    }

                    Label {
                        text: "Saved to " + Recorder.recordings.replace(Paths.home, "~") + " when you stop"
                        font.pixelSize: Theme.smallSize
                        font.weight: Font.Normal
                        color: Theme.errorContainerContent
                    }
                }
            }

            BarButton {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 34
                icon: "\u{F04DB}"
                text: "Stop"
                active: true
                activeFill: Theme.error
                activeContent: Theme.errorContent
                onClicked: Recorder.stop()
            }
        }

        // ── What to take ──────────────────────────────────────────────────────
        Grid {
            width: parent.width
            visible: !(root.tab === "record" && Recorder.recording)
            columns: root.tab === "shot" ? 3 : 2
            spacing: 8

            Repeater {
                model: root.tab === "shot" ? root.shots : root.records

                delegate: Rectangle {
                    id: tile

                    required property var modelData
                    required property int index

                    width: (parent.width - (parent.columns - 1) * 8) / parent.columns
                    height: 82
                    radius: 18
                    color: tileMouse.pressed ? Theme.pressLayer : tileMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        spacing: 3

                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tile.modelData.icon
                            font.pixelSize: 22
                            color: Theme.primary
                        }

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: tile.modelData.label
                            elide: Text.ElideRight
                            font.weight: Font.Bold
                        }

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: (tile.index + 1) + " · " + tile.modelData.hint
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.take(tile.index)
                    }
                }
            }
        }

        OptionRow {
            title: "Delay"
            visible: !(root.tab === "record" && Recorder.recording)

            Repeater {
                model: [0, 3, 5, 10]

                delegate: Choice {
                    required property int modelData
                    text: modelData ? modelData + " s" : "None"
                    selected: root.delay === modelData
                    onClicked: root.delay = modelData
                }
            }
        }

        OptionRow {
            title: "Sound"
            visible: root.tab === "record" && !Recorder.recording

            Repeater {
                model: [
                    { value: "none", label: "None" },
                    { value: "sys", label: "System" },
                    { value: "mic", label: "Mic" },
                    { value: "both", label: "Both" }
                ]

                delegate: Choice {
                    required property var modelData
                    text: modelData.label
                    selected: root.audio === modelData.value
                    onClicked: root.audio = modelData.value
                }
            }
        }

        OptionRow {
            title: "Size"
            visible: root.tab === "record" && !Recorder.recording

            Repeater {
                model: [{ value: false, label: "Full" }, { value: true, label: "Half (smaller file)" }]

                delegate: Choice {
                    required property var modelData
                    text: modelData.label
                    selected: root.half === modelData.value
                    onClicked: root.half = modelData.value
                }
            }
        }

        // ── Recent (the Record side) ──────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 4
            visible: root.tab === "record" && root.recordings.length > 0

            Item {
                width: parent.width
                height: 26

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 4
                    text: "Recent"
                    font.weight: Font.DemiBold
                    color: Theme.textMuted
                }

                BarButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F0770}"
                    text: "Folder"
                    tooltip: Recorder.recordings.replace(Paths.home, "~")
                    onClicked: root.play(Recorder.recordings)
                }
            }

            Repeater {
                model: root.recordings

                Rectangle {
                    id: rec

                    required property var modelData
                    readonly property bool armed: root.trashArmed === modelData.path
                    readonly property bool replay: modelData.path.includes("/Replays/")

                    width: parent.width
                    height: 44
                    radius: 14
                    color: recArea.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                    // a click on the row plays it
                    MouseArea {
                        id: recArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.play(rec.modelData.path)
                    }

                    Icon {
                        id: recIcon
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: rec.replay ? "\u{F044A}" : "\u{F0FCF}"
                        font.pixelSize: 18
                        color: Theme.primary
                    }

                    Column {
                        anchors.left: recIcon.right
                        anchors.leftMargin: 12
                        anchors.right: recButtons.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Label {
                            width: parent.width
                            text: rec.modelData.name
                            elide: Text.ElideMiddle
                            font.pixelSize: 12
                        }

                        Label {
                            text: root.whenText(rec.modelData.when) + "  ·  " + root.sizeText(rec.modelData.size) + (rec.replay ? "  ·  replay" : "")
                            font.pixelSize: Theme.smallSize
                            font.weight: Font.Normal
                            color: Theme.textMuted
                        }
                    }

                    Row {
                        id: recButtons

                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        BarButton {
                            icon: "\u{F040A}"
                            tooltip: "Play"
                            onClicked: root.play(rec.modelData.path)
                        }

                        BarButton {
                            icon: "\u{F09E7}"
                            text: rec.armed ? "To the Trash?" : ""
                            active: rec.armed
                            activeFill: Theme.errorContainer
                            activeContent: Theme.errorContainerContent
                            tooltip: rec.armed ? "" : "Move to the Trash"
                            onClicked: root.trash(rec.modelData.path)
                        }
                    }
                }
            }
        }

        Label {
            width: parent.width
            text: root.tab === "shot" ? "Copied to the clipboard and opened in satty to mark up; satty's Save (Ctrl+S) keeps it in " + Recorder.screenshots.replace(Paths.home, "~") + "."
                : "Area: drag a box after the card closes (Esc cancels). Stop with the red pill in the bar, or Super+Alt+R."
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.smallSize
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Options ───────────────────────────────────────────────────────────
    component OptionRow: Row {
        property string title

        spacing: 6

        Label {
            anchors.verticalCenter: parent.verticalCenter
            width: 62
            text: parent.title
            color: Theme.textMuted
        }
    }
}
