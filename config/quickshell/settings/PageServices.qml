import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets
import "../magicpen/targets.js" as MagicTargets
import "../launcher/engines.js" as Engines
import QtQuick.Dialogs

// Settings → Services: launcher, quick apps (Super+R) order, AI chat, screen
// share, music recognition, web search, screen picker, magic pen, weather,
// Timeworld, Booru, keypress display, USB drives, security alerts, Bluetooth,
// stats and save folders.
SettingsPage {
    id: page

    property string query: ""
    // Whether the magic pen's own-search field holds a usable address.
    readonly property bool customOk: !!MagicTargets.custom(custom.text)
    readonly property var favourites: Prefs.favourites
    // the AI models that can answer now, the one picked kept even if not
    readonly property var aiModels: AiChat.usable.filter(m => m.ready || (m.provider === AiChat.provider && m.model === AiChat.model))
    readonly property var matches: {
        AppInfo.generation;
        const q = query.trim().toLowerCase();
        if (!q)
            return [];
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && !favourites.includes(e.id)
                && (e.name.toLowerCase().includes(q) || (e.genericName ?? "").toLowerCase().includes(q) || e.id.toLowerCase().includes(q)))
            .sort((a, b) => a.name.localeCompare(b.name))
            .slice(0, 8);
    }

    function move(i, by) {
        const f = favourites.slice();
        const j = i + by;
        if (j < 0 || j >= f.length)
            return;
        [f[i], f[j]] = [f[j], f[i]];
        Prefs.favourites = f;
    }

    function remove(i) {
        const f = favourites.slice();
        f.splice(i, 1);
        Prefs.favourites = f;
    }

    function add(id) {
        if (!favourites.includes(id))
            Prefs.favourites = favourites.concat([id]);
        query = "";
    }

    title: "Services"
    subtitle: "Quick apps (Super+R), the AI chat, web search and the magic pen, the weather's city, Timeworld, the stats and where things are saved."

    // The launcher (services/Apps.qml): how names match, its prefixes (after
    // end-4's search settings) and the ">" actions
    function setPrefix(id, key) {
        const next = Object.assign({}, Prefs.launcherPrefixes ?? {});
        const builtin = Apps.builtinPrefixes.find(p => p.id === id)?.key ?? "";
        if (key === builtin)
            delete next[id];
        else
            next[id] = key;
        Prefs.launcherPrefixes = next;
    }

    Section {
        title: "Launcher"
        note: "Every style's launcher. A prefix first changes what's searched: type " + (Apps.keyFor("help") || "?") + " there for the list."

        SettingRow {
            icon: "\u{F0349}"
            title: "Match"
            text: Prefs.launcherMatch === "exact" ? "Only names with the words as typed in them."
                : Prefs.launcherMatch === "typos" ? "As Fuzzy, and a slip forgiven: fierfox, spotfy and dsicord still find theirs (one letter off from 4 letters, two from 8)."
                : "Words as typed first, then the letters in order: ffx finds Firefox."

            below: Chips {
                options: [{ label: "Exact", value: "exact" }, { label: "Fuzzy", value: "fuzzy" }, { label: "Typos too", value: "typos" }]
                value: Prefs.launcherMatch
                onPicked: v => Prefs.launcherMatch = v
            }
        }

        Repeater {
            model: Apps.builtinPrefixes

            delegate: SettingRow {
                id: pre

                required property var modelData
                readonly property string key: Apps.keyFor(modelData.id)
                property string problem: ""

                icon: "\u{F0174}"
                title: modelData.name
                text: problem !== "" ? problem
                    : key === "" ? "Off: typed, its characters are just a search."
                    : modelData.hint.split("%").join(key)

                Row {
                    spacing: 10

                    TextField {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 64
                        visible: pre.key !== ""
                        mono: true
                        text: pre.key.trim()
                        onEdited: t => {
                            // letters get the space after them they need
                            const k = /^[A-Za-z0-9]+$/.test(t) ? t + " " : t;
                            if (k === "") {
                                pre.problem = "";
                                return;
                            }
                            pre.problem = Apps.keyProblem(pre.modelData.id, k);
                            if (pre.problem === "")
                                page.setPrefix(pre.modelData.id, k);
                        }
                    }

                    Toggle {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: pre.key !== ""
                        onToggled: {
                            if (pre.key !== "") {
                                pre.problem = "";
                                page.setPrefix(pre.modelData.id, "");
                                return;
                            }
                            // back on with its own characters, if they're free
                            const k = pre.modelData.key;
                            pre.problem = Apps.keyProblem(pre.modelData.id, k);
                            if (pre.problem === "")
                                page.setPrefix(pre.modelData.id, k);
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0450}"
            title: "The usual prefixes"
            text: "Every prefix on, with its own characters again."
            visible: Object.keys(Prefs.launcherPrefixes ?? {}).length > 0

            ActionButton {
                text: "Reset"
                onClicked: Prefs.launcherPrefixes = {}
            }
        }

        SettingRow {
            icon: "\u{F0425}"
            title: "Power actions"
            text: "The actions (" + (Apps.keyFor("actions") || ">") + "dark, " + (Apps.keyFor("actions") || ">") + "lock…) also have shutdown, restart and logout. Off, so a stray Enter in the launcher can't power the laptop off."

            Toggle {
                checked: Prefs.launcherPowerActions
                onToggled: Prefs.launcherPowerActions = !Prefs.launcherPowerActions
            }
        }
    }

    Section {
        title: "Quick apps (Super+R)"
        note: "Apps that aren't installed are skipped on the tiles."

        SettingRow {
            icon: "\u{F0766}"
            title: "Show them"
            text: "Tiles in a row, or round icons on a ring with an × in the middle: the pointer anywhere round the ring picks the nearest app."

            below: Chips {
                options: [{ label: "Tiles", value: "tiles", icon: "\u{F0570}" }, { label: "Ring", value: "ring", icon: "\u{F0766}" }]
                value: Prefs.quickAppsLook
                onPicked: v => Prefs.quickAppsLook = v
            }
        }

        Repeater {
            model: page.favourites

            delegate: SettingRow {
                id: fav

                required property string modelData
                required property int index
                readonly property var entry: {
                    AppInfo.generation;
                    return DesktopEntries.byId(modelData);
                }

                title: (index < 9 ? (index + 1) + "   " : "") + (entry?.name ?? modelData)
                text: entry ? modelData : modelData + " · not installed"

                Row {
                    spacing: 4

                    BarButton {
                        implicitHeight: 30
                        icon: "\u{F0143}"
                        dim: fav.index === 0
                        tooltip: "Earlier"
                        onClicked: page.move(fav.index, -1)
                    }

                    BarButton {
                        implicitHeight: 30
                        icon: "\u{F0140}"
                        dim: fav.index === page.favourites.length - 1
                        tooltip: "Later"
                        onClicked: page.move(fav.index, 1)
                    }

                    BarButton {
                        implicitHeight: 30
                        icon: "\u{F0156}"
                        tooltip: "Remove"
                        onClicked: page.remove(fav.index)
                    }
                }

                Image {
                    parent: fav
                    x: 18
                    y: (58 - height) / 2
                    width: 24
                    height: 24
                    sourceSize.width: 48
                    sourceSize.height: 48
                    source: Quickshell.iconPath(fav.entry?.icon ?? "", "application-x-executable")
                }

                // Room for the app's icon (the Image above) before the name.
                icon: " "
            }
        }

        SettingRow {
            visible: page.favourites.length === 0
            title: "No favourites"
            text: "Add some below."
        }
    }

    Section {
        title: "Add an app"

        SettingRow {
            icon: "\u{F0349}"
            title: "Search"

            below: Rectangle {
                width: parent.width
                height: 38
                radius: Theme.r(12)
                color: search.activeFocus ? Theme.tileFillHigh : Theme.tileFill
                border.width: search.activeFocus ? 1 : 0
                border.color: Theme.primary

                TextInput {
                    id: search

                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    text: page.query
                    onTextEdited: page.query = text
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text
                    selectByMouse: true
                    Keys.onReturnPressed: if (page.matches.length) page.add(page.matches[0].id)

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !search.text
                        text: "Type an app's name…"
                        font.weight: Font.Normal
                        color: Theme.textMuted
                    }
                }
            }
        }

        Repeater {
            model: page.matches

            delegate: SettingRow {
                id: hit

                required property var modelData

                title: modelData.name
                text: modelData.genericName || modelData.id
                icon: " "

                Image {
                    parent: hit
                    x: 18
                    y: (58 - height) / 2
                    width: 24
                    height: 24
                    sourceSize.width: 48
                    sourceSize.height: 48
                    source: Quickshell.iconPath(hit.modelData.icon ?? "", "application-x-executable")
                }

                ActionButton {
                    icon: "\u{F0415}"
                    text: "Add"
                    onClicked: page.add(hit.modelData.id)
                }
            }
        }
    }

    Section {
        SettingRow {
            title: "Back to the defaults"
            text: "Zen, Code - OSS, Discord, Telegram and Spotify."

            ActionButton {
                text: "Reset"
                onClicked: Prefs.favourites = ["app.zen_browser.zen", "code-oss", "discord", "org.telegram.desktop", "com.spotify.Client"]
            }
        }
    }

    // the sidebar chat (services/AiChat.qml, ai.json): what its / commands set;
    // and the screen-share picker (screen-share.sh): ours or Hyprland's
    Section {
        title: "Screen sharing"

        SettingRow {
            icon: "\u{F1483}"
            title: "Our picker"
            text: "When an app asks to share the screen: the screens and windows with live pictures, a part of a screen, and the last one again. Off: Hyprland's own picker."

            Toggle {
                checked: page.sharePicker
                onToggled: {
                    page.sharePicker = !page.sharePicker;
                    Quickshell.execDetached([Paths.script("capture/screen-share.sh"), page.sharePicker ? "install" : "remove"]);
                }
            }
        }
    }
    // ── Webcam blur (hypr/scripts/capture/webcam-fx.py) ──
    Section {
        title: "Webcam blur"
        note: "Your camera with what's behind you blurred, as a camera of its own: pick “Blurred Camera” in Meet, Discord, Zoom or OBS. Found by a small model on this computer (MODNet, about 25 MB, fetched the first time); nothing leaves the laptop. The camera is on only while this is."

        SettingRow {
            icon: "\u{F0567}"
            title: "Blur behind me"
            text: page.webcamState === "no-device" ? "Needs the Blurred Camera device first: run the two commands below once (sudo), then turn this on."
                : page.webcamState === "no-onnxruntime" ? "Needs python-onnxruntime: sudo pacman -S python-onnxruntime-cpu"
                : Bus.webcamBlur ? "On: the Blurred Camera shows you with the background blurred. Turn it off after the call." : "Off: the real camera only. Only for this session: it's off again after a restart."

            Toggle {
                checked: Bus.webcamBlur
                enabled: page.webcamState === "ready" || page.webcamState === "no-model"
                onToggled: Bus.webcamBlur = !Bus.webcamBlur
            }
        }

        SettingRow {
            visible: page.webcamState === "no-device"
            title: "Set up the Blurred Camera (once)"
            text: "A second virtual camera, /dev/video11, beside the phone's (/dev/video10). Copy, paste in a terminal:"

            below: Column {
                width: parent.width
                spacing: 6

                TextEdit {
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    text: page.webcamSetup
                    font.family: Theme.monoFont
                    font.pixelSize: Theme.smallSize
                    color: Theme.text
                }

                Row {
                    spacing: 6

                    ActionButton {
                        icon: "\u{F018F}"
                        text: "Copy"
                        onClicked: Quickshell.execDetached(["wl-copy", "--", page.webcamSetup])
                    }
                    ActionButton {
                        icon: "\u{F0450}"
                        text: "Check again"
                        onClicked: webcamCheck.running = true
                    }
                }
            }
        }

        SettingRow {
            title: "Strength"
            text: "How soft the background gets. A change applies when it's next turned on."

            Stepper {
                value: Prefs.webcamBlurStrength
                from: 4
                to: 30
                step: 2
                onStepped: v => Prefs.webcamBlurStrength = v
            }
        }
    }
    property string webcamState: ""
    readonly property string webcamSetup: "echo 'options v4l2loopback devices=2 video_nr=10,11 card_label=\"Phone Camera,Blurred Camera\" exclusive_caps=1,1' | sudo tee /etc/modprobe.d/v4l2loopback.conf\nsudo modprobe -r v4l2loopback && sudo modprobe v4l2loopback"
    Process {
        id: webcamCheck
        running: true
        command: ["python3", Paths.script("capture/webcam-fx.py"), "--status"]
        stdout: StdioCollector {
            onStreamFinished: page.webcamState = text.trim()
        }
    }

    property bool sharePicker: false
    Process {
        running: true
        command: [Paths.script("capture/screen-share.sh"), "--status"]
        stdout: StdioCollector {
            onStreamFinished: page.sharePicker = text.trim() === "on"
        }
    }

    // the keypress display (services/KeyCast.qml, apps/KeyCastView.qml)
    Section {
        title: "Keypress display"
        note: "Wayland keeps each app's keys from the others, so showmethekey's helper reads them (sudo pacman -S showmethekey); it asks for your password when it starts. It stops while the screen is locked, and it's hidden again at the next login."

        SettingRow {
            icon: "\u{F030C}"
            title: "Show the keys you press (Super+Alt+K)"
            text: "On: Super+Alt+K shows every key you press, low in the middle of the screen, and hides it again. Off: the key does nothing."

            Toggle {
                checked: Prefs.keyDisplay
                onToggled: Prefs.keyDisplay = !Prefs.keyDisplay
            }
        }
    }

    Section {
        title: "USB drives"

        SettingRow {
            icon: "\u{F0553}"
            title: "Open drives as they're plugged in"
            text: "A USB stick, an SD card or a phone's storage is mounted when you plug it in (under /run/media), and a notification offers Open and Eject. Eject unmounts it and powers it off, so it can be pulled out; the USB drives tool in the tools card lists them too."

            Toggle {
                checked: Prefs.usbAutomount
                onToggled: Prefs.usbAutomount = !Prefs.usbAutomount
            }
        }
    }

    Section {
        title: "Security alerts"

        SettingRow {
            icon: "\u{F0498}"
            title: "Tell me when AppArmor steps in"
            text: "A notification when a rule blocks a program, or in log-only mode would have, with Open for the AppArmor page; the tools button on the bar counts them until you look. A finished virus scan says what it found the same way."

            Toggle {
                checked: Prefs.securityAlerts
                onToggled: Prefs.securityAlerts = !Prefs.securityAlerts
            }
        }
    }

    Section {
        title: "AI (Super+A)"
        note: "The chat's /model, /temp, /prompt, /openai and /tool set the same. API keys stay in the keyring: /key in the chat."
        visible: Prefs.aiPolicy !== "no"

        Component.onCompleted: if (visible && !AiChat.models.length) AiChat.refreshModels()

        SettingRow {
            icon: "\u{F06A9}"
            title: "Model"
            text: AiChat.modelsLoading ? "Looking for models…"
                : page.aiModels.length ? "Ollama's while it runs; gpt-oss-20b with no key at all (Pollinations' free service: one reply every 30 s, and it sees what you type); Gemini's once it has a key; an OpenAI-compatible server's once its address is below."
                : "None ready: start Ollama, or give the chat a key with /key."

            ActionButton {
                text: "Look again"
                onClicked: AiChat.refreshModels()
            }

            below: Chips {
                visible: page.aiModels.length > 0
                options: page.aiModels.map(m => ({ label: m.label, value: m.provider + "/" + m.model }))
                value: AiChat.provider + "/" + AiChat.model
                onPicked: v => AiChat.pick(page.aiModels.find(m => m.provider + "/" + m.model === v))
            }
        }

        SettingRow {
            icon: "\u{F050F}"
            title: "Temperature"
            text: "Low keeps answers steady, high makes them more varied (0 to 2)."

            Stepper {
                value: Math.round(AiChat.temperature * 10)
                from: 0
                to: 20
                text: (value / 10).toFixed(1)
                onStepped: v => AiChat.setting("temperature", v / 10)
            }
        }

        SettingRow {
            icon: "\u{F0182}"
            title: "System prompt"
            text: "What the model is told before every chat."

            ActionButton {
                visible: AiChat.system !== AiChat.defaultSystem
                text: "Reset"
                onClicked: AiChat.setting("system", AiChat.defaultSystem)
            }

            below: TextField {
                text: AiChat.system
                onEdited: t => AiChat.setting("system", t || AiChat.defaultSystem)
            }
        }

        SettingRow {
            id: keysRow

            icon: "\u{F0306}"
            title: "API keys"
            text: "Kept in the keyring (secret-tool), never in a file; the chat's /key does the same. Gemini: " + (AiChat.keysSaved.gemini ? "saved" : "none") + ". OpenAI-compatible: " + (AiChat.keysSaved.openai ? "saved" : "none") + ". A free Gemini key: aistudio.google.com/api-keys (sign in with Google, Create API key, paste it below)."
            Component.onCompleted: AiChat.checkKeys()

            ActionButton {
                icon: "\u{F0339}"
                text: "Get a Gemini key"
                onClicked: Quickshell.execDetached(["xdg-open", "https://aistudio.google.com/api-keys"])
            }

            below: Column {
                width: parent.width
                spacing: 8

                Repeater {
                    model: [["gemini", "Gemini key (aistudio.google.com)"], ["openai", "OpenAI-compatible server's key"]]

                    Row {
                        id: keyRow

                        required property var modelData

                        width: parent.width
                        spacing: 8

                        TextField {
                            width: parent.width - (removeKey.visible ? removeKey.width + 8 : 0)
                            secret: true
                            placeholder: modelData[1] + (AiChat.keysSaved[modelData[0]] ? ": saved; a new one replaces it" : ", then Enter")
                            onEdited: t => {
                                if (t !== "")
                                    AiChat.setKey(keyRow.modelData[0], t);
                                clear();
                            }
                        }

                        ActionButton {
                            id: removeKey
                            visible: !!AiChat.keysSaved[keyRow.modelData[0]]
                            icon: "\u{F01B4}"
                            text: "Remove"
                            onClicked: AiChat.setKey(keyRow.modelData[0], "")
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F011C}"
            title: "Explain phone apps"
            text: "The Phone page's Apps tab gets a ? on each app: an AI says what it is and whether it's safe to remove. Gemini when its key is saved (above), else the chat's model. Only the app's package name and label are sent. Answers are kept, so each app is asked once."

            Toggle {
                checked: Prefs.phoneAi
                onToggled: Prefs.phoneAi = !Prefs.phoneAi
            }
        }

        SettingRow {
            visible: Prefs.aiPolicy !== "local"
            icon: "\u{F0318}"
            title: "OpenAI-compatible server"
            text: "Its address, e.g. https://api.openai.com/v1, or http://localhost:1234/v1 for LM Studio; its models then show above."

            below: TextField {
                text: AiChat.openaiUrl
                placeholder: "None"
                mono: true
                onEdited: t => AiChat.setting("openaiUrl", t)
            }
        }

        SettingRow {
            icon: "\u{F018D}"
            title: "Functions"
            text: "The model may ask to run a command; each one waits for your Allow."

            Toggle {
                checked: AiChat.tools
                onToggled: AiChat.setting("tools", !AiChat.tools)
            }
        }

        // after end-4's: the system prompt in Settings too (the chat's /prompt sets it)
        SettingRow {
            icon: "\u{F0B79}"
            title: "System prompt"
            text: "What the model is told before every chat: how to answer, who you are."

            ActionButton {
                visible: AiChat.system !== AiChat.defaultSystem
                text: "Default"
                onClicked: AiChat.setting("system", AiChat.defaultSystem)
            }

            below: TextField {
                text: AiChat.system
                placeholder: AiChat.defaultSystem
                saveButton: true
                onEdited: t => AiChat.setting("system", t || AiChat.defaultSystem)
            }
        }
    }

    // music recognition (music-recognize.sh, Super+Alt+Shift+M; reads these
    // from settings.json)
    property string musicStatus: ""

    Process {
        id: musicStatusProc
        command: [Paths.script("audio/music-recognize.sh"), "--status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.musicStatus = JSON.parse(text.trim().split("\n").pop()).summary ?? "";
                } catch (e) {}
            }
        }
    }

    // the last song, and songrec missing, while the page is open
    Timer {
        interval: 5000
        running: page.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: musicStatusProc.running = true
    }

    Section {
        title: "Music recognition (Super+Alt+Shift+M)"
        note: "Needs songrec (sudo pacman -S songrec). It turns the sound into a fingerprint on this machine; only that goes to Shazam, never the audio."

        SettingRow {
            icon: "\u{F147D}"
            title: "Listen now"
            text: page.musicStatus

            ActionButton {
                text: "Listen"
                onClicked: Quickshell.execDetached([Paths.script("audio/music-recognize.sh")])
            }
        }

        SettingRow {
            icon: "\u{F057E}"
            title: "Listen to"
            text: "What the speakers play, or the microphone (a song on another device)."

            below: Chips {
                options: [{ label: "What's playing", value: "desktop", icon: "\u{F057E}" }, { label: "Microphone", value: "mic", icon: "\u{F036C}" }]
                value: Prefs.musicSource
                onPicked: v => Prefs.musicSource = v
            }
        }

        SettingRow {
            icon: "\u{F051B}"
            title: "Give up after"
            text: "It asks Shazam every 3 s and stops at the first match."

            Stepper {
                value: Prefs.musicSeconds
                from: 5
                to: 60
                step: 5
                suffix: " s"
                onStepped: v => Prefs.musicSeconds = v
            }
        }
    }

    // web search: Super+Alt+D (web-search.sh) and Super+D with no app match
    Section {
        title: "Search"

        SettingRow {
            icon: "\u{F059F}"
            title: "Search with"

            below: Chips {
                options: Engines.all.map(e => ({ label: e.label, value: e.id }))
                value: Prefs.searchEngine
                onPicked: v => Prefs.searchEngine = v
            }
        }

        SettingRow {
            icon: "\u{F02D7}"
            title: "Ask which in Super+Alt+D"
            text: "Off: the words go straight to the one above. Either way !g, !ddg, !b, !yt, !gh or !aw before them picks one."

            Toggle {
                checked: Prefs.searchAsk
                onToggled: Prefs.searchAsk = !Prefs.searchAsk
            }
        }

        SettingRow {
            icon: "\u{F0349}"
            title: "Search the web from Super+D"
            text: "When no app matches what you typed, Enter searches for it."

            Toggle {
                checked: Prefs.launcherWeb
                onToggled: Prefs.launcherWeb = !Prefs.launcherWeb
            }
        }
    }

    // the screen picker (RegionOverlay.qml): Super+Shift+A, Super+O, Super+Q
    Section {
        title: "Screen picker (Super+Shift+A)"
        note: "Lens, text (Super+O) and QR (Super+Q) freeze the screen so you can pick from it: drag a box, click a window, or draw a loop. Tab or 1-5 change what a pick does, C switches box and loop, Esc cancels. Only Lens sends anything off the machine: the picture goes to Google."

        SettingRow {
            icon: "\u{F0F03}"
            title: "Pick with"
            text: "A box to drag, or a loop to draw round something."

            below: Chips {
                options: [{ label: "Box", value: false, icon: "\u{F0489}" }, { label: "Loop", value: true, icon: "\u{F0F03}" }]
                value: Prefs.regionCircle
                onPicked: v => Prefs.regionCircle = v
            }
        }

        SettingRow {
            icon: "\u{F01A4}"
            title: "Guide lines"
            text: "Lines across the screen through the pointer, over windows and while you drag too. Off: only over the bare desktop."

            Toggle {
                checked: Prefs.regionGuides
                onToggled: Prefs.regionGuides = !Prefs.regionGuides
            }
        }

        SettingRow {
            icon: "\u{F05C9}"
            title: "Outline"
            text: "How thick the box's edge is. A window under the pointer gets one more."

            Stepper {
                value: Prefs.regionStroke
                from: 1
                to: 8
                suffix: " px"
                onStepped: v => Prefs.regionStroke = v
            }
        }

        SettingRow {
            icon: "\u{F004C}"
            title: "Room round the pick"
            text: "Added on every side of what you pick, so nothing is cut too close. The dim shows it as you point."

            Stepper {
                value: Prefs.regionPadding
                from: 0
                to: 64
                step: 4
                text: value === 0 ? "None" : value + " px"
                onStepped: v => Prefs.regionPadding = v
            }
        }

        SettingRow {
            icon: "\u{F0F82}"
            title: "Outline every window"
            text: "Each window on the screen faintly outlined while you pick, so you can see where they are."

            Toggle {
                checked: Prefs.regionHints
                onToggled: Prefs.regionHints = !Prefs.regionHints
            }
        }
    }

    // the magic pen (magicpen/Pen.qml): search target, browser, own search,
    // Translate language, local model; Ollama's models read on open
    property var penModels: []
    // the pen's targets as they'd be edited (yours, or the built-in list)
    readonly property var penList: MagicTargets.editable(Prefs.magicTargets)
    property string penGroup: "search"
    function penEdit(i, change) {
        const l = penList.slice();
        l[i] = Object.assign({}, l[i], change);
        Prefs.magicTargets = l;
    }
    function penMove(i, by) {
        const l = penList.slice(), j = i + by;
        if (j < 0 || j >= l.length)
            return;
        [l[i], l[j]] = [l[j], l[i]];
        Prefs.magicTargets = l;
    }
    function penRemove(i) {
        const l = penList.slice();
        l.splice(i, 1);
        Prefs.magicTargets = l;
    }

    Process {
        id: penModelList
        command: ["curl", "-s", "--max-time", "3", "http://127.0.0.1:11434/api/tags"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.penModels = (JSON.parse(text).models ?? []).map(m => m.name);
                } catch (e) {
                    page.penModels = [];
                }
            }
        }
    }

    // tesseract's installed language packs (tesseract-data-*), but osd
    property var ocrLangs: []
    readonly property var ocrNames: ({ eng: "English", hin: "Hindi", spa: "Spanish", fra: "French", deu: "German", jpn: "Japanese", kor: "Korean", chi_sim: "Chinese", ara: "Arabic", rus: "Russian", por: "Portuguese", ben: "Bengali", tam: "Tamil", tel: "Telugu", mar: "Marathi", guj: "Gujarati", pan: "Punjabi", urd: "Urdu", ita: "Italian", nld: "Dutch" })

    function ocrName(code) {
        return code.split("+").map(c => ocrNames[c] ?? c).join(" + ");
    }

    Process {
        id: ocrLangList
        command: ["tesseract", "--list-langs"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: page.ocrLangs = text.split("\n").slice(1).map(l => l.trim()).filter(l => /^[a-z_]+$/.test(l) && l !== "osd")
        }
    }

    Section {
        title: "Magic pen (Super+Ctrl+S)"
        note: "Pick anything on screen as the screen picker does (a box, a loop or a click on a window): its words are read (and can be edited) and searched where you pick, or the picture is copied for you to paste. Nothing is sent until you pick a search; Explain and Translate here stay on this machine."

        SettingRow {
            icon: "\u{F0DC9}"
            title: "Enter searches with"

            below: Chips {
                options: MagicTargets.all(Prefs.magicCustomUrl, Prefs.magicTargets).map(t => ({ label: t.label, value: t.id }))
                value: MagicTargets.byId(Prefs.magicTarget, Prefs.magicCustomUrl, Prefs.magicTargets).id
                onPicked: v => Prefs.magicTarget = v
            }
        }

        // targets: order, names, browser; add your own (https, %s); reset
        SettingRow {
            icon: "\u{F0279}"
            title: "Targets"
            text: "The card's searches in order. A name renames it (Enter); ↑ ↓ move it; the browser pill picks where it opens (As set follows Open pages in); × takes it off."

            below: Column {
                width: parent.width
                spacing: 6

                Repeater {
                    model: page.penList

                    Rectangle {
                        id: penRow

                        required property var modelData
                        required property int index

                        width: parent.width
                        height: 40
                        radius: Theme.r(12)
                        color: Look.cardFill
                        border.width: Look.pacman ? 1 : 0
                        border.color: Look.cardBorder

                        TextInput {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.right: penTools.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: penRow.modelData.label
                            font.family: Theme.font
                            font.pixelSize: 13
                            color: Look.text
                            clip: true
                            selectByMouse: true
                            onAccepted: {
                                if (text.trim() !== "")
                                    page.penEdit(penRow.index, { label: text.trim() });
                                focus = false;
                            }
                        }

                        Row {
                            id: penTools

                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: penRow.modelData.group + (penRow.modelData.text ? "" : ", paste")
                                font.pixelSize: 11
                                color: Look.muted
                                rightPadding: 6
                            }
                            ActionButton {
                                text: MagicTargets.openers.find(o => o[0] === (penRow.modelData.opener ?? ""))?.[1] ?? "As set"
                                onClicked: {
                                    const ids = MagicTargets.openers.map(o => o[0]);
                                    page.penEdit(penRow.index, { opener: ids[(ids.indexOf(penRow.modelData.opener ?? "") + 1) % ids.length] });
                                }
                            }
                            ActionButton {
                                text: "↑"
                                visible: penRow.index > 0
                                onClicked: page.penMove(penRow.index, -1)
                            }
                            ActionButton {
                                text: "↓"
                                visible: penRow.index < page.penList.length - 1
                                onClicked: page.penMove(penRow.index, 1)
                            }
                            ActionButton {
                                text: "×"
                                visible: page.penList.length > 1
                                onClicked: page.penRemove(penRow.index)
                            }
                        }
                    }
                }

                // a new one: a name, the address, its group
                Row {
                    width: parent.width
                    spacing: 6

                    Rectangle {
                        width: 150
                        height: 38
                        radius: Theme.r(12)
                        color: penName.activeFocus ? Theme.tileFillHigh : Theme.tileFill

                        TextInput {
                            id: penName
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.font
                            font.pixelSize: 13
                            color: Look.text
                            clip: true

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: penName.text === ""
                                text: "Name"
                                font.pixelSize: 13
                                color: Look.muted
                            }
                        }
                    }
                    Rectangle {
                        width: parent.width - 150 - penAdd.width - 12
                        height: 38
                        radius: Theme.r(12)
                        color: penUrl.activeFocus ? Theme.tileFillHigh : Theme.tileFill
                        border.width: penUrl.text !== "" && MagicTargets.make("x", penUrl.text, "search") === null ? 1 : 0
                        border.color: Theme.error

                        TextInput {
                            id: penUrl
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.font
                            font.pixelSize: 13
                            color: Look.text
                            clip: true

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: penUrl.text === ""
                                text: "https://…?q=%s (without %s: a page to paste into)"
                                font.pixelSize: 13
                                color: Look.muted
                            }
                        }
                    }
                    ActionButton {
                        id: penAdd
                        text: "Add"
                        primary: MagicTargets.make(penName.text, penUrl.text, "search") !== null
                        onClicked: {
                            const t = MagicTargets.make(penName.text, penUrl.text, page.penGroup);
                            if (!t)
                                return;
                            Prefs.magicTargets = MagicTargets.editable(Prefs.magicTargets).concat([t]);
                            penName.text = "";
                            penUrl.text = "";
                        }
                    }
                }
                Chips {
                    options: MagicTargets.groups.map(g => ({ label: "In " + g, value: g }))
                    value: page.penGroup
                    onPicked: v => page.penGroup = v
                }
                ActionButton {
                    visible: Prefs.magicTargets.length > 0
                    text: "Back to the built-in list"
                    onClicked: Prefs.magicTargets = []
                }
            }
        }

        SettingRow {
            icon: "\u{F05B5}"
            title: "Open pages in"
            text: "Popup: a small window of its own (Brave's or Chromium's app window), floating over the rest."

            below: Chips {
                options: [{ label: "Browser", value: "browser" }, { label: "Popup", value: "popup" }]
                value: Prefs.magicOpen
                onPicked: v => Prefs.magicOpen = v
            }
        }

        SettingRow {
            icon: "\u{F0349}"
            title: "Your own search"
            text: "An https address with %s where the words go, e.g. https://duckduckgo.com/?q=%s"

            below: Rectangle {
                width: parent.width
                height: 38
                radius: Theme.r(12)
                color: custom.activeFocus ? Theme.tileFillHigh : Theme.tileFill
                border.width: custom.activeFocus || (custom.text !== "" && !page.customOk) ? 1 : 0
                border.color: custom.text !== "" && !page.customOk ? Theme.error : Look.accent

                TextInput {
                    id: custom

                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    text: Prefs.magicCustomUrl
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Look.text
                    clip: true
                    // Saved once it's a valid address (or emptied).
                    onTextChanged: {
                        if (text === "" || MagicTargets.custom(text))
                            Prefs.magicCustomUrl = text;
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F02DA}"
            title: "Keep a history"
            text: Prefs.magicHistory
                ? (PenHistory.items.length ? "The last searches (the words and where they went; never the pictures). A click searches again with the default. Turning it off clears it." : "Nothing searched since it was turned on.")
                : "Off: nothing is kept. On: the last 30 searches' words and where they went, on this machine only."

            Toggle {
                checked: Prefs.magicHistory
                onToggled: Prefs.magicHistory = !Prefs.magicHistory
            }

            below: Column {
                visible: Prefs.magicHistory && PenHistory.items.length > 0
                width: parent.width
                spacing: 4

                Repeater {
                    model: PenHistory.items.slice(0, 10)

                    Rectangle {
                        id: hist

                        required property var modelData

                        width: parent.width
                        height: 34
                        radius: Theme.r(10)
                        color: histArea.containsMouse ? Theme.tileFillHigh : Look.cardFill

                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.right: histWhere.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: hist.modelData.words
                            elide: Text.ElideRight
                            font.pixelSize: 12
                        }
                        Label {
                            id: histWhere
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: hist.modelData.where
                            font.pixelSize: 11
                            color: Look.muted
                        }
                        MouseArea {
                            id: histArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const t = MagicTargets.byId(Prefs.magicTarget, Prefs.magicCustomUrl, Prefs.magicTargets);
                                const url = MagicTargets.addressFor(t, hist.modelData.words, Prefs.magicTranslateTo);
                                if (url !== "")
                                    Qt.openUrlExternally(url);
                            }
                        }
                    }
                }
                ActionButton {
                    text: "Clear"
                    onClicked: PenHistory.clear()
                }
            }
        }

        SettingRow {
            icon: "\u{F05CA}"
            title: "Translate into"
            text: "For Google Translate, and for Translate here."

            below: Chips {
                options: MagicTargets.languages.map(l => ({ label: l[1], value: l[0] }))
                value: Prefs.magicTranslateTo
                onPicked: v => Prefs.magicTranslateTo = v
            }
        }

        SettingRow {
            icon: "\u{F0674}"
            title: "Explain and Translate here with"
            text: page.penModels.length > 0
                ? "A model of Ollama's, on this machine: nothing leaves it. One that sees pictures (gemma3, llava, qwen2.5vl) also gets the pick itself."
                : "Ollama has no model, or isn't running. To set it up: sudo systemctl enable --now ollama, then ollama pull gemma3:4b (about 3 GB; it sees pictures too)."

            below: Chips {
                visible: page.penModels.length > 0
                options: [{ label: "The first one", value: "" }].concat(page.penModels.map(n => ({ label: n, value: n })))
                value: page.penModels.includes(Prefs.magicModel) ? Prefs.magicModel : ""
                onPicked: v => Prefs.magicModel = v
            }
        }

        SettingRow {
            icon: "\u{F113A}"
            title: "Read words in"
            text: page.ocrLangs.length > 1
                ? "The languages tesseract reads the pick in. Two at once is slower, so pick only what you read."
                : "Only English is installed. More: sudo pacman -S tesseract-data-hin (Hindi), tesseract-data-jpn, and so on."

            below: Chips {
                visible: page.ocrLangs.length > 1
                // each pack alone, then English with each of the others
                options: page.ocrLangs.map(l => ({ label: page.ocrName(l), value: l }))
                    .concat(page.ocrLangs.includes("eng") ? page.ocrLangs.filter(l => l !== "eng").map(l => ({ label: page.ocrName("eng+" + l), value: "eng+" + l })) : [])
                value: Prefs.magicOcrLangs
                onPicked: v => Prefs.magicOcrLangs = v
            }
        }
    }

    // weather (services/Weather.qml, weather.sh): place (city, point or here),
    // how often, details in the clock card. Always °C.
    Section {
        title: "Weather"
        note: "From wttr.in (the air quality from Open-Meteo), in °C, fetched again as often as below, or when the place changes."

        SettingRow {
            id: placeRow

            // the coordinates as typed, if they don't read as a point
            property string pointError: ""

            // the place found for Where I am, said plainly
            readonly property string hereText: {
                const h = Weather.here;
                const near = Weather.data?.nearest_area?.[0]?.areaName?.[0]?.value ?? "";
                if (!h)
                    return "Found from the Wi-Fi networks round the laptop (only their hardware addresses and strengths, never their names), which beaconDB (beacondb.net, an open location service) turns into a point. Looking…";
                const km = h.accuracy >= 1000 ? Math.round(h.accuracy / 1000) + " km" : Math.max(10, Math.round(h.accuracy / 10) * 10) + " m";
                return (h.byIp ? "Only from your IP, to about " + km + ": beaconDB doesn't know the " + (h.networks > 0 ? h.networks + " Wi-Fi networks" : "Wi-Fi networks (none seen)") + " round here yet."
                    : "From " + h.networks + " Wi-Fi networks round you, to about " + km + ".")
                    + (near ? " Now: " + near + "." : "") + " Your networks' addresses go to beaconDB each time the weather is fetched; never in offline mode.";
            }

            icon: Prefs.weatherHere ? "\u{F16C1}" : "\u{F0590}"
            title: Prefs.weatherHere ? "Where I am" : Prefs.weatherByPoint ? "Coordinates" : "City"
            text: Prefs.weatherHere ? placeRow.hereText
                : Prefs.weatherByPoint
                ? (placeRow.pointError !== "" ? placeRow.pointError : "Latitude, longitude, as Google Maps copies them (19.0771, 72.9986). wttr.in names the nearest place it knows" + (Weather.data?.nearest_area?.[0]?.areaName?.[0]?.value ? ": now " + Weather.data.nearest_area[0].areaName[0].value + "." : "."))
                : "A city, an airport code, or ~ and a landmark (~Eiffel Tower). Empty: wttr.in's guess from your IP" + (Weather.place && !Prefs.weatherCity ? ", now " + Weather.place + "." : ".")

            below: Column {
                width: parent ? parent.width : 300
                spacing: 10

                // a place name (default), a point, or here (by Wi-Fi; after end-4)
                Chips {
                    options: [{ label: "Place name", value: "city" }, { label: "Coordinates", value: "point" }, { label: "Where I am", value: "here" }]
                    value: Prefs.weatherHere ? "here" : Prefs.weatherByPoint ? "point" : "city"
                    onPicked: v => {
                        Prefs.weatherHere = v === "here";
                        if (v !== "here")
                            Prefs.weatherByPoint = v === "point";
                    }
                }

                TextField {
                    visible: !Prefs.weatherByPoint && !Prefs.weatherHere
                    text: Prefs.weatherCity
                    placeholder: "Your IP's guess"
                    saveButton: true
                    onEdited: t => {
                        // saved unchanged: refetch (wttr.in only if over 15 min old)
                        if (t === Prefs.weatherCity)
                            Weather.refresh();
                        Prefs.weatherCity = t;
                    }
                }

                TextField {
                    visible: Prefs.weatherByPoint && !Prefs.weatherHere
                    text: Prefs.weatherLat !== "" || Prefs.weatherLon !== "" ? Prefs.weatherLat + ", " + Prefs.weatherLon : ""
                    placeholder: "19.0771, 72.9986"
                    mono: true
                    saveButton: true
                    onEdited: t => {
                        const m = /^\s*(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)\s*$/.exec(t);
                        const la = m ? Number(m[1]) : NaN, lo = m ? Number(m[2]) : NaN;
                        if (!m || Math.abs(la) > 90 || Math.abs(lo) > 180) {
                            placeRow.pointError = "That isn't a point: two numbers, latitude (−90 to 90), then longitude (−180 to 180), like 19.0771, 72.9986.";
                            return;
                        }
                        placeRow.pointError = "";
                        if (m[1] === Prefs.weatherLat && m[2] === Prefs.weatherLon)
                            Weather.refresh();
                        Prefs.weatherLat = m[1];
                        Prefs.weatherLon = m[2];
                    }
                }
            }
        }

        // after end-4's: how often it's fetched again
        SettingRow {
            icon: "\u{F0450}"
            title: "Refresh every"

            below: Chips {
                options: [{ label: "15 min", value: 15 }, { label: "30 min", value: 30 }, { label: "1 h", value: 60 }, { label: "2 h", value: 120 }]
                value: Prefs.weatherMinutes
                onPicked: v => Prefs.weatherMinutes = v
            }
        }

        SettingRow {
            icon: "\u{F11D9}"
            title: "Details"
            text: "On the onmeds, Aluminium and Pacman looks: the clock's card shows UV, wind, rain, humidity, visibility, pressure, sunrise and sunset (after end-4's weather popup) in place of the weather now and the next two days. A tap on the weather there flips this too."

            Toggle {
                checked: Prefs.weatherDetails
                onToggled: Prefs.weatherDetails = !Prefs.weatherDetails
            }
        }

        SettingRow {
            icon: "\u{F0A71}"
            title: "Air quality"
            text: "The AQI beside the weather, from the fine dust in the air (PM2.5 and PM10, Open-Meteo's, for the same place; no key). India's scale in India (Good to Severe, a day's mean), the US one elsewhere."

            Toggle {
                checked: Prefs.airQuality
                onToggled: Prefs.airQuality = !Prefs.airQuality
            }
        }

        SettingRow {
            visible: Prefs.airQuality
            icon: "\u{F0026}"
            title: "Warn when the air is very poor"
            text: "A notification when it turns Very poor or Severe (Very unhealthy or Hazardous on the US scale): keep the windows shut, a mask outside. Once a day, and again if it gets worse."

            Toggle {
                checked: Prefs.airWarn
                onToggled: Prefs.airWarn = !Prefs.airWarn
            }
        }
    }

    // Timeworld: the clock card's first tab (cards/TimeworldPage.qml)
    Section {
        title: "Timeworld"
        note: "The clock card's first tab: the time here and in your cities."

        SettingRow {
            icon: "\u{F0954}"
            title: "Seconds"
            text: "The big clock shows the seconds too; the cities' times stay hours and minutes (and none while you plan a call: a time picked on the slider has none). The bar's own: Settings → Appearance."

            Toggle {
                checked: Prefs.clockSecondsWorld
                onToggled: Prefs.clockSecondsWorld = !Prefs.clockSecondsWorld
            }
        }
    }

    // What the Anime tab calls itself to Danbooru (services/Booru.qml: agent).
    Section {
        title: "Networking"
        note: "Danbooru's Cloudflare check turns away anything that claims to be a browser without being one, and anything with no name. A plain app name has been getting through; some connections are challenged whatever they send, and then Danbooru stays out of reach. The other sites aren't told this."

        SettingRow {
            icon: "\u{F05A9}"
            title: "User agent"
            text: "The name the Anime tab gives Danbooru. Empty: auchlinux/1.0."

            below: TextField {
                text: Prefs.userAgent
                placeholder: "auchlinux/1.0"
                mono: true
                onEdited: t => Prefs.userAgent = t
            }
        }
    }

    // Bluetooth pairing (services/BtAgent.qml, hypr/scripts/network/bt-agent.py).
    Section {
        title: "Bluetooth"

        SettingRow {
            icon: "\u{F00AF}"
            title: "Pairing asks here"
            text: !Prefs.btPairInShell ? "Off: blueman's dialogs ask instead."
                : BtAgent.ready ? "A card in the corner asks: the code to compare, a PIN to type, a device that wants to connect."
                : BtAgent.error !== "" ? "Couldn't start: " + BtAgent.error
                : "Starting…"

            Toggle {
                checked: Prefs.btPairInShell
                onToggled: Prefs.btPairInShell = !Prefs.btPairInShell
            }
        }
    }

    // system stats (services/SysStats.qml): read only while shown
    Section {
        title: "Resources"

        SettingRow {
            icon: "\u{F0EE0}"
            title: "Update every"
            text: "While the stats card or a desktop widget's gauge is showing; nothing is read otherwise."

            Stepper {
                value: Prefs.statsInterval
                from: 1
                to: 10
                suffix: " s"
                onStepped: v => Prefs.statsInterval = v
            }
        }
    }

    // save folders (Prefs.*Dir, "" = default), read by the scripts too
    Section {
        title: "Save paths"
        note: "Empty: the folder shown greyed. A folder that isn't there yet is made on the first save."

        Repeater {
            model: [
                { key: "wallpaperDir", icon: "\u{F0E09}", title: "Wallpapers", text: "What the picker (Super+Shift+W) shows, and where the Anime tab's and random wallpapers go (its anime/ folder).", fallback: Paths.home + "/Pictures/wallpapers" },
                { key: "screenshotDir", icon: "\u{F0104}", title: "Screenshots", text: "Where a screenshot goes when you save it (satty's Save, the snip card's Save): Print, Super+P and the capture card copy it to the clipboard and save nothing by themselves.", fallback: Paths.home + "/Pictures/Screenshots" },
                { key: "recordingDir", icon: "\u{F0A1C}", title: "Screen recordings", text: "Super+Alt+R and the capture card.", fallback: Paths.home + "/Videos/Recordings" },
                { key: "animeSaveDir", icon: "\u{F01DA}", title: "Anime tab saves", text: "A picture's Save in the Anime tab (Set as wallpaper goes to the wallpapers' anime/).", fallback: Paths.home + "/Pictures/booru" },
                { key: "drawingDir", icon: "\u{F0F49}", title: "Drawings", text: "The draw card's Save.", fallback: Paths.home + "/Pictures" },
                { key: "webcamDir", icon: "\u{F0567}", title: "Webcam snapshots", text: "The webcam's snap.", fallback: Paths.home + "/Pictures" }
            ]

            delegate: SettingRow {
                id: savePath

                required property var modelData

                icon: modelData.icon
                title: modelData.title
                text: modelData.text

                below: PathField {
                    path: Prefs[savePath.modelData.key]
                    fallback: savePath.modelData.fallback
                    onPicked: p => Prefs[savePath.modelData.key] = p
                }
            }
        }
    }

    // A folder, typed (~ ok) or chosen: `path` ("" = `fallback`, greyed);
    // `picked` gives a full path, or "" when emptied.
    component PathField: Row {
        id: root

        property string path
        property string fallback

        signal picked(string path)

        function tilde(p) {
            return p.startsWith(Paths.home) ? "~" + p.slice(Paths.home.length) : p;
        }

        // "~/x" and "x" are both under home; no slash at the end
        function full(t) {
            t = t.trim().replace(/\/+$/, "");
            if (t === "" || t === "~")
                return t === "~" ? Paths.home : "";
            return t.startsWith("~/") ? Paths.home + t.slice(1) : t.startsWith("/") ? t : Paths.home + "/" + t;
        }

        width: parent ? parent.width : 400
        spacing: 8

        TextField {
            width: root.width - choose.width - root.spacing
            text: root.tilde(root.path)
            placeholder: root.tilde(root.fallback)
            onEdited: t => root.picked(root.full(t))
        }

        ActionButton {
            id: choose
            anchors.verticalCenter: parent.verticalCenter
            text: "Choose…"
            onClicked: dialog.open()
        }

        FolderDialog {
            id: dialog
            currentFolder: "file://" + (root.path || root.fallback)
            onAccepted: root.picked(decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, "")))
        }
    }
}
