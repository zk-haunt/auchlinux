import QtQuick
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets

// Settings → Terminal (kitty):
//   Prompt      prompt style (Super+Alt+T cycles)
//   Window      font, size, opacity, padding, cursor (term-config.sh)
//   Background  blurred picture and a corner one (term-bg.sh)
//   Fastfetch   looks (after simple-fastfetch-theme-manager and Fastfetch
//               Designer): preview, use, copy, edit logo, colours, modules and
//               labels; export/import (commands stripped). fastfetch-manager.sh
SettingsPage {
    id: page

    property bool shown: false
    // --json: { current, looks: [{ name, mine }] }
    property var list: ({})
    // the looks with a repo copy to reset to (fastfetch-manager.sh --resettable)
    property var resettable: []
    // the look being shown and edited
    property string pick: ""
    // --look: { name, mine, logo, image, colours, separator, modules, html }
    property var look: ({})
    property var pictures: []
    property var moduleTypes: []
    property string addFilter: ""
    property string message: ""
    property bool deleteArmed: false
    // the line whose label and colour are open to change (-1: none)
    property int lineEdit: -1
    // a line colour as the preview's terminal colours show it
    function colourOf(c) {
        const names = { black: "#45475a", red: "#f38ba8", green: "#a6e3a1", yellow: "#f9e2af", blue: "#89b4fa", magenta: "#f5c2e7", cyan: "#94e2d5", white: "#bac2de", bright_black: "#585b70" };
        return /^#/.test(c) ? c : names[c.replace(/^bright_(?!black)/, "")] ?? Look.muted;
    }
    // a few icons to offer for a line (Nerd Font, as the looks use)
    function iconsFor(type) {
        const m = { os: ["\u{F08C7}", "\u{F303}"], kernel: ["\u{F033D}", "\u{F17C}"], wm: ["\u{F10AC}", "\u{F05AF}"], de: ["\u{F10AC}"],
            uptime: ["\u{F0150}", "\u{F051F}"], packages: ["\u{F03D6}", "\u{F03D3}"], shell: ["\u{F018D}", "\u{F489}"], terminal: ["\u{F018D}", "\u{F120}"],
            cpu: ["\u{F0EE0}", "\u{F4BC}"], gpu: ["\u{F08AE}", "\u{F0379}"], memory: ["\u{F035B}", "\u{F061A}"], swap: ["\u{F04E1}"], disk: ["\u{F02CA}", "\u{F01BC}"],
            battery: ["\u{F0079}", "\u{F12A3}"], host: ["\u{F0322}", "\u{F109}"], display: ["\u{F0379}"], locale: ["\u{F01E7}"], localip: ["\u{F0A60}"],
            font: ["\u{F0B34}"], theme: ["\u{F03D8}"], icons: ["\u{F003B}"], weather: ["\u{F0590}"], media: ["\u{F075A}"], datetime: ["\u{F00F0}"] };
        return m[type.toLowerCase()] ?? [];
    }

    readonly property string manager: Paths.script("look/fastfetch-manager.sh")
    // term-config.sh --json: { style, styles, set, style_values, fonts }
    property var term: ({})
    property string termMsg: ""

    function termDo(args) {
        termJob.command = [Paths.script("look/term-config.sh")].concat(args);
        termJob.running = true;
    }

    // a Window setting: what's set here, else the prompt style's own
    function termValue(key) {
        return (page.term.set ?? {})[key] ?? (page.term.style_values ?? {})[key] ?? "";
    }

    // pick VALUE for KEY; the prompt style's own value just unsets it
    function termPick(key, value) {
        const own = (page.term.style_values ?? {})[key] ?? "";
        if (String(value) === "" || (String(value) === String(own) && !((page.term.set ?? {})[key])))
            page.termDo(["unset", key]);
        else
            page.termDo(["set", key, String(value)]);
    }

    Process {
        id: readTerm
        command: [Paths.script("look/term-config.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.term = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: termJob
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    page.termMsg = r.ok ? "" : r.msg;
                } catch (e) {}
            }
        }
        onExited: readTerm.running = true
    }
    // term-bg.sh --json: { on, picture, image, dim, blur }
    property var bg: ({})
    property bool bgBusy: false
    property string bgMsg: ""
    // how many wallpapers the strip shows (more on "More")
    property int bgShown: 24
    readonly property var bgPictures: Wallpapers.files.filter(f => !Wallpapers.isVideo(f) && f !== Wallpapers.current)
    readonly property var looks: list.looks ?? []
    readonly property var presets: [
        { label: "The terminal's", value: ["", "", "", ""] },
        { label: "Gruvbox", value: ["#fabd2f", "#fb4934", "#ebdbb2", "#928374"] },
        { label: "Catppuccin", value: ["#cba6f7", "#89b4fa", "#cdd6f4", "#6c7086"] },
        { label: "Nord", value: ["#88c0d0", "#81a1c1", "#eceff4", "#4c566a"] },
        { label: "Rosé Pine", value: ["#c4a7e7", "#ebbcba", "#e0def4", "#6e6a86"] },
        { label: "Tokyo Night", value: ["#7aa2f7", "#bb9af7", "#c0caf5", "#565f89"] },
        { label: "Monochrome", value: ["#ffffff", "#ffffff", "#bdbdbd", "#666666"] }
    ]
    readonly property var colours: look.colours ?? {}
    readonly property var logo: typeof look.logo === "object" && look.logo !== null ? look.logo : ({})
    readonly property string logoKind: look.image ? "picture" : logo.type === "file" && String(logo.source ?? "").endsWith("/dots.txt") ? "dots" : logo.type === "small" ? "small" : logo.type === "none" ? "none" : "distro"

    title: "Terminal"
    subtitle: "kitty and what it starts with: the prompt, the font and window, a picture behind it, and fastfetch's looks."

    onShownChanged: if (shown) {
        readTerm.running = true;
        readBg.running = true;
        readList.running = true;
        readPictures.running = true;
        if (moduleTypes.length === 0)
            readTypes.running = true;
    }

    function show(name) {
        if (name !== pick)
            lineEdit = -1;
        pick = name;
        deleteArmed = false;
        readLook.command = [manager, "--look", name];
        readLook.running = true;
    }

    // An edit: the script copies a repo look first; then show what it became.
    function edit(op, args) {
        if (pick === "")
            return;
        doEdit.command = [manager, "--do", op, pick].concat(args ?? []);
        doEdit.running = true;
    }

    // the terminal's background: term-bg.sh does it, then it's read again
    function bgDo(args) {
        if (bgBusy)
            return;
        bgBusy = true;
        bgMsg = "";
        bgJob.command = [Paths.script("look/term-bg.sh")].concat(args);
        bgJob.running = true;
    }

    Process {
        id: readBg
        command: [Paths.script("look/term-bg.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.bg = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: bgJob
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    page.bgMsg = r.ok ? "" : r.msg;
                } catch (e) {}
            }
        }
        onExited: {
            page.bgBusy = false;
            readBg.running = true;
        }
    }

    function run(args) {
        doOther.command = [manager].concat(args);
        doOther.running = true;
    }

    Process {
        id: readResettable
        running: true
        command: [page.manager, "--resettable"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.resettable = JSON.parse(text).looks ?? [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: readList
        command: [page.manager, "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.list = JSON.parse(text);
                } catch (e) {
                    return;
                }
                const names = page.looks.map(l => l.name);
                if (!names.includes(page.pick))
                    page.show(page.list.current && names.includes(page.list.current) ? page.list.current : (names[0] ?? ""));
            }
        }
    }

    Process {
        id: readLook
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.ok)
                        page.look = d;
                } catch (e) {}
            }
        }
    }

    Process {
        id: readPictures
        command: [page.manager, "--pictures"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.pictures = JSON.parse(text).pictures ?? [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: readTypes
        command: [page.manager, "--module-types"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.moduleTypes = JSON.parse(text).types ?? [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: doEdit
        stdout: StdioCollector {
            onStreamFinished: {
                let d = {};
                try {
                    d = JSON.parse(text);
                } catch (e) {}
                page.show(d.name || page.pick);
            }
        }
    }

    Process {
        id: doOther
        stdout: StdioCollector {
            onStreamFinished: {
                let d = {};
                try {
                    d = JSON.parse(text);
                } catch (e) {}
                readList.running = true;
                readPictures.running = true;
                if (d.ok === false && d.error)
                    page.message = "Couldn't: " + d.error + ".";
                else if (d.file)
                    page.message = "Saved as " + d.file.replace(Paths.home, "~") + ": one file with the look and its picture; Import on another install adds it.";
                else if (d.removed !== undefined)
                    page.message = "Imported as " + d.name + (d.removed ? ". " + d.removed + " command line" + (d.removed > 1 ? "s were" : " was") + " taken out: such a line runs a shell command every time a terminal opens, so an imported look never keeps one (add it back by hand only if you trust it)." : ".");
                if (d.name)
                    page.show(d.name);
                else if (d.path)
                    page.edit("logo", ["image", d.path.replace(Paths.home, "~")]);
                else if (page.pick !== "")
                    page.show(page.pick);
            }
        }
    }

    // a look exported here (or on another install): fastfetch-look-NAME.tar.gz
    FileDialog {
        id: lookFile

        title: "A fastfetch look (.tar.gz)"
        currentFolder: "file://" + Paths.home + "/Downloads"
        nameFilters: ["Fastfetch looks (*.tar.gz *.tgz)"]
        onAccepted: page.run(["--import", decodeURIComponent(String(selectedFile).replace(/^file:\/\//, ""))])
    }

    // ── The prompt ────────────────────────────────────────────────────────
    Section {
        title: "Prompt"
        note: page.termMsg !== "" ? page.termMsg : "Each prompt style brings its own kitty look (font, see-through) and fastfetch; Super+Alt+T goes through them. Window below changes any of that for all of them."

        SettingRow {
            icon: "\u{F018D}"
            title: "Prompt style"
            text: ((page.term.styles ?? []).find(x => x.name === page.term.style) ?? {}).about ?? ""

            below: Chips {
                options: (page.term.styles ?? []).map(x => ({ label: x.label, value: x.name }))
                value: page.term.style ?? ""
                onPicked: v => page.termDo(["style", v])
            }
        }
    }

    // ── The window (kitty) ────────────────────────────────────────────────
    Section {
        title: "Window"
        note: "Over the prompt style's own settings, in every style; the first chip is the style's own. Open terminals change at once."

        SettingRow {
            icon: "\u{F0B34}"
            title: "Font"
            text: page.termValue("font_family")

            below: Chips {
                options: [{ label: "The style's", value: "" }].concat((page.term.fonts ?? []).map(f => ({ label: f.replace(" Nerd Font Mono", ""), value: f })))
                value: (page.term.set ?? {}).font_family ?? ""
                onPicked: v => page.termPick("font_family", v)
            }
        }

        SettingRow {
            icon: "\u{F0284}"
            title: "Font size"
            text: page.termValue("font_size")

            below: Chips {
                options: [{ label: "The style's", value: "" }, { label: "10", value: "10" }, { label: "11", value: "11" }, { label: "12", value: "12" }, { label: "13", value: "13" }, { label: "14", value: "14" }, { label: "16", value: "16" }]
                value: (page.term.set ?? {}).font_size ?? ""
                onPicked: v => page.termPick("font_size", v)
            }
        }

        SettingRow {
            icon: "\u{F05CC}"
            title: "See-through"
            text: "How much of what's behind shows through (with a background picture: how much of the picture)."

            below: Chips {
                options: [{ label: "The style's", value: "" }, { label: "Solid", value: "1.0" }, { label: "A little", value: "0.92" }, { label: "Some", value: "0.85" }, { label: "Much", value: "0.75" }]
                value: (page.term.set ?? {}).background_opacity ?? ""
                onPicked: v => page.termPick("background_opacity", v)
            }
        }

        SettingRow {
            icon: "\u{F0293}"
            title: "Space around the text"

            below: Chips {
                options: [{ label: "The style's", value: "" }, { label: "None", value: "0" }, { label: "Small", value: "6" }, { label: "Medium", value: "12" }, { label: "Large", value: "20" }]
                value: (page.term.set ?? {}).window_padding_width ?? ""
                onPicked: v => page.termPick("window_padding_width", v)
            }
        }

        SettingRow {
            icon: "\u{F01C0}"
            title: "Cursor"

            below: Column {
                width: parent.width
                spacing: 8

                Chips {
                    options: [{ label: "The style's", value: "" }, { label: "Line", value: "beam" }, { label: "Block", value: "block" }, { label: "Underline", value: "underline" }]
                    value: (page.term.set ?? {}).cursor_shape ?? ""
                    onPicked: v => page.termPick("cursor_shape", v)
                }

                Chips {
                    options: [{ label: "The style's trail", value: "" }, { label: "A trail when it jumps", value: "1" }, { label: "No trail", value: "0" }]
                    value: (page.term.set ?? {}).cursor_trail ?? ""
                    onPicked: v => page.termPick("cursor_trail", v)
                }

                // how long the trail takes to catch up (cursor_trail_decay)
                Chips {
                    visible: page.termValue("cursor_trail") !== "0"
                    options: [{ label: "The style's speed", value: "" }, { label: "Quick", value: "0.1 0.4" }, { label: "Medium", value: "0.1 0.45" }, { label: "Slow", value: "0.15 0.6" }]
                    value: (page.term.set ?? {}).cursor_trail_decay ?? ""
                    onPicked: v => page.termPick("cursor_trail_decay", v)
                }
            }
        }
    }

    // ── The terminal's background ─────────────────────────────────────────
    Section {
        title: "Background"
        note: page.bgMsg !== "" ? page.bgMsg : "A picture behind the text in every kitty window, blurred, and never the one on the desktop; open terminals change at once. The corner picture is one of Fastfetch's pictures (fastfetch/pngs and the ones you add); each terminal shows it from its next prompt."

        SettingRow {
            icon: "\u{F0976}"
            title: "A picture behind the terminal"
            text: page.bg.on ? Wallpapers.name(page.bg.picture ?? "") : "Off: the terminal's own colour"

            Row {
                spacing: 8

                ActionButton {
                    visible: page.bg.on === true
                    icon: "\u{F049D}"
                    text: "Shuffle"
                    onClicked: page.bgDo(["shuffle"])
                }

                Toggle {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: page.bg.on === true
                    onToggled: page.bgDo([page.bg.on ? "off" : "shuffle"])
                }
            }
        }

        // the wallpapers to pick from (the one on the desktop left out)
        Column {
            visible: page.bg.on === true
            width: parent.width
            spacing: 8

            Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: page.bgPictures.slice(0, page.bgShown)

                    Rectangle {
                        id: bgPic

                        required property string modelData
                        readonly property bool chosen: page.bg.picture === modelData

                        width: 112
                        height: 70
                        radius: 12
                        color: Theme.tileFill
                        border.width: chosen ? 2 : 0
                        border.color: Look.accent
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: bgPic.chosen ? 3 : 0
                            source: Wallpapers.thumb(bgPic.modelData)
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 224
                            asynchronous: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.bgDo(["set", bgPic.modelData])
                        }
                    }
                }
            }

            ActionButton {
                visible: page.bgPictures.length > page.bgShown
                text: "More (" + (page.bgPictures.length - page.bgShown) + ")"
                onClicked: page.bgShown += 48
            }
        }

        SettingRow {
            visible: page.bg.on === true
            icon: "\u{F00DF}"
            title: "Dim"
            text: "How much of the terminal's colour lies over the picture: more is easier to read."

            below: Chips {
                options: [{ label: "Light", value: 35 }, { label: "Medium", value: 55 }, { label: "Strong", value: 70 }, { label: "Faint picture", value: 82 }]
                value: page.bg.dim ?? 55
                onPicked: v => page.bgDo(["dim", String(v)])
            }
        }

        SettingRow {
            visible: page.bg.on === true
            icon: "\u{F00B5}"
            title: "Blur"

            below: Chips {
                options: [{ label: "Soft", value: "soft" }, { label: "Strong", value: "strong" }, { label: "None", value: "none" }]
                value: page.bg.blur ?? "soft"
                onPicked: v => page.bgDo(["blur", v])
            }
        }

        // a picture in the bottom-right corner (zsh/conf.d/70-kitty-corner.zsh)
        SettingRow {
            icon: "\u{F02E9}"
            title: "A picture in the bottom-right corner"
            text: page.bg.corner ? Wallpapers.name(page.bg.corner) + ": under the text, back in its corner at every prompt" : "Off"

            Toggle {
                checked: !!page.bg.corner
                onToggled: {
                    if (page.bg.corner)
                        page.bgDo(["corner", "off"]);
                    else {
                        const pics = page.pictures;
                        const first = pics.find(p => p.endsWith("/emilia.png")) ?? pics[0];
                        if (first)
                            page.bgDo(["corner", first]);
                    }
                }
            }
        }

        Flow {
            visible: !!page.bg.corner
            width: parent.width
            spacing: 8

            Repeater {
                model: page.pictures

                Rectangle {
                    id: cornerPic

                    required property string modelData
                    readonly property bool chosen: page.bg.corner === modelData

                    width: 74
                    height: 74
                    radius: 12
                    color: Theme.tileFill
                    border.width: chosen ? 2 : 0
                    border.color: Look.accent
                    clip: true

                    Image {
                        anchors.fill: parent
                        anchors.margins: 6
                        source: "file://" + cornerPic.modelData
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 140
                        asynchronous: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.bgDo(["corner", cornerPic.modelData])
                    }
                }
            }
        }

        SettingRow {
            visible: !!page.bg.corner
            icon: "\u{F0A4D}"
            title: "Its size"
            text: "In lines of the terminal. A window too small for it goes without."

            below: Chips {
                options: [{ label: "Small", value: 10 }, { label: "Medium", value: 14 }, { label: "Large", value: 20 }]
                value: page.bg.cornerRows ?? 14
                onPicked: v => page.bgDo(["corner-size", String(v)])
            }
        }
    }

    // ── The looks ─────────────────────────────────────────────────────────
    Section {
        title: "Fastfetch"
        note: page.message !== "" ? page.message : "A change here changes the look itself; Make a copy keeps the one you start from as it is."

        SettingRow {
            icon: "\u{F08C7}"
            title: "In use: " + (page.list.current || "none")

            below: Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: page.looks

                    Choice {
                        required property var modelData
                        text: modelData.name + (modelData.name === page.list.current ? "  ·  in use" : "")
                        selected: modelData.name === page.pick
                        onClicked: page.show(modelData.name)
                    }
                }
            }
        }

        // the picked look, in colour
        Rectangle {
            width: parent.width
            height: Math.max(previewText.implicitHeight, previewImage.visible ? previewImage.height : 0) + 32
            radius: Theme.r(16)
            color: "#101014"
            clip: true

            Image {
                id: previewImage
                x: 16
                y: 16
                visible: (page.look.image ?? "") !== ""
                width: visible ? 150 : 0
                height: visible ? Math.min(220, implicitHeight * width / Math.max(1, implicitWidth)) : 0
                source: visible ? "file://" + page.look.image : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                sourceSize.width: 300
            }

            Text {
                id: previewText
                anchors.left: previewImage.right
                anchors.leftMargin: previewImage.visible ? 18 : 16
                anchors.right: parent.right
                anchors.rightMargin: 12
                y: 16
                // the script makes this from fastfetch's colours, every character escaped
                text: page.look.html ?? ""
                textFormat: Text.RichText
                font.family: Theme.monoFont
                font.pixelSize: 11
                wrapMode: Text.NoWrap
                clip: true
            }
        }

        Flow {
            width: parent.width
            spacing: 6

            ActionButton {
                icon: "\u{F012C}"
                text: "Use it"
                primary: true
                visible: page.pick !== "" && page.pick !== page.list.current
                onClicked: page.run(["--use", page.pick])
            }

            // the repo's version of the picked look again (its edits undone)
            ActionButton {
                icon: "\u{F0453}"
                text: "Reset to the repo's"
                visible: page.pick !== "" && page.resettable.includes(page.pick)
                onClicked: page.run(["--reset", page.pick])
            }

            // the desktop style's own look again (a pick made on it is forgotten)
            ActionButton {
                icon: "\u{F0450}"
                text: "Back to " + (page.list.desktop || "this style") + "'s own (" + page.list.own + ")"
                visible: !!page.list.own && page.list.own !== page.list.current
                onClicked: page.run(["--own"])
            }

            ActionButton {
                icon: "\u{F018F}"
                text: "Make a copy"
                onClicked: copyName.visible = !copyName.visible
            }

            ActionButton {
                icon: "\u{F0207}"
                text: "Export"
                visible: page.pick !== ""
                onClicked: page.run(["--export", page.pick])
            }

            ActionButton {
                icon: "\u{F02FA}"
                text: "Import…"
                onClicked: lookFile.open()
            }

            ActionButton {
                icon: "\u{F0CB6}"
                text: "Rename"
                visible: !!page.look.mine
                onClicked: renameTo.visible = !renameTo.visible
            }

            ActionButton {
                icon: "\u{F09E7}"
                text: page.deleteArmed ? "Click again to delete" : "Delete"
                visible: !!page.look.mine && page.pick !== page.list.current
                onClicked: {
                    if (!page.deleteArmed) {
                        page.deleteArmed = true;
                        return;
                    }
                    page.deleteArmed = false;
                    page.run(["--delete", page.pick]);
                    page.pick = "";
                }
            }
        }

        TextField {
            id: copyName
            visible: false
            placeholder: "Name for the copy (it becomes user-<name>), then Enter"
            onEdited: t => {
                if (/^[A-Za-z0-9_-]+$/.test(t)) {
                    page.run(["--new", page.pick, t]);
                    clear();
                    visible = false;
                }
            }
        }

        TextField {
            id: renameTo
            visible: false
            placeholder: "New name (it stays user-<name>), then Enter"
            onEdited: t => {
                if (/^[A-Za-z0-9_-]+$/.test(t)) {
                    page.run(["--rename", page.pick, t]);
                    clear();
                    visible = false;
                }
            }
        }
    }

    // ── The logo ──────────────────────────────────────────────────────────
    Section {
        title: "Fastfetch logo"
        visible: page.pick !== ""

        SettingRow {
            icon: "\u{F02E9}"
            title: "Kind"

            below: Chips {
                options: [{ label: "A picture", value: "picture" }, { label: "Wallpaper in dots", value: "dots" }, { label: "The distro's", value: "distro" }, { label: "Small", value: "small" }, { label: "None", value: "none" }]
                value: page.logoKind
                onPicked: v => {
                    if (v === "small" || v === "none" || v === "dots")
                        page.edit("logo", [v]);
                    else if (v === "distro")
                        page.edit("logo", ["distro", "arch"]);
                    else if (page.pictures.length > 0)
                        page.edit("logo", ["image", page.pictures[0].replace(Paths.home, "~")]);
                }
            }
        }

        SettingRow {
            icon: "\u{F0976}"
            title: "Picture"
            text: "From fastfetch/pngs and fastfetch/assets; a path below adds one (copied into assets). Pictures show in kitty."

            below: Column {
                width: parent.width
                spacing: 8

                Flow {
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: page.pictures

                        Rectangle {
                            id: pic

                            required property string modelData
                            readonly property bool chosen: (page.look.image ?? "") === modelData

                            width: 74
                            height: 74
                            radius: 12
                            color: Theme.tileFill
                            border.width: chosen ? 2 : 0
                            border.color: Look.accent
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: 6
                                source: "file://" + pic.modelData
                                fillMode: Image.PreserveAspectFit
                                sourceSize.width: 140
                                asynchronous: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.edit("logo", ["image", pic.modelData.replace(Paths.home, "~")])
                            }
                        }
                    }
                }

                TextField {
                    placeholder: "Add a picture: its path (png, jpg, webp, gif, svg), then Enter"
                    onEdited: t => {
                        if (t !== "")
                            page.run(["--add-picture", t]);
                        clear();
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0868}"
            title: "Distro logo"
            text: "Any name fastfetch knows: arch, endeavouros, nixos, debian…"
            visible: page.logoKind === "distro"

            below: TextField {
                text: typeof page.logo.source === "string" ? page.logo.source : ""
                placeholder: "arch"
                onEdited: t => {
                    if (/^[A-Za-z0-9_+. -]+$/.test(t))
                        page.edit("logo", ["distro", t]);
                }
            }
        }

        SettingRow {
            icon: "\u{F0A35}"
            title: "Picture height"
            text: "In lines; its width follows its shape."
            visible: page.logoKind === "picture"

            Stepper {
                value: page.logo.height ?? 18
                from: 4
                to: 40
                suffix: " lines"
                onStepped: v => page.edit("logo-size", [String(v)])
            }
        }

        SettingRow {
            icon: "\u{F0A35}"
            title: "Space around the logo"
            text: "Lines above it, columns left of it, columns between it and the details."
            visible: page.logoKind !== "none"

            below: Row {
                spacing: 10

                Repeater {
                    model: [["top", 1], ["left", 2], ["right", 4]]

                    Stepper {
                        required property var modelData
                        readonly property var pad: page.logo.padding ?? ({})
                        value: pad[modelData[0]] ?? modelData[1]
                        from: 0
                        to: 20
                        suffix: " " + modelData[0]
                        onStepped: v => {
                            const p = { top: pad.top ?? 1, left: pad.left ?? 2, right: pad.right ?? 4 };
                            p[modelData[0]] = v;
                            page.edit("padding", [String(p.top), String(p.left), String(p.right)]);
                        }
                    }
                }
            }
        }
    }

    // ── Colours and the separator ─────────────────────────────────────────
    Section {
        title: "Fastfetch colours"
        visible: page.pick !== ""
        note: "For the keys, the title, the values and the separator. A line with a colour of its own in the file keeps it."

        SettingRow {
            icon: "\u{F03D8}"
            title: "Preset"

            below: Chips {
                options: page.presets.map(p => ({ label: p.label, value: p.value.join(" ") }))
                value: ["keys", "title", "output", "separator"].map(k => page.colours[k] ?? "").join(" ")
                onPicked: v => page.edit("colours", v.split(" ").concat(["", "", "", ""]).slice(0, 4))
            }
        }

        Repeater {
            model: [["keys", "Keys"], ["title", "Title"], ["output", "Values"], ["separator", "Separator colour"]]

            SettingRow {
                id: colourRow

                required property var modelData
                readonly property string now: page.colours[modelData[0]] ?? ""

                icon: "\u{F0266}"
                title: modelData[1]
                text: now === "" ? "The terminal's colour" : ""

                Rectangle {
                    width: 22
                    height: 22
                    radius: 7
                    visible: /^#[0-9a-fA-F]{6}$/.test(colourRow.now)
                    color: visible ? colourRow.now : "transparent"
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.text, 0.3)
                }

                below: TextField {
                    text: colourRow.now
                    placeholder: "#RRGGBB, or empty for the terminal's"
                    mono: true
                    onEdited: t => {
                        if (t !== "" && !/^#[0-9a-fA-F]{6}$/.test(t))
                            return;
                        const all = ["keys", "title", "output", "separator"].map(k => k === colourRow.modelData[0] ? t : (page.colours[k] ?? ""));
                        page.edit("colours", all);
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F1290}"
            title: "Separator"
            text: "Between a key and its value. One of your own gets a space either side."

            below: Column {
                width: parent.width
                spacing: 8

                Chips {
                    options: [" ", " : ", " → ", " ▸ ", " │ ", " ~ ", "  "].map(s => ({ label: s.trim() === "" ? (s.length > 1 ? "Two spaces" : "A space") : s.trim(), value: s }))
                    value: page.look.separator ?? " "
                    onPicked: v => page.edit("separator", [v])
                }

                TextField {
                    placeholder: "Your own, then Enter"
                    mono: true
                    onEdited: t => {
                        if (t !== "")
                            page.edit("separator", [" " + t + " "]);
                    }
                }
            }
        }
    }

    // ── The lines (modules) ───────────────────────────────────────────────
    Section {
        title: "Fastfetch lines"
        visible: page.pick !== ""
        note: "Each is a fastfetch module, top to bottom."

        Repeater {
            model: page.look.modules ?? []

            Column {
                id: modLine

                required property string modelData
                required property int index
                // lines with a label of their own (not the title, a gap or the colours)
                readonly property bool keyed: !["title", "separator", "break", "colors", "custom"].includes(modelData.toLowerCase())
                readonly property string keyColour: (page.look.keyColours ?? [])[index] ?? ""

                width: parent.width
                spacing: 6

            Rectangle {
                id: mod

                readonly property string modelData: modLine.modelData
                readonly property int index: modLine.index

                width: parent.width
                height: 36
                radius: Theme.r(10)
                color: modArea.containsMouse || page.lineEdit === mod.index ? Theme.tileFillHigh : "transparent"

                MouseArea {
                    id: modArea
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Row {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Label {
                        text: (mod.index + 1) + ".  " + mod.modelData
                        font.pixelSize: 13
                    }

                    // its own colour, when it has one
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: modLine.keyColour !== ""
                        width: 10
                        height: 10
                        radius: 5
                        color: page.colourOf(modLine.keyColour)
                    }

                    // its key, or a custom line's text (from the file: plain text)
                    Label {
                        text: (page.look.labels ?? [])[mod.index] ?? ""
                        width: Math.min(implicitWidth, mod.width - 260)
                        elide: Text.ElideRight
                        font.family: Theme.monoFont
                        font.pixelSize: 12
                        color: Look.muted
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    BarButton {
                        icon: "\u{F03EB}"
                        tooltip: "Its label and colour"
                        visible: modLine.keyed
                        onClicked: page.lineEdit = page.lineEdit === mod.index ? -1 : mod.index
                    }

                    BarButton {
                        icon: "\u{F0143}"
                        tooltip: "Up"
                        dim: mod.index === 0
                        onClicked: if (mod.index > 0) page.edit("move", [String(mod.index), "up"])
                    }

                    BarButton {
                        icon: "\u{F0140}"
                        tooltip: "Down"
                        dim: mod.index === (page.look.modules ?? []).length - 1
                        onClicked: page.edit("move", [String(mod.index), "down"])
                    }

                    BarButton {
                        icon: "\u{F0156}"
                        tooltip: "Remove"
                        onClicked: page.edit("remove", [String(mod.index)])
                    }
                }
            }

                // its label (words or an icon) and its colour
                Column {
                    visible: page.lineEdit === modLine.index && modLine.keyed
                    x: 14
                    width: parent.width - 28
                    spacing: 8
                    bottomPadding: 6

                    Label {
                        text: "Label: words, an icon, or both (Enter keeps it; empty: fastfetch's own)"
                        font.pixelSize: Theme.smallSize
                        color: Look.muted
                    }
                    TextField {
                        text: (page.look.keys ?? [])[modLine.index] ?? ""
                        placeholder: modLine.modelData
                        mono: true
                        onEdited: t => page.edit("key", [String(modLine.index), t])
                    }
                    Flow {
                        width: parent.width
                        spacing: 6
                        visible: page.iconsFor(modLine.modelData).length > 0

                        Repeater {
                            model: page.iconsFor(modLine.modelData)

                            Choice {
                                required property string modelData
                                text: modelData + "  " + modLine.modelData
                                onClicked: page.edit("key", [String(modLine.index), modelData + " "])
                            }
                        }
                    }

                    Label {
                        text: "Colour"
                        font.pixelSize: Theme.smallSize
                        color: Look.muted
                    }
                    Flow {
                        width: parent.width
                        spacing: 6

                        Choice {
                            text: "the look's"
                            selected: modLine.keyColour === ""
                            onClicked: page.edit("key-colour", [String(modLine.index), ""])
                        }
                        Repeater {
                            model: ["red", "green", "yellow", "blue", "magenta", "cyan", "white", "bright_black"]

                            Choice {
                                required property string modelData
                                text: modelData.replace("bright_black", "grey")
                                selected: modLine.keyColour === modelData
                                onClicked: page.edit("key-colour", [String(modLine.index), modelData])
                            }
                        }
                    }
                    TextField {
                        text: /^#[0-9a-fA-F]{6}$/.test(modLine.keyColour) ? modLine.keyColour : ""
                        placeholder: "or any colour as #rrggbb, then Enter"
                        mono: true
                        onEdited: t => {
                            if (/^#[0-9a-fA-F]{6}$/.test(t.trim()))
                                page.edit("key-colour", [String(modLine.index), t.trim()]);
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0415}"
            title: "Add a line"
            text: "Type to find a module; it goes at the end."

            below: Column {
                width: parent.width
                spacing: 8

                TextField {
                    placeholder: "cpu, gpu, memory, battery, weather…"
                    onEdited: t => page.addFilter = t.toLowerCase()
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: page.addFilter === "" ? [] : page.moduleTypes.filter(m => m.type.includes(page.addFilter) || m.about.toLowerCase().includes(page.addFilter)).slice(0, 12)

                        Choice {
                            required property var modelData
                            text: modelData.type
                            onClicked: page.edit("add", [modelData.type])
                        }
                    }
                }
            }
        }
    }
}
