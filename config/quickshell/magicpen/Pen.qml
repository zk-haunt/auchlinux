import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import "targets.js" as T

// The magic pen's workings for one Search pick (RegionOverlay.qml makes one):
// the words (tesseract) and any QR or barcode (zbarimg), what they hold that
// can be used at once (the "found" row), the searches (targets.js, which only
// open a page), and Explain / Translate by a local Ollama model (ai-chat.py,
// 127.0.0.1 only). The look is the card's: MagicCard.qml in onmeds, else the
// style's PenCard.qml. Nothing leaves unless you pick a search; copies are
// marked sensitive, so the clipboard history skips them.
Item {
    id: root

    // the pick's picture (a PNG the picker cut out, and deletes), the pick,
    // and the room the card goes in (the picker's screen), in the card's
    // coordinates
    property string picture: ""
    property rect box: Qt.rect(0, 0, 0, 0)
    property real roomWidth: 0
    property real roomHeight: 0
    // the frozen screen under the card, for a card of glass to blur
    property Item backdrop: null

    // The words: what was read, then what the card's box holds (the card
    // sets this as you type, and fills its box on `wordsRead`).
    property string words: ""
    property bool reading: false
    signal wordsRead(string text)

    // tapping words on the pick: each word's box ([{ x, y, w, h, line, text }],
    // picture pixels), the picture's size, the tapped indices (none: all words)
    property var wordBoxes: []
    property size pictureSize: Qt.size(0, 0)
    property var tapped: []
    property string readText: ""
    function tapWord(i) {
        tapped = tapped.includes(i) ? tapped.filter(x => x !== i) : tapped.concat([i]);
        const order = tapped.slice().sort((a, b) => a - b);
        words = order.length ? order.map(j => wordBoxes[j].text).join(" ") : readText;
        wordsRead(words);
    }

    readonly property var target: T.byId(Prefs.magicTarget, Prefs.magicCustomUrl, Prefs.magicTargets)
    // what a QR or barcode in the picture says, one entry per code
    property var codes: []
    // what can be done with the words at once; first on the card when any
    readonly property var found: T.found(words, codes)
    readonly property var groups: found.length > 0 ? ["found"].concat(T.groups) : T.groups
    readonly property string language: T.lang(Prefs.magicTranslateTo)
    readonly property string languageName: T.languageName(language)
    // the app-window command for popups ([] when there is no Chromium-family
    // browser), and each browser a target can have of its own: found once
    property var popupCmd: []
    property var browserCmds: ({})

    // What the model on this machine said: "explain" or "translate" (""
    // while it hasn't been asked), its words as they come, or what went wrong.
    property string asked: ""
    property string answer: ""
    property string answerError: ""
    property bool answering: false
    property string model: ""

    // a search or a copy went out: the picker can close
    signal done

    // asked at once when the words are read: "translate" for the screen
    // translator (`auch-shell.sh region translate`, Super+Alt+Shift+T)
    property string autoAsk: ""

    function targets(group) {
        return group === "found" ? found : T.inGroup(group, Prefs.magicCustomUrl, Prefs.magicTargets);
    }

    // A "found" entry: open the link, write the mail, or copy it.
    function use(t) {
        if (t.action === "open" && /^https?:\/\/[^\s"'<>`]+$/.test(t.value)) {
            if (t.value.startsWith("https://"))
                openPage(t.value);
            else
                Qt.openUrlExternally(t.value);
        } else if (t.action === "mail" && /^[^\s@<>"']+@[^\s@<>"']+$/.test(t.value)) {
            Qt.openUrlExternally("mailto:" + t.value);
        } else if (t.action === "copy") {
            copyText(t.value);
            return;
        }
        done();
    }

    // What tesseract read, tidied: code (most lines look like it) keeps its
    // lines, anything else becomes one line.
    function tidy(text) {
        const lines = text.split("\n").map(l => l.replace(/\s+$/, "")).filter(l => l.trim() !== "");
        const codeLike = l => /[{};=<>\[\]]|\(\)|^\s{2,}|^\s*(def|function|class|import|from|return|if|for|while|const|let|var|fn|pub|#include)\b|^\s*[$#] /.test(l);
        if (lines.length > 1 && lines.filter(codeLike).length * 2 >= lines.length)
            return lines.join("\n").slice(0, 2000);
        return lines.join(" ").replace(/\s+/g, " ").trim().slice(0, 500);
    }

    // the targets a picture can go to (pasted into their page)
    readonly property var pictureTargets: T.all(Prefs.magicCustomUrl, Prefs.magicTargets).filter(t => t.page)

    // Where a card w x h goes: centred under the pick, else over it, else
    // beside it (right, then left), else at the bottom; always on the screen.
    function spot(w, h) {
        const cx = Math.max(16, Math.min(roomWidth - w - 16, box.x + box.width / 2 - w / 2));
        const sy = Math.max(16, Math.min(roomHeight - h - 16, box.y));
        const below = box.y + box.height + 14, above = box.y - h - 14;
        if (below + h < roomHeight - 16)
            return Qt.point(cx, below);
        if (above > 16)
            return Qt.point(cx, above);
        if (box.x + box.width + 14 + w < roomWidth - 16)
            return Qt.point(box.x + box.width + 14, sy);
        if (box.x - w - 14 > 16)
            return Qt.point(box.x - w - 14, sy);
        return Qt.point(cx, Math.max(16, roomHeight - h - 16));
    }

    function placeX(w, h) {
        return spot(w, h).x;
    }

    function placeY(w, h) {
        return spot(w, h).y;
    }

    // open an https address: the target's own browser, else as "Open pages in"
    // says (browser or popup window)
    function openPage(url, opener) {
        if (!/^https:\/\/[^\s"'<>]+$/.test(url))
            return;
        const how = opener || Prefs.magicOpen;
        if (how === "popup" && popupCmd.length)
            Quickshell.execDetached(popupCmd.concat(["--app=" + url]));
        else if (browserCmds[how])
            Quickshell.execDetached(browserCmds[how].concat([url]));
        else
            Qt.openUrlExternally(url);
    }

    // The words box's keys, the same on every card: Enter searches with the
    // default, Shift+Enter is a new line, Esc closes. True if it was used.
    function handleKey(event) {
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
            searchWords(target);
            return true;
        }
        if (event.key === Qt.Key_Escape) {
            done();
            return true;
        }
        return false;
    }

    function tell(text) {
        Quickshell.execDetached(["notify-send", "-a", "Magic pen", "-t", "4000", "Magic pen", text]);
    }

    // Search `t` with the words (a "found" entry does its own thing).
    function searchWords(t) {
        if (t.action) {
            use(t);
            return;
        }
        const w = words.trim();
        if (w === "")
            return;
        const url = T.addressFor(t, w, language);
        PenHistory.add(w, t.label);
        if (url !== "") {
            openPage(url, t.opener);
        } else {
            Quickshell.execDetached(["wl-copy", "--sensitive", "--", w]);
            openPage(T.pageFor(t, language), t.opener);
            tell("The words are copied: paste them into " + t.label + " with Ctrl+V.");
        }
        done();
    }

    // The picture, copied, and `t`'s page to paste it into.
    function searchPicture(t) {
        copyPicture(false);
        openPage(T.pageFor(t, language), t.opener);
        tell("The picture is copied: paste it into " + t.label + " with Ctrl+V.");
        done();
    }

    function copyPicture(close) {
        Quickshell.execDetached(["sh", "-c", "wl-copy --sensitive --type image/png < \"$1\"", "sh", picture]);
        if (close !== false)
            done();
    }

    function copyText(text) {
        if (text.trim() === "")
            return;
        Quickshell.execDetached(["wl-copy", "--sensitive", "--", text.trim()]);
        done();
    }

    // ── Asking the model here ─────────────────────────────────────────────
    // Explain: what the words (or, for a model that can see, the picture)
    // are. Translate: the words in your language.
    function ask(what) {
        stopAsking();
        asked = what;
        answer = "";
        answerError = "";
        answering = true;
        if (Prefs.magicModel !== "")
            send(Prefs.magicModel);
        else
            tags.running = true;
    }

    function stopAsking() {
        if (chat.running)
            chat.signal(15);
        tags.running = false;
        answering = false;
    }

    function forget() {
        stopAsking();
        asked = "";
        answer = "";
        answerError = "";
    }

    function send(name) {
        model = name;
        const w = words.trim();
        const system = asked === "translate"
            ? "Translate what the user gives you into " + languageName + ". Reply with the translation only, keeping its line breaks. If it is already " + languageName + ", say so in one short line."
            : "You explain something picked from the user's screen, in plain words and briefly: two to five sentences, or a short list. Code: what it does. An error: what it means and how to fix it. A word or a name: what it is. Text in another language: translate it, then explain it.";
        const msg = { role: "user", content: w !== "" ? w : "What is in this picture?" };
        // the picture too: a model that can see gets it (ai-chat.py leaves it
        // out for one that can't)
        if (picture !== "" && (asked === "explain" || w === ""))
            msg.images = [picture];
        chat.request = JSON.stringify({ provider: "ollama", model: name, system: system, temperature: 0.3, messages: [msg] });
        chat.running = true;
    }

    Component.onCompleted: {
        browsers.running = true;
        if (picture !== "") {
            reading = true;
            reader.running = true;
        }
    }

    Component.onDestruction: stopAsking()

    // ── The helpers ───────────────────────────────────────────────────────
    Process {
        id: browsers
        // one line each that's there: brave-flatpak or brave, chromium, zen-flatpak or zen, firefox
        command: ["sh", "-c", "if flatpak info com.brave.Browser >/dev/null 2>&1; then echo brave-flatpak; elif command -v brave >/dev/null; then echo brave; fi; command -v chromium >/dev/null && echo chromium; if flatpak info app.zen_browser.zen >/dev/null 2>&1; then echo zen-flatpak; elif command -v zen-browser >/dev/null; then echo zen; fi; command -v firefox >/dev/null && echo firefox; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const has = text.split("\n").map(l => l.trim());
                const brave = has.includes("brave-flatpak") ? ["flatpak", "run", "com.brave.Browser"] : has.includes("brave") ? ["brave"] : null;
                const chromium = has.includes("chromium") ? ["chromium"] : null;
                root.popupCmd = brave ?? chromium ?? [];
                const cmds = {};
                if (brave) cmds.brave = brave;
                if (chromium) cmds.chromium = chromium;
                if (has.includes("zen-flatpak")) cmds.zen = ["flatpak", "run", "app.zen_browser.zen", "--new-window"];
                else if (has.includes("zen")) cmds.zen = ["zen-browser", "--new-window"];
                if (has.includes("firefox")) cmds.firefox = ["firefox", "--new-window"];
                root.browserCmds = cmds;
            }
        }
    }

    // Reads the picture: under 600 000 px at twice the size; short and wide as
    // one line (--psm 7), else a block (6), else scattered words (11); then
    // any QR or barcode after a record separator line.
    Process {
        id: reader
        command: ["sh", "-c", `pic=$1; langs=$2
set -- $(magick identify -format '%w %h' "$pic" 2>/dev/null); w=\${1:-0}; h=\${2:-0}
img=$pic; big=""
if [ $((w * h)) -gt 0 ] && [ $((w * h)) -lt 600000 ]; then
    big=$(mktemp -p "\${pic%/*}" ocr-XXXXXX.png) && magick "$pic" -resize 200% "$big" 2>/dev/null && img=$big
fi
psm=6
[ "$h" -gt 0 ] && [ "$h" -lt 60 ] && [ "$w" -gt $((h * 3)) ] && psm=7
out=$(tesseract "$img" stdout -l "$langs" --psm $psm 2>/dev/null)
[ -z "$(printf %s "$out" | tr -d '[:space:]')" ] && out=$(tesseract "$img" stdout -l "$langs" --psm 11 2>/dev/null)
printf '%s\\n\\036\\n' "$out"
command -v zbarimg >/dev/null && zbarimg --quiet --raw "$pic" 2>/dev/null
# each word's box, for tapping words on the pick: the picture's size, then
# x y w h line text (in the picture's pixels), after a group separator
printf '\\035\\nSIZE %s %s\\n' "$w" "$h"
f=1; [ -n "$big" ] && f=2
tesseract "$img" stdout -l "$langs" --psm $psm tsv 2>/dev/null | awk -F'\\t' -v f=$f 'NR > 1 && $1 == 5 && $12 ~ /[^ ]/ { printf "%d %d %d %d %s.%s.%s %s\\n", $7 / f, $8 / f, $9 / f, $10 / f, $3, $4, $5, $12 }'
[ -n "$big" ] && rm -f -- "$big"
exit 0`, "sh", root.picture, /^[a-z_]+(\+[a-z_]+)*$/.test(Prefs.magicOcrLangs) ? Prefs.magicOcrLangs : "eng"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.reading = false;
                // the words' boxes, after the group separator
                const gs = text.indexOf("\x1d\n");
                const head = gs < 0 ? text : text.slice(0, gs);
                if (gs >= 0) {
                    const boxes = [];
                    for (const l of text.slice(gs + 2).split("\n")) {
                        let m = /^SIZE (\d+) (\d+)$/.exec(l);
                        if (m) {
                            root.pictureSize = Qt.size(Number(m[1]), Number(m[2]));
                            continue;
                        }
                        m = /^(\d+) (\d+) (\d+) (\d+) (\S+) (.+)$/.exec(l);
                        if (m && boxes.length < 400)
                            boxes.push({ x: Number(m[1]), y: Number(m[2]), w: Number(m[3]), h: Number(m[4]), line: m[5], text: m[6] });
                    }
                    root.wordBoxes = boxes;
                }
                const cut = head.indexOf("\x1e\n");
                const read = cut < 0 ? head : head.slice(0, cut);
                root.codes = cut < 0 ? [] : head.slice(cut + 2).split("\n").filter(l => l.trim() !== "").slice(0, 4);
                root.readText = root.tidy(read);
                // what was typed while it read stays
                if (root.words.trim() !== "")
                    return;
                root.words = root.tidy(read);
                root.wordsRead(root.words);
                if (root.autoAsk !== "" && root.words.trim() !== "") {
                    const what = root.autoAsk;
                    root.autoAsk = "";
                    Qt.callLater(() => root.ask(what));
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.reading = false;
        }
    }

    // the models Ollama has, when none is set: the first is asked
    Process {
        id: tags
        command: ["curl", "-s", "--max-time", "3", "http://127.0.0.1:11434/api/tags"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.answering)
                    return;
                let names = [];
                try {
                    names = (JSON.parse(text).models ?? []).map(m => m.name);
                } catch (e) {
                    if (root.asked === "translate")
                        return root.translateOnline();
                    root.answering = false;
                    root.answerError = "Ollama isn't running. Start it with: sudo systemctl start ollama";
                    return;
                }
                if (names.length === 0) {
                    if (root.asked === "translate")
                        return root.translateOnline();
                    root.answering = false;
                    root.answerError = "Ollama has no model yet. Get one with: ollama pull gemma3:4b (it can see pictures too)";
                    return;
                }
                root.send(names[0]);
            }
        }
    }

    // Translate without the model here: translate-shell (Google Translate,
    // never in offline mode; hypr/scripts/apps/translate.sh says what's missing)
    function translateOnline() {
        online.command = [Paths.script("apps/translate.sh"), "--online", language, languageName, words.trim()];
        online.running = true;
    }

    Process {
        id: online
        stdout: StdioCollector {
            id: onlineOut
        }
        stderr: StdioCollector {
            id: onlineErr
        }
        onExited: code => {
            root.answering = false;
            if (code === 0) {
                root.model = "Google Translate";
                root.answer = onlineOut.text.trim();
            } else {
                root.answerError = onlineErr.text.trim().split("\n").pop() || "It didn't translate";
            }
        }
    }

    Process {
        id: chat

        property string request

        command: ["python3", Paths.script("apps/ai-chat.py"), "chat"]
        stdinEnabled: true
        onStarted: write(request + "\n")
        onExited: root.answering = false
        stdout: SplitParser {
            onRead: line => {
                let d;
                try {
                    d = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (d.text !== undefined)
                    root.answer += d.text;
                else if (d.error)
                    root.answerError = d.error;
            }
        }
    }
}
