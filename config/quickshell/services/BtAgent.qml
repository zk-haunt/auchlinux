pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Bluetooth pairing in the shell: network/bt-agent.py is BlueZ's agent and
// its questions show in the pairing card (codes, PINs, service requests).
// Settings → Services → Bluetooth turns it off.
Singleton {
    id: root

    readonly property bool wanted: Prefs.btPairInShell ?? true
    property bool ready: false
    property string error: ""
    // the question showing: { id, kind, device, code, entered, service }
    property var request: null

    // the answer to what's showing (a "show" one is only closed)
    function answer(ok, secret) {
        const r = request;
        request = null;
        if (r && r.id > 0 && agent.running)
            agent.write(JSON.stringify({ id: r.id, ok: ok, secret: secret ?? "" }) + "\n");
    }

    Process {
        id: agent
        command: ["python3", Paths.script("network/bt-agent.py")]
        running: root.wanted
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.ready !== undefined) {
                    root.ready = m.ready;
                    root.error = m.error ?? "";
                } else if (m.cancel) {
                    root.request = null;
                } else if (m.done !== undefined) {
                    if (root.request?.id === m.done)
                        root.request = null;
                } else if (m.kind) {
                    root.request = m;
                    if (m.kind === "show")
                        showFor.restart();
                }
            }
        }
        onExited: {
            root.ready = false;
            root.request = null;
            if (root.wanted)
                again.restart();
        }
    }

    // bluetoothd restarted or the agent died: retry in 10 s
    Timer {
        id: again
        interval: 10000
        onTriggered: if (root.wanted && !agent.running) agent.running = true
    }

    // a code to type on the device has no answer: it goes after a minute
    Timer {
        id: showFor
        interval: 60000
        onTriggered: if (root.request?.kind === "show") root.request = null
    }
}
