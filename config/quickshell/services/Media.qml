pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.common

// What is playing (any MPRIS player) and how loud the output is, for the
// visualisers: PipeWire meters every node, PwNodePeakMonitor reads the
// default output, and `levels` keeps the latest readings.
Singleton {
    id: root

    readonly property var players: Mpris.players.values
    readonly property MprisPlayer playingPlayer: players.find(p => p.isPlaying) ?? null
    property MprisPlayer lastPlayer: null
    // the one to show: playing, else last played, else any paused one
    readonly property MprisPlayer player: playingPlayer ?? (players.includes(lastPlayer) ? lastPlayer : players.find(p => p.playbackState === MprisPlaybackState.Paused) ?? null)
    readonly property bool playing: player?.isPlaying ?? false
    // paused counts too, so the lock keeps its play button
    readonly property bool present: player !== null && player.playbackState !== MprisPlaybackState.Stopped
    // playing, or paused a moment ago (so track gaps don't blink the
    // visualisers away)
    readonly property bool lately: playing || pauseGrace.running

    // the cover from a local file only ("" for a web address)
    readonly property string art: {
        const u = String(player?.trackArtUrl ?? "");
        return /^(file|image):/.test(u) ? u : "";
    }

    // the cover's liveliest colour, adjusted to read on the theme, and a text
    // colour for it; the theme accent while there's no cover
    ColorQuantizer {
        id: quant
        source: Prefs.musicArtColours ? (root.player?.trackArtUrl ?? "") : ""
        depth: 3
        rescaleSize: 48
    }
    readonly property color artAccent: {
        const cs = Prefs.musicArtColours ? (quant.colors ?? []) : [];
        let best = null, score = -1;
        for (const c of cs) {
            const s = c.hslSaturation * (1 - Math.abs(c.hslLightness - 0.5) * 1.4);
            if (s > score) {
                score = s;
                best = c;
            }
        }
        if (!best || best.hslSaturation < 0.12)
            return Theme.primary;
        return Qt.hsla(best.hslHue, Math.min(0.85, Math.max(0.35, best.hslSaturation)), Theme.dark ? 0.72 : 0.38, 1);
    }
    readonly property color artInk: Theme.dark ? Qt.hsla(artAccent.hslHue, 0.5, 0.14, 1) : "white"

    // 16 kept: the bar shows the newest 4, the desktop widget all
    property var levels: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

    onPlayingPlayerChanged: if (playingPlayer) lastPlayer = playingPlayer
    onPlayingChanged: if (!playing) pauseGrace.restart()

    Timer {
        id: pauseGrace
        interval: 4000
    }

    PwNodePeakMonitor {
        id: meter
        node: Pipewire.defaultAudioSink
        // paused while memory is short
        enabled: root.playing && !Bus.memoryTight
    }

    // 20 readings a second while playing; then the bars sink to rest
    Timer {
        interval: 50
        repeat: true
        running: root.playing || root.levels.some(l => l > 0.01)
        onTriggered: {
            const next = root.playing ? Math.sqrt(Math.max(0, Math.min(1, meter.peak))) : 0;
            root.levels = [next].concat(root.levels.slice(0, root.levels.length - 1));
        }
    }
}
