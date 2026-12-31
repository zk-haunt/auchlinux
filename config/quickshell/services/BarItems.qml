pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import qs.common

// Your own bar items (Settings → Appearance → Your own items), shown in
// every style's bar. Each item { id, command, every, click, on }:
//   command  run with sh; bare names are looked for in ~/.config/auch/bar,
//            then hypr/scripts/bar-items
//   every    seconds between runs; 0 keeps it running, each line replacing
//            the last
//   click    a command for a left click; a right click re-runs it
// It prints plain text or JSON: { text, icon, colour, tooltip, level (0-100),
// alert, hide }. Each command runs once for all bars.
Singleton {
    id: root

    // tray icons on the bar or in the overflow (every style; Ctrl+click picks):
    // network/Bluetooth applets on the bar by default, the rest per Prefs.trayPinNew
    readonly property int trayHidden: SystemTray.items.values.filter(i => i.status !== Status.Passive && !trayPinned(i.id)).length

    function trayPinned(id) {
        if ((Prefs.trayPinned ?? []).includes(id))
            return true;
        if ((Prefs.trayUnpinned ?? []).includes(id))
            return false;
        return /nm-applet|network|blueman|bluetooth|^auch-readers$/i.test(id) || Prefs.trayPinNew;
    }

    function trayToggle(id) {
        const on = !trayPinned(id);
        const pins = (Prefs.trayPinned ?? []).filter(i => i !== id);
        const unpins = (Prefs.trayUnpinned ?? []).filter(i => i !== id);
        Prefs.trayPinned = on ? pins.concat([id]) : pins;
        Prefs.trayUnpinned = on ? unpins : unpins.concat([id]);
    }

    readonly property var items: (Prefs.barItems ?? []).filter(i => i && i.on !== false && (i.command ?? "").trim() !== "").concat(Plugins.barItems)
    // id → { text, icon, colour, tooltip, level, alert, hide, error }
    property var outputs: ({})

    readonly property string userDir: Paths.home + "/.config/auch/bar"
    readonly property string shipped: Paths.script("bar-items")

    function parse(line) {
        const t = (line ?? "").trim();
        if (t.startsWith("{")) {
            try {
                const o = JSON.parse(t);
                return {
                    text: String(o.text ?? ""),
                    icon: String(o.icon ?? ""),
                    colour: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(o.colour ?? o.color ?? "") ? (o.colour ?? o.color) : "",
                    tooltip: String(o.tooltip ?? ""),
                    level: Number.isFinite(Number(o.level)) && o.level !== null && o.level !== undefined ? Math.max(0, Math.min(100, Number(o.level))) : -1,
                    alert: o.alert === true,
                    hide: o.hide === true
                };
            } catch (e) {}
        }
        return { text: t, icon: "", colour: "", tooltip: "", level: -1, alert: false, hide: t === "" };
    }

    function set(id, out) {
        const o = Object.assign({}, outputs);
        o[id] = out;
        outputs = o;
    }

    function run(id) {
        const runner = runners.objectAt(items.findIndex(i => i.id === id));
        runner?.again();
    }

    function click(id) {
        const item = items.find(i => i.id === id);
        if (item && (item.click ?? "").trim() !== "")
            Quickshell.execDetached(["sh", "-c", item.click]);
    }

    Instantiator {
        id: runners

        model: root.items

        QtObject {
            id: runner

            required property var modelData
            readonly property string itemId: modelData.id
            readonly property bool follower: (Number(modelData.every) || 0) <= 0
            property string last: ""

            function again() {
                if (follower) {
                    proc.running = false;
                    Qt.callLater(() => proc.running = true);
                } else if (!proc.running) {
                    proc.running = true;
                }
            }

            property Process proc: Process {
                command: ["sh", "-c", runner.modelData.command]
                environment: ({ PATH: root.userDir + ":" + root.shipped + ":" + Quickshell.env("PATH") })
                running: true
                stdout: SplitParser {
                    onRead: line => {
                        if (runner.follower)
                            root.set(runner.itemId, root.parse(line));
                        else if (line.trim() !== "")
                            runner.last = line;
                    }
                }
                onExited: code => {
                    if (!runner.follower)
                        root.set(runner.itemId, code === 0 || runner.last !== "" ? root.parse(runner.last) : Object.assign(root.parse("!"), { alert: true, tooltip: "It stopped with " + code + ": " + runner.modelData.command }));
                    else
                        restart.restart();   // a follower that ended: again in 5 s
                    runner.last = "";
                }
            }

            property Timer every: Timer {
                interval: Math.max(2, Number(runner.modelData.every) || 0) * 1000
                running: !runner.follower
                repeat: true
                onTriggered: if (!runner.proc.running) runner.proc.running = true
            }

            property Timer restart: Timer {
                interval: 5000
                onTriggered: runner.proc.running = true
            }
        }
    }
}
