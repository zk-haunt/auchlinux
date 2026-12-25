pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

// One picture pinned over everything, fullscreen games too (after end-4).
// Place, size and opacity kept (Prefs.pinnedPicture). Super+Alt+I shows/hides
// it or pins the clipboard's; Super+Alt+Shift+I lets clicks through.
Singleton {
    id: root

    readonly property var state: Prefs.pinnedPicture ?? ({})
    readonly property string path: state.path ?? ""
    readonly property bool has: path !== ""
    readonly property bool shown: has && (state.shown ?? true)
    readonly property bool through: state.through ?? false
    readonly property real alpha: Math.max(0.15, Math.min(1, state.alpha ?? 1))
    // its screen: where it was pinned, else the focused one
    readonly property string screen: state.screen && Quickshell.screens.some(s => s.name === state.screen) ? state.screen
        : (Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? "")

    function update(patch) {
        Prefs.pinnedPicture = Object.assign({}, root.state, patch);
    }

    function set(file) {
        if (!file)
            return;
        // a new picture: focused screen, top right, as wide as before
        update({ path: file, screen: Hyprland.focusedMonitor?.name ?? "", shown: true, through: false, x: state.x ?? -1, y: state.y ?? -1, w: state.w ?? 420, alpha: state.alpha ?? 1 });
    }

    function fromClipboard() {
        getter.command = [Paths.script("shell/pin-picture.sh"), "clip"];
        getter.running = true;
    }

    function choose() {
        Bus.card = "";
        getter.command = [Paths.script("shell/pin-picture.sh"), "choose"];
        getter.running = true;
    }

    function toggle() {
        if (!has)
            fromClipboard();
        else
            update({ shown: !shown });
    }

    function toggleThrough() {
        if (has)
            update({ through: !through, shown: true });
    }

    function setAlpha(a) {
        update({ alpha: Math.round(Math.max(0.15, Math.min(1, a)) * 100) / 100 });
    }

    function remove() {
        Prefs.pinnedPicture = {};
    }

    Process {
        id: getter

        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p !== "")
                    root.set(p);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const why = text.trim();
                if (why !== "")
                    Quickshell.execDetached(["notify-send", "-a", "Pinned picture", "-i", "image-x-generic", "Nothing to pin", why]);
            }
        }
    }
}
