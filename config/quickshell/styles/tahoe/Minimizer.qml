import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common

// Minimising as macOS (tahoe): Super+M or the title bar's yellow button
// (hyprbars, Bus.macMinimize) pours the front window into the dock with the
// genie (genie.vert) while Hyprland moves it to "special:minimized"; the dock
// shows it by the Trash, and a click plays it backwards and brings it back.
// One per screen; the window is captured once (ScreencopyView) and the picture
// is what moves.
PanelWindow {
    id: root

    required property ShellScreen modelData
    property var dock: null

    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name

    // where each minimised window was, by address: { x, y, w, h } on screen
    property var places: ({})
    // the window being poured, and which way
    property var target: null
    property string address: ""
    property bool restoring: false
    property rect from: Qt.rect(0, 0, 1, 1)
    property var to: ({ x: 0, y: 0, w: 1, h: 1 })
    property real progress: 0
    property bool running: false

    function addr(t) {
        return t.address.startsWith("0x") ? t.address : "0x" + t.address;
    }

    function minimize() {
        const t = Hyprland.activeToplevel;
        if (!t || running)
            return;
        const o = t.lastIpcObject ?? {};
        if ((o.workspace?.name ?? "").startsWith("special:") || !o.at || !o.size)
            return;
        const mon = Hyprland.focusedMonitor?.lastIpcObject ?? { x: 0, y: 0 };
        const r = { x: o.at[0] - (mon.x ?? 0), y: o.at[1] - (mon.y ?? 0), w: o.size[0], h: o.size[1] };
        const p = Object.assign({}, places);
        p[addr(t)] = r;
        places = p;
        start(t, r, false);
    }

    function restore(entry) {
        const t = entry?.toplevel;
        if (!t || running)
            return;
        const r = places[entry.address] ?? { x: modelData.width * 0.2, y: modelData.height * 0.15, w: modelData.width * 0.6, h: modelData.height * 0.6 };
        start(t, r, true);
    }

    function start(t, r, back) {
        target = t;
        address = addr(t);
        restoring = back;
        from = Qt.rect(r.x, r.y, r.w, r.h);
        to = dock ? dock.minimizeTarget() : { x: modelData.width / 2, y: modelData.height - 60, w: 40, h: 40 };
        progress = back ? 1 : 0;
        running = true;
        shot.captureSource = t.wayland ?? t;
        shot.captureFrame();
        waitShot.restart();
    }

    // the picture is there (or isn't coming): move the window and play
    function go() {
        waitShot.stop();
        if (!restoring)
            Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${address}", workspace = "special:minimized", follow = false })`);
        anim.from = restoring ? 1 : 0;
        anim.to = restoring ? 0 : 1;
        anim.restart();
    }

    function done() {
        if (restoring) {
            const ws = Hyprland.focusedWorkspace?.id ?? 1;
            Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${address}", workspace = ${ws}, follow = false })`);
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${address}" })`);
            const p = Object.assign({}, places);
            delete p[address];
            places = p;
        }
        running = false;
        target = null;
        shot.captureSource = null;
    }

    Connections {
        target: Bus
        function onMacMinimize() {
            if (root.here)
                root.minimize();
        }
    }

    Timer {
        id: waitShot
        interval: 350
        onTriggered: root.go()
    }

    NumberAnimation {
        id: anim
        target: root
        property: "progress"
        duration: 560
        easing.type: Easing.InOutCubic
        onFinished: root.done()
    }

    screen: modelData
    visible: running
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "mac-genie"
    WlrLayershell.layer: WlrLayer.Top

    // captured once; drawn only through the genie (hideSource below)
    ScreencopyView {
        id: shot

        width: root.from.width
        height: root.from.height
        live: false
        onHasContentChanged: if (hasContent && root.running && waitShot.running) root.go()
    }

    ShaderEffectSource {
        id: picture

        sourceItem: shot
        hideSource: true
        live: true
        visible: false
    }

    // Settings → Desktop & Dock → Minimize windows using: Genie (the funnel
    // below) or Scale, the picture shrinking straight into its place in the
    // dock as it fades a little
    readonly property bool scaleEffect: (Prefs.dockMinimize ?? "genie") === "scale"

    ShaderEffect {
        readonly property real p: root.progress
        readonly property real k: p * p * (3 - 2 * p)
        readonly property var source: picture

        visible: root.scaleEffect && root.running && shot.hasContent
        x: root.from.x + (root.to.x - root.to.w / 2 - root.from.x) * k
        y: root.from.y + (root.to.y - root.from.y) * k
        width: root.from.width + (root.to.w - root.from.width) * k
        height: root.from.height + (root.to.h - root.from.height) * k
        opacity: 1 - 0.35 * k
    }

    ShaderEffect {
        anchors.fill: parent
        visible: !root.scaleEffect && root.running && shot.hasContent
        mesh: GridMesh {
            resolution: Qt.size(16, 32)
        }
        readonly property var source: picture
        readonly property vector4d src: Qt.vector4d(root.from.x, root.from.y, root.from.width, root.from.height)
        readonly property vector4d dst: Qt.vector4d(root.to.x, root.to.y, root.to.w, root.to.h)
        readonly property real progress: root.progress
        vertexShader: Qt.resolvedUrl("genie.vert.qsb")
        fragmentShader: Qt.resolvedUrl("genie.frag.qsb")
    }
}
