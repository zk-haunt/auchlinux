pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Lyrics of what plays (music-menu.sh lyrics), with the line and word being
// sung. Asked only while shown, once a song.
Singleton {
    id: root

    // views showing lyrics; 0 asks nothing
    property int users: 0
    readonly property var player: Media.player
    readonly property bool playing: player?.isPlaying ?? false

    property string phase: "idle"
    property string name: ""
    property bool synced: false
    property var lines: []
    property real pos: 0

    readonly property string key: player ? (player.trackArtist || "") + "|" + (player.trackTitle || "") : ""

    // the line begun (a touch early)
    readonly property int cur: lineAt(lines, synced, pos + 0.2)

    function lineAt(list, isSynced, at) {
        if (!isSynced)
            return -1;
        let lo = 0, hi = list.length - 1, found = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (list[mid].t <= at) {
                found = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
        return found;
    }

    // line i's words: [{ text, t0, t1 }]
    function wordsOf(list, i) {
        const ln = list[i];
        if (!ln)
            return [];
        const next = list[i + 1]?.t ?? (ln.t + 5);
        if (ln.words && ln.words.length) {
            return ln.words.map((w, j) => ({ text: w.text, t0: w.t, t1: ln.words[j + 1]?.t ?? Math.min(next, w.t + 1.2) }));
        }
        const parts = String(ln.text || "").split(/\s+/).filter(x => x);
        if (!parts.length)
            return [];
        // spread over the gap, at most ~0.45 s a letter
        const total = parts.reduce((s, w) => s + w.length + 1, 0);
        const span = Math.max(0.6, Math.min((next - ln.t) * 0.9, total * 0.45));
        let t = ln.t;
        return parts.map(w => {
            const d = span * (w.length + 1) / total;
            const o = { text: w, t0: t, t1: t + d };
            t += d;
            return o;
        });
    }

    function karaoke(list, i, at, on, off) {
        const esc = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        return wordsOf(list, i).map(w => '<font color="' + (at >= w.t0 ? on : off) + '">' + esc(w.text) + "</font>").join(" ");
    }

    function title() {
        const a = player?.trackArtist || "", t = player?.trackTitle || "";
        // a video title often holds the artist
        return a && !/\s[-\u2013~]\s/.test(t) ? a + " - " + t : t;
    }

    function fetch() {
        if (users <= 0 || !player || !(player.trackTitle)) {
            phase = "idle";
            return;
        }
        if (job.running) {
            again = true;
            return;
        }
        phase = "loading";
        lines = [];
        synced = false;
        asked = key;
        job.command = [Paths.script("audio/music-menu.sh"), "lyrics", title(), String(Math.round(player.length || 0)), ""];
        job.running = true;
    }

    property string asked: ""
    property bool again: false

    onKeyChanged: if (users > 0) fetch()
    onUsersChanged: if (users > 0 && asked !== key) fetch()

    Process {
        id: job

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    root.name = r.name || "";
                    if (!r.ok) {
                        root.phase = "offline";
                    } else if (!r.found) {
                        root.phase = "none";
                    } else {
                        root.lines = r.lines || [];
                        root.synced = r.synced === true;
                        root.phase = "ok";
                    }
                } catch (e) {
                    root.phase = "offline";
                }
            }
        }
        onRunningChanged: if (!running && (root.again || root.asked !== root.key)) {
            root.again = false;
            root.fetch();
        }
    }

    // MPRIS doesn't push the position: poll it every 150 ms
    Timer {
        interval: 150
        repeat: true
        running: root.users > 0 && root.playing && root.synced
        onTriggered: {
            root.player.positionChanged();
            root.pos = root.player.position;
        }
    }
    Connections {
        target: root.player
        function onPositionChanged() {
            root.pos = root.player.position;
        }
    }
}
