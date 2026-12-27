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
import "m3.js" as M3
import qs.cards
import QtQuick.Effects
import qs.tools

// aluminium's quick settings (Super+Shift+Z; Bus.card "gbquick", the style's
// route for "controls"): header (Settings, battery, power), sliders
// (brightness with night light, volume with the sound page), big tiles (Wi-Fi,
// Bluetooth: the icon switches, the rest opens the page), then tiles in pages
// (GTilePager, below). The pencil edits them (services/QuickTiles.qml): minus
// removes, corner arrows resize, hold to move, tap one below to add.
// Pages (Bus.cardPage): "wifi", "bluetooth", "sound" (WifiCard, BluetoothCard,
// Mixer) under a back arrow; the next open is the main page.
GPanel {
    id: root

    property var statusBar: null
    property string page: ""
    // the pencil: the tiles are being picked
    property bool editing: false
    property bool holdingBrightness: false

    readonly property var wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: (wifiDevice?.networks.values ?? []).find(n => n.connected) ?? null
    readonly property var btConnected: (Bluetooth.defaultAdapter?.devices.values ?? []).filter(d => d.connected)
    // A page's body gets the screen's room below its header, up to 520.
    readonly property real bodyRoom: Math.min(520, modelData.height - M3.statusHeight - M3.taskbarHeight - 120)

    // A tile from the add list comes in at the end: show where it went, and
    // read a tool's status now, as it was not shown when the panel opened.
    function addTile(id) {
        QuickTiles.add("aluminium", id);
        pager.reveal(id);
        QuickTiles.refreshTools("aluminium");
    }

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
    panelWidth: 340
    panelHeight: column.implicitHeight

    onOpenChanged: {
        if (root.open) {
            root.setPage(Bus.cardPage);
            Toggles.refresh();
            // the tiles open on their first page, and the tools' tiles say
            // what their tools say now
            pager.jump(0);
            QuickTiles.refreshTools("aluminium");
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

    Column {
        id: column

        width: root.panelWidth

        // ── Main page ─────────────────────────────────────────────────────
        Column {
            visible: root.page === ""
            x: 16
            width: parent.width - 32
            topPadding: 16
            bottomPadding: 20
            spacing: 16

            // The header.
            Item {
                width: parent.width
                height: 40

                GButton {
                    id: settingsButton

                    width: 40
                    height: 40
                    fill: Theme.surfaceContainerHighest
                    onClicked: {
                        Bus.card = "";
                        Bus.settingsOpen = true;
                    }

                    MIcon {
                        anchors.centerIn: parent
                        name: "settings"
                    }
                }

                Tooltip {
                    target: settingsButton
                    hovered: settingsButton.hovered
                    text: "Settings"
                }

                // The pencil: pick the tiles; a tick while picking.
                GButton {
                    id: editButton

                    x: settingsButton.width + 8
                    width: 40
                    height: 40
                    fill: Theme.surfaceContainerHighest
                    checked: root.editing
                    onClicked: root.editing = !root.editing

                    MIcon {
                        anchors.centerIn: parent
                        name: root.editing ? "check" : "edit"
                        color: editButton.ink
                    }
                }

                Tooltip {
                    target: editButton
                    hovered: editButton.hovered
                    text: root.editing ? "Done" : "Edit the tiles"
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Row {
                        visible: Battery.present
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        MIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: Battery.charging ? "battery_charging_full" : "battery_" + Math.max(0, Math.min(6, Math.floor(Battery.percent / 15))) + "_bar"
                            size: 18
                            color: Theme.textMuted
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Battery.percent + "%"
                            color: Theme.textMuted
                        }
                    }

                    GButton {
                        id: powerButton

                        width: 56
                        height: 40
                        fill: Theme.secondaryContainer
                        onClicked: Bus.show("power")

                        MIcon {
                            anchors.centerIn: parent
                            name: "power_settings_new"
                            color: Theme.secondaryContainerContent
                        }
                    }

                    Tooltip {
                        target: powerButton
                        hovered: powerButton.hovered
                        text: "Lock, sleep, restart, shut down"
                    }
                }
            }

            // Brightness, and night light beside it.
            Row {
                visible: Brightness.present && !root.editing
                width: parent.width
                spacing: 8

                PillSlider {
                    width: parent.width - nightButton.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    value: Brightness.value
                    to: 1
                    onMoved: v => Brightness.set(v)
                    implicitHeight: M3.sliderHeight

                    MIcon {
                        x: (parent.height - width) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        name: "brightness_6"
                        size: 18
                        fill: 1
                        color: Theme.primaryContent
                    }
                }

                GButton {
                    id: nightButton

                    width: 40
                    height: 40
                    fill: Theme.surfaceContainerHighest
                    checked: Toggles.nightlight
                    onClicked: Toggles.flip("nightlight")

                    MIcon {
                        anchors.centerIn: parent
                        name: "nightlight"
                        fill: nightButton.checked ? 1 : 0
                        color: nightButton.ink
                    }
                }
            }

            // Volume, and the sound page beside it.
            Row {
                visible: !root.editing
                width: parent.width
                spacing: 8

                PillSlider {
                    width: parent.width - soundButton.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: Audio.hasOutput
                    value: Audio.volume / Audio.span
                    to: 1
                    onMoved: v => Audio.setVolume(v * Audio.span)
                    implicitHeight: M3.sliderHeight

                    MIcon {
                        x: (parent.height - width) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        name: Audio.muted || Audio.volume === 0 ? "volume_off" : Audio.volume < 0.5 ? "volume_down" : "volume_up"
                        size: 18
                        fill: 1
                        color: Theme.primaryContent
                    }
                }

                GButton {
                    id: soundButton

                    width: 40
                    height: 40
                    fill: Theme.surfaceContainerHighest
                    onClicked: Bus.cardPage = "sound"

                    MIcon {
                        anchors.centerIn: parent
                        name: "tune"
                    }
                }

                Tooltip {
                    target: soundButton
                    hovered: soundButton.hovered
                    text: "Outputs, inputs and apps"
                }
            }

            // Wi-Fi and Bluetooth.
            Row {
                visible: !root.editing
                width: parent.width
                spacing: 8

                GTileBig {
                    width: (parent.width - parent.spacing) / 2
                    on: Toggles.wifi
                    icon: Toggles.wifi ? "wifi" : "wifi_off"
                    title: "Wi-Fi"
                    subtitle: !Toggles.wifi ? "Off" : root.wifiNet ? root.wifiNet.name : "Not connected"
                    onToggled: Toggles.flip("wifi")
                    onOpened: Bus.cardPage = "wifi"
                }

                GTileBig {
                    width: (parent.width - parent.spacing) / 2
                    on: Toggles.bluetooth
                    icon: Toggles.bluetooth ? "bluetooth" : "bluetooth_disabled"
                    title: "Bluetooth"
                    subtitle: !Toggles.bluetooth ? "Off" : root.btConnected.length === 1 ? root.btConnected[0].name
                        : root.btConnected.length > 1 ? root.btConnected.length + " devices" : "On"
                    onToggled: Toggles.flip("bluetooth")
                    onOpened: Bus.cardPage = "bluetooth"
                }
            }

            // The tiles the pencil picked, in pages; while picking, Reset and
            // the dots under them, then the tiles that could come in.
            Column {
                width: parent.width
                spacing: 8

                GTilePager {
                    id: pager

                    width: parent.width
                    editing: root.editing
                }

                GTileSpare {
                    visible: root.editing
                    width: parent.width
                    // what the screen has left for the list, up to its own most
                    listHeight: Math.max(80, Math.min(200, root.modelData.height - M3.statusHeight - M3.taskbarHeight - 360))
                    onPicked: id => root.addTile(id)
                }
            }
        }

        // ── A page: Wi-Fi, Bluetooth or Sound ─────────────────────────────
        Column {
            visible: root.page !== ""
            width: parent.width
            topPadding: 12
            bottomPadding: 16
            spacing: 8

            // Back, the page's name, and what its card has beside its name
            // (header: false below): the switch, the network menu, 150 %,
            // pavucontrol.
            Item {
                x: 8
                width: parent.width - 16
                height: 40

                GButton {
                    id: back

                    width: 40
                    height: 40
                    onClicked: Bus.cardPage = ""

                    MIcon {
                        anchors.centerIn: parent
                        name: "arrow_back"
                    }
                }

                Column {
                    x: back.width + 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: tools.x - x - 8

                    Label {
                        width: parent.width
                        text: ({ wifi: "Wi-Fi", bluetooth: "Bluetooth", sound: "Sound" })[root.page] ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 18
                    }

                    Label {
                        visible: root.page === "bluetooth" && bluetooth.enabled && (bluetooth.adapter?.discovering ?? false)
                        width: parent.width
                        text: "Looking for devices…"
                        elide: Text.ElideRight
                        font.pixelSize: Theme.smallSize
                        color: Theme.textMuted
                    }
                }

                Row {
                    id: tools

                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    GButton {
                        id: boost

                        visible: root.page === "sound"
                        anchors.verticalCenter: parent.verticalCenter
                        width: boostText.implicitWidth + 24
                        height: 32
                        fill: Theme.surfaceContainerHighest
                        checked: mixer.overdrive
                        onClicked: mixer.setOverdrive(!mixer.overdrive)

                        Label {
                            id: boostText

                            anchors.centerIn: parent
                            text: "150%"
                            font.pixelSize: Theme.smallSize
                            color: boost.ink
                        }

                        Tooltip {
                            target: boost
                            hovered: boost.hovered
                            text: mixer.overdrive ? "Sliders go up to 150 %. Click for 100 %" : "Let sliders go past 100 %, up to 150 %"
                        }
                    }

                    GButton {
                        id: pavu

                        visible: root.page === "sound" && mixer.hasPavucontrol
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: mixer.launch(["sh", "-c", "pavucontrol-qt || pavucontrol"])

                        MIcon {
                            anchors.centerIn: parent
                            name: "settings"
                        }

                        Tooltip {
                            target: pavu
                            hovered: pavu.hovered
                            text: "pavucontrol: profiles, ports, moving an app to another output"
                        }
                    }

                    GButton {
                        id: netMenu

                        visible: root.page === "wifi"
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: {
                            Bus.card = "";
                            Run.app([Paths.script("network/net-menu.sh")]);
                        }

                        MIcon {
                            anchors.centerIn: parent
                            name: "tune"
                        }

                        Tooltip {
                            target: netMenu
                            hovered: netMenu.hovered
                            text: "Connection details, VPN and DNS (the network menu)"
                        }
                    }

                    // An M3 switch.
                    Rectangle {
                        visible: root.page === "wifi" || root.page === "bluetooth"
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property bool on: root.page === "wifi" ? Toggles.wifi : Toggles.bluetooth
                        width: 52
                        height: 32
                        radius: 16
                        color: on ? Theme.primary : Theme.surfaceContainerHighest
                        border.width: on ? 0 : 2
                        border.color: Theme.outline

                        Rectangle {
                            width: parent.on ? 24 : 16
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: parent.on ? parent.width - width - 4 : 8
                            color: parent.on ? Theme.primaryContent : Theme.outline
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
                }
            }

            // The page's body, scrolling when taller than bodyRoom; only the
            // page showing scans, discovers or tracks its streams.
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

    // The tiles in pages, as Android's: four by two cells per page, each tile small
    // (1 cell), wide (2) or large (2x2); overflow goes to the next page.
    //   page      swipe, the wheel, two fingers, or a dot
    //   tap       the tile's action (QuickTiles.act)
    //   editing   minus, resize arrows, hold and drag to move (to an edge: next
    //             page); Reset and the dots under the pages
    // One mouse area tells tap, swipe and drag apart; the tiles only draw, kept in
    // a model by id so moves animate.
    component GTilePager: Item {
        id: root

        property string style: "aluminium"
        // the pencil: the tiles are being picked
        property bool editing: false

        // A page's cells. Four across is what the round tiles were; two down is
        // the default set, so more tiles go to more pages, not a taller panel.
        readonly property int cols: 4
        readonly property int rows: 2
        readonly property real gap: 8
        readonly property real cellH: M3.smallTileHeight
        readonly property real cellW: (width - (cols - 1) * gap) / cols
        readonly property real gridH: rows * cellH + (rows - 1) * gap
        // The view reaches this far past the grid, so the marks that stand out of
        // a corner tile are not cut off.
        readonly property real bleed: 10
        // One page to the next is the view's width: the next page's tiles are out
        // of sight while this one rests.
        readonly property real stride: width + 2 * bleed

        readonly property var pages: QuickTiles.pages(style, cols, rows)
        readonly property int count: pages.length
        // the page it settles on, and where the pages are now, in pages (a
        // fraction while they are swiped or slide)
        property int page: 0
        property real pos: 0

        // ── The gesture ───────────────────────────────────────────────────────
        property bool down: false
        property real downX: 0
        property real downY: 0
        property real downPos: 0
        property bool swiping: false
        // the tile under the pointer when it went down, {id, part, tile}
        property var hit: null
        property var samples: []
        property real lastX: 0
        property real lastY: 0
        // the pointer, over which tile and which part of it
        property string hoverId: ""
        property string hoverPart: ""
        // the tile being dragged, its picked-up copy's size and where in it the
        // pointer holds it
        property string dragId: ""
        property int dragFrom: -1
        property string dragSize: "small"
        property real dragW: 0
        property real dragH: 0
        property real grabX: 0
        property real grabY: 0
        // where it would land: the tile it is over (or the last of the page, with
        // `dropAfter`), and the place in the order it would take (-1: none)
        property string dropId: ""
        property bool dropAfter: false
        property int dropIndex: -1
        property real dropMarkX: 0
        property real dropMarkY: 0
        property real dropMarkH: 0
        // -1 or 1 while the pointer holds at the left or right edge
        property int edge: 0
        // how far a wheel or a pad has turned, toward one page
        property real wheelSum: 0
        property bool wheelHold: false

        // A page that exists. It reads the pages, not `count`, which follows them
        // a moment later.
        function clampPage(p) {
            return Math.max(0, Math.min(root.pages.length - 1, p));
        }

        // To a page, sliding.
        function goTo(p) {
            root.page = root.clampPage(p);
            slide.stop();
            slide.to = root.page;
            slide.start();
        }

        // To a page at once (the panel opens on the first).
        function jump(p) {
            slide.stop();
            root.page = root.clampPage(p);
            root.pos = root.page;
        }

        function pageOf(id) {
            for (let n = 0; n < root.pages.length; n++) {
                if (root.pages[n].some(t => t.id === id))
                    return n;
            }
            return -1;
        }

        // Show the page a tile is on (after it was added, resized or moved).
        function reveal(id) {
            const n = root.pageOf(id);
            if (n >= 0 && n !== root.page)
                root.goTo(n);
        }

        function reset() {
            QuickTiles.reset(root.style);
            root.jump(0);
        }

        // Keep the list model in step with the pages: a tile that is still there
        // stays the same item (so it slides), the others come and go.
        function sync() {
            const want = [];
            root.pages.forEach((p, n) => p.forEach(t => want.push({
                    tid: t.id, sz: t.size, pg: n, cx: t.x, cy: t.y, cw: t.w, ch: t.h
                })));
            for (let i = tiles.count - 1; i >= 0; i--) {
                if (!want.some(t => t.tid === tiles.get(i).tid))
                    tiles.remove(i);
            }
            want.forEach((t, i) => {
                let at = -1;
                for (let j = i; j < tiles.count; j++) {
                    if (tiles.get(j).tid === t.tid) {
                        at = j;
                        break;
                    }
                }
                if (at < 0) {
                    tiles.insert(i, t);
                } else {
                    if (at !== i)
                        tiles.move(at, i, 1);
                    tiles.set(i, t);
                }
            });
            // the last page may be gone
            if (root.page > root.pages.length - 1)
                root.goTo(root.pages.length - 1);
        }

        // What the pointer is over, at (x, y) in the view: { id, part, tile } or null.
        function hitAt(x, y) {
            const sx = x - strip.x, sy = y - strip.y;
            for (let i = 0; i < rep.count; i++) {
                const t = rep.itemAt(i);
                if (!t)
                    continue;
                const part = t.partAt(sx - t.x, sy - t.y);
                if (part !== "")
                    return { id: t.tid, part: part, tile: t };
            }
            return null;
        }

        function pointerAt(x, y) {
            root.lastX = x;
            root.lastY = y;
            if (root.dragId !== "" || root.swiping)
                return;
            const h = root.hitAt(x, y);
            root.hoverId = h ? h.id : "";
            root.hoverPart = h ? h.part : "";
        }

        // A tap: a tile does what it does; while editing, a mark does its job.
        function tap(h) {
            if (!h)
                return;
            if (!root.editing) {
                QuickTiles.act(h.id);
            } else if (h.part === "remove") {
                QuickTiles.remove(root.style, h.id);
            } else if (h.part === "resize") {
                QuickTiles.cycleSize(root.style, h.id);
                Qt.callLater(() => root.reveal(h.id));
            }
        }

        // ── Swiping ───────────────────────────────────────────────────────────
        function swipeTo(x) {
            const raw = root.downPos - (x - root.downX) / root.stride;
            const last = root.count - 1;
            // past the first or the last page it gives, but only a third as far
            root.pos = raw < 0 ? raw * 0.35 : raw > last ? last + (raw - last) * 0.35 : raw;
            const now = Date.now();
            root.samples = root.samples.filter(s => now - s.t < 150).concat([{ t: now, x: x }]);
        }

        // The finger lets go: on to the next page if it was dragged far enough or
        // flicked, else back; never more than one page from where it started.
        function settle() {
            const now = Date.now();
            const s = root.samples.filter(p => now - p.t < 150);
            // px per ms, + toward the previous page
            const v = s.length >= 2 ? (s[s.length - 1].x - s[0].x) / Math.max(1, s[s.length - 1].t - s[0].t) : 0;
            const from = Math.round(root.downPos);
            const to = Math.round(root.pos - v * 160 / root.stride);
            root.goTo(Math.max(from - 1, Math.min(from + 1, to)));
        }

        // One notch of a wheel is a page; a pad's stream of small turns adds up to
        // one, then waits for the stream (and its coasting) to stop.
        function wheelFlip(w) {
            const across = Math.abs(w.angleDelta.x) + Math.abs(w.pixelDelta.x);
            const along = Math.abs(w.angleDelta.y) + Math.abs(w.pixelDelta.y);
            const horizontal = across > along;
            const smooth = horizontal ? w.pixelDelta.x !== 0 : w.pixelDelta.y !== 0;
            const d = smooth ? (horizontal ? w.pixelDelta.x : w.pixelDelta.y) : (horizontal ? w.angleDelta.x : w.angleDelta.y);
            if (d === 0)
                return;
            wheelQuiet.restart();
            if (root.wheelHold)
                return;
            root.wheelSum += d;
            if (Math.abs(root.wheelSum) < (smooth ? 60 : 100))
                return;
            // turning down or to the left (negative) is on to the next page
            root.goTo(root.page + (root.wheelSum < 0 ? 1 : -1));
            root.wheelSum = 0;
            root.wheelHold = smooth;
        }

        // ── Dragging a tile ───────────────────────────────────────────────────
        function beginDrag(h) {
            const t = h.tile;
            root.dragId = h.id;
            root.dragFrom = t.index;
            root.dragSize = t.size;
            root.dragW = t.width;
            root.dragH = t.height;
            root.grabX = root.lastX - (t.x + strip.x);
            root.grabY = root.lastY - (t.y + strip.y);
            root.hoverId = "";
            root.hoverPart = "";
            root.dragTo(root.lastX, root.lastY);
        }

        function endDrag() {
            root.dragId = "";
            root.dropId = "";
            root.dropIndex = -1;
            root.dropAfter = false;
            root.edge = 0;
        }

        // Where a tile dropped at (x, y) would land: onto the tile it is over (or
        // the nearest on that page), taking its place in the order; in the free
        // cells after the last tile of a page, after it.
        function dropAt(x, y) {
            const sx = x - strip.x, sy = y - strip.y;
            const seen = Math.round(root.pos);
            let best = null, bestD = Infinity, last = null;
            for (let i = 0; i < rep.count; i++) {
                const t = rep.itemAt(i);
                if (!t || t.pg !== seen)
                    continue;
                if (!last || t.index > last.index)
                    last = t;
                const d = Math.hypot(Math.max(t.x - sx, 0, sx - (t.x + t.width)), Math.max(t.y - sy, 0, sy - (t.y + t.height)));
                if (d < bestD) {
                    bestD = d;
                    best = t;
                }
            }
            if (!best)
                return null;
            const from = root.dragFrom;
            if (best === last && bestD > 0 && (sx > best.x + best.width || sy > best.y + best.height)) {
                const to = from < last.index ? last.index : last.index + 1;
                return {
                    id: last.tid,
                    index: last.index === from ? -1 : to,
                    after: true,
                    x: last.x + last.width + 4,
                    y: last.y,
                    h: last.height
                };
            }
            return { id: best.tid, index: best.index === from ? -1 : best.index, after: false, x: 0, y: 0, h: 0 };
        }

        function dragTo(x, y) {
            root.lastX = x;
            root.lastY = y;
            ghost.x = x - root.grabX;
            ghost.y = y - root.grabY;
            const d = root.dropAt(x, y);
            // dropped where it came from: nothing to show
            const lands = d && d.index >= 0;
            root.dropId = lands ? d.id : "";
            root.dropIndex = lands ? d.index : -1;
            root.dropAfter = lands ? d.after : false;
            root.dropMarkX = d ? d.x : 0;
            root.dropMarkY = d ? d.y : 0;
            root.dropMarkH = d ? d.h : 0;
            root.edge = x < 24 ? -1 : x > view.width - 24 ? 1 : 0;
        }

        function drop() {
            const id = root.dragId, to = root.dropIndex;
            root.endDrag();
            if (id !== "" && to >= 0) {
                QuickTiles.move(root.style, id, to);
                Qt.callLater(() => root.reveal(id));
            }
        }

        onEditingChanged: {
            if (!root.editing) {
                root.endDrag();
                root.hoverId = "";
                root.hoverPart = "";
            }
        }
        onPagesChanged: root.sync()
        Component.onCompleted: root.sync()

        // the room the pages and their dots take
        implicitHeight: (root.editing || tiles.count > 0 ? root.gridH : 0) + (footer.height > 0 ? 10 + footer.height : 0)

        GTileInfo {
            id: kinds
        }

        ListModel {
            id: tiles
        }

        NumberAnimation {
            id: slide

            target: root
            property: "pos"
            duration: M3.enterMs * 0.9
            easing.type: Easing.BezierSpline
            easing.bezierCurve: M3.enterCurve
            // a tile held at the edge: the page it was carried to is the one it drops on
            onRunningChanged: if (!running && root.dragId !== "") root.dragTo(root.lastX, root.lastY)
        }

        Timer {
            id: holdTimer

            interval: 350
            onTriggered: {
                if (root.down && !root.swiping && root.editing && root.hit && root.hit.part === "body")
                    root.beginDrag(root.hit);
            }
        }

        // carried to the next page while held at the edge
        Timer {
            id: edgeTimer

            interval: 600
            repeat: true
            running: root.dragId !== "" && root.edge !== 0 && root.clampPage(root.page + root.edge) !== root.page
            onTriggered: root.goTo(root.page + root.edge)
        }

        // the pad's coasting after a page turn is not another turn
        Timer {
            id: wheelQuiet

            interval: 200
            onTriggered: {
                root.wheelSum = 0;
                root.wheelHold = false;
            }
        }

        // ── The pages ─────────────────────────────────────────────────────────
        Item {
            id: view

            x: -root.bleed
            y: -root.bleed
            width: root.width + 2 * root.bleed
            height: root.gridH + 2 * root.bleed
            visible: root.editing || tiles.count > 0
            clip: true

            // The pointer over the pages: one area, so a tap, a swipe and a drag
            // are told apart in one place. It lies under the tiles, which take no
            // clicks, so a tooltip's own tap handler on a tile still hears them.
            MouseArea {
                id: touch

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root.dragId !== "" ? Qt.ClosedHandCursor : root.hoverId === "" ? Qt.ArrowCursor
                    : root.editing && root.hoverPart === "body" ? Qt.OpenHandCursor : Qt.PointingHandCursor

                onPressed: m => {
                    root.down = true;
                    root.downX = m.x;
                    root.downY = m.y;
                    root.downPos = root.pos;
                    root.swiping = false;
                    root.lastX = m.x;
                    root.lastY = m.y;
                    root.hit = root.hitAt(m.x, m.y);
                    root.samples = [{ t: Date.now(), x: m.x }];
                    if (root.editing && root.hit && root.hit.part === "body")
                        holdTimer.restart();
                }
                onPositionChanged: m => {
                    root.pointerAt(m.x, m.y);
                    if (!pressed)
                        return;
                    if (root.dragId !== "") {
                        root.dragTo(m.x, m.y);
                        return;
                    }
                    // while editing, a tile pressed and dragged moves at once: no
                    // hold needed (pages swipe from the space between tiles)
                    if (root.editing && root.hit && root.hit.part === "body" && Math.hypot(m.x - root.downX, m.y - root.downY) > 8) {
                        holdTimer.stop();
                        root.beginDrag(root.hit);
                        if (root.dragId !== "") {
                            root.dragTo(m.x, m.y);
                            return;
                        }
                    }
                    if (!root.swiping && Math.abs(m.x - root.downX) > 8) {
                        root.swiping = true;
                        holdTimer.stop();
                        slide.stop();
                        root.hoverId = "";
                        root.hoverPart = "";
                    }
                    if (root.swiping)
                        root.swipeTo(m.x);
                }
                onReleased: m => {
                    holdTimer.stop();
                    if (root.dragId !== "") {
                        root.dragTo(m.x, m.y);
                        root.drop();
                    } else if (root.swiping) {
                        root.settle();
                    } else if (!slide.running && Math.hypot(m.x - root.downX, m.y - root.downY) <= 12) {
                        // let go where it went down: a tap; dragged off the tile
                        // first, it is not
                        root.tap(root.hit);
                    }
                    root.down = false;
                    root.swiping = false;
                    root.hit = null;
                    root.pointerAt(m.x, m.y);
                }
                onCanceled: {
                    holdTimer.stop();
                    if (root.dragId !== "")
                        root.endDrag();
                    else if (root.swiping)
                        root.settle();
                    root.down = false;
                    root.swiping = false;
                    root.hit = null;
                }
                onExited: {
                    if (!pressed) {
                        root.hoverId = "";
                        root.hoverPart = "";
                    }
                }
                onWheel: w => root.wheelFlip(w)
            }

            // all the pages side by side, slid by `pos`
            Item {
                id: strip

                x: -root.pos * root.stride

                Repeater {
                    id: rep

                    model: tiles

                    GTile {
                        id: tile

                        required property int index
                        required property string tid
                        required property string sz
                        required property int pg
                        required property int cx
                        required property int cy
                        required property int cw
                        required property int ch
                        readonly property var info: kinds.of(tid)

                        size: sz
                        icon: info.icon
                        glyph: info.glyph
                        label: info.label
                        subtitle: info.subtitle
                        on: QuickTiles.isOn(tid)
                        editing: root.editing
                        hovered: root.hoverId === tid && root.dragId === ""
                        pressed: root.down && root.hit?.id === tid && !root.swiping && root.dragId === ""
                        part: root.hoverId === tid ? root.hoverPart : ""
                        away: root.dragId === tid
                        target: root.dropId === tid && !root.dropAfter

                        x: pg * root.stride + root.bleed + cx * (root.cellW + root.gap)
                        y: root.bleed + cy * (root.cellH + root.gap)
                        width: cw * root.cellW + (cw - 1) * root.gap
                        height: ch * root.cellH + (ch - 1) * root.gap
                        Behavior on x {
                            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                        }
                        Behavior on y {
                            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                        }
                        Behavior on width {
                            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                        }
                        Behavior on height {
                            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                        }
                    }
                }

                // where a dragged tile would go after the last one of a page
                Rectangle {
                    visible: root.dropAfter && root.dragId !== ""
                    x: root.dropMarkX
                    y: root.dropMarkY
                    width: 3
                    height: root.dropMarkH
                    radius: 1.5
                    color: Theme.primary
                }
            }

            // the tile in the hand
            GTile {
                id: ghost

                visible: root.dragId !== ""
                z: 10
                lifted: true
                size: root.dragSize
                width: root.dragW
                height: root.dragH
                icon: root.dragInfo ? root.dragInfo.icon : ""
                glyph: root.dragInfo ? root.dragInfo.glyph : ""
                label: root.dragInfo ? root.dragInfo.label : ""
                subtitle: root.dragInfo ? root.dragInfo.subtitle : ""
                on: root.dragId !== "" && QuickTiles.isOn(root.dragId)
                editing: true
            }
        }

        readonly property var dragInfo: root.dragId !== "" ? kinds.of(root.dragId) : null

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            y: (root.gridH - height) / 2
            visible: root.editing && tiles.count === 0
            text: "No tiles. Add one below"
            color: Theme.textMuted
        }

        // ── Under the pages: Reset, and the dots ──────────────────────────────
        Item {
            id: footer

            y: root.gridH + 10
            width: root.width
            height: root.editing ? 36 : root.count > 1 ? 8 : 0

            GButton {
                id: resetButton

                visible: root.editing && QuickTiles.changed(root.style)
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                fill: Theme.surfaceContainerHighest
                onClicked: root.reset()

                MIcon {
                    anchors.centerIn: parent
                    name: "restart_alt"
                    size: 20
                    color: resetButton.ink
                }

                Tooltip {
                    target: resetButton
                    hovered: resetButton.hovered
                    text: "Back to the tiles it started with"
                }
            }

            QuickTilePager.QuickTileDots {
                anchors.centerIn: parent
                height: 20
                visible: root.count > 1
                count: root.count
                position: root.pos
                restColor: Theme.outlineVariant
                onPicked: i => root.goTo(i)
            }
        }
    }

    // One tile at its size (small: icon; wide: icon, name, line; large: icon in a
    // circle, name and line), lit while on. It takes no pointer (the pager does
    // and sets `hovered` and `part`); editing shows the minus and resize marks.
    component GTile: Rectangle {
        id: root

        // "small", "wide" or "large" (services/QuickTiles.qml)
        property string size: "small"
        // a Material Symbols name; `glyph` is a Nerd Font icon for a tool the
        // symbols have nothing for
        property string icon
        property string glyph
        property string label
        // the line under the name (wide and large)
        property string subtitle
        property bool on
        property bool hovered
        property bool pressed
        property bool editing
        // picked up: the one that follows the pointer while it is dragged
        property bool lifted
        // another tile is being dropped here
        property bool target
        // its picked-up copy is being dragged
        property bool away
        // what the pointer is over while editing: "remove", "resize" or "body"
        property string part: ""

        readonly property bool small: size === "small"
        readonly property bool large: size === "large"
        // what is drawn on it: on the accent while it is on
        readonly property color ink: on ? Theme.primaryContent : Theme.text
        // the corner marks stand this far out of the tile
        readonly property real overhang: 6

        // Which part of it is at (x, y), in its own coordinates: a corner mark,
        // the body, or "" past it. The marks stand partly outside the body.
        function partAt(x, y) {
            if (editing) {
                if (Math.hypot(x - 5, y - 5) <= 14)
                    return "remove";
                if (Math.hypot(x - (width - 5), y - (height - 5)) <= 14)
                    return "resize";
            }
            return x >= 0 && x <= width && y >= 0 && y <= height ? "body" : "";
        }

        // pills up to the height of the wide ones, 28 dp from there (the panel's)
        radius: Math.min(height / 2, 28)
        color: on ? Theme.primary : Theme.surfaceContainerHighest
        border.width: editing ? 1 : 0
        border.color: Theme.withAlpha(ink, 0.3)
        scale: lifted ? 1.06 : 1
        opacity: away ? 0.35 : 1
        // the one in the hand stands off the page
        layer.enabled: lifted
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.6
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowVerticalOffset: 3
        }
        Behavior on color {
            ColorAnimation { duration: Theme.fast }
        }
        Behavior on scale {
            NumberAnimation { duration: 120 }
        }
        Behavior on opacity {
            NumberAnimation { duration: 120 }
        }

        // The state layer, in the colour of what is drawn on it.
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.ink
            opacity: root.pressed ? 0.12 : root.hovered ? 0.08 : 0
            Behavior on opacity {
                NumberAnimation { duration: 90 }
            }
        }

        // The icon sits in a 40 box: in the middle of a small tile, at the left
        // of a wide one, in its tonal circle at the top left of a large one.
        Item {
            id: box

            x: root.small ? (root.width - width) / 2 : root.large ? 14 : 5
            y: root.large ? 14 : (root.height - height) / 2
            width: 40
            height: 40
            Behavior on x {
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Theme.withAlpha(root.ink, root.on ? 0.16 : 0.08)
                opacity: root.large ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: 150 }
                }
            }

            MIcon {
                anchors.centerIn: parent
                visible: root.icon !== ""
                name: root.icon
                size: root.large ? 24 : 22
                fill: root.on ? 1 : 0
                color: root.ink
            }

            // the tool's own glyph, where the symbols have nothing for it
            Icon {
                anchors.centerIn: parent
                visible: root.icon === "" && root.glyph !== ""
                text: root.glyph
                font.pixelSize: root.large ? 22 : 20
                color: root.ink
            }
        }

        // The name and the line under it.
        Column {
            id: words

            x: root.large ? 16 : 44
            y: root.large ? root.height - height - 14 : (root.height - height) / 2
            width: root.width - x - (root.large ? 16 : 10)
            opacity: root.small ? 0 : 1
            visible: opacity > 0.01
            Behavior on x {
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }

            Label {
                width: parent.width
                text: root.label
                elide: Text.ElideRight
                // a wide tile has about 96 px for a name
                font.pixelSize: root.large ? 14 : 13
                font.weight: Font.Medium
                color: root.ink
            }

            // a tool's line is whatever its script says: plain text
            Label {
                width: parent.width
                visible: text !== ""
                text: root.subtitle
                elide: Text.ElideRight
                wrapMode: root.large ? Text.Wrap : Text.NoWrap
                maximumLineCount: root.large ? 2 : 1
                font.pixelSize: root.large ? 12 : 11
                font.weight: Font.Normal
                color: Theme.withAlpha(root.ink, 0.8)
            }
        }

        // A ring where a dragged tile would land.
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: root.radius + 2
            color: "transparent"
            border.width: 2
            border.color: root.on ? Theme.text : Theme.primary
            visible: root.target
        }

        GTileBadge {
            id: removeMark

            visible: root.editing && !root.lifted && !root.away
            x: -root.overhang
            y: -root.overhang
            kind: "remove"
            hot: root.part === "remove"
        }

        GTileBadge {
            id: resizeMark

            visible: root.editing && !root.lifted && !root.away
            x: root.width - width + root.overhang
            y: root.height - height + root.overhang
            kind: "resize"
            shrink: root.large
            hot: root.part === "resize"
        }

        // A small tile has no name on it: it shows in a tooltip, as it did.
        Tooltip {
            target: root
            hovered: root.hovered && root.small && !root.editing
            text: root.label
        }

        Tooltip {
            target: removeMark
            hovered: root.part === "remove"
            text: "Take it out"
        }

        Tooltip {
            target: resizeMark
            hovered: root.part === "resize"
            text: root.large ? "Make it small" : root.small ? "Make it wide" : "Make it large"
        }
    }

    // An editing mark on a tile: the minus (remove) or the corner arrows (next
    // size); only drawn, the pager handles the click.
    component GTileBadge: Rectangle {
        id: root

        // "remove" or "resize"
        property string kind: "remove"
        // resize on the biggest size: the arrows point in, as the next one is smaller
        property bool shrink: false
        // the pointer is on it
        property bool hot: false

        width: 22
        height: 22
        radius: 11
        color: kind === "remove" ? Theme.error : Theme.secondary
        border.width: 2
        border.color: Theme.surfaceContainer
        scale: hot ? 1.14 : 1
        Behavior on scale {
            NumberAnimation { duration: 90 }
        }

        MIcon {
            anchors.centerIn: parent
            name: root.kind === "remove" ? "remove" : root.shrink ? "close_fullscreen" : "open_in_full"
            size: 14
            // the arrows come drawn along the other diagonal: turn them to lie
            // along the one into the corner the badge sits in
            rotation: root.kind === "resize" ? 90 : 0
            color: root.kind === "remove" ? Theme.errorContent : Theme.surface
        }
    }

    // A tile's look by id (services/QuickTiles.qml): { icon, glyph, label,
    // subtitle }; Material Symbols name, else the tool's Nerd Font glyph. On/off
    // and action are QuickTiles'. Bindings calling of() redraw when it changes.
    component GTileInfo: QtObject {
        // The symbol for each tool, by its name in services/Tools.qml.
        readonly property var toolIcons: ({
                "Updates": "system_update_alt",
                "Music": "music_note",
                "Recognise music": "graphic_eq",
                "Notes": "sticky_note_2",
                "Timer": "timer",
                "Draw": "draw",
                "Capture": "photo_camera",
                "Fastfetch": "terminal",
                "Network": "lan",
                "AppArmor": "shield",
                "Lynis": "policy",
                "Logs": "receipt_long",
                "Virus scan": "coronavirus",
                "Clean-up": "cleaning_services",
                "Report IP/URL": "report",
                "Phone": "mobile",
                "File shares": "folder_shared",
                "Wallpaper": "wallpaper",
                "Replay": "replay"
            })

        function of(id) {
            if (QuickTiles.isTool(id)) {
                const t = QuickTiles.toolInfo(id);
                return { icon: toolIcons[t.name] ?? "", glyph: t.glyph, label: t.name, subtitle: t.summary };
            }
            const on = QuickTiles.isOn(id);
            const word = on ? "On" : "Off";
            switch (id) {
            case "dnd":
                return {
                    icon: Notifs.dnd ? "do_not_disturb_on" : "do_not_disturb_off",
                    glyph: "",
                    label: "Do not disturb",
                    subtitle: word
                };
            case "nightlight":
                return { icon: "nightlight", glyph: "", label: "Night light", subtitle: word };
            case "dark":
                // dark or light, the whole desktop (wall-menu.sh mode)
                return { icon: "dark_mode", glyph: "", label: "Dark theme", subtitle: word };
            case "caffeine":
                // no screen-off, no sleep
                return { icon: "coffee", glyph: "", label: "Stay awake", subtitle: word };
            case "airplane":
                return { icon: "airplanemode_active", glyph: "", label: "Airplane mode", subtitle: word };
            case "mic":
                return {
                    icon: Audio.micMuted ? "mic_off" : "mic",
                    glyph: "",
                    label: "Microphone",
                    subtitle: !Audio.hasMic ? "None found" : Audio.micMuted ? "Muted" : "On"
                };
            case "speaker":
                return {
                    icon: Audio.muted ? "volume_off" : "volume_up",
                    glyph: "",
                    label: "Sound",
                    subtitle: !Audio.hasOutput ? "None found" : Audio.muted ? "Muted" : Math.round(Audio.volume * 100) + "%"
                };
            case "flashbang":
                // the screen dims while most of it is bright
                return { icon: "brightness_alert", glyph: "", label: "Anti-flashbang", subtitle: word };
            case "greyscale":
                return { icon: "filter_b_and_w", glyph: "", label: "Greyscale", subtitle: word };
            case "invert":
                return { icon: "invert_colors", glyph: "", label: "Colour inversion", subtitle: word };
            case "paper":
                // ink on warm paper, for reading (a screen shader)
                return { icon: "chrome_reader_mode", glyph: "", label: "Paper", subtitle: word };
            case "picker":
                return { icon: "colorize", glyph: "", label: "Colour picker", subtitle: "Copies the hex" };
            case "offline":
                // the shell and its scripts send nothing out
                return { icon: "cloud_off", glyph: "", label: "Offline mode", subtitle: word };
            case "saver":
                return { icon: "energy_savings_leaf", glyph: "", label: "Energy saver", subtitle: word };
            case "record":
                return { icon: "screen_record", glyph: "", label: "Screen record", subtitle: on ? "Recording" : "Off" };
            }
            return { icon: "help", glyph: "", label: id, subtitle: "" };
        }
    }

    // While editing, under the pages: a help line and the tiles you can add, four a
    // row, in a fixed-height scrolling list (MusicScroll), so the panel never grows.
    component GTileSpare: Column {
        id: root

        property string style: "aluminium"
        // the most room the list takes: two rows and a half, so the next row
        // shows; a shorter list takes what it needs
        property real listHeight: 200

        // the list, to scroll it from outside
        readonly property alias view: list.view

        signal picked(string id)

        readonly property var spare: QuickTiles.spare(style)
        // the list's rows, four ids each
        readonly property var rows: {
            const out = [];
            for (let i = 0; i < spare.length; i += 4)
                out.push(spare.slice(i, i + 4));
            return out;
        }
        // a row is as high as its tile plus a gap; the height is worked out here,
        // not measured (the scroll bar narrows the list and would loop)
        readonly property real rowHeight: 76
        readonly property real rowGap: 8
        readonly property real need: rows.length > 0 ? rows.length * (rowHeight + rowGap) - rowGap : 0

        spacing: 10

        GTileInfo {
            id: kinds
        }

        Label {
            width: parent.width
            text: (root.spare.length > 0 ? "Tap to add a tile, hold" : "Every tile is in. Hold") + " and drag one to move it"
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.pixelSize: Theme.smallSize
            font.weight: Font.Normal
            color: Theme.textMuted
        }

        MusicScroll {
            id: list

            width: parent.width
            height: Math.min(root.listHeight, root.need)
            model: root.rows.length

            delegate: Row {
                id: line

                required property int index
                readonly property var ids: root.rows[index] ?? []
                readonly property real cell: (width - 3 * spacing) / 4

                width: ListView.view ? ListView.view.width : 0
                height: root.rowHeight
                spacing: 8

                Repeater {
                    model: line.ids

                    GTileAdd {
                        id: add

                        required property string modelData
                        readonly property var info: kinds.of(modelData)

                        width: line.cell
                        icon: info.icon
                        glyph: info.glyph
                        label: info.label
                        onClicked: root.picked(modelData)
                    }
                }
            }

            Component.onCompleted: view.spacing = root.rowGap
        }
    }

    // A tile that could be added to the quick settings: a round icon with its
    // name under it (the list below the tiles while they are being picked). A
    // click adds it.
    component GTileAdd: Item {
        id: root

        // a Material Symbols name; `glyph` is a Nerd Font icon for a tool the
        // symbols have nothing for
        property string icon
        property string glyph
        property string label

        signal clicked

        implicitWidth: 66
        implicitHeight: 76

        Rectangle {
            id: disc

            anchors.horizontalCenter: parent.horizontalCenter
            width: 44
            height: 44
            radius: 22
            color: Theme.surfaceContainerHighest
            scale: mouse.pressed ? 0.94 : 1
            Behavior on scale {
                NumberAnimation { duration: 90 }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Theme.text
                opacity: mouse.pressed ? 0.12 : mouse.containsMouse ? 0.08 : 0
                Behavior on opacity {
                    NumberAnimation { duration: 90 }
                }
            }

            MIcon {
                anchors.centerIn: parent
                visible: root.icon !== ""
                name: root.icon
                size: 22
            }

            Icon {
                anchors.centerIn: parent
                visible: root.icon === "" && root.glyph !== ""
                text: root.glyph
                font.pixelSize: 20
            }
        }

        Label {
            anchors.top: disc.bottom
            anchors.topMargin: 4
            width: parent.width
            text: root.label
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignTop
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: 11
            font.weight: Font.Normal
            lineHeight: 0.95
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    // A big tile of the quick settings (Wi-Fi, Bluetooth): the icon in a circle
    // switches it; the rest of the tile opens its page.
    component GTileBig: Rectangle {
        id: tile

        property bool on
        property string icon
        property string title
        property string subtitle

        signal toggled
        signal opened

        height: M3.bigTileHeight
        radius: height / 2
        color: on ? Theme.primary : Theme.surfaceContainerHighest
        Behavior on color {
            ColorAnimation { duration: Theme.fast }
        }

        readonly property color ink: on ? Theme.primaryContent : Theme.text

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: tile.ink
            opacity: bodyMouse.pressed ? 0.12 : bodyMouse.containsMouse ? 0.08 : 0
        }

        MouseArea {
            id: bodyMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.opened()
        }

        GButton {
            id: iconButton

            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            height: 40
            fill: tile.on ? Theme.withAlpha(Theme.primaryContent, 0.16) : Theme.withAlpha(Theme.text, 0.08)
            onClicked: tile.toggled()

            MIcon {
                anchors.centerIn: parent
                name: tile.icon
                fill: tile.on ? 1 : 0
                color: tile.ink
            }
        }

        Column {
            anchors.left: iconButton.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter

            Label {
                width: parent.width
                text: tile.title
                elide: Text.ElideRight
                font.pixelSize: 14
                font.weight: Font.Medium
                color: tile.ink
            }

            // The network's or the device's name: plain text.
            Label {
                width: parent.width
                text: tile.subtitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: 12
                color: Theme.withAlpha(tile.ink, 0.8)
            }
        }
    }
}
