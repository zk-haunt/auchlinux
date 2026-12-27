import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.UPower
import qs.common
import qs.mixer
import qs.network
import qs.services
import qs.widgets
import "nd.js" as N
import QtQuick.Effects
import qs.tools

// The pacman quick settings (Super+Shift+Z; Bus.card "ndquick"): a black panel
// from the status bar's Wi-Fi and battery; monochrome (on is white).
//   header      the date in dot-matrix digits, Settings, power
//   big tiles   Wi-Fi, Bluetooth (icon switches, rest opens the page)
//   sliders     brightness and volume, the level in dots
//   tiles       in swipeable pages at three sizes, as the phone's
//               (QuickTilePager, below); the pencil edits them
//               (services/QuickTiles.qml)
// Pages (Bus.cardPage): "wifi", "bluetooth", "sound" under a back arrow; the
// next open is the main page.
NPanel {
    id: root

    property var statusBar: null
    property string page: ""
    property bool holdingBrightness: false
    // the pencil: the tiles are being picked
    property bool editing: false

    readonly property var wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: (wifiDevice?.networks.values ?? []).find(n => n.connected) ?? null
    readonly property var btConnected: (Bluetooth.defaultAdapter?.devices.values ?? []).filter(d => d.connected)
    readonly property real bodyRoom: Math.min(520, modelData.height - 200)
    readonly property real inner: panelWidth - 32

    function setPage(p) {
        root.page = ["wifi", "bluetooth", "sound"].includes(p) ? p : "";
    }

    function syncBrightness() {
        const want = root.open && root.page === "";
        if (want === root.holdingBrightness)
            return;
        root.holdingBrightness = want;
        if (want)
            Brightness.hold();
        else
            Brightness.release();
    }

    name: Style.route("controls").card
    bars: statusBar ? [statusBar] : []
    align: "right"
    keyboardOnDemand: true
    panelWidth: 350
    panelHeight: column.implicitHeight

    onOpenChanged: {
        if (root.open) {
            root.setPage(Bus.cardPage);
            Toggles.refresh();
            tiles.opened();
        } else {
            root.editing = false;
        }
        root.syncBrightness();
    }
    onPageChanged: root.syncBrightness()
    Component.onDestruction: if (root.holdingBrightness) Brightness.release()

    Connections {
        target: Bus
        function onCardPageChanged() {
            Qt.callLater(() => {
                if (Bus.card === root.name)
                    root.setPage(Bus.cardPage);
            });
        }
    }

    SystemClock {
        id: time
        precision: SystemClock.Minutes
    }

    Column {
        id: column

        width: root.panelWidth

        // ── Main page ─────────────────────────────────────────────────────
        Column {
            visible: root.page === ""
            x: 16
            width: root.inner
            topPadding: 16
            bottomPadding: 18
            spacing: 14

            Item {
                width: parent.width
                height: 38

                DotText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDate(time.date, "ddd d MMM").toUpperCase()
                    size: 20
                    color: root.c.text
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // The pencil: pick the tiles; a tick while picking.
                    Round {
                        icon: root.editing ? "check" : "pencil_simple"
                        on: root.editing
                        size: 36
                        onClicked: root.editing = !root.editing
                    }

                    Round {
                        icon: "gear"
                        on: false
                        size: 36
                        onClicked: {
                            Bus.card = "";
                            Bus.settingsOpen = true;
                        }
                    }

                    Round {
                        icon: "power"
                        on: false
                        size: 36
                        red: true
                        onClicked: Bus.show("power")
                    }
                }
            }

            Row {
                visible: !root.editing
                width: parent.width
                spacing: 10

                Big {
                    width: (parent.width - parent.spacing) / 2
                    on: Toggles.wifi
                    icon: Toggles.wifi ? "wifi_high" : "wifi_slash"
                    title: "WI-FI"
                    subtitle: !Toggles.wifi ? "Off" : root.wifiNet ? root.wifiNet.name : "Not connected"
                    onToggled: Toggles.flip("wifi")
                    onOpened: Bus.cardPage = "wifi"
                }

                Big {
                    width: (parent.width - parent.spacing) / 2
                    on: Toggles.bluetooth
                    icon: Toggles.bluetooth ? "bluetooth" : "bluetooth_slash"
                    title: "BLUETOOTH"
                    subtitle: !Toggles.bluetooth ? "Off" : root.btConnected.length === 1 ? root.btConnected[0].name
                        : root.btConnected.length > 1 ? root.btConnected.length + " devices" : "On"
                    onToggled: Toggles.flip("bluetooth")
                    onOpened: Bus.cardPage = "bluetooth"
                }
            }

            Bar {
                visible: Brightness.present && !root.editing
                icon: "sun"
                value: Brightness.value
                onMoved: v => Brightness.set(Math.max(0.01, v))
            }

            Bar {
                visible: !root.editing
                icon: Audio.muted || Audio.volume === 0 ? "speaker_x" : Audio.volume < 0.5 ? "speaker_low" : "speaker_high"
                value: Audio.volume / Audio.span
                enabled: Audio.hasOutput
                more: true
                onMoved: v => Audio.setVolume(v * Audio.span)
                onMoreClicked: Bus.cardPage = "sound"
            }

            // The tiles the pencil picked, in pages: swipe, or turn the wheel.
            // While picking, the Wi-Fi tiles and the sliders give way and the
            // tiles that could come in sit below.
            QuickTilePager {
                id: tiles

                width: parent.width
                editing: root.editing
            }
        }

        // ── A page: Wi-Fi, Bluetooth or Sound ─────────────────────────────
        Column {
            visible: root.page !== ""
            width: parent.width
            topPadding: 12
            bottomPadding: 14
            spacing: 8

            Item {
                x: 10
                width: parent.width - 20
                height: 40

                Round {
                    id: back

                    anchors.verticalCenter: parent.verticalCenter
                    icon: "caret_left"
                    on: false
                    size: 36
                    onClicked: Bus.cardPage = ""
                }

                DotText {
                    x: back.width + 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: ({ wifi: "WI-FI", bluetooth: "BLUETOOTH", sound: "SOUND" })[root.page] ?? ""
                    size: 20
                    color: root.c.text
                }

                // A switch: white while on.
                Rectangle {
                    visible: root.page === "wifi" || root.page === "bluetooth"
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool on: root.page === "wifi" ? Toggles.wifi : Toggles.bluetooth
                    width: 46
                    height: 26
                    radius: 13
                    color: on ? root.c.on : root.c.raised
                    border.width: on ? 0 : 1
                    border.color: root.c.line

                    Rectangle {
                        width: 18
                        height: 18
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        x: parent.on ? parent.width - width - 4 : 4
                        color: parent.on ? root.c.onInk : root.c.muted
                        Behavior on x {
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Toggles.flip(root.page)
                    }
                }

                Row {
                    visible: root.page === "sound"
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Chip {
                        text: "150%"
                        on: mixer.overdrive
                        onClicked: mixer.setOverdrive(!mixer.overdrive)
                    }

                    Chip {
                        visible: mixer.hasPavucontrol
                        text: "More"
                        on: false
                        onClicked: mixer.launch(["sh", "-c", "pavucontrol-qt || pavucontrol"])
                    }
                }
            }

            Item {
                x: 16
                width: parent.width - 32
                height: scroller.height

                Flickable {
                    id: scroller

                    width: parent.width
                    height: Math.min(contentHeight, root.bodyRoom)
                    contentWidth: width
                    contentHeight: root.page === "wifi" ? wifi.implicitHeight
                        : root.page === "bluetooth" ? bluetooth.implicitHeight
                        : root.page === "sound" ? mixer.implicitHeight
                        : 0
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    clip: true

                    WifiCard {
                        id: wifi

                        header: false
                        width: scroller.width
                        visible: root.page === "wifi"
                        shown: root.open && root.page === "wifi"
                    }

                    BluetoothCard {
                        id: bluetooth

                        header: false
                        width: scroller.width
                        visible: root.page === "bluetooth"
                        shown: root.open && root.page === "bluetooth"
                    }

                    Mixer {
                        id: mixer

                        header: false
                        width: scroller.width
                        visible: root.page === "sound"
                        open: root.open && root.page === "sound"
                    }
                }
            }
        }
    }

    // A round button: white while on; `red` for the power button's icon.
    component Round: Rectangle {
        id: round

        property string icon
        property bool on
        property bool red: false
        property real size: 40

        signal clicked

        width: size
        height: size
        radius: size / 2
        color: on ? root.c.on : Theme.withAlpha(root.c.text, roundMouse.containsMouse ? 0.14 : 0.07)
        border.width: on ? 0 : 1
        border.color: root.c.line

        PhosphorIcon {
            anchors.centerIn: parent
            name: round.icon
            size: round.size * 0.44
            color: round.red ? N.red : round.on ? root.c.onInk : root.c.text
        }

        MouseArea {
            id: roundMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: round.clicked()
        }
    }

    // A big tile: the icon switches it; the rest opens its page.
    component Big: Rectangle {
        id: big

        property bool on
        property string icon
        property string title
        property string subtitle

        signal toggled
        signal opened

        height: 64
        radius: N.tileRadius
        color: on ? root.c.on : root.c.raised
        border.width: on ? 0 : 1
        border.color: root.c.line

        readonly property color ink: on ? root.c.onInk : root.c.text

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: big.opened()
        }

        Rectangle {
            id: bigIcon

            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            height: 40
            radius: 20
            color: Theme.withAlpha(big.ink, bigIconMouse.containsMouse ? 0.16 : 0.08)

            PhosphorIcon {
                anchors.centerIn: parent
                name: big.icon
                size: 18
                color: big.ink
            }

            MouseArea {
                id: bigIconMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: big.toggled()
            }
        }

        Column {
            anchors.left: bigIcon.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter

            DotText {
                width: parent.width
                text: big.title
                size: 14
                elide: Text.ElideRight
                color: big.ink
            }

            // The network's or device's name: plain text.
            Text {
                width: parent.width
                text: big.subtitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: "Space Grotesk"
                font.pixelSize: 11
                color: Theme.withAlpha(big.ink, 0.65)
            }
        }
    }

    // A thick slider: the fill white, the icon on it, the level in dots.
    component Bar: Item {
        id: bar

        property string icon
        property real value: 0
        property bool enabled: true
        property bool more: false

        signal moved(real v)
        signal moreClicked

        width: parent.width
        height: 46
        opacity: enabled ? 1 : 0.5

        Rectangle {
            id: track

            width: parent.width - (bar.more ? 52 : 0)
            height: parent.height
            radius: height / 2
            color: root.c.raised
            border.width: 1
            border.color: root.c.line
            clip: true

            Rectangle {
                width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, bar.value)))
                height: parent.height
                radius: height / 2
                color: root.c.on
                Behavior on width {
                    enabled: !drag.pressed
                    NumberAnimation { duration: 120 }
                }
            }

            PhosphorIcon {
                x: (parent.height - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                name: bar.icon
                size: 18
                fill: true
                color: root.c.onInk
            }

            DotText {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(Math.max(0, Math.min(1, bar.value)) * 100)
                size: 15
                color: bar.value > 0.85 ? root.c.onInk : root.c.text
            }

            MouseArea {
                id: drag

                anchors.fill: parent
                enabled: bar.enabled
                onPressed: m => bar.moved(Math.max(0, Math.min(1, m.x / track.width)))
                onPositionChanged: m => {
                    if (pressed)
                        bar.moved(Math.max(0, Math.min(1, m.x / track.width)));
                }
                onWheel: w => bar.moved(Math.max(0, Math.min(1, bar.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
            }
        }

        Round {
            visible: bar.more
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            icon: "sliders_horizontal"
            on: false
            size: 46
            onClicked: bar.moreClicked()
        }
    }

    // A small capsule (the Sound page's).
    component Chip: Rectangle {
        id: chip

        property string text
        property bool on

        signal clicked

        width: chipLabel.implicitWidth + 20
        height: 28
        radius: 14
        color: on ? root.c.on : Theme.withAlpha(root.c.text, chipMouse.containsMouse ? 0.14 : 0.07)
        border.width: on ? 0 : 1
        border.color: root.c.line

        Text {
            id: chipLabel

            anchors.centerIn: parent
            text: chip.text
            font.family: "Space Grotesk"
            font.pixelSize: 11
            color: chip.on ? root.c.onInk : root.c.text
        }

        MouseArea {
            id: chipMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: chip.clicked()
        }
    }

    // The quick tiles as the phone's: QuickTiles in pages of four by two cells,
    // each at one of three sizes (QTile, below), dots under them.
    //   swipe     drag, the wheel or a touchpad; a dot goes to its page
    //   editing   red minus removes, the handle steps the size, hold (1/3 s) and
    //             drag to move (an edge turns the page); reset and hint under the
    //             dots, then the tiles you can add, four a row, scrolling
    // One pointer area takes every press, so a swipe can start on a tile.
    component QuickTilePager: Item {
        id: root

        // the tiles' key in services/QuickTiles.qml
        readonly property string style: "pacman"
        // the pencil: the tiles are being edited
        property bool editing: false

        readonly property var c: N.palette(Theme.dark)

        // ── The grid ──────────────────────────────────────────────────────────
        // Four cells across, as the round tiles were; two rows, which is what
        // they took (a row of 52 and its name was 71). Cells are square: a small
        // tile is a disc, a wide one two cells, a large one two by two.
        readonly property int cols: 4
        readonly property int rows: 2
        readonly property real gap: 10
        readonly property real cell: (width - (cols - 1) * gap) / cols
        readonly property real unit: cell + gap
        readonly property real pagesHeight: rows * cell + (rows - 1) * gap
        // The pages are cut a little beyond the grid, so a badge, a handle or a
        // lifted tile at its edge isn't; the next page starts a whole cut away.
        readonly property real edge: 14
        readonly property real edgeV: 8
        readonly property real step: width + 2 * edge

        // ── What is shown ─────────────────────────────────────────────────────
        readonly property var pages: QuickTiles.pages(style, cols, rows)
        readonly property int count: pages.length
        readonly property var spare: QuickTiles.spare(style)
        readonly property bool changed: QuickTiles.changed(style)
        property int page: 0
        // off for a jump (opening on the first page)
        property bool animate: true

        // ── The pointer ───────────────────────────────────────────────────────
        // the tile under it (hoverId) and which part of it
        property string hoverId: ""
        property string hoverPart: ""
        // the tile being pressed (a click's feedback)
        property string pressId: ""
        // the tile lifted, where the pointer has it, where on the tile it took it
        // (the pages' own coordinates), and the tile it is over
        property string dragId: ""
        property var dragEntry: null
        // its item, which only changes when something is lifted
        readonly property var lifted: dragId !== "" && dragEntry ? viewOf(dragEntry) : null
        property real dragPX: 0
        property real dragPY: 0
        property real grabX: 0
        property real grabY: 0
        property string targetId: ""
        // which edge the lifted tile is at: -1 left, 1 right, 0 neither
        property int edgeWant: 0
        // the wheel: what it has turned, and whether this turn already flipped
        property real wheelSum: 0
        property bool wheelLocked: false
        // how far a press may wander and still be a click, and how long a hold is
        readonly property real slop: 8
        readonly property int holdMs: 330
        readonly property real edgeZone: 34

        // the add list's view
        property alias addView: addList.view

        // ── The editor's room ─────────────────────────────────────────────────
        readonly property int addRowHeight: 84
        readonly property int addRowGap: 8
        // two rows and a little of the third, so it shows it scrolls
        readonly property real addRoom: 204
        readonly property int spareRows: Math.ceil(spare.length / cols)
        readonly property real addHeight: spareRows === 0 ? 0 : Math.min(addRoom, spareRows * addRowHeight + (spareRows - 1) * addRowGap)
        // the dots, with the reset button beside them while editing
        readonly property real controlsHeight: editing ? 30 : count > 1 ? 16 : 0

        implicitHeight: pagesHeight + (editing ? 6 + controlsHeight + 8 + hint.implicitHeight + (spareRows > 0 ? 10 + addHeight : 0) : count > 1 ? 6 + controlsHeight : 0)
        height: implicitHeight
        // with no tile at all there is nothing to show (the pencil still does)
        visible: editing || count > 1 || pages[0].length > 0

        // The Phosphor icon of each tool (phosphor.js); a tool that isn't here
        // draws its own glyph.
        readonly property var toolIcons: ({
                "Updates": "arrow_circle_up",
                "Music": "music_notes",
                "Recognise music": "waveform",
                "Notes": "notepad",
                "Timer": "timer",
                "Draw": "scribble_loop",
                "Capture": "camera",
                "Fastfetch": "terminal_window",
                "Network": "wifi_high",
                "AppArmor": "shield",
                "Lynis": "gauge",
                "Logs": "list_bullets",
                "Virus scan": "virus",
                "Clean-up": "broom",
                "Report IP/URL": "warning",
                "Phone": "device_mobile",
                "File shares": "folder_simple_user",
                "Wallpaper": "image",
                "Replay": "record"
            })

        // A tile's icon, name and the line under it; whether it is on and what it
        // does are QuickTiles'.
        function info(id) {
            if (QuickTiles.isTool(id)) {
                const t = QuickTiles.toolInfo(id);
                const icon = toolIcons[t.name] ?? "";
                return { icon: icon, glyph: icon === "" ? t.glyph : "", label: t.name, subtitle: t.summary };
            }
            const state = QuickTiles.isOn(id) ? "On" : "Off";
            switch (id) {
            case "dnd":
                return { icon: Notifs.dnd ? "bell_slash" : "bell", glyph: "", label: "Silent", subtitle: state };
            case "nightlight":
                return { icon: "moon_stars", glyph: "", label: "Night light", subtitle: state };
            case "dark":
                return { icon: "circle_half", glyph: "", label: "Dark theme", subtitle: state };
            case "caffeine":
                return { icon: "coffee", glyph: "", label: "Stay awake", subtitle: state };
            case "airplane":
                return { icon: "airplane_tilt", glyph: "", label: "Airplane", subtitle: state };
            case "mic":
                return { icon: Audio.micMuted ? "microphone_slash" : "microphone", glyph: "", label: "Microphone", subtitle: !Audio.hasMic ? "None" : Audio.micMuted ? "Muted" : "Live" };
            case "speaker":
                return { icon: Audio.muted ? "speaker_x" : "speaker_high", glyph: "", label: "Sound", subtitle: !Audio.hasOutput ? "None" : Audio.muted ? "Muted" : Math.round(Audio.volume * 100) + "%" };
            case "flashbang":
                return { icon: "sun_dim", glyph: "", label: "Anti-flashbang", subtitle: state };
            case "greyscale":
                return { icon: "drop_slash", glyph: "", label: "Greyscale", subtitle: state };
            case "invert":
                return { icon: "circle_half_tilt", glyph: "", label: "Invert", subtitle: state };
            case "paper":
                return { icon: "book_open", glyph: "", label: "Paper", subtitle: state };
            case "picker":
                return { icon: "eyedropper", glyph: "", label: "Colour picker", subtitle: "Tap to pick" };
            case "offline":
                return { icon: "cloud_slash", glyph: "", label: "Offline", subtitle: state };
            case "saver":
                return { icon: "leaf", glyph: "", label: "Battery saver", subtitle: state };
            case "record":
                return { icon: "record", glyph: "", label: "Record", subtitle: Toggles.recording ? "Recording" : "Tap to start" };
            }
            return { icon: "circle", glyph: "", label: id, subtitle: "" };
        }

        // The panel opened: on the first page, the tools' status fresh.
        function opened() {
            animate = false;
            page = 0;
            touch.offset = 0;
            animate = true;
            hoverId = "";
            hoverPart = "";
            QuickTiles.refreshTools(style);
        }

        function goTo(n) {
            page = Math.max(0, Math.min(count - 1, n));
        }

        function pageOf(id) {
            return pages.findIndex(list => list.some(e => e.id === id));
        }

        // A tile from the add list comes in at the end: show the page it landed on.
        function added(id) {
            QuickTiles.add(style, id);
            if (QuickTiles.isTool(id))
                QuickTiles.refreshTools(style);
            Qt.callLater(() => {
                const p = root.pageOf(id);
                if (p >= 0)
                    root.goTo(p);
            });
        }

        // What a tap does: a switch or tool acts; while editing the red minus
        // takes the tile out and the handle steps its size.
        function tapped(e, part) {
            if (!editing)
                QuickTiles.act(e.id);
            else if (part === "badge")
                QuickTiles.remove(style, e.id);
            else if (part === "handle")
                QuickTiles.cycleSize(style, e.id);
        }

        // ── Where things are ──────────────────────────────────────────────────
        // A point of the pointer area as the page under it and the point in that
        // page's own coordinates (its first cell's corner is 0, 0).
        function locate(mx, my) {
            const sx = mx - strip.x;
            const p = Math.max(0, Math.min(count - 1, Math.floor(sx / step)));
            return { p: p, x: sx - p * step - edge, y: my - strip.y };
        }

        function rectOf(e) {
            return { x: e.x * unit, y: e.y * unit, w: e.w * cell + (e.w - 1) * gap, h: e.h * cell + (e.h - 1) * gap };
        }

        function viewOf(e) {
            return tileViews.itemAt(e.index);
        }

        // Whether a point is on the tile's own shape (the disc or the pill, not
        // the corner of its box).
        function inside(e, x, y) {
            const r = rectOf(e);
            const px = x - r.x, py = y - r.y;
            if (px < 0 || py < 0 || px > r.w || py > r.h)
                return false;
            if (e.size === "large")
                return true;
            const rad = r.h / 2;
            const cx = Math.max(rad, Math.min(r.w - rad, px));
            return Math.hypot(px - cx, py - rad) <= rad + 1;
        }

        // The tile under a point of page p and the part of it: { entry, part },
        // or null.
        function pick(p, x, y) {
            for (const e of (pages[p] ?? [])) {
                const r = rectOf(e);
                if (x < r.x - 5 || y < r.y - 5 || x > r.x + r.w + 5 || y > r.y + r.h + 5)
                    continue;
                const view = viewOf(e);
                const part = view && editing ? view.partAt(x - r.x, y - r.y) : "body";
                if (part !== "body" || inside(e, x, y))
                    return { entry: e, part: part };
            }
            return null;
        }

        // The tile whose cells a point is over (the gap after a cell counts as
        // it): where a lifted tile would land.
        function slotAt(p, x, y) {
            const cx = Math.floor(x / unit), cy = Math.floor(y / unit);
            if (cx < 0 || cy < 0 || cx >= cols || cy >= rows)
                return null;
            return (pages[p] ?? []).find(e => cx >= e.x && cx < e.x + e.w && cy >= e.y && cy < e.y + e.h) ?? null;
        }

        function hoverAt(mx, my) {
            const at = locate(mx, my);
            const hit = pick(at.p, at.x, at.y);
            hoverId = hit ? hit.entry.id : "";
            hoverPart = hit && hit.part !== "body" ? hit.part : "";
        }

        // ── Swiping ───────────────────────────────────────────────────────────
        // Past the first or last page the pages give way a third as far.
        function rubber(dx) {
            return (page === 0 && dx > 0) || (page === count - 1 && dx < 0) ? dx * 0.33 : dx;
        }

        // The finger let go `dx` from where it began, at `v` pixels a millisecond:
        // far or fast enough goes on to the next page.
        function settle(dx, v) {
            let to = page;
            if (dx < -step * 0.2 || v < -0.4)
                to = page + 1;
            else if (dx > step * 0.2 || v > 0.4)
                to = page - 1;
            touch.swiping = false;
            touch.offset = 0;
            goTo(to);
        }

        // one flip per wheel or touchpad turn: counts, flips at a notch, waits out
        // coasting; down and right go on, up and left back
        function wheeled(w) {
            w.accepted = true;
            const dx = w.pixelDelta.x !== 0 ? w.pixelDelta.x : w.angleDelta.x / 2;
            const dy = w.pixelDelta.y !== 0 ? w.pixelDelta.y : w.angleDelta.y / 2;
            const d = Math.abs(dx) > Math.abs(dy) ? dx : dy;
            if (d === 0)
                return;
            wheelQuiet.restart();
            if (wheelLocked)
                return;
            wheelSum += d;
            if (Math.abs(wheelSum) >= 50) {
                goTo(page + (wheelSum < 0 ? 1 : -1));
                wheelSum = 0;
                wheelLocked = true;
            }
        }

        // ── Moving a tile ─────────────────────────────────────────────────────
        // The hold is up: lift the tile that was pressed.
        function lift() {
            const e = touch.down;
            if (!e || !editing || touch.part !== "body" || touch.moved)
                return;
            const view = viewOf(e);
            if (!view)
                return;
            grabX = touch.downX - strip.x - view.homeX;
            grabY = touch.downY - strip.y - view.homeY;
            dragPX = touch.mouseX;
            dragPY = touch.mouseY;
            dragEntry = e;
            dragId = e.id;
            retarget();
        }

        function dragTo(mx, my) {
            dragPX = mx;
            dragPY = my;
            // at an edge, a pause turns the page under the tile
            const want = mx < edgeZone && page > 0 ? -1 : mx > viewport.width - edgeZone && page < count - 1 ? 1 : 0;
            if (want !== edgeWant) {
                edgeWant = want;
                if (want !== 0)
                    edgeTimer.restart();
                else
                    edgeTimer.stop();
            }
            retarget();
        }

        // the tile the lifted one is over
        function retarget() {
            if (dragId === "")
                return;
            const at = locate(dragPX, dragPY);
            const hit = slotAt(at.p, at.x, at.y);
            targetId = hit && hit.id !== dragId ? hit.id : "";
        }

        function endDrag() {
            edgeTimer.stop();
            edgeWant = 0;
            targetId = "";
            dragEntry = null;
            dragId = "";
        }

        // Let go: onto another tile, the lifted one takes its place in the order;
        // onto room left on a page, it goes after that page's last tile; else it
        // goes back.
        function drop() {
            const from = dragEntry;
            const at = locate(dragPX, dragPY);
            const hit = slotAt(at.p, at.x, at.y);
            let to = -1;
            if (hit && hit.id !== from.id) {
                to = hit.index;
            } else if (!hit && at.x >= 0 && at.y >= 0 && at.x <= cols * unit - gap && at.y <= rows * unit - gap) {
                const list = pages[at.p] ?? [];
                const last = list.length > 0 ? list[list.length - 1].index : -1;
                if (last >= 0 && last !== from.index)
                    to = from.index < last ? last : last + 1;
            }
            endDrag();
            if (to >= 0 && to !== from.index)
                QuickTiles.move(style, from.id, to);
        }

        onEditingChanged: {
            if (!editing && dragId !== "")
                endDrag();
            hoverId = "";
            hoverPart = "";
            // the list of tiles to add starts at its top each time
            if (editing)
                addView.positionViewAtBeginning();
        }

        onCountChanged: {
            if (page > count - 1)
                page = Math.max(0, count - 1);
        }

        onPagesChanged: sync()
        Component.onCompleted: sync()

        // The tiles as a list that keeps each tile's item while the tiles change,
        // so a resize or a move glides instead of redrawing: one row a tile, in
        // order, with the page and the cells the model gave it.
        ListModel {
            id: tileModel
        }

        function sync() {
            const flat = [];
            pages.forEach((list, p) => {
                list.forEach(e => flat.push({ tid: e.id, tsize: e.size, tindex: e.index, tpage: p, tx: e.x, ty: e.y, tw: e.w, th: e.h }));
            });
            for (let i = tileModel.count - 1; i >= 0; i--) {
                if (!flat.some(t => t.tid === tileModel.get(i).tid))
                    tileModel.remove(i);
            }
            flat.forEach((t, i) => {
                let at = -1;
                for (let j = i; j < tileModel.count; j++) {
                    if (tileModel.get(j).tid === t.tid) {
                        at = j;
                        break;
                    }
                }
                if (at < 0) {
                    tileModel.insert(i, t);
                } else {
                    if (at !== i)
                        tileModel.move(at, i, 1);
                    tileModel.set(i, t);
                }
            });
        }

        Timer {
            id: holdTimer

            interval: root.holdMs
            onTriggered: root.lift()
        }

        // a lifted tile that stays at an edge turns the page, and again if it stays
        Timer {
            id: edgeTimer

            interval: 520
            repeat: true
            onTriggered: {
                if (root.edgeWant !== 0)
                    root.goTo(root.page + root.edgeWant);
                if ((root.edgeWant < 0 && root.page === 0) || (root.edgeWant > 0 && root.page === root.count - 1))
                    stop();
            }
        }

        // the wheel's turn is over once it has been quiet a moment
        Timer {
            id: wheelQuiet

            interval: 220
            onTriggered: {
                root.wheelLocked = false;
                root.wheelSum = 0;
            }
        }

        // ── The pages ─────────────────────────────────────────────────────────
        Item {
            id: viewport

            x: -root.edge
            y: -root.edgeV
            width: root.step
            height: root.pagesHeight + 2 * root.edgeV
            clip: true

            Item {
                id: strip

                x: -root.page * root.step + touch.offset
                y: root.edgeV

                Behavior on x {
                    enabled: root.animate && !touch.swiping
                    NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                }

                // The pages gliding under a pointer that has not moved (the wheel,
                // a dot, the edge turned one) change what is under it: what a lifted
                // tile is over, or the tile its hover and tooltip belong to.
                onXChanged: {
                    if (root.dragId !== "")
                        root.retarget();
                    else if (touch.containsMouse && !touch.pressed)
                        root.hoverAt(touch.mouseX, touch.mouseY);
                }

                // where the lifted tile came from
                Rectangle {
                    visible: root.lifted !== null
                    x: root.lifted?.homeX ?? 0
                    y: root.lifted?.homeY ?? 0
                    width: root.lifted?.fitW ?? 0
                    height: root.lifted?.fitH ?? 0
                    radius: root.lifted?.corner ?? 0
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.withAlpha(root.c.text, 0.22)
                }

                Repeater {
                    id: tileViews

                    model: tileModel

                    delegate: QTile {
                        id: tile

                        required property string tid
                        required property string tsize
                        required property int tpage
                        required property int tx
                        required property int ty
                        required property int tw
                        required property int th
                        readonly property var info: root.info(tid)

                        sizeName: tsize
                        icon: info.icon
                        glyph: info.glyph
                        label: info.label
                        subtitle: info.subtitle
                        on: QuickTiles.isOn(tid)
                        editing: root.editing
                        hovered: root.hoverId === tid && root.dragId === ""
                        hoverPart: root.hoverId === tid ? root.hoverPart : ""
                        pressed: root.pressId === tid
                        dragging: root.dragId === tid
                        target: root.targetId === tid
                        animate: root.animate
                        cellX: tx
                        cellY: ty
                        cellsW: tw
                        cellsH: th
                        cell: root.cell
                        gap: root.gap
                        pageShift: root.edge + tpage * root.step
                        dragX: root.dragPX - strip.x - root.grabX
                        dragY: root.dragPY - strip.y - root.grabY
                    }
                }
            }

            MouseArea {
                id: touch

                // where the press began, the tile it was on (and which part), and
                // whether it has gone further than a click goes
                property real downX: 0
                property real downY: 0
                property var down: null
                property string part: ""
                property bool moved: false
                // the pages follow the pointer by `offset`, from where the swipe took hold
                property bool swiping: false
                property real offset: 0
                property real swipeFrom: 0
                property real lastX: 0
                property double lastAt: 0
                // pixels a millisecond, smoothed
                property real speed: 0

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root.dragId !== "" ? Qt.ClosedHandCursor : root.hoverId !== "" || (pressed && down) ? Qt.PointingHandCursor : Qt.ArrowCursor

                onPressed: m => {
                    holdTimer.stop();
                    // a press is no hover: a tile's tooltip goes while it lasts
                    root.hoverId = "";
                    root.hoverPart = "";
                    downX = m.x;
                    downY = m.y;
                    moved = false;
                    swiping = false;
                    speed = 0;
                    lastX = m.x;
                    lastAt = Date.now();
                    const at = root.locate(m.x, m.y);
                    const hit = root.pick(at.p, at.x, at.y);
                    down = hit ? hit.entry : null;
                    part = hit ? hit.part : "";
                    root.pressId = down && !root.editing ? down.id : "";
                    if (down && root.editing && part === "body")
                        holdTimer.restart();
                }

                onPositionChanged: m => {
                    if (!pressed) {
                        root.hoverAt(m.x, m.y);
                        return;
                    }
                    if (root.dragId !== "") {
                        root.dragTo(m.x, m.y);
                        return;
                    }
                    const dx = m.x - downX, dy = m.y - downY;
                    if (!moved && Math.max(Math.abs(dx), Math.abs(dy)) > root.slop) {
                        // while editing, a tile pressed and dragged moves at once:
                        // no hold needed (pages swipe from the space between tiles)
                        if (root.editing && down && part === "body") {
                            holdTimer.stop();
                            root.lift();
                            if (root.dragId !== "") {
                                moved = true;
                                root.dragTo(m.x, m.y);
                                return;
                            }
                        }
                        // no longer a click, and no longer a hold
                        moved = true;
                        holdTimer.stop();
                        root.pressId = "";
                    }
                    // a drag that is mostly sideways swipes the pages, from where it took hold
                    if (moved && !swiping && Math.abs(dx) > root.slop && Math.abs(dx) > Math.abs(dy)) {
                        swiping = true;
                        swipeFrom = m.x;
                        lastX = m.x;
                        lastAt = Date.now();
                    }
                    if (swiping) {
                        offset = root.rubber(m.x - swipeFrom);
                        const now = Date.now();
                        if (now > lastAt)
                            speed = speed * 0.5 + (m.x - lastX) / (now - lastAt) * 0.5;
                        lastX = m.x;
                        lastAt = now;
                    }
                }

                onReleased: m => {
                    holdTimer.stop();
                    root.pressId = "";
                    if (root.dragId !== "") {
                        root.drop();
                    } else if (swiping) {
                        // a finger that stopped before it lifted isn't flicking
                        root.settle(m.x - swipeFrom, Date.now() - lastAt > 80 ? 0 : speed);
                    } else if (!moved && down) {
                        root.tapped(down, part);
                    }
                    down = null;
                }

                onCanceled: {
                    holdTimer.stop();
                    root.pressId = "";
                    if (root.dragId !== "")
                        root.endDrag();
                    if (swiping)
                        root.settle(0, 0);
                    down = null;
                }

                onExited: {
                    if (!pressed) {
                        root.hoverId = "";
                        root.hoverPart = "";
                    }
                }

                onWheel: w => root.wheeled(w)
            }
        }

        // ── The dots, and the way back while editing ──────────────────────────
        Item {
            id: controls

            y: root.pagesHeight + 6
            width: root.width
            height: root.controlsHeight
            visible: height > 0

            // the wheel turns the pages from here too
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: w => root.wheeled(w)
            }

            QTileButton {
                visible: root.editing && root.changed
                anchors.verticalCenter: parent.verticalCenter
                size: 30
                icon: "arrow_counter_clockwise"
                onClicked: QuickTiles.reset(root.style)
            }

            QTileDots {
                anchors.centerIn: parent
                count: root.count
                current: root.page
                onPicked: i => root.goTo(i)
            }
        }

        Text {
            id: hint

            visible: root.editing
            y: controls.y + controls.height + 8
            width: root.width
            horizontalAlignment: Text.AlignHCenter
            text: (root.spare.length > 0 ? "Hold and drag to move, tap to add" : "Hold and drag to move").toUpperCase()
            elide: Text.ElideRight
            font.family: "Space Grotesk"
            font.pixelSize: 11
            font.letterSpacing: 1.2
            color: root.c.muted
        }

        // ── The tiles that could come in ──────────────────────────────────────
        // The shared scrolling list (tools/MusicScroll.qml, its bar and the wheel
        // glide), a row of four a line. Its bar is the wallpaper's colour; this
        // panel is black and white, so the colour is taken out of it.
        MusicScroll {
            id: addList

            visible: root.editing && root.spareRows > 0
            y: hint.y + hint.implicitHeight + 10
            width: root.width
            height: root.addHeight
            view.spacing: root.addRowGap
            model: root.spareRows
            layer.enabled: true
            layer.effect: MultiEffect {
                saturation: -1
            }

            delegate: Item {
                id: row

                required property int index
                readonly property var ids: root.spare.slice(index * root.cols, (index + 1) * root.cols)

                width: ListView.view.width
                height: root.addRowHeight

                Repeater {
                    model: row.ids

                    delegate: QTileAdd {
                        id: entry

                        required property string modelData
                        required property int index
                        readonly property var info: root.info(modelData)

                        x: index * row.width / root.cols
                        width: row.width / root.cols
                        icon: info.icon
                        glyph: info.glyph
                        label: info.label
                        onClicked: root.added(modelData)
                    }
                }
            }
        }
    }

    // One quick tile at one of Android's three sizes: small a disc, wide a pill
    // (icon, name, state), large a rounded square; white while on. Editing shows a
    // red minus and a size handle. It only draws: the pager takes the pointer and
    // asks partAt() what a press hit.
    component QTile: Item {
        id: root

        // what it shows
        property string sizeName: "small"
        property string icon
        property string glyph
        property string label
        property string subtitle
        property bool on: false

        // how the pager is using it
        property bool editing: false
        property bool hovered: false
        // "badge" or "handle" while the pointer is over that part
        property string hoverPart: ""
        property bool pressed: false
        // lifted, following the pointer
        property bool dragging: false
        // a lifted tile is over it
        property bool target: false
        property bool animate: true

        // where it sits in its page, in cells, and how big a cell is
        property int cellX: 0
        property int cellY: 0
        property int cellsW: 1
        property int cellsH: 1
        property real cell: 72
        property real gap: 10
        // where its page starts in the strip of pages
        property real pageShift: 0
        // where the pointer has it, while lifted (the strip's own coordinates)
        property real dragX: 0
        property real dragY: 0

        readonly property var c: N.palette(Theme.dark)
        readonly property bool small: sizeName === "small"
        readonly property bool large: sizeName === "large"
        // plain while editing: a tile's state is not what the editor is about
        readonly property bool lit: on && !editing
        readonly property color ink: lit ? c.onInk : c.text
        readonly property real iconSize: 26

        // the size it is settling to (what partAt() judges by) and the size,
        // place and corners it is drawn at, which follow it at a pace
        readonly property real fitW: cellsW * cell + (cellsW - 1) * gap
        readonly property real fitH: cellsH * cell + (cellsH - 1) * gap
        property real slideX: cellX * (cell + gap)
        property real slideY: cellY * (cell + gap)
        property real slideW: fitW
        property real slideH: fitH
        readonly property real homeX: pageShift + slideX
        readonly property real homeY: slideY
        // the ends of a small or wide tile are half a cell round; a large one
        // keeps nearly that, so the shape stays the family's
        readonly property real corner: large ? Math.round(cell * 0.42) : cell / 2

        // After a drop, how far the tile still is from its place: it glides out of
        // that, from where it was let go, to the place it was given.
        property real relX: 0
        property real relY: 0
        // where its page was, for the glide above (a plain number, set once it exists)
        property real lastShift: 0

        // the red minus and the handle
        readonly property real badgeSize: 20
        readonly property real handleSize: 22
        readonly property real inset: 1

        // What a point of the tile (its own coordinates, as it will be once it
        // has settled) is on: "badge", "handle" or "body".
        function partAt(px, py) {
            if (!editing)
                return "body";
            if (Math.hypot(px - (inset + badgeSize / 2), py - (inset + badgeSize / 2)) <= badgeSize / 2 + 5)
                return "badge";
            if (Math.hypot(px - (fitW - inset - handleSize / 2), py - (fitH - inset - handleSize / 2)) <= handleSize / 2 + 5)
                return "handle";
            return "body";
        }

        // lifted, and gliding to its place after the drop: over the others
        readonly property bool afloat: dragging || glide.running

        x: dragging ? dragX : homeX + relX
        y: dragging ? dragY : homeY + relY
        width: slideW
        height: slideH
        z: afloat ? 100 : 0
        scale: dragging ? 1.06 : pressed ? 0.96 : 1

        onDraggingChanged: {
            if (dragging) {
                glide.stop();
                relX = 0;
                relY = 0;
            } else {
                relX = dragX - homeX;
                relY = dragY - homeY;
                glide.restart();
            }
        }

        // A drop can put the tile on another page: keep it where it is let go,
        // and glide from there.
        onPageShiftChanged: {
            if (glide.running) {
                relX += lastShift - pageShift;
                glide.restart();
            }
            lastShift = pageShift;
        }

        Component.onCompleted: lastShift = pageShift

        ParallelAnimation {
            id: glide

            NumberAnimation { target: root; property: "relX"; to: 0; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "relY"; to: 0; duration: 240; easing.type: Easing.OutCubic }
        }

        Behavior on slideX {
            enabled: root.animate
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on slideY {
            enabled: root.animate
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on slideW {
            enabled: root.animate
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on slideH {
            enabled: root.animate
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }

        Rectangle {
            id: body

            anchors.fill: parent
            radius: root.corner
            // a lifted tile is solid, so what it is over doesn't show through
            color: root.lit ? root.c.on : root.afloat ? root.c.raised : Theme.withAlpha(root.c.text, root.hovered ? 0.13 : 0.07)
            border.width: root.target ? 2 : root.lit ? 0 : 1
            border.color: root.target ? root.c.text : root.dragging ? Theme.withAlpha(root.c.text, 0.6) : root.editing ? Theme.withAlpha(root.c.text, 0.3) : root.c.line

            Behavior on radius {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
            Behavior on color {
                ColorAnimation { duration: 120 }
            }
        }

        // The dot-matrix the style sets its numbers in, as a few dots in the free
        // corner of a large tile, fading away from the corner.
        Repeater {
            model: root.large ? 25 : 0

            Rectangle {
                required property int index
                readonly property int col: index % 5
                readonly property int row: Math.floor(index / 5)
                readonly property real near: 1 - Math.hypot(4 - col, row) / 5.66

                x: root.width - 22 - (4 - col) * 8
                y: 20 + row * 8
                width: 3
                height: 3
                radius: 1.5
                color: Theme.withAlpha(root.ink, 0.45 * near * near)
            }
        }

        QTileIcon {
            // small and wide keep the icon where the disc's is; large moves it
            // to the corner
            x: root.large ? 20 : (root.cell - root.iconSize) / 2
            y: root.large ? 20 : (root.cell - root.iconSize) / 2
            name: root.icon
            glyph: root.glyph
            size: root.iconSize
            color: root.ink

            Behavior on x {
                enabled: root.animate
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                enabled: root.animate
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
        }

        // The name and what it is doing: beside the icon in a wide tile, at the
        // bottom left of a large one (clear of the handle).
        Column {
            id: texts

            x: root.large ? 18 : (root.cell + root.iconSize) / 2 + 8
            y: root.large ? root.height - 18 - height : (root.height - height) / 2
            // (never a sliver, which a small tile's hidden name would wrap in)
            width: root.large ? root.fitW - 18 - 38 : Math.max(60, root.fitW - x - 10)
            spacing: 1
            opacity: root.small ? 0 : 1
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }
            Behavior on x {
                enabled: root.animate
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }

            Text {
                id: name

                width: parent.width
                text: root.label
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.family: "Space Grotesk"
                font.pixelSize: root.large ? 14 : 13
                font.weight: Font.Medium
                color: root.ink
            }

            // a long name takes the room of the line under it
            Text {
                width: parent.width
                visible: root.subtitle !== "" && (root.large || name.lineCount < 2)
                text: root.subtitle
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: root.large ? 2 : 1
                elide: Text.ElideRight
                font.family: "Space Grotesk"
                font.pixelSize: 11
                color: Theme.withAlpha(root.ink, 0.62)
            }
        }

        // A small tile has no name on it: it shows when the pointer rests on it,
        // with the line a bigger tile has under its name. Escaped: a tool's
        // summary is its script's text, and tooltips are styled text.
        Tooltip {
            target: root
            hovered: root.hovered && root.small && !root.editing && !root.dragging
            text: Markup.esc(root.label) + (root.subtitle !== "" ? "<br>" + Markup.esc(root.subtitle) : "")
        }

        // The red minus: takes the tile out.
        Rectangle {
            x: root.inset
            y: root.inset
            width: root.badgeSize
            height: root.badgeSize
            radius: width / 2
            color: N.red
            opacity: root.editing ? 1 : 0
            visible: opacity > 0.01
            scale: root.hoverPart === "badge" ? 1.15 : 1

            Behavior on opacity {
                NumberAnimation { duration: 140 }
            }
            Behavior on scale {
                NumberAnimation { duration: 100 }
            }

            PhosphorIcon {
                anchors.centerIn: parent
                name: "minus"
                size: 12
                color: "white"
            }
        }

        // The handle: a click steps the size (small, wide, large, small again).
        Rectangle {
            x: root.width - width - root.inset
            y: root.height - height - root.inset
            width: root.handleSize
            height: root.handleSize
            radius: width / 2
            color: Theme.withAlpha(root.c.text, root.hoverPart === "handle" ? 1 : 0.82)
            opacity: root.editing ? 1 : 0
            visible: opacity > 0.01
            scale: root.hoverPart === "handle" ? 1.1 : 1

            Behavior on opacity {
                NumberAnimation { duration: 140 }
            }
            Behavior on scale {
                NumberAnimation { duration: 100 }
            }

            PhosphorIcon {
                anchors.centerIn: parent
                // the last step goes back to small
                name: root.large ? "arrows_in_simple" : "arrows_out_simple"
                size: 13
                color: root.c.onInk
            }
        }
    }

    // One tile that could be added, in the tile editor's list: a round icon with
    // its name under it, as on the phone; a click on either adds it.
    component QTileAdd: Item {
        id: root

        property string icon
        property string glyph
        property string label

        readonly property var c: N.palette(Theme.dark)

        signal clicked

        implicitWidth: 72
        implicitHeight: disc.height + 6 + 26

        QTileButton {
            id: disc

            anchors.horizontalCenter: parent.horizontalCenter
            size: 52
            icon: root.icon
            glyph: root.glyph
            interactive: false
            hovered: mouse.containsMouse
        }

        Text {
            anchors.top: disc.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 8
            horizontalAlignment: Text.AlignHCenter
            text: root.label
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.family: "Space Grotesk"
            font.pixelSize: 11
            color: root.c.muted
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    // A round tile-editor button: a grey disc with a hairline, white while `on`;
    // the reset button and each add-list disc (`interactive: false` there: the
    // whole entry takes the click and sets `hovered`).
    component QTileButton: Rectangle {
        id: root

        property string icon
        property string glyph
        property bool on: false
        property real size: 40
        property bool interactive: true
        property bool hovered: false

        readonly property var c: N.palette(Theme.dark)
        readonly property bool lit: hovered || mouse.containsMouse

        signal clicked

        width: size
        height: size
        radius: size / 2
        color: on ? c.on : Theme.withAlpha(c.text, lit ? 0.14 : 0.07)
        border.width: on ? 0 : 1
        border.color: c.line

        QTileIcon {
            anchors.centerIn: parent
            name: root.icon
            glyph: root.glyph
            size: root.size * 0.44
            color: root.on ? root.c.onInk : root.c.text
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            enabled: root.interactive
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    // The page dots: one a page, the page shown white and a little larger, the
    // rest grey; a click on a dot goes to that page. Nothing shows with a single
    // page.
    component QTileDots: Row {
        id: root

        property int count: 1
        property int current: 0
        // the most width the row may take (a lot of pages squeeze together)
        property real room: 240

        readonly property var c: N.palette(Theme.dark)
        readonly property real slot: Math.min(20, room / Math.max(1, count))

        signal picked(int index)

        visible: count > 1

        Repeater {
            model: root.count

            Item {
                id: dot

                required property int index
                readonly property bool here: index === root.current

                width: root.slot
                height: 20

                Rectangle {
                    anchors.centerIn: parent
                    width: dot.here ? 8 : 6
                    height: width
                    radius: width / 2
                    color: dot.here ? root.c.text : Theme.withAlpha(root.c.text, dotMouse.containsMouse ? 0.5 : 0.28)

                    Behavior on width {
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }
                    Behavior on color {
                        ColorAnimation { duration: 140 }
                    }
                }

                MouseArea {
                    id: dotMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(dot.index)
                }
            }
        }
    }

    // The icon of a quick tile: a Phosphor icon by its name (phosphor.js), or,
    // for a tool the style has no Phosphor icon for, the tool's own Nerd Font
    // glyph, so a new tool still draws something.
    component QTileIcon: Item {
        id: root

        property string name
        property string glyph
        property real size: 16
        property color color: Theme.text

        implicitWidth: size
        implicitHeight: size

        PhosphorIcon {
            anchors.centerIn: parent
            visible: root.name !== ""
            name: root.name
            size: root.size
            color: root.color
        }

        Text {
            anchors.centerIn: parent
            visible: root.name === "" && root.glyph !== ""
            text: root.glyph
            textFormat: Text.PlainText
            font.family: Theme.iconFont
            font.pixelSize: root.size
            color: root.color
        }
    }
}
