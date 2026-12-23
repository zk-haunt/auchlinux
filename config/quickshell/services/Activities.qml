pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Live activities for the dynamic island (after iNiR's): recording,
// dictation, packages, downloads, builds, a Timeworld call. Checked while
// shown; urgent ones go over the music.
Singleton {
    id: root

    property int users: 0
    property var found: []
    readonly property var list: (Toggles.recording ? [{ kind: "record", icon: "\u{F044A}", text: "Recording", urgent: true }] : [])
        .concat(Bus.dictation === "listening" ? [{ kind: "dictation", icon: "\u{F036C}", text: "Listening… let go to type it", urgent: true }]
            : Bus.dictation === "writing" ? [{ kind: "dictation", icon: "\u{F036C}", text: "Writing…", urgent: true }] : [])
        .concat(Reminders.activities)
        .concat(ScreenTime.eyeActivity)
        .concat(found)
    readonly property var urgent: list.filter(a => a.urgent)
    readonly property var quiet: list.filter(a => !a.urgent)

    Timer {
        interval: root.found.length ? 4000 : 10000
        repeat: true
        triggeredOnStart: true
        running: root.users > 0
        onTriggered: if (!look.running) look.running = true
    }
    onUsersChanged: if (users <= 0) found = []

    Process {
        id: look
        // package managers, recent partial downloads, build tools: one pgrep pass
        command: ["sh", "-c", 'pgrep -l -x "' + root.watched.join("|") + '"; echo --; find "$HOME/Downloads" -maxdepth 1 -mmin -2 \\( -name "*.part" -o -name "*.crdownload" -o -name "*.download" \\) -printf "%T@ %f\\n" 2>/dev/null; true']
        stdout: StdioCollector {
            onStreamFinished: {
                const cut = text.indexOf("--\n");
                const procs = cut < 0 ? text : text.slice(0, cut);
                const files = cut < 0 ? "" : text.slice(cut + 3);
                const names = procs.split("\n").map(l => l.trim().split(" ")[1]).filter(n => n);
                const first = list => names.find(n => list.includes(n));
                const parts = files.split("\n").filter(l => l.includes(" ")).map(l => ({ t: Number(l.slice(0, l.indexOf(" "))), name: l.slice(l.indexOf(" ") + 1) })).sort((a, b) => b.t - a.t);
                const out = [];
                const pkg = first(root.packageTools);
                if (pkg)
                    out.push({ kind: "packages", icon: "\u{F03D7}", text: "Updating packages (" + pkg + ")", urgent: true });
                const getter = first(root.downloaders);
                if (parts.length > 1)
                    out.push({ kind: "download", icon: "\u{F0997}", text: parts.length + " downloads" });
                else if (parts.length === 1)
                    out.push({ kind: "download", icon: "\u{F0997}", text: "Downloading " + parts[0].name.replace(/\.(part|crdownload|download)$/, "") });
                else if (getter)
                    out.push({ kind: "download", icon: "\u{F0997}", text: "Downloading (" + getter + ")" });
                const build = first(root.buildTools);
                if (build)
                    out.push({ kind: "build", icon: "\u{F1323}", text: "Building (" + build + ")" });
                root.found = out;
            }
        }
    }

    readonly property var packageTools: ["pacman", "yay", "paru", "pikaur", "makepkg"]
    readonly property var downloaders: ["aria2c", "yt-dlp", "wget"]
    readonly property var buildTools: ["cargo", "make", "ninja", "meson", "gradle"]
    readonly property var watched: packageTools.concat(downloaders, buildTools)

    function open(a) {
        if (!a)
            return;
        if (a.kind === "record")
            Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]);
        else if (a.kind === "download")
            Quickshell.execDetached(["xdg-open", Paths.home + "/Downloads"]);
        else if (a.kind === "packages")
            Bus.show("updates");
        else if (a.kind === "eyes")
            ScreenTime.eyeUntil = 0;   // a click ends the rest early
        else if (a.kind === "reminder") {
            Bus.cardPage = "timeworld";
            Bus.show("calendar");
        } else if (a.kind === "dictation" && Bus.dictation === "listening")
            Quickshell.execDetached([Paths.script("audio/dictate.sh"), "stop"]);
    }
}
