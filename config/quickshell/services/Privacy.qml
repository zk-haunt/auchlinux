pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.common

// Who uses the microphone, camera or screen now, for the privacy dots:
//   microphone  a recording stream linked to a real input
//   camera      a PipeWire video stream from a camera, or an app holding
//               /dev/video* (looked for only while the camera is powered)
//   screen      a stream from the screen-share portal
// Not seen: direct wlr-screencopy (grim, wf-recorder) and other users'
// processes.
Singleton {
    id: root

    // the apps on each, by name, once each (guarded for reloads)
    readonly property var mic: uniq((captures ?? []).filter(n => kindOf(n) === "mic").map(appName))
    readonly property var screen: uniq((captures ?? []).filter(n => kindOf(n) === "screen").map(appName))
    readonly property var camera: uniq((captures ?? []).filter(n => kindOf(n) === "camera").map(appName).concat(directCamera ?? []))
    readonly property bool active: (mic?.length ?? 0) > 0 || (camera?.length ?? 0) > 0 || (screen?.length ?? 0) > 0

    // one tooltip line: "Microphone: Discord · Camera: Zen"
    readonly property string summary: [["Microphone", mic ?? []], ["Camera", camera ?? []], ["Screen", screen ?? []]]
        .filter(k => k[1].length > 0).map(k => k[0] + ": " + k[1].join(", ")).join("  ·  ")

    // Capture streams, from what PipeWire announces about each node (binding
    // them with a PwObjectTracker crashed Quickshell). The visualiser listens to
    // the speakers, so it never counts.
    readonly property var captures: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink)

    // apps holding the camera device directly
    property var directCamera: []

    function uniq(list) {
        return list.filter((v, i) => v && list.indexOf(v) === i);
    }

    function appName(n) {
        return n?.description || n?.name || "An app";
    }

    // "mic", "camera", "screen" or "" for a capturing stream
    function kindOf(n) {
        const sources = Pipewire.linkGroups.values.filter(g => g.target === n).map(g => g.source).filter(s => s);
        if (n.type & PwNodeType.Audio)
            return sources.some(s => !s.isStream && !s.isSink) ? "mic" : "";
        if (n.type & PwNodeType.Video) {
            if (sources.some(s => (s.name ?? "").startsWith("xdph")))
                return "screen";
            return sources.length > 0 ? "camera" : "";
        }
        return "";
    }

    // ── The camera held directly ─────────────────────────────────────────
    // the cameras' USB power states ("active" while one is open)
    property var powerFiles: []
    property bool awake: false

    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/video4linux/video*; do p=$(readlink -f \"$d/device/..\" 2>/dev/null)/power/runtime_status; [ -r \"$p\" ] && echo \"$p\"; done | sort -u"]
        stdout: StdioCollector {
            onStreamFinished: root.powerFiles = text.split("\n").filter(l => l !== "")
        }
    }

    Instantiator {
        id: powerWatch

        model: root.powerFiles

        FileView {
            required property string modelData
            path: modelData
            printErrors: false
            onLoaded: root.checkAwake()
        }

        onObjectAdded: root.checkAwake()
    }

    function checkAwake() {
        let on = false;
        for (let i = 0; i < powerWatch.count; i++)
            if ((powerWatch.objectAt(i)?.text() ?? "").trim() === "active")
                on = true;
        awake = on;
        if (!on)
            directCamera = [];
        else if (!scan.running)
            scan.running = true;
    }

    // every 3 s: power state, and who has it while awake
    Timer {
        interval: 3000
        repeat: true
        running: root.powerFiles.length > 0
        onTriggered: {
            for (let i = 0; i < powerWatch.count; i++)
                powerWatch.objectAt(i)?.reload();
            root.checkAwake();
        }
    }

    // processes with /dev/video* open (incl. v4l2loopback), by command name
    Process {
        id: scan
        command: ["sh", "-c", "find /proc/[0-9]*/fd -lname '/dev/video*' 2>/dev/null | cut -d/ -f3 | sort -u | while read -r p; do cat \"/proc/$p/comm\" 2>/dev/null; done | sort -u"]
        stdout: StdioCollector {
            onStreamFinished: root.directCamera = text.split("\n").map(l => l.trim()).filter(l => l !== "")
        }
    }
}
