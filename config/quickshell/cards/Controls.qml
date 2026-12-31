import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import qs.common
import qs.services
import qs.widgets
import qs.tools

// Controls card: quick tiles in Android-style pages (QuickTilePager), then
// audio. Tiles are small, wide or large; any tool can be one. Edit (pencil,
// services/QuickTiles.qml): badge removes, corner resizes, hold-drag moves;
// the add list sits under the pages. Lit = on. Night light and caffeine have
// a chevron strip (warmth/gamma, duration); Wi-Fi/BT chevrons open their
// cards; right-click on mic opens the mixer. Settings > Display > Quick
// settings: columns, round buttons, extra sliders. Switches go through
// quick-toggles.sh (services/Toggles.qml).
Column {
    id: root

    // its card open; a host that embeds it (the edge drawer) sets it
    property bool open: Bus.card === "controls"
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property var wifiNetwork: {
        const dev = Networking.devices.values.find(d => d.type === DeviceType.Wifi && d.connected);
        return dev ? (dev.networks.values.find(n => n.connected) ?? null) : null;
    }
    readonly property var btConnected: (Bluetooth.defaultAdapter?.devices.values ?? []).filter(d => d.connected)
    // "nightlight", "caffeine" or "": which tile's strip is open.
    property string expanded: ""
    // the pencil: the tiles are being picked
    property bool editing: false
    // the brightness slider (Settings); the edge drawer has its own already
    property bool showBrightness: Prefs.quickBrightness
    // in another shell's panel (Eclipse's right drawer): closing asks it
    property bool hosted: false
    signal closeRequested
    readonly property var tiles: ({ wifi: tile_wifi, bluetooth: tile_bluetooth, nightlight: tile_nightlight, caffeine: tile_caffeine, updates: tile_updates, mic: tile_mic, speaker: tile_speaker, vpn: tile_vpn, dnd: tile_dnd, dark: tile_dark, flashbang: tile_flashbang, greyscale: tile_greyscale, invert: tile_invert, paper: tile_paper, airplane: tile_airplane, offline: tile_offline, saver: tile_saver, record: tile_record, picker: tile_picker })

    function launch(argv) {
        Run.app(argv);
        if (hosted)
            closeRequested();
        else
            Bus.card = "";
    }

    spacing: 10

    // a tile just added: show it on its page and read its tool status now
    function addTile(id) {
        QuickTiles.add("onmeds", id);
        QuickTiles.refreshTools("onmeds");
        Qt.callLater(() => pager.reveal(id));
    }

    function opened() {
        Toggles.refresh();
        updates.refresh();
        vpn.refresh();
        QuickTiles.refreshTools("onmeds");
        pager.reset();
    }

    // created already open (on demand): run the opening work
    Component.onCompleted: {
        if (open)
            opened();
        holdBrightness();
    }
    onOpenChanged: {
        if (open) {
            opened();
        } else {
            expanded = "";
            editing = false;
        }
        holdBrightness();
    }

    // hold the backlight reader while the slider shows
    property bool brightnessHeld: false
    function holdBrightness() {
        const want = open && showBrightness;
        if (want && !brightnessHeld) {
            brightnessHeld = true;
            Brightness.hold();
        } else if (!want && brightnessHeld) {
            brightnessHeld = false;
            Brightness.release();
        }
    }
    onShowBrightnessChanged: holdBrightness()
    Component.onDestruction: if (brightnessHeld) Brightness.release()

    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    ScriptStatus {
        id: updates
        name: "updates"
        command: [Paths.script("system/updates.sh"), "--status"]
        interval: 300
        active: !Bus.minimal
    }

    // the security checks' alerts, for the Tools button (as the bar's shield)
    ScriptStatus {
        id: secAlert
        name: "sec"
        command: [Paths.script("shell/sec-picker.sh"), "--status"]
        interval: 60
        active: root.open && Prefs.toolsInControls
    }

    ScriptStatus {
        id: vpn
        name: "vpn"
        command: [Paths.script("network/vpn.sh")]
        interval: 0
    }

    // ── The tiles: the ones the pencil picked (services/QuickTiles.qml) ───
    Item {
        width: parent.width
        height: 22

        // tools card button: warning colour and count when security checks say so
        BarButton {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: Prefs.toolsInControls
            implicitHeight: 22
            icon: "\u{F0BC5}"
            text: "Tools" + (secAlert.hasClass("critical") || secAlert.hasClass("warning") ? " · " + secAlert.count : "")
            iconColor: secAlert.hasClass("critical") ? Theme.error : secAlert.hasClass("warning") ? Theme.warning : Theme.textMuted
            textColor: Theme.textMuted
            // tools in the count: the tools card's badges, then any without a tile
            tooltip: {
                const alerts = secAlert.json.alerts ?? [];
                const inCard = Tools.inCard.map(e => e.name);
                const shown = alerts.filter(a => inCard.includes(a.name));
                const rest = alerts.filter(a => !inCard.includes(a.name));
                return shown.map((a, i) => (i + 1) + "  " + a.name)
                    .concat(rest.map(a => "•  " + a.name + (Style.onmeds && ["Updates", "Notes"].includes(a.name) ? " (in the clock card)" : " (not on the tools card)")))
                    .join("\n");
            }
            onClicked: {
                Bus.cardPage = "";
                Bus.show("hub");
            }
        }

        BarButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 22
            icon: root.editing ? "\u{F012C}" : "\u{F03EB}"
            text: root.editing ? "Done" : "Edit"
            iconColor: Theme.textMuted
            textColor: Theme.textMuted
            onClicked: {
                root.expanded = "";
                root.editing = !root.editing;
            }
        }
    }

    // VPN has no cell until a WireGuard profile exists (shown while editing)
    QuickTilePager {
        id: pager

        // drawn above what follows, so a dragged tile stays on top
        z: 1
        width: parent.width
        cols: Math.max(4, Math.min(6, Prefs.quickCols))
        round: Prefs.quickRound
        editing: root.editing
        hidden: root.editing || vpn.hasOutput ? [] : ["vpn"]
        faces: root.tiles
        toolFace: tile_tool
        // a tile taken out closes the strip it opened
        onRemoved: id => {
            if (root.expanded === id)
                root.expanded = "";
        }
    }

    // Under them: back to the usual set (while editing), and the dots.
    Item {
        visible: root.editing || pager.pageCount > 1
        width: parent.width
        height: root.editing ? 26 : 16

        BarButton {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: root.editing && QuickTiles.changed("onmeds")
            implicitHeight: 22
            icon: "\u{F0450}"
            text: "Reset"
            iconColor: Theme.textMuted
            textColor: Theme.textMuted
            onClicked: QuickTiles.reset("onmeds")
        }

        QuickTilePager.QuickTileDots {
            anchors.centerIn: parent
            visible: pager.pageCount > 1
            count: pager.pageCount
            position: pager.position
            onPicked: i => pager.goto(i)
        }
    }

    Label {
        visible: root.editing
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: QuickTiles.spare("onmeds").length > 0 ? "Hold and drag to rearrange, tap one below to add" : "Hold and drag to rearrange"
        font.pixelSize: 11
        font.weight: Font.Normal
        color: Theme.textMuted
    }

    // Picking: the tiles that could come in.
    QuickTileAdd {
        width: parent.width
        visible: root.editing && ids.length > 0
        ids: root.editing ? QuickTiles.spare("onmeds") : []
        faces: root.tiles
        toolFace: tile_tool
        onPicked: id => root.addTile(id)
    }

    // Each tile, as the pages draw it.
    Component {
        id: tile_wifi

        QuickTile {
            icon: Toggles.wifi ? "\u{F05A9}" : "\u{F05AA}"
            title: "Wi-Fi"
            subtitle: !Toggles.wifi ? "Off" : root.wifiNetwork?.name ?? "Not connected"
            on: Toggles.wifi
            expandable: true
            onClicked: Toggles.flip("wifi")
            onExpandClicked: Bus.show("wifi")
            onRightClicked: Bus.show("wifi")
        }
    }

    Component {
        id: tile_bluetooth

        QuickTile {
            icon: Toggles.bluetooth ? "\u{F00AF}" : "\u{F00B2}"
            title: "Bluetooth"
            subtitle: !Toggles.bluetooth ? "Off" : root.btConnected.length === 1 ? root.btConnected[0].name
                : root.btConnected.length > 1 ? root.btConnected.length + " connected" : "On"
            on: Toggles.bluetooth
            expandable: true
            onClicked: Toggles.flip("bluetooth")
            onExpandClicked: Bus.show("bluetooth")
            onRightClicked: Bus.show("bluetooth")
        }
    }

    Component {
        id: tile_nightlight

        QuickTile {
            icon: "\u{F0594}"
            title: "Night light"
            subtitle: Toggles.nightlight ? Toggles.nightTemp + " K" : "Off"
            on: Toggles.nightlight
            expandable: true
            expanded: root.expanded === "nightlight"
            onClicked: Toggles.flip("nightlight")
            onExpandClicked: root.expanded = root.expanded === "nightlight" ? "" : "nightlight"
            onRightClicked: root.expanded = root.expanded === "nightlight" ? "" : "nightlight"
        }
    }

    Component {
        id: tile_caffeine

        QuickTile {
            icon: Toggles.caffeine ? "\u{F0176}" : "\u{F06CA}"
            title: "Caffeine"
            subtitle: !Toggles.caffeine ? "Off" : Toggles.caffeineUntil > 0 ? Toggles.left() : "Until turned off"
            on: Toggles.caffeine
            expandable: true
            expanded: root.expanded === "caffeine"
            onClicked: Toggles.flip("caffeine")
            onExpandClicked: root.expanded = root.expanded === "caffeine" ? "" : "caffeine"
            onRightClicked: root.expanded = root.expanded === "caffeine" ? "" : "caffeine"
        }
    }

    Component {
        id: tile_updates

        QuickTile {
            readonly property int count: Number(updates.count) || 0

            icon: "\u{F06B0}"
            title: "Updates"
            subtitle: !updates.hasOutput ? "Checking…" : count > 0 ? (count === 1 ? "1 update" : count + " updates") : "Up to date"
            on: count > 0
            onClicked: root.launch([Paths.script("system/updates.sh"), "upgrade"])
        }
    }

    Component {
        id: tile_mic

        QuickTile {
            readonly property bool muted: root.source?.audio?.muted ?? false

            icon: muted ? "\u{F036D}" : "\u{F036C}"
            title: "Microphone"
            subtitle: muted ? "Muted" : Math.round((root.source?.audio?.volume ?? 0) * 100) + "%"
            on: !muted
            onClicked: if (root.source?.audio) root.source.audio.muted = !muted
            // Right-click: the mixer, on its microphones.
            onRightClicked: {
                Bus.mixerTab = "inputs";
                Bus.show("mixer");
            }
        }
    }

    Component {
        id: tile_speaker

        QuickTile {
            readonly property bool muted: root.sink?.audio?.muted ?? false

            icon: muted ? "\u{F0581}" : "\u{F057E}"
            title: "Sound"
            subtitle: !root.sink?.audio ? "No output" : muted ? "Muted" : Math.round((root.sink?.audio?.volume ?? 0) * 100) + "%"
            on: !!root.sink?.audio && !muted
            onClicked: QuickTiles.act("speaker")
            // Right-click: the mixer, on its outputs.
            onRightClicked: {
                Bus.mixerTab = "outputs";
                Bus.show("mixer");
            }
        }
    }

    Component {
        id: tile_vpn

        // Only with a WireGuard profile in NetworkManager (hypr/scripts/network/vpn.sh).
        QuickTile {
            readonly property bool up: vpn.hasClass("connected")

            icon: vpn.icon || "\u{F0582}"
            title: "VPN"
            subtitle: up ? "Connected" : "Off"
            on: up
            onClicked: {
                Quickshell.execDetached([Paths.script("network/vpn.sh"), "toggle"]);
                vpnRecheck.restart();
            }

            Timer {
                id: vpnRecheck
                interval: 2500
                onTriggered: vpn.refresh()
            }
        }
    }

    Component {
        id: tile_dnd

        QuickTile {
            icon: Notifs.dnd ? "\u{F009B}" : "\u{F009A}"
            title: "Silent"
            subtitle: Notifs.dnd ? "Popups held back" : "Off"
            on: Notifs.dnd
            onClicked: Notifs.dnd = !Notifs.dnd
        }
    }

    Component {
        id: tile_dark

        QuickTile {
            icon: "\u{F00DF}"
            title: "Dark theme"
            subtitle: Toggles.dark ? "Dark" : "Light"
            on: Toggles.dark
            onClicked: QuickTiles.act("dark")
        }
    }

    Component {
        id: tile_flashbang

        QuickTile {
            icon: "\u{F04E0}"
            title: "Anti-flashbang"
            subtitle: Toggles.flashbang ? "Bright screens dimmed" : "Off"
            on: Toggles.flashbang
            onClicked: QuickTiles.act("flashbang")
        }
    }

    Component {
        id: tile_greyscale

        QuickTile {
            icon: "\u{F02F0}"
            title: "Greyscale"
            subtitle: Toggles.greyscale ? "No colour" : "Off"
            on: Toggles.greyscale
            onClicked: QuickTiles.act("greyscale")
        }
    }

    Component {
        id: tile_invert

        QuickTile {
            icon: "\u{F0301}"
            title: "Invert colours"
            subtitle: Toggles.invert ? "Inverted" : "Off"
            on: Toggles.invert
            onClicked: QuickTiles.act("invert")
        }
    }

    Component {
        id: tile_paper

        QuickTile {
            icon: "\u{F05DA}"
            title: "Paper"
            subtitle: Toggles.paper ? "Ink on paper" : "Off"
            on: Toggles.paper
            onClicked: QuickTiles.act("paper")
        }
    }

    Component {
        id: tile_offline

        QuickTile {
            icon: "\u{F0164}"
            title: "Offline mode"
            subtitle: Toggles.offline ? "Nothing goes out" : "Off"
            on: Toggles.offline
            onClicked: QuickTiles.act("offline")
        }
    }

    Component {
        id: tile_airplane

        QuickTile {
            icon: "\u{F001D}"
            title: "Airplane mode"
            subtitle: Toggles.airplane ? "On" : "Off"
            on: Toggles.airplane
            onClicked: QuickTiles.act("airplane")
        }
    }

    Component {
        id: tile_saver

        QuickTile {
            icon: "\u{F032A}"
            title: "Battery saver"
            subtitle: QuickTiles.isOn("saver") ? "Powersave" : "Off"
            on: QuickTiles.isOn("saver")
            onClicked: QuickTiles.act("saver")
        }
    }

    Component {
        id: tile_record

        QuickTile {
            icon: "\u{F044A}"
            title: "Screen record"
            subtitle: Toggles.recording ? "Recording" : "Off"
            on: Toggles.recording
            onClicked: QuickTiles.act("record")
        }
    }

    Component {
        id: tile_picker

        QuickTile {
            icon: "\u{F020A}"
            title: "Colour picker"
            subtitle: "Copies the hex"
            onClicked: QuickTiles.act("picker")
        }
    }

    // a tool as a tile: icon, name, its status; lit while busy; click opens
    Component {
        id: tile_tool

        QuickTile {
            readonly property var info: QuickTiles.toolInfo(tileId)

            icon: info.glyph
            title: info.name
            subtitle: info.summary
            on: info.on
            onClicked: QuickTiles.act(tileId)
        }
    }

    // ── Night light: how warm, how bright ─────────────────────────────────
    Rectangle {
        width: parent.width
        height: warmth.implicitHeight + 24
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.expanded === "nightlight"

        Column {
            id: warmth

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 10

            // 1500 K to 6500 K; applied once the slider stops
            Slider {
                id: warmthSlider

                property int pending: 0

                width: parent.width
                icon: "\u{F0594}"
                value: (6500 - Toggles.nightTemp) / 5000
                valueText: Math.round((6500 - value * 5000) / 100) * 100 + " K"
                fill: Theme.tertiary
                fillContent: Theme.tertiaryContent
                onMoved: v => {
                    pending = Math.round((6500 - v * 5000) / 100) * 100;
                    value = v;
                    applyWarmth.restart();
                }
                onIconClicked: Toggles.flip("nightlight")

                Timer {
                    id: applyWarmth
                    interval: 150
                    onTriggered: {
                        Quickshell.execDetached({
                            command: [Paths.script("system/nightlight.sh"), "set", String(warmthSlider.pending)],
                            environment: { NIGHTLIGHT_QUIET: "1" }
                        });
                        Toggles.refresh();
                    }
                }
            }

            // gamma 10-100 %; same delay
            Slider {
                id: gammaSlider

                property int pending: 0

                width: parent.width
                icon: "\u{F00DF}"
                value: (Toggles.nightGamma - 10) / 90
                valueText: "Gamma " + Math.round(10 + value * 90) + "%"
                fill: Theme.tertiary
                fillContent: Theme.tertiaryContent
                onMoved: v => {
                    pending = Math.round(10 + v * 90);
                    value = v;
                    applyGamma.restart();
                }
                onIconClicked: Toggles.flip("nightlight")

                Timer {
                    id: applyGamma
                    interval: 150
                    onTriggered: {
                        Quickshell.execDetached({
                            command: [Paths.script("system/nightlight.sh"), "gamma", String(gammaSlider.pending)],
                            environment: { NIGHTLIGHT_QUIET: "1" }
                        });
                        Toggles.refresh();
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: [["Candle", 2000], ["Warm", 3000], ["Soft", 4000], ["Mild", 5000]]

                    Choice {
                        required property var modelData
                        text: modelData[0] + " · " + modelData[1] + " K"
                        selected: Toggles.nightlight && Toggles.nightTemp === modelData[1]
                        onClicked: {
                            Quickshell.execDetached({
                                command: [Paths.script("system/nightlight.sh"), "set", String(modelData[1])],
                                environment: { NIGHTLIGHT_QUIET: "1" }
                            });
                            Toggles.refresh();
                        }
                    }
                }

                // Gamma presets, after the warmths (they fill the last row).
                Repeater {
                    model: [70, 80]

                    Choice {
                        required property int modelData
                        text: "Gamma " + modelData + "%"
                        selected: Toggles.nightlight && Toggles.nightGamma === modelData
                        onClicked: {
                            Quickshell.execDetached({
                                command: [Paths.script("system/nightlight.sh"), "gamma", String(modelData)],
                                environment: { NIGHTLIGHT_QUIET: "1" }
                            });
                            Toggles.refresh();
                        }
                    }
                }
            }
        }
    }

    // ── Caffeine: for how long ────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: lengths.implicitHeight + 24
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor
        visible: root.expanded === "caffeine"

        Column {
            id: lengths

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 10

            Label {
                leftPadding: 4
                text: "Keep the screen awake for"
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: [["30 min", 30], ["1 h", 60], ["2 h", 120], ["4 h", 240], ["Until off", 0]]

                    Choice {
                        required property var modelData
                        text: modelData[0]
                        // The "until off" pill is lit for an untimed caffeine.
                        selected: Toggles.caffeine && modelData[1] === 0 && Toggles.caffeineUntil === 0
                        onClicked: Toggles.run(["caffeine", modelData[1] > 0 ? String(modelData[1]) : "on"])
                    }
                }
            }
        }
    }

    // ── Brightness (Settings → Display → Quick settings) ─────────────────
    Rectangle {
        visible: !root.editing && root.showBrightness && Brightness.present
        width: parent.width
        height: 56
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Slider {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 24
            icon: "\u{F00DF}"
            value: Math.max(0, Brightness.value)
            valueText: Math.round(Math.max(0, Brightness.value) * 100) + "%"
            onMoved: v => Brightness.set(v)
        }
    }

    // ── Audio ─────────────────────────────────────────────────────────────
    Rectangle {
        visible: !root.editing
        width: parent.width
        height: audio.implicitHeight + 24
        radius: Theme.cr(20)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        Column {
            id: audio

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 10

            Item {
                width: parent.width
                height: 20

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - mixer.width - 8
                    leftPadding: 4
                    text: root.sink?.description ?? "No output"
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                BarButton {
                    id: mixer
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 22
                    icon: "\u{F0C5F}"
                    text: "Mixer"
                    iconColor: Theme.textMuted
                    textColor: Theme.textMuted
                    // The shell's mixer card (mixer/).
                    onClicked: Bus.show("mixer")
                }
            }

            Slider {
                width: parent.width
                visible: root.sink !== null
                icon: muted ? "\u{F075F}" : "\u{F057E}"
                // all the way across is the volume limit (Settings → General)
                value: (root.sink?.audio?.volume ?? 0) / Audio.span
                valueText: Math.round((root.sink?.audio?.volume ?? 0) * 100) + "%"
                muted: root.sink?.audio?.muted ?? false
                onMoved: v => Audio.setVolume(v * Audio.span)
                onIconClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
            }

            // the microphone (Settings → Display → Quick settings); its icon mutes it
            Slider {
                width: parent.width
                visible: Prefs.quickMicSlider && Audio.hasMic
                icon: Audio.micMuted ? "\u{F036D}" : "\u{F036C}"
                value: Math.min(1, Audio.micVolume)
                valueText: Math.round(Audio.micVolume * 100) + "%"
                muted: Audio.micMuted
                onMoved: v => {
                    if (root.source?.audio) {
                        root.source.audio.muted = false;
                        root.source.audio.volume = v;
                    }
                }
                onIconClicked: Audio.toggleMic()
            }
        }
    }

    // A quick tile in three sizes: small (icon), wide (icon, name, state), large
    // (2x2, icon top, text bottom). Lit = on. Fills its slot. The chevron (wide
    // and large only) opens extras; right-click works on any size.
    component QuickTile: Rectangle {
        id: tile

        // set by the face: id, slot size, clickable (not while editing)
        property string tileId: ""
        property string size: "wide"
        property bool live: true

        property string icon
        property string title
        property string subtitle
        property bool on: false
        // Shows a chevron that opens the tile's strip.
        property bool expandable: false
        property bool expanded: false

        readonly property bool small: size === "small"
        readonly property bool large: size === "large"
        readonly property bool chevron: expandable && !small && live
        // round buttons: a small tile is a circle
        readonly property bool round: small && Prefs.quickRound

        signal clicked
        signal rightClicked
        signal expandClicked

        radius: round ? Math.min(width, height) / 2 : Theme.cr(large ? 24 : 20)
        color: on ? Theme.withAlpha(Theme.primary, 0.16) : Theme.tileFill
        border.color: on ? Theme.withAlpha(Theme.primary, 0.5) : "transparent"
        border.width: 1

        Behavior on color {
            ColorAnimation { duration: Theme.normal }
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
            opacity: mouse.containsMouse ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: tile.live
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: m => m.button === Qt.RightButton ? tile.rightClicked() : tile.clicked()
        }

        // icon disc: left (wide), centre (small), top left (large)
        Rectangle {
            id: disc
            x: tile.small ? (tile.width - width) / 2 : tile.large ? 14 : 12
            y: tile.large ? 14 : (tile.height - height) / 2
            width: tile.large ? 52 : tile.round ? Math.max(28, Math.min(tile.width, tile.height) - 10) : 40
            height: width
            radius: tile.round ? width / 2 : Theme.cr(width / 2)
            color: tile.on ? Theme.primary : Theme.tileFillHigh
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor
            Behavior on color {
                ColorAnimation { duration: Theme.normal }
            }

            Icon {
                anchors.centerIn: parent
                text: tile.icon
                font.pixelSize: tile.large ? 24 : tile.round ? Math.round(disc.width * 0.42) : 18
                color: tile.on ? Theme.primaryContent : Theme.text
            }
        }

        // name and state: beside the disc (wide) or at the bottom (large, may wrap);
        // the handle takes the corner while editing
        Column {
            id: words
            x: tile.large ? 14 : disc.x + disc.width + 12
            y: tile.large ? tile.height - height - 12 : (tile.height - height) / 2
            width: Math.max(0, tile.large ? tile.width - 28 - (tile.live ? 0 : 26) : tile.width - x - (tile.chevron ? 40 : tile.live ? 12 : 36))
            spacing: 2
            opacity: tile.small ? 0 : 1
            visible: opacity > 0.01
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }

            Label {
                width: parent.width
                text: tile.title
                elide: Text.ElideRight
                font.pixelSize: tile.large ? 16 : 13
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                visible: text !== ""
                text: tile.subtitle
                elide: Text.ElideRight
                wrapMode: tile.large ? Text.Wrap : Text.NoWrap
                maximumLineCount: tile.large ? 2 : 1
                font.pixelSize: tile.large ? 12 : 11
                font.weight: Font.Normal
                color: tile.on ? Theme.primary : Theme.textMuted
            }
        }

        BarButton {
            id: chevron
            x: tile.width - width - 8
            y: tile.large ? 8 : (tile.height - height) / 2
            visible: tile.chevron
            implicitWidth: 28
            implicitHeight: 28
            icon: tile.expanded ? "\u{F0143}" : "\u{F0140}"
            iconColor: Theme.textMuted
            onClicked: tile.expandClicked()
        }

        // small tiles show their words on hover
        Tooltip {
            target: tile
            hovered: mouse.containsMouse
            text: tile.small && tile.live ? "<b>" + Markup.esc(tile.title) + "</b>" + (tile.subtitle !== "" ? "<br>" + Markup.esc(tile.subtitle) : "") : ""
        }
    }

    // Addable tiles under the pages while editing: a scrolling grid, four per
    // row, with the Music page's scrollbar and wheel. Added tiles leave; the rest
    // close up in place.
    component QuickTileAdd: Item {
        id: root

        // the ids to list, in order, and what draws each (as QuickTilePager.qml has them)
        property var ids: []
        property alias view: grid
        property var faces: ({})
        property Component toolFace: null
        readonly property int perRow: 4
        readonly property real cellH: 90
        // two rows and a bit of the third, so there is a sign that it scrolls
        readonly property real tallest: 210

        signal picked(string id)

        // Make the list the ids: take out what went, put in what came, in order.
        function sync() {
            for (let i = shown.count - 1; i >= 0; i--)
                if (!ids.includes(shown.get(i).tid))
                    shown.remove(i);
            ids.forEach((id, i) => {
                if (i < shown.count && shown.get(i).tid === id)
                    return;
                let at = -1;
                for (let j = i + 1; j < shown.count; j++)
                    if (shown.get(j).tid === id)
                        at = j;
                if (at >= 0)
                    shown.move(at, i, 1);
                else
                    shown.insert(i, { tid: id });
            });
        }

        height: Math.min(tallest, grid.contentHeight)
        onIdsChanged: sync()
        Component.onCompleted: sync()

        ListModel {
            id: shown
        }

        GridView {
            id: grid

            anchors.fill: parent
            anchors.rightMargin: bar.visible ? 14 : 0
            clip: true
            cellWidth: Math.floor(width / root.perRow)
            cellHeight: root.cellH
            boundsBehavior: Flickable.StopAtBounds
            model: shown

            delegate: QuickTileAddCell {
                required property string tid

                width: grid.cellWidth
                tileId: tid
                face: root.faces[tid] ?? root.toolFace
                onClicked: root.picked(tid)
            }

            displaced: Transition {
                NumberAnimation { properties: "x,y"; duration: Theme.normal; easing.type: Easing.OutCubic }
            }

            SmoothWheel {
                flickable: grid
            }
        }

        MusicScrollbar {
            id: bar

            flickable: grid
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
        }
    }

    // An addable tile: round icon and name; click adds. Read from the tile's own
    // face (drawn hidden), so Controls.qml alone defines tiles.
    component QuickTileAddCell: Item {
        id: cell

        required property string tileId
        property Component face: null

        signal clicked

        height: 84

        QuickTilePager.QuickTileFace {
            id: probe

            visible: false
            tile: cell.face
            tileId: cell.tileId
            size: "small"
            live: false
        }

        Rectangle {
            id: disc

            anchors.horizontalCenter: parent.horizontalCenter
            y: 2
            width: 48
            height: 48
            radius: Theme.cr(24)
            color: Theme.tileFillHigh
            border.width: Theme.tileEdge
            border.color: Theme.tileEdgeColor

            // the hover and press layers, as on every other control
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: hit.pressed ? Theme.pressLayer : Theme.hoverLayer
                opacity: hit.containsMouse ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: Theme.fast }
                }
            }

            Icon {
                anchors.centerIn: parent
                text: probe.icon
                font.pixelSize: 20
            }

            // the plus: this adds it
            Rectangle {
                x: parent.width - width + 2
                y: -2
                width: 18
                height: 18
                radius: Theme.cr(9)
                color: Theme.primary
                border.color: Theme.surfaceContainerLowest
                border.width: 2

                Icon {
                    anchors.centerIn: parent
                    text: "\u{F0415}"
                    font.pixelSize: 11
                    color: Theme.primaryContent
                }
            }
        }

        Label {
            anchors.top: disc.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 8
            horizontalAlignment: Text.AlignHCenter
            text: probe.title
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: 11
            font.weight: Font.Normal
        }

        MouseArea {
            id: hit

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cell.clicked()
        }
    }
}
