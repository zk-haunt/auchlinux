pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The switches' state, as shell/quick-toggles.sh reports it. Read every
// minute, after a change, and on `auch-shell.sh refresh caffeine`.
Singleton {
    id: root

    property var state: ({})

    readonly property bool wifi: state.wifi ?? false
    readonly property bool bluetooth: state.bluetooth ?? false
    readonly property bool airplane: state.airplane ?? false
    readonly property bool nightlight: state.nightlight ?? false
    readonly property bool caffeine: state.caffeine ?? false
    readonly property bool recording: state.record ?? false
    // anti-flashbang shader
    readonly property bool flashbang: state.flashbang ?? false
    // colour shaders, one at a time
    readonly property bool greyscale: state.greyscale ?? false
    readonly property bool invert: state.invert ?? false
    readonly property bool paper: state.paper ?? false
    // nothing goes out
    readonly property bool offline: state.offline ?? false
    // until the first read: what's on screen
    readonly property bool dark: state.dark ?? Theme.dark
    // timed caffeine end (epoch s); 0 = until off
    readonly property real caffeineUntil: state.caffeineUntil ?? 0
    readonly property int nightTemp: state.nightTemp ?? 4000
    readonly property int nightGamma: state.nightGamma ?? 80

    // ticks every 30 s for "48 min left"
    property real now: Date.now() / 1000

    function left() {
        const s = Math.max(0, caffeineUntil - now);
        if (s >= 3600)
            return `${Math.floor(s / 3600)} h ${String(Math.floor(s % 3600 / 60)).padStart(2, "0")} min left`;
        return `${Math.max(1, Math.round(s / 60))} min left`;
    }

    function refresh() {
        read.running = true;
    }

    function refreshSoon() {
        soon.restart();
    }

    function run(args, quiet) {
        Quickshell.execDetached(quiet ? { command: [Paths.script("shell/quick-toggles.sh")].concat(args), environment: { NIGHTLIGHT_QUIET: "1" } }
            : [Paths.script("shell/quick-toggles.sh")].concat(args));
        soon.restart();
    }

    // flip one, shown at once
    function flip(name) {
        const next = Object.assign({}, state);
        next[name] = !state[name];
        state = next;
        run([name]);
    }

    Process {
        id: read
        command: [Paths.script("shell/quick-toggles.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.state = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer {
        id: soon
        interval: 800
        onTriggered: root.refresh()
    }

    Timer {
        interval: 30000
        running: root.caffeine && root.caffeineUntil > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now() / 1000
    }

    Connections {
        target: Bus
        function onRefresh(name) {
            if (["caffeine", "nightlight", "toggles"].includes(name))
                root.refresh();
            // recording started or stopped
            else if (name === "screenrecord")
                soon.restart();
        }
    }
}
