import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common

// Wallpaper transitions (Settings > Display > Transition): wall-menu.sh sends
// old, new and mode (`wallfx play`); this draws wallfx.frag over awww on each
// monitor. Once the cover shows, awww switches underneath; when done this goes.
// trace needs wall-fx.py's subject map (~/.cache/auch/wallfx), else colonies.
// Layer "wallpaper-fx" (background, above awww, under widgets; no animation).
Scope {
    id: root

    property bool running: false
    // all three loaded on every screen, the old one showing
    property int readyScreens: 0
    property bool swapped: false
    property string oldPic: ""
    property string newPic: ""
    property string mapPic: ""
    property string kind: "colonies"
    property real maxIn: 0.1
    property real maxOut: 0.8
    property real progress: 0
    property var seeds: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5]
    property real spin: 0
    // the shader's modes, in its order, and how long each runs (ms)
    readonly property var kinds: ["colonies", "trace", "melt", "peel", "ripple", "glitch", "crt", "pixelate", "dissolve", "shatter", "stripes", "iris", "blinds", "circle", "magic", "duotone"]
    readonly property var durations: ({ colonies: 1300, trace: 2100, melt: 1800, peel: 1700, ripple: 1600, glitch: 1100, crt: 1300, pixelate: 1100, dissolve: 1500, shatter: 1900, stripes: 1500, iris: 1500, blinds: 1600, circle: 1300, magic: 1900, duotone: 2200 })

    function play(old, next, info) {
        if (running)
            finish();
        let how = {};
        try {
            how = JSON.parse(info || "{}");
        } catch (e) {}
        kind = how.kind === "trace" ? (how.map ? "trace" : "colonies") : root.kinds.includes(how.kind) ? how.kind : "colonies";
        mapPic = kind === "trace" ? how.map : "";
        maxIn = Math.max(0.005, how.maxIn ?? 0.1);
        maxOut = Math.max(0.02, how.maxOut ?? 0.8);
        oldPic = old;
        newPic = next;
        // six seeds kept off the very edges; the line starts somewhere new
        seeds = Array.from({ length: 12 }, () => 0.06 + Math.random() * 0.88);
        spin = Math.random();
        progress = 0;
        readyScreens = 0;
        swapped = false;
        running = true;
        Bus.wallFxRunning = true;
        giveUp.restart();
    }

    // awww takes the new picture, under the cover
    function swap() {
        if (swapped)
            return;
        swapped = true;
        Quickshell.execDetached(["awww", "img", newPic, "--resize", "crop", "--transition-type", "none"]);
    }

    function finish() {
        anim.stop();
        giveUp.stop();
        swap();
        running = false;
        Bus.wallFxRunning = false;
        progress = 0;
    }

    // every screen showing the old picture: swap, then go
    onReadyScreensChanged: if (running && readyScreens >= Quickshell.screens.length) startSoon.restart()

    Timer {
        id: startSoon
        // a frame or two for the cover to be on screen before awww changes under it
        interval: 60
        onTriggered: {
            root.swap();
            anim.duration = root.durations[root.kind] ?? 1300;
            anim.restart();
        }
    }

    NumberAnimation {
        id: anim
        target: root
        property: "progress"
        from: 0
        to: 1
        easing.type: Easing.InOutSine
        onFinished: root.finish()
    }

    // an unloadable picture or unseen screen mustn't block the change
    Timer {
        id: giveUp
        interval: 4000
        onTriggered: if (root.running && !anim.running) root.finish()
    }

    IpcHandler {
        target: "wallfx"

        // OLD/NEXT: pictures (video stills); INFO: wall-fx.py JSON or ""; "ok" once begun
        function play(old: string, next: string, info: string): string {
            root.play(old, next, info);
            return "ok";
        }
    }

    Variants {
        model: root.running ? Quickshell.screens : []

        PanelWindow {
            id: win

            required property ShellScreen modelData
            readonly property bool loaded: oldImage.status === Image.Ready && newImage.status === Image.Ready
                && (root.kind !== "trace" || mapImage.status === Image.Ready)
            property bool counted: false

            // uv offset/scale for a centre-cropped fill (awww --resize crop)
            function crop(img) {
                const iw = Math.max(1, img.implicitWidth), ih = Math.max(1, img.implicitHeight);
                const s = Math.max(width / iw, height / ih);
                const sx = width / (iw * s), sy = height / (ih * s);
                return Qt.vector4d((1 - sx) / 2, (1 - sy) / 2, sx, sy);
            }

            function report() {
                if (loaded && !counted && width > 0) {
                    counted = true;
                    root.readyScreens++;
                }
            }

            // counted after a few drawn frames, not on load: under a busy render the
            // new wallpaper flashed before the transition
            FrameAnimation {
                running: win.loaded && !win.counted && win.width > 0
                onTriggered: if (currentFrame >= 3) win.report()
            }

            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "wallpaper-fx"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Image {
                id: oldImage
                visible: false
                source: root.oldPic ? "file://" + root.oldPic : ""
                asynchronous: true
                sourceSize.width: win.width
                sourceSize.height: win.height
                fillMode: Image.PreserveAspectCrop
            }

            Image {
                id: newImage
                visible: false
                source: root.newPic ? "file://" + root.newPic : ""
                asynchronous: true
                sourceSize.width: win.width
                sourceSize.height: win.height
                fillMode: Image.PreserveAspectCrop
            }

            Image {
                id: mapImage
                visible: false
                source: root.mapPic ? "file://" + root.mapPic : ""
                asynchronous: true
                cache: false
                smooth: true
            }

            ShaderEffect {
                anchors.fill: parent
                visible: win.loaded

                readonly property size size: Qt.size(width, height)
                readonly property vector4d oldCrop: win.crop(oldImage)
                readonly property vector4d newCrop: win.crop(newImage)
                readonly property real progress: root.progress
                readonly property real mode: Math.max(0, root.kinds.indexOf(root.kind))
                readonly property vector4d seedsA: Qt.vector4d(root.seeds[0], root.seeds[1], root.seeds[2], root.seeds[3])
                readonly property vector4d seedsB: Qt.vector4d(root.seeds[4], root.seeds[5], root.seeds[6], root.seeds[7])
                readonly property vector4d seedsC: Qt.vector4d(root.seeds[8], root.seeds[9], root.seeds[10], root.seeds[11])
                readonly property real cell: 7
                readonly property real maxIn: root.maxIn
                readonly property real maxOut: root.maxOut
                readonly property real spin: root.spin
                readonly property real lineWidth: 1.8
                readonly property color tint: Theme.primary
                readonly property var oldPic: oldImage
                readonly property var newPic: newImage
                // colonies never read it; any loaded picture will do
                readonly property var map: root.kind === "trace" ? mapImage : newImage

                fragmentShader: Qt.resolvedUrl("wallfx.frag.qsb")
            }
        }
    }
}
