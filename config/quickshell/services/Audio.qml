pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.common

// Default output and mic volume/mute (PipeWire)
Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    readonly property bool hasOutput: sink?.audio ? true : false
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property string output: sink?.description ?? ""

    readonly property bool hasMic: source?.audio ? true : false
    readonly property real micVolume: source?.audio?.volume ?? 0
    readonly property bool micMuted: source?.audio?.muted ?? false

    // max volume: 150 % or the earbang limit; `span`: slider reach.
    // Setting a volume unmutes.
    readonly property real limit: (Prefs.earbang ? Math.min(150, Prefs.volumeLimit) : 150) / 100
    readonly property real span: Math.max(1, limit)

    function setVolume(v) {
        if (!sink?.audio)
            return;
        sink.audio.muted = false;
        sink.audio.volume = Math.max(0, Math.min(limit, v));
    }

    function toggleMute() {
        if (sink?.audio)
            sink.audio.muted = !sink.audio.muted;
    }

    function toggleMic() {
        if (source?.audio)
            source.audio.muted = !source.audio.muted;
    }

    // node audio only fills while tracked
    PwObjectTracker {
        objects: [root.sink, root.source]
    }
}
