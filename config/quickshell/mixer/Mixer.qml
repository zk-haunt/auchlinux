import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Mixer card (Bus.card "mixer"; the controls card's Mixer button): output
// volume large, then tabs as pavucontrol's: Outputs, Inputs (a slider each,
// click a name for default), Playback, Recording (per app). A device's chevron
// opens balance, ports and card modes; with several devices an app shows its
// one and a click moves it. "150%" lets sliders pass 100 %. Volume and balance
// via PipeWire; modes, ports and moving apps via mixer.sh (pactl).
Column {
    id: root

    // shown: as its own card, or set by a style that embeds it
    property bool open: Bus.card === "mixer"
    // own title row (back, 150 %, pavucontrol); off where a host draws one
    property bool header: true
    // "outputs", "inputs", "playback" or "recording".
    property string tab: "outputs"
    // Sliders up to the volume limit (Settings → General) instead of 100 %.
    property bool overdrive: false
    readonly property real maxVolume: overdrive ? Math.max(1, Audio.limit) : Math.min(1, Audio.limit)
    property bool hasPavucontrol: false

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    // isStream: an app, not a device. isSink: a speaker, or an app playing
    // into one; recording = non-sink streams, minus the shell's own visualizer
    // ("Quickshell Peak Detect").
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var inputs: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)
    readonly property var playback: Pipewire.nodes.values.filter(n => n.audio && n.isStream && n.isSink)
    readonly property var recording: Pipewire.nodes.values.filter(n => n.audio && n.isStream && !n.isSink && !(n.properties["application.name"] ?? "").startsWith("Quickshell"))
    readonly property var shown: ({ outputs: outputs, inputs: inputs, playback: playback, recording: recording })[tab] ?? []
    readonly property bool appTab: tab === "playback" || tab === "recording"
    readonly property bool micTab: tab === "inputs" || tab === "recording"

    function deviceName(n) {
        return n?.description || n?.nickname || n?.name || "Unknown";
    }

    // A glyph for a device from its name: headphones, Bluetooth, HDMI or a speaker.
    function deviceIcon(n) {
        const s = ((n?.name ?? "") + " " + (n?.description ?? "")).toLowerCase();
        if (s.includes("bluez"))
            return "\u{F00AF}";
        if (s.includes("headphone") || s.includes("headset"))
            return "\u{F02CB}";
        if (s.includes("hdmi") || s.includes("displayport"))
            return "\u{F0379}";
        return "\u{F04C3}";
    }

    function appName(n) {
        return n?.properties["application.name"] || n?.description || n?.name || "App";
    }

    function setDefault(n) {
        if (root.tab === "outputs")
            Pipewire.preferredDefaultAudioSink = n;
        else
            Pipewire.preferredDefaultAudioSource = n;
    }

    // the loudest channel (as pavucontrol), so balance survives volume changes
    function peak(n) {
        const vs = n?.audio?.volumes ?? [];
        return vs.length ? Math.max(...vs) : (n?.audio?.volume ?? 0);
    }

    // A slider's position (0-1) on the current scale (100 % or 150 %).
    function position(n) {
        return peak(n) / maxVolume;
    }

    function setVolume(n, v) {
        if (!n?.audio)
            return;
        const target = v * maxVolume;
        const vs = n.audio.volumes ?? [];
        const top = vs.length ? Math.max(...vs) : 0;
        n.audio.muted = false;
        if (top > 0.0001 && vs.some(x => Math.abs(x - top) > 0.0001))
            n.audio.volumes = vs.map(x => x / top * target);   // keep the balance
        else
            n.audio.volume = target;
    }

    function percent(n) {
        return Math.round(peak(n) * 100) + "%";
    }

    // Left/right balance of a stereo device: -1 (all left) … 0 … 1 (all right).
    function lr(n) {
        const ch = n?.audio?.channels ?? [];
        const l = ch.indexOf(PwAudioChannel.FrontLeft), r = ch.indexOf(PwAudioChannel.FrontRight);
        return ch.length === 2 && l >= 0 && r >= 0 ? [l, r] : null;
    }

    function balance(n) {
        const i = lr(n), vs = n?.audio?.volumes ?? [];
        if (!i)
            return 0;
        const top = Math.max(vs[i[0]], vs[i[1]]);
        return top > 0 ? (vs[i[1]] - vs[i[0]]) / top : 0;
    }

    function setBalance(n, b) {
        const i = lr(n);
        if (!i || !n.audio)
            return;
        const top = peak(n), vs = [0, 0];
        vs[i[0]] = top * Math.min(1, 1 - b);
        vs[i[1]] = top * Math.min(1, 1 + b);
        n.audio.volumes = vs;
    }

    // ── What pactl knows (hypr/scripts/audio/mixer.sh info) ─────────────────────
    // Cards with their modes, and each device's ports; matched by PipeWire id.
    property var info: ({ cards: [], outputs: [], inputs: [] })
    // The device row whose details are open, by node id.
    property string expandedId: ""

    function devInfo(n) {
        return info.outputs.concat(info.inputs).find(d => d.id === String(n?.id)) ?? null;
    }

    function cardFor(n) {
        const d = devInfo(n);
        return d ? (info.cards.find(c => c.id === d.card) ?? null) : null;
    }

    // usable modes, minus "off" (it would remove the row and the way back)
    function modesFor(n) {
        return (cardFor(n)?.profiles ?? []).filter(p => p.available && p.name !== "off");
    }

    // "Play HiFi quality Music (Mic1, Mic2, Speaker)" → "Mic1, Mic2, Speaker".
    function modeLabel(p) {
        const d = p.description || p.name;
        const m = d.match(/^Play HiFi quality Music \((.*)\)$/);
        return m ? m[1] : d === "Play HiFi quality Music" ? "HiFi" : d;
    }

    // a name minus what all of `list` share ("Ryzen HD Audio … Speaker" → "Speaker")
    function shortName(n, list) {
        const full = deviceName(n);
        if (list.length < 2)
            return full;
        const words = list.map(d => deviceName(d).split(" "));
        let k = 0;
        while (words.every(w => w.length > k + 1 && w[k] === words[0][k]))
            k++;
        return full.split(" ").slice(k).join(" ") || full;
    }

    // The device an app's stream runs through: where its link goes.
    function streamDevice(n) {
        const playing = root.tab === "playback";
        for (const g of Pipewire.linkGroups.values) {
            if (playing ? g.source === n : g.target === n)
                return playing ? g.target : g.source;
        }
        return null;
    }

    function act(args) {
        Quickshell.execDetached([Paths.script("audio/mixer.sh")].concat(args));
        refreshSoon.restart();
    }

    function setOverdrive(on) {
        overdrive = on;
        settings.setText(JSON.stringify({ overdrive: on }));
    }

    function launch(argv) {
        Bus.card = "";
        Run.app(argv);
    }

    spacing: 12

    function opened() {
        tab = Bus.mixerTab || "outputs";
        Bus.mixerTab = "";
        expandedId = "";
        pavuCheck.running = true;
        infoProc.running = true;
    }

    // already open when loaded on demand: do the opening work too
    Component.onCompleted: if (open) opened()
    onOpenChanged: if (open) opened()
    onOutputsChanged: if (open) refreshSoon.restart()
    onInputsChanged: if (open) refreshSoon.restart()

    Process {
        id: infoProc
        command: [Paths.script("audio/mixer.sh"), "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    // After a change, or a device appearing: ask pactl again.
    Timer {
        id: refreshSoon
        interval: 500
        onTriggered: infoProc.running = true
    }

    // Volumes are only live for tracked nodes.
    PwObjectTracker {
        objects: root.open ? Pipewire.nodes.values.filter(n => n.audio) : []
    }

    // The 150 % choice, kept across restarts.
    FileView {
        id: settings
        path: Quickshell.statePath("mixer.json")
        printErrors: false
        onLoaded: {
            try {
                root.overdrive = JSON.parse(settings.text()).overdrive === true;
            } catch (e) {}
        }
    }

    Process {
        id: pavuCheck
        command: ["sh", "-c", "command -v pavucontrol-qt || command -v pavucontrol"]
        onExited: code => root.hasPavucontrol = code === 0
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        visible: root.header
        width: parent.width
        height: 26

        BarButton {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 26
            icon: "\u{F0141}"
            text: "Sound"
            onClicked: Bus.show("controls")
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            BarButton {
                implicitHeight: 24
                icon: "\u{F075D}"
                text: "150%"
                active: root.overdrive
                iconColor: active ? activeContent : Theme.textMuted
                textColor: active ? activeContent : Theme.textMuted
                tooltip: root.overdrive ? "Sliders go up to 150 %. Click for 100 %" : "Let sliders go past 100 %, up to 150 % (as pavucontrol does)"
                onClicked: root.setOverdrive(!root.overdrive)
            }

            BarButton {
                visible: root.hasPavucontrol
                implicitHeight: 24
                icon: "\u{F0493}"
                text: "Settings"
                iconColor: Theme.textMuted
                textColor: Theme.textMuted
                tooltip: "pavucontrol: profiles, ports, moving an app to another output"
                onClicked: root.launch(["sh", "-c", "pavucontrol-qt || pavucontrol"])
            }
        }
    }

    // ── The output, large ─────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: big.implicitHeight + 28
        radius: Theme.cr(22)
        color: Theme.withAlpha(Theme.primaryContainer, 0.55)
        border.width: 1
        border.color: Theme.withAlpha(Theme.primary, 0.35)

        Column {
            id: big

            x: 16
            y: 14
            width: parent.width - 32
            spacing: 10

            Row {
                spacing: 14

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 48
                    height: 48
                    radius: Theme.cr(16)
                    color: Theme.primary

                    Icon {
                        anchors.centerIn: parent
                        text: root.sink?.audio?.muted ? "\u{F075F}" : root.deviceIcon(root.sink)
                        font.pixelSize: 22
                        color: Theme.primaryContent
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Label {
                        text: root.sink?.audio ? (root.sink.audio.muted ? "Muted" : root.percent(root.sink)) : "\u2014"
                        font.pixelSize: 30
                        font.weight: Font.DemiBold
                        // Past 100 % it's amplified (and can distort): say so in colour.
                        color: root.peak(root.sink) > 1.001 ? Theme.error : Theme.primaryContainerContent
                    }

                    Label {
                        width: big.width - 62
                        text: root.sink ? root.deviceName(root.sink) : "No output"
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        color: Theme.withAlpha(Theme.primaryContainerContent, 0.75)
                    }
                }
            }

            Slider {
                width: parent.width
                visible: root.sink !== null
                icon: muted ? "\u{F075F}" : "\u{F057E}"
                value: root.position(root.sink)
                valueText: root.percent(root.sink)
                muted: root.sink?.audio?.muted ?? false
                onMoved: v => root.setVolume(root.sink, v)
                onIconClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
            }
        }
    }

    // ── Tabs ──────────────────────────────────────────────────────────────
    Flow {
        width: parent.width
        spacing: 8

        Repeater {
            model: [["outputs", "Outputs", root.outputs.length], ["inputs", "Inputs", root.inputs.length], ["playback", "Playback", root.playback.length], ["recording", "Recording", root.recording.length]]

            Choice {
                required property var modelData
                text: modelData[1] + "  " + modelData[2]
                selected: root.tab === modelData[0]
                onClicked: root.tab = modelData[0]
            }
        }
    }

    // ── The list ──────────────────────────────────────────────────────────
    Column {
        width: parent.width
        spacing: 8

        Label {
            visible: root.shown.length === 0
            width: parent.width
            topPadding: 6
            bottomPadding: 6
            horizontalAlignment: Text.AlignHCenter
            text: ({ outputs: "No output", inputs: "No microphone", playback: "Nothing is playing", recording: "Nothing is recording" })[root.tab] ?? ""
            font.pixelSize: 12
            color: Theme.textMuted
        }

        Repeater {
            model: root.shown

            Rectangle {
                id: row

                required property var modelData
                readonly property bool isApp: root.appTab
                readonly property bool isDefault: !isApp && modelData === (root.tab === "outputs" ? root.sink : root.source)
                // A device's details: balance (stereo), ports (if several), modes.
                readonly property bool stereo: !isApp && root.lr(modelData) !== null
                readonly property var ports: isApp ? [] : (root.devInfo(modelData)?.ports ?? []).filter(p => p.available)
                readonly property var modes: isApp ? [] : root.modesFor(modelData)
                readonly property bool hasDetails: stereo || ports.length > 1 || modes.length > 1
                readonly property bool expanded: hasDetails && root.expandedId === String(modelData.id)
                // An app: the devices it could be moved to.
                readonly property var devices: !isApp ? [] : root.tab === "playback" ? root.outputs : root.inputs

                width: parent.width
                height: rowColumn.implicitHeight + 20
                radius: Theme.cr(18)
                color: isDefault ? Theme.withAlpha(Theme.primary, 0.14) : Theme.tileFill
                border.width: 1
                border.color: isDefault ? Theme.withAlpha(Theme.primary, 0.55) : "transparent"

                Behavior on color {
                    ColorAnimation { duration: Theme.fast }
                }

                Column {
                    id: rowColumn

                    x: 12
                    y: 10
                    width: parent.width - 24
                    spacing: 8

                    // What it is: a device (click to make it the default) or an app.
                    Item {
                        width: parent.width
                        height: 22

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            // Devices: the default's dot is filled.
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !row.isApp
                                width: 14
                                height: 14
                                radius: Theme.cr(7)
                                color: "transparent"
                                border.width: 2
                                border.color: row.isDefault ? Theme.primary : Theme.textMuted

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 6
                                    height: 6
                                    radius: Theme.cr(3)
                                    visible: row.isDefault
                                    color: Theme.primary
                                }
                            }

                            IconImage {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.isApp
                                implicitSize: 18
                                source: row.isApp ? AppInfo.icon(row.modelData.properties["application.process.binary"] || root.appName(row.modelData)) : ""
                                asynchronous: true
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, rowColumn.width - 40)
                                text: row.isApp ? root.appName(row.modelData) : root.deviceName(row.modelData)
                                elide: Text.ElideRight
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: row.isDefault ? Theme.primary : Theme.text
                            }

                            // An app: what it plays or records (a browser tab's title).
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.isApp && text !== ""
                                width: Math.max(0, rowColumn.width - x)
                                text: row.isApp ? (row.modelData.properties["media.name"] ?? "") : ""
                                elide: Text.ElideRight
                                font.pixelSize: 11
                                color: Theme.textMuted
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: row.hasDetails ? 30 : 0
                            enabled: !row.isApp && !row.isDefault
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.setDefault(row.modelData)
                        }

                        // Balance, ports, modes.
                        Icon {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.hasDetails
                            text: row.expanded ? "\u{F0143}" : "\u{F0140}"
                            font.pixelSize: 16
                            color: chevronArea.containsMouse ? Theme.text : Theme.textMuted

                            MouseArea {
                                id: chevronArea
                                anchors.fill: parent
                                anchors.margins: -8
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.expandedId = row.expanded ? "" : String(row.modelData.id)
                            }
                        }
                    }

                    // An app, with two or more devices: which one it's on; a click moves it.
                    Flow {
                        visible: row.isApp && row.devices.length > 1
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: row.isApp && row.devices.length > 1 ? row.devices : []

                            Choice {
                                required property var modelData
                                text: root.shortName(modelData, row.devices)
                                selected: root.streamDevice(row.modelData) === modelData
                                onClicked: if (!selected) root.act(["move", root.tab, String(row.modelData.id), modelData.name])
                            }
                        }
                    }

                    Slider {
                        width: parent.width
                        icon: muted ? (root.micTab ? "\u{F036D}" : "\u{F075F}") : (root.micTab ? "\u{F036C}" : row.isApp ? "\u{F057E}" : root.deviceIcon(row.modelData))
                        value: root.position(row.modelData)
                        valueText: root.percent(row.modelData)
                        muted: row.modelData.audio?.muted ?? false
                        fill: row.isApp ? Theme.tertiary : Theme.primary
                        fillContent: row.isApp ? Theme.tertiaryContent : Theme.primaryContent
                        onMoved: v => root.setVolume(row.modelData, v)
                        onIconClicked: if (row.modelData.audio) row.modelData.audio.muted = !row.modelData.audio.muted
                    }

                    // ── Details ───────────────────────────────────────────
                    Column {
                        visible: row.expanded
                        width: parent.width
                        spacing: 8

                        // Left … right; the icon puts it back in the centre.
                        Slider {
                            visible: row.stereo
                            width: parent.width
                            icon: "\u{F05D1}"
                            value: (root.balance(row.modelData) + 1) / 2
                            valueText: {
                                const b = root.balance(row.modelData);
                                return Math.abs(b) < 0.02 ? "Balance · centre" : (b < 0 ? "Left " : "Right ") + Math.round(Math.abs(b) * 100) + "%";
                            }
                            fill: Theme.tertiary
                            fillContent: Theme.tertiaryContent
                            onMoved: v => {
                                const b = v * 2 - 1;
                                root.setBalance(row.modelData, Math.abs(b) < 0.06 ? 0 : b);
                            }
                            onIconClicked: root.setBalance(row.modelData, 0)
                        }

                        Label {
                            visible: row.ports.length > 1
                            text: "Port"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1.2
                            font.capitalization: Font.AllUppercase
                            color: Theme.textMuted
                        }

                        Flow {
                            visible: row.ports.length > 1
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: row.ports.length > 1 ? row.ports : []

                                Choice {
                                    required property var modelData
                                    text: modelData.description || modelData.name
                                    selected: root.devInfo(row.modelData)?.activePort === modelData.name
                                    onClicked: if (!selected) root.act(["port", root.tab === "outputs" ? "sink" : "source", row.modelData.name, modelData.name])
                                }
                            }
                        }

                        Label {
                            visible: row.modes.length > 1
                            text: "Mode"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1.2
                            font.capitalization: Font.AllUppercase
                            color: Theme.textMuted
                        }

                        Flow {
                            visible: row.modes.length > 1
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: row.modes.length > 1 ? row.modes : []

                                Choice {
                                    required property var modelData
                                    text: root.modeLabel(modelData)
                                    selected: root.cardFor(row.modelData)?.active === modelData.name
                                    onClicked: if (!selected) root.act(["profile", root.cardFor(row.modelData).name, modelData.name])
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
