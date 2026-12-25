import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Settings → Apps: default apps per type, login apps and printers, via
// apps-config.py (xdg-mime, autostart folders) and printers.py (CUPS).
SettingsPage {
    id: page

    property bool shown: false
    property var cats: []
    property var starts: []
    property string addFilter: ""
    // printers.py: { installed, running, default, printers: [{ name, state }], jobs: [{ id, printer, user, size }], tool }
    property var printing: ({})
    // apps-config.py webapps: { apps: [{ id, name, url, browser }], browsers: [{ id, label }] }
    property var web: ({})
    property string webName: ""
    property string webBrowser: ""
    // apps-config.py icons: [{ id, name, icon, original }]
    property var iconsMine: []
    property string iconFilter: ""
    property var iconApp: null

    readonly property string tool: Paths.script("apps/apps-config.py")
    // vscode-bg.sh --json: { app, ready, back, corner, fade, pictures }
    property var vsc: ({})
    property string vscMsg: ""

    function vscDo(args) {
        vscJob.command = [Paths.script("look/vscode-bg.sh")].concat(args);
        vscJob.running = true;
    }

    Process {
        id: readVsc
        command: [Paths.script("look/vscode-bg.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.vsc = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: vscJob
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.vscMsg = JSON.parse(text).msg ?? "";
                } catch (e) {}
            }
        }
        onExited: readVsc.running = true
    }

    // setup and remove run in a terminal: recheck while shown
    Timer {
        interval: 4000
        repeat: true
        running: page.shown && page.vsc.app === true
        onTriggered: readVsc.running = true
    }

    title: "Apps"
    subtitle: "Which app opens links, folders, pictures, videos and the rest, which apps start when you log in, and printers."

    onShownChanged: if (shown) {
        Plugins.reload();
        readVsc.running = true;
        readDefaults.running = true;
        readStarts.running = true;
        readPrinters.running = true;
        readWeb.running = true;
        readIcons.running = true;
    }

    Process {
        id: readIcons
        command: [page.tool, "icons"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.iconsMine = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: doIcon
        onExited: readIcons.running = true
    }

    function setIcon(args) {
        doIcon.command = [tool].concat(args);
        doIcon.running = true;
    }

    Process {
        id: readWeb
        command: [page.tool, "webapps"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.web = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: doWeb
        onExited: readWeb.running = true
    }

    function printer(args) {
        doPrint.command = [Paths.script("system/printers.py")].concat(args);
        doPrint.running = true;
    }

    Process {
        id: readPrinters
        command: [Paths.script("system/printers.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.printing = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: doPrint
        onExited: readPrinters.running = true
    }

    // the queue changes while something prints: look again now and then
    Timer {
        interval: 5000
        running: page.shown && (page.printing.jobs?.length ?? 0) > 0
        repeat: true
        onTriggered: readPrinters.running = true
    }

    function run(args) {
        doIt.command = [tool].concat(args);
        doIt.running = true;
    }

    Process {
        id: readDefaults
        command: [page.tool, "defaults"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.cats = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: readStarts
        command: [page.tool, "autostart"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.starts = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: doIt
        onExited: {
            readDefaults.running = true;
            readStarts.running = true;
        }
    }

    // ── Defaults ──────────────────────────────────────────────────────────
    Section {
        title: "Opens with"
        note: "For every app that asks the desktop (a link in a chat, a file in a download bar). Only apps that say they can open that kind are offered."

        Repeater {
            model: page.cats

            SettingRow {
                id: cat

                required property var modelData

                icon: ({ browser: "\u{F059F}", files: "\u{F024B}", images: "\u{F02E9}", video: "\u{F0567}", music: "\u{F075A}", text: "\u{F0219}", pdf: "\u{F0226}", mail: "\u{F01EE}", archives: "\u{F05C4}" })[modelData.key] ?? "\u{F003B}"
                title: modelData.label
                text: modelData.choices.length === 0 ? "No app here says it can open these." : ""

                below: Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: cat.modelData.choices

                        Choice {
                            required property var modelData
                            text: modelData.name
                            selected: modelData.id === cat.modelData.current
                            onClicked: if (!selected) page.run(["default", cat.modelData.key, modelData.id])
                        }
                    }
                }
            }
        }
    }

    // ── At login ──────────────────────────────────────────────────────────
    Section {
        title: "Start at login"
        note: "The apps that ask to start with the desktop, and yours. Switching one off keeps it installed. The shell, the bar and what Hyprland's own autostart runs aren't here."

        Repeater {
            model: page.starts

            SettingRow {
                id: start

                required property var modelData

                icon: "\u{F040A}"
                title: modelData.name
                text: modelData.mine ? "Added by you" : modelData.id

                Row {
                    spacing: 6

                    Toggle {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: start.modelData.on
                        onToggled: page.run(["autostart-set", start.modelData.id, start.modelData.on ? "off" : "on"])
                    }

                    ActionButton {
                        visible: start.modelData.mine
                        icon: "\u{F01B4}"
                        text: "Remove"
                        onClicked: page.run(["autostart-remove", start.modelData.id])
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0415}"
            title: "Add an app"
            text: "Type part of its name."

            below: Column {
                width: parent.width
                spacing: 8

                TextField {
                    placeholder: "Discord, Syncthing, KeePassXC…"
                    onEdited: t => page.addFilter = t.toLowerCase()
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: page.addFilter === "" ? [] : DesktopEntries.applications.values
                            .filter(e => !e.noDisplay && (e.name ?? "").toLowerCase().includes(page.addFilter) && !page.starts.some(s => s.id === e.id + ".desktop"))
                            .slice(0, 12)

                        Choice {
                            required property var modelData
                            text: "+ " + modelData.name
                            onClicked: page.run(["autostart-add", modelData.id + ".desktop"])
                        }
                    }
                }
            }
        }
    }

    // ── Printers ──────────────────────────────────────────────────────────
    Section {
        title: "Printers"
        note: !page.printing.installed ? "No printing system here. To print: sudo pacman -S cups system-config-printer, then sudo systemctl enable --now cups.socket."
            : !page.printing.running ? "CUPS is installed but not running: sudo systemctl enable --now cups.socket."
            : ""

        Repeater {
            model: page.printing.printers ?? []

            SettingRow {
                id: printerRow

                required property var modelData
                readonly property bool isDefault: modelData.name === page.printing.default

                icon: "\u{F042A}"
                title: modelData.name
                text: (isDefault ? "The default · " : "") + (modelData.state === "idle" ? "Ready" : modelData.state === "disabled" ? "Paused" : "Printing")

                ActionButton {
                    visible: !printerRow.isDefault
                    text: "Make default"
                    onClicked: page.printer(["default", printerRow.modelData.name])
                }
            }
        }

        Repeater {
            model: page.printing.jobs ?? []

            SettingRow {
                id: jobRow

                required property var modelData

                icon: "\u{F0F1C}"
                title: "Job " + modelData.id
                text: modelData.printer + " · " + Math.max(1, Math.round(modelData.size / 1024)) + " KB · " + modelData.user

                ActionButton {
                    text: "Cancel"
                    onClicked: page.printer(["cancel", jobRow.modelData.id])
                }
            }
        }

        SettingRow {
            visible: !!page.printing.running
            icon: "\u{F0415}"
            title: "Add or set up a printer"
            text: page.printing.tool ? "Opens the printer settings." : "Opens CUPS's own page in your browser (install system-config-printer for a window of its own)."

            ActionButton {
                text: "Open"
                onClicked: page.printer(["add"])
            }
        }
    }

    // ── Web apps ──────────────────────────────────────────────────────────
    Section {
        title: "Web apps"
        note: (page.web.browsers ?? []).length === 0 ? "Needs a Chromium browser (Chromium, Chrome, Brave, Vivaldi or Edge): web apps open in one with no tabs or address bar."
            : "A site in a window of its own, with no tabs or address bar, as an app: in the launcher, the dock and the shelf. Its icon is the site's own, fetched once."

        Repeater {
            model: page.web.apps ?? []

            SettingRow {
                id: webRow

                required property var modelData

                icon: "\u{F059F}"
                title: modelData.name
                text: modelData.url

                ActionButton {
                    icon: "\u{F01B4}"
                    text: "Remove"
                    onClicked: {
                        doWeb.command = [page.tool, "webapp-remove", webRow.modelData.id];
                        doWeb.running = true;
                    }
                }
            }
        }

        SettingRow {
            visible: (page.web.browsers ?? []).length > 0
            icon: "\u{F0415}"
            title: "Make one"
            text: "Its name, then its address (and Enter)."

            below: Column {
                width: parent.width
                spacing: 8

                TextField {
                    placeholder: "Name: YouTube Music, WhatsApp, Notion…"
                    onEdited: t => page.webName = t
                }

                TextField {
                    placeholder: "Address: music.youtube.com"
                    mono: true
                    onEdited: t => {
                        if (t === "" || page.webName === "")
                            return;
                        doWeb.command = [page.tool, "webapp-add", page.webName, t].concat(page.webBrowser ? [page.webBrowser] : []);
                        doWeb.running = true;
                        clear();
                    }
                }

                Chips {
                    visible: (page.web.browsers ?? []).length > 1
                    options: (page.web.browsers ?? []).map(b => ({ label: b.label, value: b.id }))
                    value: page.webBrowser || ((page.web.browsers ?? [])[0]?.id ?? "")
                    onPicked: v => page.webBrowser = v
                }
            }
        }
    }

    // ── Pictures in VS Code (hypr/scripts/look/vscode-bg.sh) ───────────────────
    Section {
        title: "VS Code pictures"
        visible: page.vsc.app === true
        note: page.vscMsg !== "" ? page.vscMsg : "A big picture faded behind the code and a small one in the bottom-right corner. VS Code has no setting for it: Set up adds one stylesheet to VS Code (and puts it back after each update), once, with your password. A change shows in a new VS Code window or after Reload Window."

        SettingRow {
            icon: "\u{F0A1E}"
            title: page.vsc.ready ? "Set up in VS Code" : "Not set up in VS Code yet"
            text: page.vsc.ready ? "Any change, off too, shows in a new VS Code window or after Ctrl+Shift+P → Reload Window. Remove takes the stylesheet out again." : "The pictures below are ready; VS Code shows them once this is done."

            ActionButton {
                primary: !page.vsc.ready
                text: page.vsc.ready ? "Remove" : "Set up"
                onClicked: page.vscDo([page.vsc.ready ? "remove" : "setup"])
            }
        }

        Repeater {
            model: [{ key: "back", title: "Behind the code", text: "Big, faded, in the middle of the editor" },
                { key: "corner", title: "In the corner", text: "Small, at the bottom right" }]

            SettingRow {
                id: vscRow

                required property var modelData
                readonly property string now: page.vsc[modelData.key] ?? ""

                icon: modelData.key === "back" ? "\u{F0976}" : "\u{F02E9}"
                title: modelData.title
                text: now !== "" ? now.slice(now.lastIndexOf("/") + 1) : "None"

                Toggle {
                    checked: vscRow.now !== ""
                    // on again: the picture it had last (vscode-bg.sh on)
                    onToggled: page.vscDo([vscRow.modelData.key, vscRow.now !== "" ? "off" : "on"])
                }

                below: Flow {
                    visible: vscRow.now !== ""
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: page.vsc.pictures ?? []

                        Rectangle {
                            id: vscPic

                            required property string modelData
                            readonly property bool chosen: vscRow.now === modelData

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
                                source: "file://" + vscPic.modelData
                                fillMode: Image.PreserveAspectFit
                                sourceSize.width: 140
                                asynchronous: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.vscDo([vscRow.modelData.key, vscPic.modelData])
                            }
                        }
                    }
                }
            }
        }

        // how strong each is: 5, 15 or 30 %, or a number of your own
        Repeater {
            model: [
                { key: "back", cmd: "fade", value: "fade", title: "How strong the big one is", text: "It lies over the code, so a faint one keeps it readable." },
                { key: "corner", cmd: "cornerfade", value: "cornerFade", title: "How strong the corner one is", text: "Lower lets what's under it show through: the end of a line, a chat's box." }
            ]

            SettingRow {
                id: strengthRow

                required property var modelData
                readonly property int now: page.vsc[modelData.value] ?? 15

                visible: (page.vsc[modelData.key] ?? "") !== ""
                icon: "\u{F00DF}"
                title: modelData.title
                text: modelData.text

                below: Row {
                    spacing: 10

                    // own width: Chips in a Row made a layout loop
                    Chips {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 210
                        options: [{ label: "5%", value: 5 }, { label: "15%", value: 15 }, { label: "30%", value: 30 }]
                        value: strengthRow.now
                        onPicked: v => page.vscDo([strengthRow.modelData.cmd, String(v)])
                    }

                    TextField {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 130
                        placeholder: [5, 15, 30].includes(strengthRow.now) ? "Custom %" : strengthRow.now + "%"
                        onEdited: t => {
                            const n = parseInt(String(t).replace(/[^0-9]/g, ""));
                            if (n >= 1 && n <= 100)
                                page.vscDo([strengthRow.modelData.cmd, String(n)]);
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0415}"
            title: "Add a picture"
            text: "Its path, then Enter. A cut-out PNG (a transparent background) looks best."

            below: TextField {
                placeholder: "~/Pictures/…png"
                onEdited: t => {
                    if (t !== "")
                        page.vscDo(["add", t.replace(/^~/, Paths.home)]);
                    clear();
                }
            }
        }
    }

    // ── Icons of your own (after DoodlebookOS's Icon Studio) ─────────────
    Section {
        title: "App icons"
        note: "Give an app another icon: one from your icon theme by its name, or a picture. It shows everywhere (launcher, dock, shelf, other menus), as a copy of the app's entry in ~/.local/share/applications; Reset removes it."

        Repeater {
            model: page.iconsMine

            SettingRow {
                id: iconRow

                required property var modelData

                title: modelData.name
                text: "Now: " + modelData.icon.replace(Paths.home, "~") + " (its own: " + modelData.original + ")"

                IconImage {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 28
                    source: iconRow.modelData.icon.startsWith("/") ? "file://" + iconRow.modelData.icon : Quickshell.iconPath(iconRow.modelData.icon, "application-x-executable")
                }

                ActionButton {
                    text: "Reset"
                    onClicked: page.setIcon(["icon-reset", iconRow.modelData.id])
                }
            }
        }

        SettingRow {
            icon: "\u{F0E09}"
            title: "Change one"
            text: page.iconApp ? "For " + page.iconApp.name + ": an icon's name from your theme (folder-red, utilities-terminal…) or a picture's path, then Enter." : "Type part of the app's name, then pick it."

            below: Column {
                width: parent.width
                spacing: 8

                TextField {
                    visible: !page.iconApp
                    placeholder: "Firefox, Dolphin, kitty…"
                    onEdited: t => page.iconFilter = t.toLowerCase()
                }

                Flow {
                    visible: !page.iconApp
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: page.iconFilter === "" ? [] : DesktopEntries.applications.values
                            .filter(e => !e.noDisplay && (e.name ?? "").toLowerCase().includes(page.iconFilter)).slice(0, 10)

                        Choice {
                            required property var modelData
                            text: modelData.name
                            onClicked: page.iconApp = modelData
                        }
                    }
                }

                Row {
                    visible: !!page.iconApp
                    width: parent.width
                    spacing: 8

                    TextField {
                        width: parent.width - 90
                        placeholder: "folder-red, or ~/Pictures/icon.png"
                        mono: true
                        onEdited: t => {
                            if (t !== "" && page.iconApp)
                                page.setIcon(["icon-set", page.iconApp.id + ".desktop", t.replace(/^~/, Paths.home)]);
                            page.iconApp = null;
                            page.iconFilter = "";
                            clear();
                        }
                    }

                    ActionButton {
                        text: "Cancel"
                        onClicked: page.iconApp = null
                    }
                }
            }
        }
    }

    // ── Plugins (services/Plugins.qml) ────────────────────────────────────
    Section {
        title: "Plugins"
        note: "A bar item, a tile for the tools card or a desktop widget of your own: a folder in ~/.config/auch/plugins with a plugin.json and what it runs; the shell's files stay as they are. The format is at the top of config/quickshell/services/Plugins.qml, and the examples show each kind."

        Repeater {
            model: Plugins.all

            SettingRow {
                id: plugRow

                required property var modelData
                readonly property bool on: !(Prefs.pluginsOff ?? []).includes(modelData.id)

                icon: modelData.error ? "\u{F0026}" : modelData.kind === "bar" ? "\u{F072C}" : modelData.kind === "tile" ? "\u{F0BC5}" : "\u{F0E09}"
                title: modelData.name + (modelData.name !== modelData.id ? "  ·  " + modelData.id : "")
                text: modelData.error ? "Not loaded: " + modelData.error + "."
                    : modelData.kind === "bar" ? "A bar item, in every style's bar while it's on" + (modelData.every ? " (every " + modelData.every + " s)" : "") + "."
                    : modelData.kind === "tile" ? "A tile in the tools card; Settings → Appearance → Tools can put it on the bar, and quick settings' pencil adds it there."
                    : "A desktop widget: Super+Shift+D, then Add, " + modelData.name + "."

                Toggle {
                    visible: !plugRow.modelData.error
                    checked: plugRow.on
                    onToggled: Plugins.setOn(plugRow.modelData.id, !plugRow.on)
                }
            }
        }

        SettingRow {
            icon: "\u{F0431}"
            title: Plugins.all.length ? Plugins.all.length + (Plugins.all.length === 1 ? " plugin" : " plugins") : "No plugins yet"
            text: Plugins.all.length ? "Changed a plugin.json? Reload reads them all again (a folder added or taken away is noticed by itself)."
                : "Add the examples copies four in to start from: the free disk space on the bar, a Trash tile, how much of the day has gone, and the uptime."

            Row {
                spacing: 8

                ActionButton {
                    text: "Add the examples"
                    onClicked: Plugins.addExamples()
                }

                ActionButton {
                    text: "Open the folder"
                    onClicked: Plugins.openFolder()
                }

                ActionButton {
                    text: "Reload"
                    onClicked: Plugins.reload()
                }
            }
        }
    }
}
