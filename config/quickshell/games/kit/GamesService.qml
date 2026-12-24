pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Games catalogue (after impasto's GamesService, GPL-3.0): tints, the open
// game, and best scores with play counts (games.json).
//   id      lowercase file name, record key
//   icon    tile glyph       tint   a hue from kit/Theme.qml
//   width, height   board size (the window adds strip and padding)
//   unit    points or moves  lower  true where fewer is better
Singleton {
    id: root

    readonly property var catalogue: [
        { id: "whack", name: "Whack-a-Mole", icon: "󰣪", tint: "green",
          width: 520, height: 440, unit: "points", lower: false },
        { id: "snake", name: "Snake Sprint", icon: "󱔎", tint: "green",
          width: 520, height: 520, unit: "points", lower: false },
        { id: "flood", name: "Flood Colors", icon: "󰖌", tint: "blue",
          width: 520, height: 560, unit: "moves", lower: true },
        { id: "mini2048", name: "2048 Mini", icon: "󰎠", tint: "blue",
          width: 480, height: 520, unit: "points", lower: false },
        { id: "lights", name: "Lights Out", icon: "󰛨", tint: "yellow",
          width: 460, height: 500, unit: "moves", lower: true },
        // tint distinct from its slabs' green, yellow and blue
        { id: "hextris", name: "Hextris", icon: "󰋘", tint: "red",
          width: 520, height: 560, unit: "points", lower: false },
        { id: "bots", name: "Bot Bash", icon: "󰚩", tint: "red",
          width: 520, height: 520, unit: "points", lower: false },
        { id: "target", name: "Target Smash", icon: "󰓾", tint: "red",
          width: 560, height: 460, unit: "points", lower: false },
        { id: "space", name: "Space Blaster", icon: "󱓞", tint: "blue",
          width: 520, height: 600, unit: "points", lower: false },
        { id: "tetris", name: "Tetris", icon: "▙", tint: "accent",
          width: 460, height: 600, unit: "points", lower: false },
        { id: "solitaire", name: "Solitaire", icon: "♠", tint: "green",
          width: 760, height: 560, unit: "moves", lower: true }
    ]

    function entry(id: string): var {
        return root.catalogue.find(item => item.id === id) ?? null;
    }

    readonly property var tints: ({
            accent: Theme.accent,
            green: Theme.green,
            yellow: Theme.yellow,
            red: Theme.red,
            blue: Theme.blue
        })
    function tintOf(id: string): color {
        const item = root.entry(id);
        return item ? (root.tints[item.tint] ?? Theme.accent) : Theme.accent;
    }

    readonly property int stripHeight: 28
    readonly property int stripGap: 12

    // open game ("" = shelf), and the last opened
    property string playing: ""
    property string lastOpened: ""
    function open(id: string): void {
        if (!root.entry(id))
            return;
        root.playing = id;
        root.lastOpened = id;
    }
    function leave(): void {
        root.playing = "";
    }

    // id -> { best, plays, playedAt }
    property var bests: ({})
    function recordOf(id: string): var {
        return root.bests[id] ?? null;
    }
    function played(id: string): bool {
        return root.recordOf(id) !== null;
    }
    function bestOf(id: string): int {
        const record = root.recordOf(id);
        return record ? record.best : 0;
    }

    signal newBest(string id, int score)

    // round over: true if it beat the best
    function record(id: string, score: int): bool {
        const item = root.entry(id);
        if (!item)
            return false;
        if (score <= 0 && !item.lower)
            return false;
        const previous = root.recordOf(id);
        const better = previous === null || (item.lower ? score < previous.best : score > previous.best);
        const next = Object.assign({}, root.bests);
        next[id] = {
            best: better ? score : previous.best,
            plays: (previous ? previous.plays : 0) + 1,
            playedAt: Date.now()
        };
        root.bests = next;
        saver.restart();
        if (better)
            root.newBest(id, score);
        return better;
    }

    property bool loaded: false
    Timer {
        id: saver
        interval: 200
        onTriggered: if (root.loaded) file.setText(JSON.stringify({ bests: root.bests }) + "\n")
    }
    FileView {
        id: file
        path: Quickshell.statePath("games.json")
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text());
                // merged: a round may end before the file is read
                root.bests = Object.assign({}, d.bests ?? {}, root.bests);
            } catch (e) {}
            root.loaded = true;
            if (Object.keys(root.bests).length)
                saver.restart();
        }
        onLoadFailed: root.loaded = true
    }
}
