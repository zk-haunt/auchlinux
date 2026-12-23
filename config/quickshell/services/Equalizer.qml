pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The equalizer (audio/eq.sh) and Auto: a preset per song by genre or title
Singleton {
    id: root

    // eq.sh --status
    property var state: ({ on: false, gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], preset: "flat", auto: false, presets: [] })
    readonly property var freqs: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]

    function run(args) {
        const p = runner.createObject(root, { command: [Paths.script("audio/eq.sh")].concat(args) });
        p.running = true;
    }

    function refresh() {
        run(["--status"]);
    }

    function presetFor(player) {
        const genre = String(player?.metadata?.["xesam:genre"] ?? "").toLowerCase();
        const words = [player?.trackTitle, player?.trackAlbum, player?.trackArtist, player?.identity].join(" ").toLowerCase();
        const rules = [
            [/podcast|talk|speech|audiobook|spoken|news|interview|episode|lecture/, "voice"],
            [/classical|orchestra|opera|baroque|symphon|piano sonata/, "classical"],
            [/metal|rock|punk|grunge|alternative/, "rock"],
            [/electronic|edm|house|techno|dubstep|trance|drum|dance|synthwave/, "electronic"],
            [/hip.?hop|rap|trap|r&b|rnb|reggaeton|phonk/, "bass"],
            [/jazz|blues|folk|acoustic|country|singer/, "acoustic"],
            [/lo.?fi|chill|ambient|sleep/, "loudness"],
            [/pop|k-pop|j-pop|indie/, "vocal"]
        ];
        for (const [re, preset] of rules)
            if (genre && re.test(genre))
                return preset;
        // no genre: only the reliable words (voice, lo-fi)
        for (const [re, preset] of rules.slice(0, 1).concat(rules.slice(6, 7)))
            if (re.test(words))
                return preset;
        return "";
    }

    Connections {
        target: Media.player
        enabled: root.state.on && root.state.auto
        function onTrackTitleChanged() {
            follow.restart();
        }
    }

    Timer {
        id: follow
        interval: 1200
        onTriggered: {
            const p = root.presetFor(Media.player);
            if (p && p !== root.state.preset)
                root.run(["preset", p]);
        }
    }

    Component {
        id: runner
        Process {
            id: proc
            stdout: StdioCollector {
                onStreamFinished: {
                    const line = text.trim().split("\n").pop();
                    try {
                        root.state = JSON.parse(line);
                    } catch (e) {}
                    proc.destroy();
                }
            }
        }
    }

    Component.onCompleted: refresh()
}
