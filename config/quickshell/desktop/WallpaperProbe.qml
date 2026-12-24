import QtQuick
import Quickshell.Io
import qs.common

// Wallpaper lightness behind a patch, to pick text ink (after end-4's
// AbstractBackgroundWidget.qml, GPL-3.0). ImageMagick's mean of a small copy;
// runs on picture, monitor or patch change, never on a timer.
Item {
    id: root

    // the wallpaper's file; "" for none
    property string path
    // the monitor's size and the patch, in the monitor's pixels
    property size screen: Qt.size(1920, 1080)
    property rect patch: Qt.rect(0, 0, 100, 100)

    // the patch's mean lightness, 0 to 1, once it has been measured
    property real lightness: 0.5
    property bool known: false
    readonly property bool dark: lightness < 0.5

    // the picture is looked at 192 px wide, whatever the monitor
    readonly property int base: 192
    readonly property var looks: [path, screen, patch]

    visible: false
    onLooksChanged: settle.restart()
    onPathChanged: if (path === "") known = false
    Component.onCompleted: settle.restart()

    // a widget that is being moved settles before it is measured
    Timer {
        id: settle

        interval: 400
        onTriggered: {
            if (root.path === "" || root.screen.width < 1)
                return;
            const w = root.base, h = Math.max(1, Math.round(w * root.screen.height / root.screen.width)), k = w / root.screen.width;
            const x = Math.max(0, Math.min(w - 1, Math.round(root.patch.x * k)));
            const y = Math.max(0, Math.min(h - 1, Math.round(root.patch.y * k)));
            const pw = Math.max(1, Math.min(w - x, Math.round(root.patch.width * k)));
            const ph = Math.max(1, Math.min(h - y, Math.round(root.patch.height * k)));
            probe.running = false;
            probe.command = ["magick", "-define", "jpeg:size=" + 2 * w + "x" + 2 * h, root.path + "[0]",
                "-resize", w + "x" + h + "^", "-gravity", "center", "-extent", w + "x" + h, "+gravity",
                "-crop", pw + "x" + ph + "+" + x + "+" + y, "+repage",
                "-colorspace", "HSL", "-format", "%[fx:mean.b]", "info:"];
            probe.running = true;
        }
    }

    Process {
        id: probe

        stdout: StdioCollector {
            onStreamFinished: {
                const v = parseFloat(text);
                if (!isNaN(v)) {
                    root.lightness = v;
                    root.known = true;
                }
            }
        }
    }
}

