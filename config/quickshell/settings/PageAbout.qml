import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// Settings → About (after end-4): the distro (/etc/os-release), these
// dotfiles, this machine and the desktop's software.
SettingsPage {
    id: page

    property bool shown: false
    property var info: ({})

    readonly property string dotfiles: "https://github.com/zk-haunt/auchlinux"

    title: "About"
    subtitle: "The distro, these dotfiles, this machine, and what the desktop runs on."

    onShownChanged: if (shown) read.running = true

    Process {
        id: read
        command: ["sh", "-c", `
            echo "host=$(cat /etc/hostname 2>/dev/null || uname -n)"
            echo "os=$(. /etc/os-release 2>/dev/null; echo "$PRETTY_NAME")"
            . /etc/os-release 2>/dev/null
            echo "osname=$NAME"
            echo "home=$HOME_URL"
            echo "docs=$DOCUMENTATION_URL"
            echo "support=$SUPPORT_URL"
            echo "bugs=$BUG_REPORT_URL"
            echo "privacy=$PRIVACY_POLICY_URL"
            for f in /usr/share/pixmaps/"$LOGO".svg /usr/share/pixmaps/"$LOGO".png; do [ -n "$LOGO" ] && [ -f "$f" ] && { echo "logo=$f"; break; }; done
            echo "kernel=$(uname -r)"
            echo "hyprland=$(hyprctl version -j 2>/dev/null | sed -n 's/.*"tag": *"\\([^"]*\\)".*/\\1/p' | head -n1)"
            echo "quickshell=$(qs --version 2>/dev/null | head -n1 | sed 's/^Quickshell //; s/ (.*//')"
            echo "cpu=$(sed -n 's/^model name[[:space:]]*: //p' /proc/cpuinfo | head -n1)"
            echo "memory=$(awk '/MemTotal/ { printf "%.1f GB", $2 / 1048576 }' /proc/meminfo)"
            echo "uptime=$(uptime -p 2>/dev/null | sed 's/^up //')"
            echo "packages=$(pacman -Qq 2>/dev/null | wc -l)"
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0)
                        o[line.slice(0, i)] = line.slice(i + 1).trim();
                }
                page.info = o;
            }
        }
    }

    // ── The distro ────────────────────────────────────────────────────────
    Section {
        title: "Distro"

        Column {
            width: parent.width
            spacing: 16
            topPadding: 6
            bottomPadding: 14
            leftPadding: 14
            rightPadding: 14

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 24

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (page.info.logo ?? "") !== ""
                    source: page.info.logo ? "file://" + page.info.logo : ""
                    sourceSize.height: 96
                    height: 96
                    fillMode: Image.PreserveAspectFit
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Label {
                        text: page.info.osname || page.info.os || "…"
                        font.pixelSize: 24
                        font.weight: Font.Normal
                    }

                    LinkLabel {
                        url: page.info.home ?? ""
                    }
                }
            }

            // centred: only as wide as the chips (or the card, when they wrap)
            Flow {
                readonly property real natural: {
                    let w = -spacing;
                    for (const c of children)
                        if (c.visible && c.width > 0)
                            w += c.width + spacing;
                    return w;
                }

                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width - 28, natural)
                spacing: 8

                Repeater {
                    model: [
                        { icon: "\u{F05DA}", text: "Documentation", key: "docs" },
                        { icon: "\u{F087E}", text: "Help & Support", key: "support" },
                        { icon: "\u{F00E4}", text: "Report a Bug", key: "bugs" },
                        { icon: "\u{F099D}", text: "Privacy Policy", key: "privacy" }
                    ].filter(l => page.info[l.key])

                    ActionButton {
                        required property var modelData
                        icon: modelData.icon
                        text: modelData.text
                        onClicked: Qt.openUrlExternally(page.info[modelData.key])
                    }
                }
            }
        }
    }

    // ── These dotfiles ────────────────────────────────────────────────────
    Section {
        title: "Dotfiles"

        Column {
            width: parent.width
            spacing: 16
            topPadding: 6
            bottomPadding: 14
            leftPadding: 14
            rightPadding: 14

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 24

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 88
                    height: 88
                    radius: 44
                    color: Theme.primaryContainer

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F02A4}"
                        font.pixelSize: 44
                        color: Theme.primaryContainerContent
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Label {
                        text: "auchlinux"
                        font.pixelSize: 24
                        font.weight: Font.Normal
                    }

                    LinkLabel {
                        url: page.dotfiles
                    }
                }
            }

            // centred: only as wide as the chips (or the card, when they wrap)
            Flow {
                readonly property real natural: {
                    let w = -spacing;
                    for (const c of children)
                        if (c.visible && c.width > 0)
                            w += c.width + spacing;
                    return w;
                }

                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width - 28, natural)
                spacing: 8

                ActionButton {
                    icon: "\u{F05DA}"
                    text: "Documentation"
                    onClicked: Qt.openUrlExternally(page.dotfiles)
                }

                ActionButton {
                    icon: "\u{F05D6}"
                    text: "Issues"
                    onClicked: Qt.openUrlExternally(page.dotfiles + "/issues")
                }
            }
        }
    }

    Section {
        title: "This machine"

        Repeater {
            model: [
                { icon: "\u{F0379}", title: "Name", key: "host" },
                { icon: "\u{F08C7}", title: "System", key: "os" },
                { icon: "\u{F035B}", title: "Processor", key: "cpu" },
                { icon: "\u{F035B}", title: "Memory", key: "memory" },
                { icon: "\u{F0954}", title: "Up for", key: "uptime" },
                { icon: "\u{F03D6}", title: "Packages", key: "packages" }
            ]

            delegate: SettingRow {
                required property var modelData

                icon: modelData.icon
                title: modelData.title

                Label {
                    text: page.info[modelData.key] || "…"
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }
    }

    Section {
        title: "The desktop"

        Repeater {
            model: [
                { title: "Hyprland", key: "hyprland" },
                { title: "Quickshell", key: "quickshell" },
                { title: "Kernel", key: "kernel" }
            ]

            delegate: SettingRow {
                required property var modelData

                title: modelData.title

                Label {
                    text: page.info[modelData.key] || "…"
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }
        }

        SettingRow {
            title: "Settings are saved in"
            text: Quickshell.statePath("settings.json").replace(Paths.home, "~")

            Row {
                spacing: 8

                ActionButton {
                    text: "Open config"
                    onClicked: Quickshell.execDetached(["dolphin", Paths.home + "/.config"])
                }

                ActionButton {
                    text: "Restart the shell"
                    onClicked: Quickshell.execDetached([Paths.script("shell/auch-shell.sh"), "restart"])
                }
            }
        }
    }

    // a web address in the accent; a click opens it
    component LinkLabel: Label {
        id: link

        property string url

        text: url
        color: Theme.primary
        font.underline: linkArea.containsMouse

        MouseArea {
            id: linkArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Qt.openUrlExternally(link.url)
        }
    }

    // ── Your setup as a file (after end4-pC's presets) ────────────────────
    // Export: style, workflow and settings, minus private or machine-only ones
    // (folders, addresses, calendar links, shelf files, clock city). Load: known
    // settings of the same type, and the style; the old ones kept for Undo.
    property string presetNote: ""
    readonly property var privateKeys: ["clockZone", "clockPlace", "userAgent", "wallpaperDir", "screenshotDir", "recordingDir", "animeSaveDir", "drawingDir", "webcamDir", "magicCustomUrl", "shelfItems", "calendarFeeds", "barItems"]
    readonly property string backupPath: Paths.home + "/.local/state/auch/setup-before-load.json"

    function snapshot() {
        let all = {};
        try {
            all = JSON.parse(settingsFile.text());
        } catch (e) {}
        const prefs = {};
        for (const k of Object.keys(all))
            if (!privateKeys.includes(k))
                prefs[k] = all[k];
        return { format: "auch-setup/1", made: new Date().toISOString(), style: Style.current, workflow: Style.workflow, prefs: prefs };
    }

    function exportSetup() {
        settingsFile.reload();
        const name = Paths.home + "/auch-setup-" + Qt.formatDateTime(new Date(), "yyyyMMdd-HHmm") + ".json";
        exportFile.path = name;
        exportFile.setText(JSON.stringify(snapshot(), null, 1) + "\n");
        presetNote = "Saved as " + name.replace(Paths.home, "~") + ". Share it as it is: it has no folders, addresses or keys.";
    }

    function apply(setup, backup) {
        if (!setup || setup.format !== "auch-setup/1" || typeof setup.prefs !== "object") {
            presetNote = "That isn't a setup file from here.";
            return;
        }
        if (backup) {
            backupFile.setText(JSON.stringify(snapshot()) + "\n");
        }
        let n = 0;
        for (const k of Object.keys(setup.prefs)) {
            if (privateKeys.includes(k) || !(k in Prefs))
                continue;
            const v = setup.prefs[k], now = Prefs[k];
            // Qt list wrappers fail Array.isArray but have a length
            const listy = x => x !== null && x !== undefined && typeof x === "object" && typeof x.length === "number";
            if (typeof v !== typeof now || listy(v) !== listy(now))
                continue;
            Prefs[k] = v;
            n++;
        }
        if (typeof setup.style === "string" && /^[a-z]+$/.test(setup.style) && setup.style !== Style.current)
            Quickshell.execDetached([Paths.script("look/change-style.sh"), setup.style]);
        presetNote = n + " settings loaded" + (setup.style && setup.style !== Style.current ? ", and the " + setup.style + " style" : "") + "." + (backup ? " Undo puts yours back." : "");
    }

    FileView {
        id: settingsFile
        path: Quickshell.statePath("settings.json")
        printErrors: false
    }

    FileView {
        id: exportFile
        printErrors: false
    }

    FileView {
        id: backupFile
        path: page.backupPath
        printErrors: false
    }

    FileView {
        id: importFile
        printErrors: false
        onLoaded: {
            try {
                page.apply(JSON.parse(importFile.text()), true);
            } catch (e) {
                page.presetNote = "That file isn't JSON.";
            }
        }
        onLoadFailed: page.presetNote = "Couldn't read that file."
    }

    Section {
        title: "Your setup"
        note: page.presetNote !== "" ? page.presetNote : "Your desktop as one file to keep or share: the style and every setting, without folders, addresses, calendar links or keys."

        SettingRow {
            icon: "\u{F0193}"
            title: "Save it as a file"
            text: "In your home folder, auch-setup-<date>.json."

            ActionButton {
                text: "Save"
                primary: true
                onClicked: page.exportSetup()
            }
        }

        SettingRow {
            icon: "\u{F0552}"
            title: "Load one"
            text: "Its path, then Enter. Only settings this shell has are taken, each only if it's the same kind of value."

            below: TextField {
                placeholder: "~/auch-setup-….json"
                mono: true
                onEdited: t => {
                    if (t === "")
                        return;
                    importFile.path = "";
                    importFile.path = t.replace(/^~/, Paths.home);
                    clear();
                }
            }
        }

        SettingRow {
            icon: "\u{F054C}"
            title: "Undo the last load"
            text: "Puts back what you had before it."

            ActionButton {
                text: "Undo"
                onClicked: {
                    backupFile.reload();
                    try {
                        page.apply(JSON.parse(backupFile.text()), false);
                        page.presetNote = "Your setup is back.";
                    } catch (e) {
                        page.presetNote = "Nothing to undo.";
                    }
                }
            }
        }
    }
}
