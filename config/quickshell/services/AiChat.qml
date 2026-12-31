pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

// The AI sidebar's chat (Super+A; after end-4's). ai-chat.py does the talking
// (Ollama, Gemini, an OpenAI-compatible server, Pollinations); keys in the
// keyring. The model may ask to run a command: only Allow runs it (60 s max).
// Chats saved only on /save; settings always (ai.json).
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/apps/ai-chat.py"

    // { role: "user" | "assistant" | "tool" | "note", text, error, author,
    //   call (JSON or ""), callState: "ask" | "ran" | "denied" }
    readonly property alias messages: messageModel
    property bool busy: false
    property bool running: false
    // { provider, model, label, ready }
    property var models: []
    property bool modelsLoading: false

    property string provider: "ollama"
    property string model: ""
    property real temperature: 0.5
    property string openaiUrl: ""
    readonly property string defaultSystem: "You are a helpful assistant on a Linux desktop (Arch Linux, Hyprland). Answer briefly and clearly; use Markdown."
    property string system: defaultSystem
    property bool tools: false

    // the sidebar's state: pinned (Ctrl+P), wide (Ctrl+O), detached (Ctrl+D)
    property bool pinned: false
    property string pinnedScreen: ""
    property bool wide: false
    property bool detached: false

    function togglePin(screen) {
        pinned = !pinned;
        pinnedScreen = screen;
    }

    function toggleDetach() {
        detached = !detached;
        pinned = false;
        Bus.card = detached ? "" : "ai";
    }

    readonly property var current: models.find(m => m.provider === provider && m.model === model) ?? null
    // the models the AI policy allows ("local": Ollama only)
    readonly property var usable: Prefs.aiPolicy === "local" ? models.filter(m => m.provider === "ollama") : models
    readonly property string chatsDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/auch/ai-chats"
    readonly property string modelLabel: model === "" ? "No model" : (current?.label ?? model)

    // for the "/" helper: `args` ones fill the box, the rest run at once
    readonly property var commands: [
        { name: "/model", desc: "Pick a model: /model and its name (alone: the list)", args: true },
        { name: "/key", desc: "An API key, into the keyring: /key gemini KEY or /key openai KEY", args: true },
        { name: "/prompt", desc: "The system prompt: /prompt and the new one (alone: shows it)", args: true },
        { name: "/temp", desc: "How free the answers are, from 0 to 2", args: true },
        { name: "/tool", desc: "Functions: let the model run commands you allow, on or off", args: false },
        { name: "/save", desc: "Keep this chat: /save and a name", args: true },
        { name: "/load", desc: "Bring a saved chat back: /load and its name (alone: the list)", args: true },
        { name: "/openai", desc: "An OpenAI-compatible server: /openai and its address", args: true },
        { name: "/clear", desc: "A new chat", args: false },
        { name: "/help", desc: "Every command, and the sidebar's keys", args: false }
    ]

    ListModel {
        id: messageModel
    }

    // /anime opens the Anime tab
    signal animeAsked

    function add(role, text, extra) {
        messageModel.append(Object.assign({ role: role, text: text, error: false, author: "", call: "", callState: "", context: "" }, extra ?? {}));
    }

    // "What I'm on": the next message carries your distro, desktop, time and
    // last app (machine()), then it's off again
    property bool withContext: false

    function contextText() {
        return "About my computer, for this question: " + machine(true) + ". It's " + Qt.formatDateTime(new Date(), "dddd d MMMM yyyy, HH:mm") + ".";
    }

    // this computer, also for the {setup} snippet: read once, stays local
    property string distro: ""
    property string hyprland: ""
    property string lastClass: ""
    readonly property string lastApp: lastClass ? (AppInfo.name(lastClass) || lastClass) : ""

    function machine(app) {
        return (distro || "Linux") + ", Hyprland" + (hyprland ? " " + hyprland : "") + " with the auchlinux desktop (" + (Style.info?.name ?? Style.current) + " style)"
            + (app && lastApp ? ", in " + lastApp : "");
    }

    function noteApp() {
        const t = Hyprland.activeToplevel;
        const cls = t?.wayland?.appId || t?.lastIpcObject?.class || "";
        if (cls && cls !== "org.quickshell")
            lastClass = cls;
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            root.noteApp();
        }
    }

    Component.onCompleted: noteApp()

    Process {
        running: true
        command: ["sh", "-c", '. /etc/os-release 2>/dev/null; printf "%s\\n" "${PRETTY_NAME:-$NAME}"; hyprctl version -j 2>/dev/null | jq -r ".tag // empty" | sed "s/^v//"']
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                root.distro = (l[0] ?? "").trim();
                root.hyprland = (l[1] ?? "").trim();
            }
        }
    }

    function note(text, error) {
        add("note", text, { error: error === true });
    }

    function refreshModels() {
        modelsLoading = true;
        modelsProc.running = false;
        modelsProc.running = true;
    }

    function pick(m) {
        provider = m.provider;
        model = m.model;
        save.restart();
        if (m.provider === "pollinations")
            note("A free public service (Pollinations): no key, one reply every 30 s, and it sees what you type. Keep anything private for a local model.");
    }

    // Settings → Services → AI: temperature, system, openaiUrl, tools
    function setting(key, value) {
        root[key] = value;
        save.restart();
        if (key === "openaiUrl")
            refreshModels();
    }

    function send(text) {
        const t = String(text).trim();
        if (t === "" || busy)
            return;
        if (t.startsWith("/")) {
            command(t);
            return;
        }
        if (withContext) {
            withContext = false;
            note("Sent with it: " + machine(true) + ", " + Qt.formatDateTime(new Date(), "d MMM, HH:mm"));
            add("user", t, { context: contextText() });
        } else {
            add("user", t);
        }
        ask();
    }

    // the conversation so far to the model, and a new answer to fill
    function ask() {
        if (Prefs.aiPolicy === "local" && provider !== "ollama") {
            note("Local models only (Settings → General → Policies): pick one of Ollama's.", true);
            return;
        }
        if (model === "") {
            note("Pick a model first (the chip under the box, or /model).", true);
            return;
        }
        const history = [];
        for (let i = 0; i < messageModel.count; i++) {
            const m = messageModel.get(i);
            if (m.role === "note" || m.error)
                continue;
            if (m.role === "tool")
                history.push({ role: "tool", content: m.text, tool_call: JSON.parse(m.call) });
            else if (m.call !== "")
                history.push({ role: "assistant", content: m.text, tool_call: JSON.parse(m.call) });
            else if (m.text !== "")
                history.push({ role: m.role, content: m.context ? m.context + "\n\n" + m.text : m.text });
        }
        add("assistant", "", { author: modelLabel });
        chat.request = JSON.stringify({
            provider: provider,
            model: model,
            base_url: openaiUrl,
            temperature: temperature,
            system: system,
            tools: tools,
            messages: history
        });
        busy = true;
        chat.running = true;
    }

    function stop() {
        chat.running = false;
        runner.running = false;
    }

    function clear() {
        stop();
        messageModel.clear();
    }

    // answer `i` again: it and everything after go, the model is asked anew
    function regenerate(i) {
        if (busy)
            return;
        while (messageModel.count > i)
            messageModel.remove(messageModel.count - 1);
        ask();
    }

    function edit(i, text) {
        messageModel.setProperty(i, "text", text);
    }

    function remove(i) {
        if (!busy)
            messageModel.remove(i);
    }

    // answer `i`'s command: Allow runs it, Deny refuses; the model hears back
    function answerCall(i, allow) {
        const m = messageModel.get(i);
        if (m.callState !== "ask")
            return;
        const call = JSON.parse(m.call);
        if (!allow) {
            messageModel.setProperty(i, "callState", "denied");
            add("tool", "The user did not allow this command to run.", { call: m.call });
            ask();
            return;
        }
        messageModel.setProperty(i, "callState", "ran");
        runner.call = m.call;
        runner.command = ["timeout", "60", "sh", "-c", String(call.args?.command ?? "")];
        busy = true;
        running = true;
        runner.running = true;
    }

    // a chat's file name (safe characters), or the date and time
    function chatName(name) {
        const n = String(name ?? "").trim().replace(/[^\w .-]/g, "_").replace(/^\.+/, "").slice(0, 60);
        return n || Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm");
    }

    function saveChat(name) {
        const items = [];
        for (let i = 0; i < messageModel.count; i++) {
            const m = messageModel.get(i);
            if (m.role !== "note" && (m.text !== "" || m.call !== ""))
                items.push({ role: m.role, text: m.text, error: m.error, author: m.author, call: m.call, callState: m.callState });
        }
        if (!items.length) {
            note("Nothing to save yet.", true);
            return;
        }
        saveFile.name = chatName(name);
        saveFile.content = JSON.stringify({ model: model, messages: items }, null, 1) + "\n";
        mkdirProc.running = true;
    }

    function loadChat(name) {
        if (String(name ?? "").trim() === "") {
            chatsProc.running = true;
            return;
        }
        stop();
        loadFile.name = chatName(name);
        const path = chatsDir + "/" + loadFile.name + ".json";
        // a new path loads by itself; the same one again needs asking
        if (loadFile.path === path)
            loadFile.reload();
        else
            loadFile.path = path;
    }

    function command(t) {
        const [cmd, ...rest] = t.slice(1).split(/\s+/);
        const arg = t.slice(1 + cmd.length).trim();
        if (cmd === "clear") {
            clear();
        } else if (cmd === "anime" && Prefs.animePolicy !== "no") {
            animeAsked();
        } else if (cmd === "save") {
            saveChat(arg);
        } else if (cmd === "load" || cmd === "chats") {
            loadChat(cmd === "load" ? arg : "");
        } else if (cmd === "tool") {
            tools = arg === "on" ? true : arg === "off" ? false : !tools;
            save.restart();
            note(tools ? "Functions on: the model may ask to run commands; you allow each one." : "Functions off.");
        } else if (cmd === "key") {
            const [who, key] = [rest[0], rest.slice(1).join(" ")];
            if (who !== "gemini" && who !== "openai") {
                note("/key gemini YOUR_KEY or /key openai YOUR_KEY (no key: removes it)", true);
                return;
            }
            setKey(who, key);
        } else if (cmd === "model") {
            if (arg === "") {
                note("Models: " + (usable.map(m => m.label + (m.ready ? "" : " (needs a key)")).join(", ") || "none found"));
                return;
            }
            const m = usable.find(m => m.model === arg) ?? usable.find(m => m.model.includes(arg));
            if (m) {
                pick(m);
                note("Now: " + m.model);
            } else {
                note("No model like \"" + arg + "\". /model lists them.", true);
            }
        } else if (cmd === "temp") {
            const v = Number(arg);
            if (arg !== "" && v >= 0 && v <= 2) {
                temperature = Math.round(v * 10) / 10;
                save.restart();
                note("Temperature: " + temperature);
            } else {
                note("/temp and a number from 0 to 2 (now " + temperature + ")", true);
            }
        } else if (cmd === "openai") {
            openaiUrl = arg;
            save.restart();
            refreshModels();
            note(arg ? "OpenAI-compatible server: " + arg : "OpenAI-compatible server removed");
        } else if (cmd === "prompt" || cmd === "system") {
            if (arg === "") {
                note("System prompt: " + system);
            } else {
                system = arg;
                save.restart();
                note("System prompt set.");
            }
        } else {
            note(commands.map(c => c.name + "  " + c.desc).join("\n")
                + "\nCtrl+P pins the sidebar, Ctrl+O widens it, Ctrl+D makes it a window");
        }
    }

    Process {
        id: chat

        property string request

        command: ["python3", root.script, "chat"]
        stdinEnabled: true
        onStarted: write(request + "\n")
        onExited: {
            root.busy = false;
            const last = messageModel.count - 1;
            const m = last >= 0 ? messageModel.get(last) : null;
            if (m && m.role === "assistant" && m.text === "" && m.call === "" && !m.error)
                messageModel.remove(last);
        }
        stdout: SplitParser {
            onRead: line => {
                let d;
                try {
                    d = JSON.parse(line);
                } catch (e) {
                    return;
                }
                const last = messageModel.count - 1;
                const answering = last >= 0 && messageModel.get(last).role === "assistant";
                if (d.text !== undefined && answering) {
                    messageModel.setProperty(last, "text", messageModel.get(last).text + d.text);
                } else if (d.tool && answering) {
                    messageModel.setProperty(last, "call", JSON.stringify(d.tool));
                    messageModel.setProperty(last, "callState", "ask");
                } else if (d.error) {
                    if (answering && messageModel.get(last).text === "") {
                        messageModel.setProperty(last, "text", d.error);
                        messageModel.setProperty(last, "error", true);
                    } else {
                        root.note(d.error, true);
                    }
                }
            }
        }
    }

    // an allowed command; its output (the end if long) goes to the model
    Process {
        id: runner

        property string call
        property string output

        workingDirectory: Quickshell.env("HOME")
        stdout: StdioCollector {
            id: runOut
        }
        stderr: StdioCollector {
            id: runErr
        }
        onExited: code => {
            root.running = false;
            root.busy = false;
            let out = (runOut.text + (runErr.text ? "\n" + runErr.text : "")).trim();
            if (out.length > 6000)
                out = "…" + out.slice(-6000);
            root.add("tool", (out || "(no output)") + (code === 124 ? "\n(stopped after 60 s)" : code ? "\n(exit code " + code + ")" : ""), { call: call });
            root.ask();
        }
    }

    // keys into the keyring ("" removes); which providers have one, never the key
    property var keysSaved: ({})

    function setKey(who, key) {
        if (keyProc.running)
            return;
        keyProc.secret = key;
        keyProc.who = who;
        keyProc.running = true;
    }

    function checkKeys() {
        if (!keysProc.running)
            keysProc.running = true;
    }

    Process {
        id: keysProc
        command: ["sh", "-c", "for p in gemini openai; do if secret-tool lookup service auch-ai provider $p >/dev/null 2>&1; then echo $p; fi; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {};
                for (const p of text.split("\n").filter(l => l))
                    o[p] = true;
                root.keysSaved = o;
            }
        }
    }

    // the key goes to the script on stdin, then is forgotten
    Process {
        id: keyProc

        property string secret
        property string who

        command: ["python3", root.script, "key", who]
        stdinEnabled: true
        onStarted: {
            write(secret + "\n");
            secret = "";
        }
        onExited: code => {
            root.note(code === 0 ? (who === "gemini" ? "Gemini" : "OpenAI-compatible") + " key saved in the keyring." : "The keyring didn't take the key.", code !== 0);
            root.refreshModels();
            root.checkKeys();
        }
    }

    Process {
        id: modelsProc
        command: ["python3", root.script, "models", root.openaiUrl]
        stdout: StdioCollector {
            onStreamFinished: {
                root.modelsLoading = false;
                try {
                    root.models = JSON.parse(text);
                } catch (e) {
                    root.models = [];
                }
                // nothing picked yet: the first that works, local first
                if (root.model === "") {
                    const m = root.usable.find(m => m.ready);
                    if (m)
                        root.pick(m);
                }
            }
        }
    }

    // ── Saved chats ───────────────────────────────────────────────────────
    Process {
        id: mkdirProc
        command: ["mkdir", "-p", root.chatsDir]
        onExited: {
            saveFile.path = root.chatsDir + "/" + saveFile.name + ".json";
            saveFile.setText(saveFile.content);
            root.note("Saved as \"" + saveFile.name + "\" (/load " + saveFile.name + ").");
        }
    }

    FileView {
        id: saveFile

        property string name
        property string content

        preload: false
        blockWrites: true
        printErrors: false
    }

    FileView {
        id: loadFile

        property string name

        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(text());
                messageModel.clear();
                for (const m of v.messages ?? [])
                    root.add(["user", "assistant", "tool"].includes(m.role) ? m.role : "assistant", String(m.text ?? ""), {
                        error: m.error === true,
                        author: String(m.author ?? ""),
                        call: String(m.call ?? ""),
                        // a question left open in a saved chat stays closed
                        callState: m.callState === "ask" ? "denied" : String(m.callState ?? "")
                    });
                root.note("Loaded \"" + name + "\".");
            } catch (e) {
                root.note("\"" + name + "\" doesn't read as a chat.", true);
            }
        }
        onLoadFailed: root.note("No saved chat called \"" + name + "\". /load alone lists them.", true)
    }

    Process {
        id: chatsProc
        command: ["sh", "-c", "ls -1t -- \"$1\" 2>/dev/null | sed -n 's/\\.json$//p' | head -n 30", "sh", root.chatsDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = text.split("\n").filter(n => n);
                root.note(names.length ? "Saved chats, newest first: " + names.join(", ") : "No saved chats yet (/save).");
            }
        }
    }

    // ── Kept across restarts (not the chat) ───────────────────────────────
    property bool loaded: false

    Timer {
        id: save
        interval: 300
        onTriggered: if (root.loaded) file.setText(JSON.stringify({
                provider: root.provider,
                model: root.model,
                temperature: root.temperature,
                openaiUrl: root.openaiUrl,
                system: root.system,
                tools: root.tools
            }, null, 1) + "\n")
    }

    FileView {
        id: file
        path: Quickshell.statePath("ai.json")
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(file.text());
                for (const k of ["provider", "model", "openaiUrl", "system"])
                    if (typeof v[k] === "string")
                        root[k] = v[k];
                if (typeof v.temperature === "number")
                    root.temperature = v.temperature;
                if (typeof v.tools === "boolean")
                    root.tools = v.tools;
                root.loaded = true;
            } catch (e) {
                console.warn("ai: ai.json doesn't read, left alone:", e);
            }
        }
        onLoadFailed: root.loaded = true
    }
}
