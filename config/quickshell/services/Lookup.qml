pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "../magicpen/targets.js" as T

// The launcher's lookups, asked a moment after the last key:
//   jdict      `j `: apps/jdict.py, JMdict (EDRDG, CC BY-SA 4.0), offline
//   translate  `tr `: apps/translate.sh, Ollama else translate-shell
Singleton {
    readonly property alias jdict: jdict
    readonly property alias translate: translate

    Scope {
        id: jdict

        property string wanted: ""
        property string answered: ""
        property var results: []
        // not built yet (jdict.py setup)
        property bool missing: false
        signal arrived

        function look(q) {
            q = String(q ?? "").trim();
            if (q === wanted)
                return;
            wanted = q;
            if (q !== "")
                jdictWait.restart();
        }

        function setup() {
            Quickshell.execDetached(["kitty", "--hold", "--title", "Japanese dictionary", Paths.script("apps/jdict.py"), "setup"]);
            missing = false;
            answered = "";
        }

        Timer {
            id: jdictWait
            interval: 120
            onTriggered: {
                if (jdictProc.running) {
                    restart();   // the one running finishes first
                    return;
                }
                jdictProc.asked = jdict.wanted;
                jdictProc.running = true;
            }
        }

        Process {
            id: jdictProc

            property string asked: ""

            command: [Paths.script("apps/jdict.py"), "lookup", asked]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const d = JSON.parse(text);
                        jdict.missing = !Array.isArray(d) && d?.error === "nodb";
                        jdict.results = Array.isArray(d) ? d : [];
                    } catch (e) {
                        jdict.results = [];
                    }
                    jdict.answered = jdictProc.asked;
                    jdict.arrived();
                }
            }
        }
    }

    Scope {
        id: translate

        property string wanted: ""
        property string answered: ""
        property string answer: ""
        property string error: ""
        signal arrived

        function look(q) {
            q = String(q ?? "").trim();
            if (q === wanted)
                return;
            wanted = q;
            if (q !== "")
                translateWait.restart();
        }

        function copy() {
            if (answer !== "" && answered === wanted)
                Quickshell.execDetached(["wl-copy", "--", answer]);
        }

        Timer {
            id: translateWait
            interval: 600
            onTriggered: {
                if (translateProc.running) {
                    restart();
                    return;
                }
                translateProc.asked = translate.wanted;
                translateProc.code = /^[a-z]{2,3}(-[A-Za-z]{2,4})?$/.test(Prefs.magicTranslateTo ?? "") ? Prefs.magicTranslateTo : "en";
                translateProc.running = true;
            }
        }

        Process {
            id: translateProc
            property string asked: ""
            property string code: "en"
            command: [Paths.script("apps/translate.sh"), code, T.languageName(code), asked]
            stdout: StdioCollector {
                id: out
            }
            stderr: StdioCollector {
                id: err
            }
            onExited: code => {
                translate.answer = code === 0 ? out.text.trim() : "";
                translate.error = code === 0 ? "" : (err.text.trim().split("\n").pop() || "It didn't translate");
                translate.answered = translateProc.asked;
                translate.arrived();
            }
        }
    }
}
