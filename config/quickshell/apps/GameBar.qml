import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.capture
import qs.common
import qs.services
import qs.widgets

// Game bar (Super+`; after Windows' Win+G and end-4): draggable panels over a
// dimmed screen (Prefs.gameBarDim), positions kept (Prefs.gameBarPanels):
//   Performance  CPU/GPU load and history, memory, temperatures
//   Sound        output, mic, per-app volume
//   Capture      snip, record, save the replay
//   Music        what plays (while something does)
//   Crosshair    shape, colour, size (Crosshair.qml)
//   Picture      a pinned picture (services/PinnedPicture.qml)
// Esc, Super+` or a click on the dim closes. Nothing runs while closed.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "gamebar" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    property var cpuHistory: []
    property var gpuHistory: []

    function where(key, fallback) {
        const p = (Prefs.gameBarPanels ?? {})[key];
        return p && p.length === 2 ? Qt.point(Math.max(0, Math.min(width - 120, p[0])), Math.max(0, Math.min(height - 60, p[1]))) : fallback;
    }

    function keep(key, x, y) {
        const next = Object.assign({}, Prefs.gameBarPanels ?? {});
        next[key] = [Math.round(x), Math.round(y)];
        Prefs.gameBarPanels = next;
    }

    screen: modelData
    visible: open || shade.opacity > 0.01
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-gamebar"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // a minute of samples while open
    Timer {
        interval: 1000
        running: root.open
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.cpuHistory = root.cpuHistory.concat([SysStats.cpu]).slice(-60);
            root.gpuHistory = root.gpuHistory.concat([Math.max(0, SysStats.gpuBusy)]).slice(-60);
        }
    }

    component Panel: Rectangle {
        id: panel

        required property string key
        required property string label
        required property string glyph
        property point home: Qt.point(40, 80)
        default property alias content: body.data

        x: root.where(key, home).x
        y: root.where(key, home).y
        width: 320
        height: body.implicitHeight + 58
        radius: 22
        color: Theme.withAlpha(Theme.surfaceContainerLow, 0.94)
        border.width: 1
        border.color: Theme.withAlpha(Theme.text, 0.1)
        opacity: root.open ? 1 : 0
        // zooms in from the centre on open (after end-4)
        transform: Scale {
            origin.x: root.width / 2 - panel.x
            origin.y: root.height / 2 - panel.y
            xScale: root.open ? 1 : 0.86
            yScale: root.open ? 1 : 0.86

            Behavior on xScale {
                NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
            }
            Behavior on yScale {
                NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        // clicks stay on a panel
        MouseArea {
            anchors.fill: parent
        }

        // drag the head to move
        Rectangle {
            id: head
            width: parent.width
            height: 40
            radius: panel.radius
            color: drag.active ? Theme.withAlpha(Theme.primary, 0.14) : "transparent"

            Row {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: panel.glyph
                    font.pixelSize: 16
                    color: Theme.primary
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: panel.label
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }
            }

            Icon {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F01DB}"
                font.pixelSize: 14
                color: Theme.textMuted
            }

            DragHandler {
                id: drag
                target: panel
                onActiveChanged: if (!active) root.keep(panel.key, panel.x, panel.y)
            }

            HoverHandler {
                cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            }
        }

        Column {
            id: body
            x: 16
            y: 46
            width: parent.width - 32
            spacing: 10
        }
    }

    // small 0-100 line chart
    component Spark: Shape {
        id: spark

        required property var samples
        required property color tint

        width: parent.width
        height: 36
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: spark.tint
            strokeWidth: 2
            fillColor: Theme.withAlpha(spark.tint, 0.15)
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: {
                    const n = spark.samples.length, step = spark.width / 59;
                    const pts = spark.samples.map((v, i) => Qt.point(spark.width - (n - 1 - i) * step, spark.height - Math.min(100, v) / 100 * spark.height));
                    return n ? [Qt.point(pts[0].x, spark.height)].concat(pts, [Qt.point(spark.width, spark.height)]) : [];
                }
            }
        }
    }

    component Figure: Column {
        required property string value
        required property string what
        property color tint: Theme.text
        spacing: 0

        Label {
            text: parent.value
            font.pixelSize: 18
            font.weight: Font.Bold
            color: parent.tint
        }

        Label {
            text: parent.what
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }
    }

    Rectangle {
        id: shade

        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, Math.max(0, Math.min(0.85, Prefs.gameBarDim)))
        opacity: root.open ? 1 : 0
        focus: root.open

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        Keys.onEscapePressed: Bus.card = ""

        MouseArea {
            anchors.fill: parent
            onClicked: Bus.card = ""
        }

        // time, top centre
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 24
            text: Qt.formatTime(clock.date, Prefs.clock24h ? "HH:mm" : "h:mm")
            font.pixelSize: 28
            font.weight: Font.Bold
            color: "white"
        }

        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }

        // dim level (after end-4)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 62
            spacing: 6
            opacity: root.open ? 1 : 0

            Repeater {
                model: [["No dim", 0, "\u{F00E0}"], ["Dim", 0.35, "\u{F00DF}"], ["Dark", 0.6, "\u{F00DD}"]]

                BarButton {
                    required property var modelData
                    implicitHeight: 28
                    icon: modelData[2]
                    text: modelData[0]
                    active: Math.abs(Prefs.gameBarDim - modelData[1]) < 0.01
                    onClicked: Prefs.gameBarDim = modelData[1]
                }
            }
        }

        // ── Performance ───────────────────────────────────────────────────
        Panel {
            key: "perf"
            label: "Performance"
            glyph: "\u{F04C5}"
            home: Qt.point(root.width - 360, 90)

            Row {
                spacing: 22

                Figure {
                    value: SysStats.cpu + "%"
                    what: "CPU" + (SysStats.cpuTemp ? " · " + SysStats.cpuTemp + "°" : "")
                    tint: SysStats.cpu >= 85 ? Theme.error : Theme.primary
                }

                Figure {
                    value: SysStats.gpuBusy >= 0 ? SysStats.gpuBusy + "%" : "\u2013"
                    what: "Graphics" + (SysStats.gpuTemp ? " · " + SysStats.gpuTemp + "°" : "")
                    tint: SysStats.gpuBusy >= 90 ? Theme.error : Theme.tertiary
                }

                Figure {
                    value: SysStats.memPercent + "%"
                    what: "Memory"
                }
            }

            Item {
                width: parent.width
                height: 36

                Spark {
                    samples: root.cpuHistory
                    tint: Theme.primary
                }

                Spark {
                    samples: root.gpuHistory
                    tint: Theme.tertiary
                }
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                text: "The last minute: CPU in the accent, graphics in the second colour."
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        // ── Sound ─────────────────────────────────────────────────────────
        Panel {
            id: sound

            readonly property var apps: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio)

            key: "sound"
            label: "Sound"
            glyph: "\u{F057E}"
            home: Qt.point(40, 90)

            PwObjectTracker {
                objects: root.open ? sound.apps : []
            }

            Slider {
                width: parent.width
                icon: Audio.muted ? "\u{F075F}" : "\u{F057E}"
                value: Audio.volume / Audio.span
                muted: Audio.muted
                onMoved: v => Audio.setVolume(v * Audio.span)
                onIconClicked: Audio.toggleMute()
            }

            Slider {
                width: parent.width
                visible: Audio.hasMic
                icon: Audio.micMuted ? "\u{F036D}" : "\u{F036C}"
                value: Audio.micVolume
                muted: Audio.micMuted
                onMoved: v => { if (Audio.source?.audio) Audio.source.audio.volume = v; }
                onIconClicked: Audio.toggleMic()
            }

            Repeater {
                model: sound.apps

                Column {
                    id: app

                    required property var modelData

                    width: parent.width
                    spacing: 2

                    // PipeWire app name: plain text (Label)
                    Label {
                        width: parent.width
                        text: app.modelData.properties?.["application.name"] || app.modelData.description || app.modelData.name
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }

                    Slider {
                        width: parent.width
                        icon: "\u{F075A}"
                        value: app.modelData.audio?.volume ?? 0
                        muted: app.modelData.audio?.muted ?? false
                        onMoved: v => { if (app.modelData.audio) app.modelData.audio.volume = v; }
                        onIconClicked: if (app.modelData.audio) app.modelData.audio.muted = !app.modelData.audio.muted
                    }
                }
            }
        }

        // ── Capture ───────────────────────────────────────────────────────
        Panel {
            key: "capture"
            label: Recorder.recording ? "Recording · " + Recorder.clock(Recorder.seconds) : "Capture"
            glyph: Recorder.recording ? "\u{F044A}" : "\u{F0100}"
            home: Qt.point(40, root.height - 220)

            Flow {
                width: parent.width
                spacing: 8

                BarButton {
                    icon: "\u{F0A3D}"
                    text: "Snip"
                    onClicked: Recorder.screenshot("sf", 0)
                }

                BarButton {
                    icon: "\u{F0100}"
                    text: "Screen"
                    onClicked: Recorder.screenshot("p", 0)
                }

                BarButton {
                    icon: Recorder.recording ? "\u{F04DB}" : "\u{F044A}"
                    text: Recorder.recording ? "Stop" : "Record"
                    active: Recorder.recording
                    activeFill: Theme.error
                    activeContent: Theme.errorContent
                    onClicked: Recorder.recording ? Recorder.stop() : Recorder.record(false, "sys", false, 0)
                }

                BarButton {
                    icon: "\u{F0459}"
                    text: "Save replay"
                    tooltip: "The last minute, if the instant replay is on (Super+Ctrl+R too)"
                    onClicked: {
                        Bus.card = "";
                        Quickshell.execDetached([Paths.script("capture/replay.sh"), "save"]);
                    }
                }
            }
        }

        // crosshair preview while on
        Crosshair.CrosshairMark {
            anchors.centerIn: parent
            visible: Prefs.crosshair
            opacity: root.open ? 1 : 0
        }

        // ── Crosshair ─────────────────────────────────────────────────────
        Panel {
            key: "crosshair"
            label: "Crosshair"
            glyph: "\u{F01A3}"
            home: Qt.point(root.width / 2 - 160, 90)

            Flow {
                width: parent.width
                spacing: 8

                BarButton {
                    icon: Prefs.crosshair ? "\u{F0521}" : "\u{F0522}"
                    text: Prefs.crosshair ? "On" : "Off"
                    active: Prefs.crosshair
                    onClicked: Prefs.crosshair = !Prefs.crosshair
                }

                BarButton {
                    icon: "\u{F0293}"
                    text: Prefs.crosshairAlways ? "Always" : "Games only"
                    tooltip: "Games only: while game mode is on (Super+G) or a game is fullscreen, not over films"
                    active: Prefs.crosshairAlways
                    onClicked: Prefs.crosshairAlways = !Prefs.crosshairAlways
                }
            }

            Label {
                width: parent.width
                wrapMode: Text.Wrap
                text: !Prefs.crosshair ? "Turn it on: it shows in the middle of the screen, here too while the game bar is open."
                    : Prefs.crosshairAlways ? "In the middle of the screen, always (it never takes a click)."
                    : "In games: while game mode is on (Super+G) or a game is fullscreen (Steam, Proton, Minecraft…), never over a film. Shown here while the game bar is open."
                font.pixelSize: 11
                color: Theme.textMuted
            }

            Row {
                spacing: 6

                Repeater {
                    model: [["cross", "Cross"], ["t", "T"], ["dot", "Dot"], ["circle", "Ring"]]

                    BarButton {
                        required property var modelData
                        text: modelData[1]
                        active: Prefs.crosshairStyle === modelData[0]
                        onClicked: Prefs.crosshairStyle = modelData[0]
                    }
                }
            }

            Row {
                spacing: 8

                Repeater {
                    model: ["#3cff7a", "#ff3b3b", "#2de2ff", "#ffe14a", "#ff4fd8", "#ffffff"]

                    Rectangle {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24
                        radius: 12
                        color: modelData
                        border.width: Prefs.crosshairColor === modelData ? 3 : 1
                        border.color: Prefs.crosshairColor === modelData ? Theme.text : Theme.withAlpha(Theme.text, 0.25)

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Prefs.crosshairColor = parent.modelData
                        }
                    }
                }

                Item {
                    width: 6
                    height: 1
                }

                BarButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F0374}"
                    tooltip: "Smaller"
                    onClicked: Prefs.crosshairSize = Math.max(8, Prefs.crosshairSize - 4)
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Prefs.crosshairSize
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                BarButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F0415}"
                    tooltip: "Bigger"
                    onClicked: Prefs.crosshairSize = Math.min(80, Prefs.crosshairSize + 4)
                }
            }
        }

        // ── Picture (services/PinnedPicture.qml) ──
        Panel {
            key: "picture"
            label: "Picture"
            glyph: "\u{F02E9}"
            home: Qt.point(40, root.height / 2 - 60)

            Flow {
                width: parent.width
                spacing: 8

                BarButton {
                    icon: "\u{F0192}"
                    text: "From clipboard"
                    tooltip: "Pin the picture you copied (a screenshot, a map from the browser)"
                    onClicked: PinnedPicture.fromClipboard()
                }

                BarButton {
                    icon: "\u{F0256}"
                    text: "A file…"
                    onClicked: PinnedPicture.choose()
                }

                BarButton {
                    visible: PinnedPicture.has
                    icon: PinnedPicture.shown ? "\u{F0209}" : "\u{F0208}"
                    text: PinnedPicture.shown ? "Hide" : "Show"
                    onClicked: PinnedPicture.toggle()
                }

                BarButton {
                    visible: PinnedPicture.has
                    icon: "\u{F0CFD}"
                    text: "Clicks through"
                    active: PinnedPicture.through
                    tooltip: "Clicks pass through it to the game (Super+Alt+Shift+I)"
                    onClicked: PinnedPicture.toggleThrough()
                }

                BarButton {
                    visible: PinnedPicture.has
                    icon: "\u{F0374}"
                    tooltip: "More see-through"
                    onClicked: PinnedPicture.setAlpha(PinnedPicture.alpha - 0.15)
                }

                Label {
                    visible: PinnedPicture.has
                    height: 32
                    verticalAlignment: Text.AlignVCenter
                    text: Math.round(PinnedPicture.alpha * 100) + "%"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                BarButton {
                    visible: PinnedPicture.has
                    icon: "\u{F0415}"
                    tooltip: "Less see-through"
                    onClicked: PinnedPicture.setAlpha(PinnedPicture.alpha + 0.15)
                }

                BarButton {
                    visible: PinnedPicture.has
                    icon: "\u{F0156}"
                    text: "Remove"
                    onClicked: PinnedPicture.remove()
                }
            }

            Label {
                width: parent.width
                wrapMode: Text.Wrap
                text: PinnedPicture.has ? "Drag it to move it, scroll on it to resize it. Super+Alt+I shows or hides it."
                    : "Pin a picture over everything, the game too: a map, a build, a recipe. Super+Alt+I pins the one you copied."
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }

        // ── Music ─────────────────────────────────────────────────────────
        Panel {
            key: "music"
            label: "Music"
            glyph: "\u{F075A}"
            visible: Media.present
            home: Qt.point(root.width - 360, root.height - 240)

            Label {
                width: parent.width
                text: (Media.player?.trackTitle || Media.player?.identity || "") + (Media.player?.trackArtist ? "\n" + Media.player.trackArtist : "")
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WordWrap
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Row {
                spacing: 6

                BarButton {
                    icon: "\u{F04AE}"
                    onClicked: Media.player?.previous()
                }

                BarButton {
                    icon: Media.playing ? "\u{F03E4}" : "\u{F040A}"
                    active: true
                    activeFill: Media.artAccent
                    activeContent: Media.artInk
                    onClicked: Media.player?.togglePlaying()
                }

                BarButton {
                    icon: "\u{F04AD}"
                    onClicked: Media.player?.next()
                }
            }
        }
    }
}
