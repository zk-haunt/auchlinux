import QtQuick
import QtQuick.Dialogs
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.desktop
import qs.desktop.living
import qs.services
import qs.widgets
import qs.widgets.cookie

// Settings > Display: brightness, night light and schedule, OSD, theme
// (wallpaper colours, animations, lock, terminal), Idle, widgets, scale.
SettingsPage {
    id: page

    // the night train's pictures (hypr/scripts/wallpaper/living-wall.sh)
    property bool trainReady: false
    Process {
        id: trainCheck
        running: true
        command: [Paths.script("wallpaper/living-wall.sh"), "--status", "train"]
        stdout: StdioCollector {
            onStreamFinished: page.trainReady = text.trim() === "ready"
        }
    }
    Process {
        id: trainFetch
        command: [Paths.script("wallpaper/living-wall.sh"), "fetch", "train"]
        onExited: trainCheck.running = true
    }
    // City rain's city, drawn here (cypher-wall.py, about 5 s)
    property bool cityReady: false
    Process {
        id: cityCheck
        running: true
        command: [Paths.script("wallpaper/living-wall.sh"), "--status", "city"]
        stdout: StdioCollector {
            onStreamFinished: page.cityReady = text.trim() === "ready"
        }
    }
    Process {
        id: cityMake
        command: [Paths.script("wallpaper/living-wall.sh"), "make", "city"]
        onExited: cityCheck.running = true
    }

    property bool shown: false
    // Zen Browser: found, and themed (zen-theme.sh status)
    property bool zenFound: false
    property bool zenOn: false
    // apps that take the colours (app-colours.sh status)
    property var apps: ({})
    // wallpaper rotation (wall-menu.sh): every ("" off), from, order, schedule [{at, from}]
    property var rot: ({ every: "", from: "all", order: "shuffle", schedule: [] })

    function setRot(change) {
        const r = Object.assign({}, rot, change);
        rot = r;
        rotation.exec([Paths.script("wallpaper/wall-menu.sh"), "rotation", "set", JSON.stringify({ every: r.every, from: r.from, order: r.order, schedule: r.schedule })]);
    }

    function sourceName(v) {
        return v === "all" ? "all of them" : v === "favourites" ? "the favourites" : String(v).slice(5);
    }

    readonly property var sources: [{ label: "All", value: "all" }, { label: "Favourites", value: "favourites" }]
        .concat(Wallpapers.listNames.map(n => ({ label: n, value: "list:" + n })))

    title: "Display"
    subtitle: "The wallpaper and its colours, brightness, the night light, the pill that shows changes, stepping away, the looks, and how big everything is drawn."

    onShownChanged: if (shown) {
        Hyprland.refreshMonitors();   // their modes and places (lastIpcObject)
        readBrightness.running = true;
        Toggles.refresh();
        Wallpapers.loadColours(Wallpapers.current);
        read.running = true;
        fxStatus.running = true;
        zen.exec([Paths.script("look/zen-theme.sh"), "status"]);
        appsStatus.running = true;
        rotation.exec([Paths.script("wallpaper/wall-menu.sh"), "rotation"]);
        previewSoon.restart();
        if (!busy)
            idle.exec([Paths.script("system/idle.sh"), "get"]);
    }

    // ── Wallpaper & colours: first, as end-4's ─────────────────────────────

    Section {
        title: "Wallpaper & colours"
        note: "Apps already open take new colours when they next start; the shell, Hyprland and kitty change at once."

        SettingRow {
            icon: "\u{F0E09}"
            title: Wallpapers.current ? Wallpapers.name(Wallpapers.current) : "No wallpaper set"
            text: "The wallpaper the colours come from."

            Row {
                spacing: 8

                ActionButton {
                    text: "Change…"
                    onClicked: Bus.show("wallpaper")
                }

                // any picture in the home folder, not just ~/Pictures/wallpapers
                ActionButton {
                    text: "Choose file…"
                    onClicked: wallFile.open()
                }
            }

            below: Rectangle {
                width: Math.min(parent.width, 360)
                height: Math.round(width * 9 / 16)
                radius: Theme.r(14)
                color: Theme.surfaceContainer
                clip: true
                visible: Wallpapers.current !== ""

                Image {
                    anchors.fill: parent
                    source: Wallpapers.thumb(Wallpapers.current)
                    sourceSize.width: 720
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }

        // rotation: interval and times of day (a systemd timer)
        SettingRow {
            icon: "\u{F0450}"
            title: "Changes by itself"
            text: page.rot.every === "" ? "Off: the wallpaper stays until you change it" + (page.rot.schedule.length ? " (but for the times below)." : ".")
                : "Every " + page.rot.every.replace("min", " min").replace(/h$/, " h").replace(/d$/, " day") + ", " + (page.rot.order === "order" ? "the next of " : "one of ") + page.sourceName(page.rot.now ?? page.rot.from)
                    + (page.rot.schedule.length ? " (at this hour)." : ".") + " Lists are made in the picker (Super+Shift+W): under a picture, New list."

            below: Column {
                width: parent.width
                spacing: 8

                Chips {
                    options: [{ label: "Off", value: "" }, { label: "15 min", value: "15min" }, { label: "30 min", value: "30min" }, { label: "1 h", value: "1h" }, { label: "3 h", value: "3h" }, { label: "Daily", value: "1d" }]
                    value: page.rot.every
                    onPicked: v => page.setRot({ every: v })
                }

                // (with a schedule, the schedule says where from)
                Label {
                    visible: page.rot.every !== "" && page.rot.schedule.length === 0
                    text: "From"
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }

                Chips {
                    visible: page.rot.every !== "" && page.rot.schedule.length === 0
                    options: page.sources
                    value: page.rot.from
                    onPicked: v => page.setRot({ from: v })
                }

                Chips {
                    visible: page.rot.every !== "" || page.rot.schedule.length > 0
                    options: [{ label: "Shuffled", value: "shuffle" }, { label: "In order", value: "order" }]
                    value: page.rot.order
                    onPicked: v => page.setRot({ order: v })
                }
            }
        }

        SettingRow {
            icon: "\u{F0150}"
            title: "A schedule"
            text: page.rot.schedule.length ? "From each time, the pictures come from where it says (until the next time), and one changes then."
                : "Pictures for the time of day: from 07:00 a list for the morning, from 19:00 one for the night. A change happens at each time."

            below: Column {
                width: parent.width
                spacing: 8

                Repeater {
                    model: page.rot.schedule

                    Row {
                        id: slot

                        required property var modelData
                        required property int index

                        width: parent.width
                        spacing: 10

                        TimeField {
                            time: slot.modelData.at
                            onEdited: t => {
                                const s = page.rot.schedule.slice();
                                s[slot.index] = { at: t, from: slot.modelData.from };
                                page.setRot({ schedule: s });
                            }
                        }

                        Chips {
                            width: parent.width - 72 - 40 - 20
                            options: page.sources
                            value: slot.modelData.from
                            onPicked: v => {
                                const s = page.rot.schedule.slice();
                                s[slot.index] = { at: slot.modelData.at, from: v };
                                page.setRot({ schedule: s });
                            }
                        }

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: dropMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                            Icon {
                                anchors.centerIn: parent
                                text: "\u{F0156}"
                                font.pixelSize: 15
                                color: Theme.textMuted
                            }

                            MouseArea {
                                id: dropMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.setRot({ schedule: page.rot.schedule.filter((_, i) => i !== slot.index) })
                            }
                        }
                    }
                }

                ActionButton {
                    icon: "\u{F0415}"
                    text: page.rot.schedule.length ? "Another time" : "Add a time"
                    onClicked: {
                        // the first of these free: 07:00, 19:00, 12:00, 22:00
                        const taken = page.rot.schedule.map(e => e.at);
                        const at = ["07:00", "19:00", "12:00", "22:00", "00:00"].find(t => !taken.includes(t)) ?? "06:00";
                        page.setRot({ schedule: page.rot.schedule.concat([{ at: at, from: "all" }]).sort((a, b) => a.at.localeCompare(b.at)) });
                    }
                }
            }
        }

        // Zen Browser theme (zen-theme.sh), recoloured on every change
        SettingRow {
            visible: page.zenFound
            icon: "\u{F059F}"
            title: "Zen Browser in these colours"
            text: page.zenOn ? "Its tabs, sidebar, address bar and menus follow the wallpaper and the mode. Restart Zen to see a change." : "Its tabs, sidebar, address bar and menus in the wallpaper's colours: a stylesheet in Zen's profile, no extension. Your own userChrome.css stays."

            Toggle {
                checked: page.zenOn
                onToggled: {
                    page.zenOn = !page.zenOn;
                    zen.exec([Paths.script("look/zen-theme.sh"), page.zenOn ? "on" : "off"]);
                }
            }
        }

        // VS Code theme (app-colours.sh), recoloured on every change
        SettingRow {
            visible: page.apps.vscode !== undefined
            icon: "\u{F0A1E}"
            title: "VS Code in these colours"
            text: page.apps.vscodeOn ? "Its own theme, Auch Wallpaper, follows the wallpaper, the scheme and the mode at once. Off puts back the theme it had."
                : "A theme of its own (Auch Wallpaper, an extension of ours put in VS Code once) in the wallpaper's colours, changing with them while it's open."

            Toggle {
                checked: page.apps.vscodeOn ?? false
                onToggled: {
                    const on = !(page.apps.vscodeOn ?? false);
                    page.apps = Object.assign({}, page.apps, { vscodeOn: on });
                    appsSet.command = [Paths.script("look/app-colours.sh"), "vscode", on ? "on" : "off"];
                    appsSet.running = true;
                }
            }
        }

        SettingRow {
            icon: "\u{F003B}"
            title: "Other apps"
            text: "Discord through Vencord or Vesktop: " + (page.apps.discord ? "switch the theme Auch Wallpaper on in its Themes tab once." : "not here (plain Discord takes no themes).")
                + " Spotify through spicetify: " + (page.apps.spotify ? "spicetify config current_theme Auch, then spicetify apply, once." : "not here.")
                + " Obsidian: " + (page.apps.obsidian ? "switch the auch snippet on in Settings → Appearance → CSS snippets, in each vault." : "not here.")
                + " Telegram: Settings → Chat Settings → Choose from file, ~/.local/state/auch/auch.tdesktop-palette. Each follows every change after that."
        }

        SettingRow {
            icon: Toggles.dark ? "\u{F0594}" : "\u{F0599}"
            title: "Light or dark"
            text: "The whole desktop, the shell and the apps that follow it."

            below: Chips {
                options: [
                    { label: "Light", value: "light", icon: "\u{F0595}" },
                    { label: "Dark", value: "dark", icon: "\u{F0594}" }
                ]
                value: Toggles.dark ? "dark" : "light"
                onPicked: v => {
                    if ((v === "dark") !== Toggles.dark)
                        Toggles.flip("dark");
                }
            }
        }

        SettingRow {
            icon: "\u{F0F5F}"
            title: "Dark on a schedule"
            text: Prefs.themeSchedule === "sun" ? "Dark from sunset (" + NightSchedule.darkFrom + ") to sunrise (" + NightSchedule.darkTo + "), from the weather's times. Switching by hand holds until the next change."
                : Prefs.themeSchedule === "custom" ? "Dark between these times. Switching by hand holds until the next change."
                : "Off: it stays as you set it."

            below: Column {
                width: parent.width
                spacing: 10

                Chips {
                    options: [
                        { label: "Off", value: "off" },
                        { label: "Sunset to sunrise", value: "sun" },
                        { label: "Custom times", value: "custom" }
                    ]
                    value: Prefs.themeSchedule
                    onPicked: v => Prefs.themeSchedule = v
                }

                Row {
                    visible: Prefs.themeSchedule === "custom"
                    spacing: 10

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Dark from"
                        color: Theme.textMuted
                    }

                    TimeField {
                        anchors.verticalCenter: parent.verticalCenter
                        time: Prefs.darkFrom
                        onEdited: t => Prefs.darkFrom = t
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 6
                        text: "to"
                        color: Theme.textMuted
                    }

                    TimeField {
                        anchors.verticalCenter: parent.verticalCenter
                        time: Prefs.darkTo
                        onEdited: t => Prefs.darkTo = t
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0E09}"
            title: "Live wallpaper"
            text: Prefs.liveWallpaper === "city"
                ? (page.cityReady ? "City rain (the Cypher style's): the night city with rain falling in three layers, the neon flickering, the wet street rippling, lightning now and then. Moves only while the desktop shows." : "City rain: its city is being drawn (a few seconds, here on this machine).")
                : Prefs.liveWallpaper === "train"
                ? (page.trainReady ? "Night train (Persona-Quickshell's, Persona 3 Reload art): clouds and water flowing, stars, the window bars going by, and the scene leaning towards the pointer. Moves only while the desktop shows." : "Night train: its pictures aren't here yet (about 15 MB from Persona-Quickshell's repo, for your desktop only).")
                : Prefs.liveWallpaper
                ? "Space: hills and pines under a pale moon, stars, shooting stars and ships, drawn as it goes. It slides a little at each workspace and moves only while the desktop shows. Picking a picture puts it away."
                : "Off: the picture. Space draws a world instead, hills and pines under a pale moon, that slides a little at each workspace. Night train is Persona's train at night, living. City rain is the Cypher style's night city in the rain."

            ActionButton {
                visible: Prefs.liveWallpaper === "train" && !page.trainReady
                text: trainFetch.running ? "Getting them…" : "Get its pictures"
                onClicked: trainFetch.running = true
            }

            ActionButton {
                visible: Prefs.liveWallpaper === "space"
                text: "New world"
                onClicked: Prefs.liveSeed = 1 + Math.floor(Math.random() * 997)
            }

            below: Column {
                spacing: 10

                Chips {
                    options: [{ label: "Off", value: "" }, { label: "Space", value: "space" }, { label: "Night train", value: "train" }, { label: "City rain", value: "city" }]
                    value: Prefs.liveWallpaper
                    onPicked: v => {
                        Prefs.liveWallpaper = v;
                        if (v === "train" && !page.trainReady)
                            trainFetch.running = true;
                        if (v === "city" && !page.cityReady)
                            cityMake.running = true;
                    }
                }

                Chips {
                    visible: Prefs.liveWallpaper === "space"
                    options: [{ label: "Dusk", value: "dusk" }, { label: "Mist", value: "mist" }, { label: "Rose", value: "rose" }, { label: "Night", value: "night" }, { label: "Theme", value: "theme" }]
                    value: Prefs.liveMood
                    onPicked: v => Prefs.liveMood = v
                }

                // in front of the far hills: more hills, the sea or a city
                Chips {
                    visible: Prefs.liveWallpaper === "space"
                    options: [{ label: "Hills", value: "hills" }, { label: "Sea", value: "sea" }, { label: "City", value: "city" }]
                    value: Prefs.liveScene
                    onPicked: v => Prefs.liveScene = v
                }

                // each part on or off
                Flow {
                    visible: Prefs.liveWallpaper === "space"
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: [["stars", "Stars"], ["shooting", "Shooting stars"], ["ships", "Ships"], ["trees", "Trees"], ["rocks", "Rocks and bases"], ["traveller", "A traveller"]]

                        ActionButton {
                            required property var modelData
                            readonly property bool on: (Prefs.liveParts ?? {})[modelData[0]] ?? true
                            text: (on ? "✓ " : "") + modelData[1]
                            primary: on
                            onClicked: {
                                const next = Object.assign({ stars: true, shooting: true, ships: true, trees: true, rocks: true, traveller: true }, Prefs.liveParts ?? {});
                                next[modelData[0]] = !on;
                                Prefs.liveParts = next;
                            }
                        }
                    }
                }

                Row {
                    visible: Prefs.liveWallpaper !== ""
                    spacing: 14

                    // what it looks like, small and still (the train: its picture)
                    Image {
                        visible: Prefs.liveWallpaper === "train" && page.trainReady
                        width: 256
                        height: 144
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(512, 288)
                        asynchronous: true
                        source: visible ? "file://" + (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/auch/living/train/bg.png" : ""
                    }
                    ClippingRectangle {
                        visible: Prefs.liveWallpaper === "city" && page.cityReady
                        width: 256
                        height: 144
                        radius: 12
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.text, 0.15)

                        CityScene {
                            anchors.fill: parent
                            dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/auch/living/city"
                            moving: false
                            at: 3.4
                        }
                    }
                    ClippingRectangle {
                        visible: Prefs.liveWallpaper === "space"
                        width: 256
                        height: 144
                        radius: 12
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.text, 0.15)

                        LiveWallView {
                            anchors.fill: parent
                            mood: Prefs.liveMood
                            seed: Prefs.liveSeed
                            stars: Prefs.liveParts?.stars ?? true
                            shooting: Prefs.liveParts?.shooting ?? true
                            ships: Prefs.liveParts?.ships ?? true
                            trees: Prefs.liveParts?.trees ?? true
                            rocks: Prefs.liveParts?.rocks ?? true
                            traveller: Prefs.liveParts?.traveller ?? true
                            scene: Prefs.liveScene
                            time: 3.2
                            moving: false
                        }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Toggle {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: Prefs.liveMotion
                            onToggled: Prefs.liveMotion = !Prefs.liveMotion
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Prefs.liveMotion ? "Moving on an empty desktop" : "Still"
                            color: Theme.textMuted
                            font.pixelSize: Theme.smallSize
                        }
                    }
                }
            }
        }

        // parallax: drawn bigger and slid per workspace (after end-4)
        SettingRow {
            icon: "\u{F0976}"
            title: "Wallpaper parallax"
            text: Prefs.liveWallpaper !== "" ? "For a picture: the live wallpaper has its own slide."
                : Prefs.wallParallax ? "The picture is drawn a little bigger than the screen and slides a short way at each workspace (1 at its left edge, 10 at its right), so the windows seem to float in front of it. Not for videos."
                : "Off: the picture stays put. On, it's drawn a little bigger and slides a short way at each workspace, for depth."

            Toggle {
                checked: Prefs.wallParallax
                onToggled: Prefs.wallParallax = !Prefs.wallParallax
            }

            below: Chips {
                visible: Prefs.wallParallax
                options: [{ label: "Subtle", value: 1.05 }, { label: "Some", value: 1.1 }, { label: "Deep", value: 1.2 }]
                value: Prefs.wallParallaxZoom
                onPicked: v => Prefs.wallParallaxZoom = v
            }
        }

        SettingRow {
            icon: "\u{F07FD}"
            title: "3D depth"
            text: Prefs.wallDepth ? "The picture's near parts shift more than its far ones as the pointer moves over the desktop: the subject (cut out as for the trace transition) in front of the world, or a landscape's ground in front of its sky. It sways slowly by itself when the pointer is elsewhere. In place of the parallax while on; widgets set behind the subject sit in front meanwhile."
                : "Off: the picture stays flat. On, near parts shift more than far ones as the pointer moves over the desktop."

            Toggle {
                checked: Prefs.wallDepth
                onToggled: Prefs.wallDepth = !Prefs.wallDepth
            }

            below: Chips {
                visible: Prefs.wallDepth
                options: [{ label: "Subtle", value: 8 }, { label: "Some", value: 14 }, { label: "Deep", value: 24 }]
                value: Prefs.wallDepthStrength
                onPicked: v => Prefs.wallDepthStrength = v
            }
        }

        SettingRow {
            icon: "\u{F049F}"
            title: "Random wallpaper"
            text: "A picture at random from the site picked becomes the wallpaper, kept in " + Wallpapers.dir.replace(Paths.home, "~") + "/anime/<site>/sfw (or nsfw). Safe-rated" + (Booru.wallNsfwAllowed ? " unless NSFW, below, is on; the Anime tab's own switch doesn't count." : ".")

            ActionButton {
                text: "Random"
                onClicked: Booru.randomWallpaper(Prefs.wallRandomSite)
            }

            below: Chips {
                options: Booru.randomSites.map(s => ({ label: s.name, value: s.id }))
                value: Booru.randomSites.some(s => s.id === Prefs.wallRandomSite) ? Prefs.wallRandomSite : Booru.randomSites[0].id
                onPicked: v => Prefs.wallRandomSite = v
            }
        }

        // hidden while NSFW is disallowed (Booru.wallNsfwAllowed)
        SettingRow {
            visible: Booru.wallNsfwAllowed
            icon: "\u{F0209}"
            title: "NSFW random wallpapers"
            text: "On: NSFW pictures only. Only yande.re has any; the other sites stay safe either way."

            Toggle {
                checked: Prefs.wallRandomNsfw
                onToggled: Prefs.wallRandomNsfw = !Prefs.wallRandomNsfw
            }
        }

        SettingRow {
            icon: "\u{F03D8}"
            title: "Colour"
            text: "Which of the wallpaper's colours the theme is built from; each wallpaper remembers its own."

            below: Row {
                spacing: 8

                Repeater {
                    model: Wallpapers.coloursOf === Wallpapers.current ? Wallpapers.colours : []

                    delegate: Rectangle {
                        id: swatch

                        required property string modelData
                        required property int index
                        readonly property bool chosen: index === Wallpapers.colourIndex(Wallpapers.current)

                        width: 34
                        height: 34
                        radius: 17
                        color: "transparent"
                        border.width: 2
                        border.color: chosen ? Theme.text : swatchMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.4) : "transparent"

                        Rectangle {
                            anchors.centerIn: parent
                            width: swatch.chosen ? 22 : 26
                            height: width
                            radius: width / 2
                            color: swatch.modelData
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.text, 0.3)
                        }

                        MouseArea {
                            id: swatchMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Wallpapers.setColour(Wallpapers.current, swatch.index)
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0E0C}"
            title: "Scheme style"
            text: "How the colour becomes a palette: tonal spot is calm, vibrant and expressive are bolder, fidelity and content stay closest to the picture."

            below: Chips {
                options: ["tonal-spot", "vibrant", "expressive", "fidelity", "content", "rainbow", "fruit-salad", "neutral", "monochrome"]
                    .map(s => ({ label: s.replace("-", " "), value: s }))
                value: page.scheme
                onPicked: s => {
                    page.scheme = s;
                    page.run([Paths.script("wallpaper/wall-menu.sh"), "scheme", s]);
                }
            }
        }

        // window ring: accent into a second colour (ring-second state file)
        SettingRow {
            icon: "\u{F0E09}"
            title: "Window ring"
            text: "The focused window's border runs from the accent into a second colour: the scheme's second one, its third, none (the accent alone), or one of these."

            below: Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: [["secondary", "Second", ""], ["tertiary", "Third", ""], ["accent", "Accent only", ""],
                        ["#ff6b9d", "", "#ff6b9d"], ["#ffb35c", "", "#ffb35c"], ["#ffe066", "", "#ffe066"], ["#8ee88b", "", "#8ee88b"], ["#5cd6ff", "", "#5cd6ff"], ["#b392ff", "", "#b392ff"]]

                    ActionButton {
                        required property var modelData
                        readonly property bool on: page.ringSecond === modelData[0]
                        text: modelData[1] !== "" ? (on ? "✓ " : "") + modelData[1] : (on ? "✓" : " ")
                        primary: on && modelData[2] === ""
                        width: modelData[2] !== "" ? 34 : implicitWidth

                        Rectangle {
                            visible: parent.modelData[2] !== ""
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: height / 2
                            color: parent.modelData[2] || "transparent"
                            border.width: parent.on ? 2 : 0
                            border.color: Theme.text
                        }

                        onClicked: {
                            page.ringSecond = modelData[0];
                            Quickshell.execDetached(["sh", "-c", 'mkdir -p "$HOME/.local/state/auch" && printf "%s\\n" "$1" > "$HOME/.local/state/auch/ring-second" && hyprctl reload >/dev/null', "sh", modelData[0]]);
                        }
                    }
                }
            }
        }

        // little touches, after Persona-Quickshell's
        SettingRow {
            icon: "\u{F0E0C}"
            title: "A ripple where you click the desktop"
            text: "A ring that grows and fades where the empty desktop is clicked."

            Toggle {
                checked: Prefs.clickRipple
                onToggled: Prefs.clickRipple = !Prefs.clickRipple
            }
        }

        // the glass leaning towards the ring's second colour (Theme.glassy)
        SettingRow {
            icon: "\u{F0E09}"
            title: "Glass tint"
            text: "The bar's islands, the cards and popups lean towards the window ring's second colour (above)."

            below: Chips {
                options: [{ label: "Off", value: 0 }, { label: "A hint", value: 0.06 }, { label: "Some", value: 0.12 }, { label: "Strong", value: 0.2 }]
                value: Prefs.glassTint
                onPicked: v => Prefs.glassTint = v
            }
        }

        // colour targets (wall-menu.sh targets); the shell always follows
        SettingRow {
            icon: "\u{F0E09}"
            title: "Wallpaper colours for"
            text: "Each one lit takes the wallpaper's (or the scheme's) colours; one turned off keeps the colours it has now. The shell always follows."

            below: Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: [["hyprland", "Window borders"], ["terminal", "Terminal (kitty, Yazi, fastfetch, Neovim)"], ["gtk", "GTK apps"], ["qt", "Qt apps"]]

                    ActionButton {
                        required property var modelData
                        readonly property bool on: !page.targetsOff.includes(modelData[0])
                        text: (on ? "✓ " : "") + modelData[1]
                        primary: on
                        onClicked: {
                            const off = on ? page.targetsOff.concat([modelData[0]]) : page.targetsOff.filter(t => t !== modelData[0]);
                            page.targetsOff = off;
                            page.run([Paths.script("wallpaper/wall-menu.sh"), "targets"].concat(off.length ? off : ["none"]));
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F03D8}"
            title: "Colours from"
            text: "The wallpaper, or one of 57 ready-made schemes (editor schemes such as Dracula, Kanagawa, One Dark and Solarized, and gemstones) for the shell, Hyprland, kitty, GTK and Qt alike; dark or light follows the mode. Pick one… tries each live as you move through the list (Super+Ctrl+T): Enter keeps it, Esc goes back."

            ActionButton {
                icon: "\u{F03D8}"
                text: "Pick one…"
                primary: true
                onClicked: Bus.card = "themes"
            }

            below: Chips {
                // the wallpaper's, the one in use, and yours
                options: [{ label: "The wallpaper", value: "" }]
                    .concat(page.preset !== "" && !page.mine.includes(page.preset) ? [{ label: page.preset.split("-").map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" "), value: page.preset }] : [])
                    .concat(page.mine.map(n => ({ label: n, value: n, icon: "\u{F0E09}" })))
                value: page.preset
                onPicked: v => {
                    page.preset = v;
                    page.run([Paths.script("wallpaper/wall-menu.sh"), "preset", v || "off"]);
                }
            }
        }

        // ── Make your own (after lyne-dots, our own code) ──
        // one colour and a style; matugen builds the rest, previewed before saving
        SettingRow {
            icon: "\u{F0266}"
            title: "Make your own"
            text: "Pick one colour and a style: the whole scheme is built from it, for the shell, Hyprland, kitty, GTK, Qt, Zen and Neovim alike. Super+Shift+C copies a colour from the screen; Paste takes it."

            below: Column {
                width: parent.width
                spacing: 10

                Row {
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 34
                        radius: 17
                        color: page.seedOk ? page.seed : "transparent"
                        border.width: 1
                        border.color: Theme.islandBorder
                    }

                    TextField {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 130
                        text: page.seed
                        placeholder: "#3a86ff"
                        mono: true
                        onEdited: t => page.seed = t.trim()
                    }

                    ActionButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Paste"
                        onClicked: pasteColour.running = true
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: ["#e53935", "#fb8c00", "#fdd835", "#7cb342", "#00897b", "#00acc1", "#1e88e5", "#3949ab", "#8e24aa", "#d81b60", "#6d4c41", "#546e7a"]

                        Rectangle {
                            required property string modelData
                            width: 26
                            height: 26
                            radius: 13
                            color: modelData
                            border.width: page.seed.toLowerCase() === modelData ? 3 : 0
                            border.color: Theme.text

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.seed = parent.modelData
                            }
                        }
                    }
                }

                Chips {
                    options: [
                        { label: "Tonal", value: "tonal-spot" }, { label: "Vibrant", value: "vibrant" },
                        { label: "Expressive", value: "expressive" }, { label: "Faithful", value: "fidelity" },
                        { label: "Rainbow", value: "rainbow" }, { label: "Fruit salad", value: "fruit-salad" },
                        { label: "Neutral", value: "neutral" }, { label: "Mono", value: "monochrome" }
                    ]
                    value: page.seedStyle
                    onPicked: v => page.seedStyle = v
                }

                // the preview: a bar, a card and its buttons in the new colours
                Rectangle {
                    visible: page.preview.surface !== undefined
                    width: Math.min(parent.width, 460)
                    height: previewCol.implicitHeight + 28
                    radius: 18
                    color: page.preview.surface ?? "transparent"
                    border.width: 1
                    border.color: page.preview.outline_variant ?? "transparent"

                    Column {
                        id: previewCol
                        x: 14
                        y: 14
                        width: parent.width - 28
                        spacing: 10

                        // a bar
                        Rectangle {
                            width: parent.width
                            height: 34
                            radius: 17
                            color: page.preview.surface_container ?? "transparent"

                            Rectangle {
                                x: 6
                                anchors.verticalCenter: parent.verticalCenter
                                width: 52
                                height: 24
                                radius: 12
                                color: page.preview.primary ?? "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "1 2 3"
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: page.preview.on_primary ?? "black"
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "12:30"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                color: page.preview.on_surface ?? "black"
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Repeater {
                                    model: ["secondary", "tertiary", "error"]

                                    Rectangle {
                                        required property string modelData
                                        width: 12
                                        height: 12
                                        radius: 6
                                        color: page.preview[modelData] ?? "transparent"
                                    }
                                }
                            }
                        }

                        // a card
                        Rectangle {
                            width: parent.width
                            height: cardCol.implicitHeight + 24
                            radius: 14
                            color: page.preview.surface_container_high ?? "transparent"

                            Column {
                                id: cardCol
                                x: 12
                                y: 12
                                width: parent.width - 24
                                spacing: 6

                                Text {
                                    text: "Wi-Fi"
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: page.preview.on_surface ?? "black"
                                }
                                Text {
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    text: "Connected, 5 GHz. Text and the quieter text under it, as cards show them."
                                    font.pixelSize: 12
                                    color: page.preview.on_surface_variant ?? "black"
                                }
                                Row {
                                    spacing: 6

                                    Rectangle {
                                        width: 84
                                        height: 28
                                        radius: 14
                                        color: page.preview.primary ?? "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "Connect"
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                            color: page.preview.on_primary ?? "black"
                                        }
                                    }
                                    Rectangle {
                                        width: 84
                                        height: 28
                                        radius: 14
                                        color: page.preview.secondary_container ?? "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "Forget"
                                            font.pixelSize: 12
                                            color: page.preview.on_secondary_container ?? "black"
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Row {
                    spacing: 8

                    TextField {
                        id: schemeName
                        anchors.verticalCenter: parent.verticalCenter
                        width: 180
                        placeholder: "A name: ocean, my-red…"
                        onEdited: t => text = t
                    }

                    ActionButton {
                        anchors.verticalCenter: parent.verticalCenter
                        primary: true
                        text: "Save and use"
                        onClicked: {
                            const name = schemeName.text.trim().toLowerCase().replace(/[^a-z0-9-]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 32);
                            if (!name || !page.seedOk)
                                return;
                            page.run(["sh", "-c", '"$1" make "$2" "$3" "$4" >/dev/null && "$1" preset "$2"', "sh",
                                Paths.script("wallpaper/wall-menu.sh"), name, page.seed, page.seedStyle]);
                            page.preset = name;
                        }
                    }
                }

                // your schemes: × deletes one
                Flow {
                    visible: page.mine.length > 0
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: page.mine

                        BarButton {
                            required property string modelData
                            icon: "\u{F0156}"
                            text: modelData
                            tooltip: "Delete this scheme of yours"
                            onClicked: page.run([Paths.script("wallpaper/wall-menu.sh"), "forget", modelData])
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0A3A}"
            title: "Rounded screen corners"
            text: "A small black curve in each corner, over everything, as a phone's glass. Gone while a window is fullscreen."

            below: Chips {
                options: [{ label: "Off", value: 0 }, { label: "Small", value: 10 }, { label: "Medium", value: 16 }, { label: "Large", value: 24 }]
                value: Prefs.screenCorners
                onPicked: v => Prefs.screenCorners = v
            }
        }

        // Hyprland's blur noise and the shell's GrainLayer
        SettingRow {
            icon: "\u{F0D7C}"
            title: "Grain"
            text: Prefs.grain <= 0 ? "Off: smooth glass."
                : Prefs.grainWhere === "everything" ? "A fine film of grain over the whole screen, windows and bar too (not over a fullscreen window)."
                : Prefs.grainWhere === "wallpaper" ? "Grain on the glass (see-through windows, the shell's panels) and on the wallpaper."
                : "Grain on the glass: see-through windows like the terminal, the bar and the panels. A window drawn solid shows none."

            below: Column {
                spacing: 10

                Chips {
                    options: [{ label: "Off", value: 0 }, { label: "Fine", value: 0.02 }, { label: "Light", value: 0.05 }, { label: "Medium", value: 0.09 }, { label: "Strong", value: 0.15 }]
                    value: Prefs.grain
                    onPicked: v => {
                        Prefs.grain = v;
                        page.run(["sh", "-c", 'mkdir -p "$HOME/.local/state/auch" && printf "%s\\n" "$1" > "$HOME/.local/state/auch/grain" && hyprctl eval "hl.config({ decoration = { blur = { noise = $1 } } })" > /dev/null', "sh", String(v)]);
                    }
                }

                Chips {
                    visible: Prefs.grain > 0
                    options: [{ label: "Glass", value: "glass" }, { label: "Glass and wallpaper", value: "wallpaper" }, { label: "Everything", value: "everything" }]
                    value: Prefs.grainWhere
                    onPicked: v => Prefs.grainWhere = v
                }
            }
        }

        SettingRow {
            icon: "\u{F075A}"
            title: "Music in the cover's colour"
            text: "The music card and widget take their accent from what's playing's cover (a cover the player keeps on this machine; web ones keep the theme's)."

            Toggle {
                checked: Prefs.musicArtColours
                onToggled: Prefs.musicArtColours = !Prefs.musicArtColours
            }
        }

        // dynamic wallpapers (dynamic-wall.py): a .heic split into pictures, kept
        // out of the picker, switched by a timer
        SettingRow {
            icon: "\u{F0599}"
            title: "Dynamic wallpapers"
            text: page.dynMsg !== "" ? page.dynMsg
                : "A macOS dynamic wallpaper (.heic, e.g. from dynamicwallpaper.club): one scene at several times of day, the right one put up by itself as the hours go by or the sun moves. Only here: the picker never shows them, and picking any other wallpaper ends one."

            Row {
                spacing: 6

                ActionButton {
                    text: page.makeOpen ? "Close" : "Make one…"
                    onClicked: page.makeOpen = !page.makeOpen
                }
                ActionButton {
                    text: dynRun.running ? "Working…" : "Import…"
                    onClicked: if (!dynRun.running) heicFile.open()
                }
            }
        }

        // Make one: your own pictures, each from a time of day to the next
        Column {
            visible: page.makeOpen
            width: parent.width
            spacing: 8

            Label {
                width: parent.width
                text: "Your own pictures, each shown from its time until the next one's; the last stays on past midnight until the first. 2 to 12 of them."
                wrapMode: Text.Wrap
                font.pixelSize: Theme.smallSize
                color: Look.muted
            }

            TextField {
                text: page.makeName
                placeholder: "A name for it (my-day, seasons…), then Enter"
                onEdited: t => page.makeName = t
            }

            Repeater {
                model: page.makeSlots

                Row {
                    id: slotRow

                    required property var modelData
                    required property int index

                    spacing: 8

                    TextField {
                        width: 90
                        mono: true
                        text: slotRow.modelData.time
                        placeholder: "HH:MM"
                        onEdited: t => page.setSlot(slotRow.index, "time", t.trim())
                    }

                    Rectangle {
                        width: 96
                        height: 54
                        radius: 8
                        color: Theme.tileFill
                        clip: true
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            anchors.fill: parent
                            visible: slotRow.modelData.path !== ""
                            source: slotRow.modelData.path !== "" ? "file://" + slotRow.modelData.path : ""
                            sourceSize.width: 192
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                        Label {
                            anchors.centerIn: parent
                            visible: slotRow.modelData.path === ""
                            text: "no picture"
                            font.pixelSize: Theme.smallSize
                            color: Look.muted
                        }
                    }

                    ActionButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: slotRow.modelData.path === "" ? "Pick…" : "Change…"
                        onClicked: {
                            page.slotPicking = slotRow.index;
                            slotFile.open();
                        }
                    }
                    ActionButton {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: page.makeSlots.length > 2
                        text: "Remove"
                        onClicked: page.makeSlots = page.makeSlots.filter((x, i) => i !== slotRow.index)
                    }
                }
            }

            Row {
                spacing: 6

                ActionButton {
                    visible: page.makeSlots.length < 12
                    text: "Add a time"
                    onClicked: page.makeSlots = page.makeSlots.concat([{ time: "", path: "" }])
                }
                ActionButton {
                    text: dynRun.running ? "Making it…" : "Make it"
                    primary: true
                    onClicked: page.makeIt()
                }
            }
        }

        Repeater {
            model: page.dynSets

            SettingRow {
                id: dynRow

                required property var modelData
                readonly property var d: modelData
                readonly property string how: d.kind === "solar" ? "the sun" : d.kind === "h24" ? "the hour" : d.kind === "apr" ? "dark or light mode" : ""

                icon: "\u{F0E09}"
                title: d.name.replace(/[-_]+/g, " ").replace(/^./, c => c.toUpperCase())
                text: d.frames.length + " pictures" + (dynRow.how ? ", by " + dynRow.how : ", no schedule in it")
                    + (d.following ? ". In use: follows " + dynRow.how + "." : d.active ? ". On screen, standing still (Use follows again)." : ".")

                Row {
                    spacing: 6

                    ActionButton {
                        text: dynRow.d.following ? "Stop" : "Use"
                        primary: !dynRow.d.following
                        onClicked: if (!dynRun.running) page.dynDo(dynRow.d.following ? ["stop"] : ["use", dynRow.d.name])
                    }
                    ActionButton {
                        visible: !dynRow.d.active
                        text: "Remove"
                        onClicked: if (!dynRun.running) page.dynDo(["remove", dynRow.d.name])
                    }
                }

                // its pictures in order, the one for now ringed
                below: Flow {
                    width: parent ? parent.width : 300
                    spacing: 4

                    Repeater {
                        model: dynRow.d.frames

                        Rectangle {
                            required property string modelData
                            width: 64
                            height: 36
                            radius: 6
                            color: Theme.tileFill
                            border.width: modelData === dynRow.d.now ? 2 : 0
                            border.color: Theme.primary
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: parent.border.width
                                source: "file://" + parent.modelData
                                sourceSize.width: 128
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }
                    }
                }
            }
        }

        SettingRow {
            icon: "\u{F0E09}"
            title: "Transition"
            text: "How a new wallpaper comes in. Trace: a picture with a subject (a person, an animal, a car) has its outline drawn by a thin line first, then the world grows out of it; one without becomes colonies. Colonies: square cells eat in from a few random spots. Melt: it runs down in columns. Peel: it curls off like a page. Ripple: a wave rings out. Glitch: it tears and splits. CRT: an old TV switching off and on. Pixelate: it breaks into squares and back. Dissolve: it burns away in glowing patches. Shatter: it cracks and the shards fall. Stripes: slanted bands sweep it across. Iris: it closes into a circle and the new one opens out. Blinds: slats turn over. Random takes another each time. A dark/ and a light/ folder in the wallpaper folder keep random wallpapers to the mode's."

            below: Chips {
                options: ["trace", "colonies", "melt", "peel", "ripple", "glitch", "crt", "pixelate", "dissolve", "shatter", "stripes", "iris", "blinds", "circle", "magic", "duotone", "grow", "fade", "wipe", "wave", "outer", "center", "left", "right", "top", "bottom", "random", "none"]
                    .map(s => ({ label: s, value: s }))
                value: page.transition
                onPicked: s => {
                    page.transition = s;
                    page.run([Paths.script("wallpaper/wall-menu.sh"), "transition", s]);
                }
            }
        }

        // trace cut-outs (wall-fx.py): model, then each wallpaper once
        SettingRow {
            visible: page.transition === "trace" || page.transition === "random"
            icon: "\u{F0E1E}"
            title: "Outlines for trace"
            text: !page.fx.imports && page.fx.plain
                ? `${page.fx.cutouts} wallpaper${page.fx.cutouts === 1 ? "" : "s"} looked at. The subject is found the simple way: what stands out from the colours round the edges, so a clear subject on a calm background traces and a busy picture comes in as colonies. For outlines from a model: sudo pacman -S python-onnxruntime-cpu.`
                    + (page.fxMsg ? " " + page.fxMsg : "")
                : !page.fx.imports
                ? "Finding the subject needs imagemagick, or onnxruntime and a model (sudo pacman -S python-onnxruntime-cpu). Until then every wallpaper comes in as colonies."
                : !page.fx.model
                ? "Download the cut-out model (IS-Net, 179 MB; it runs on this machine, nothing is sent anywhere). Until then every wallpaper comes in as colonies."
                : page.fx.preparing
                ? `Cutting out ${page.fx.preparing.now} (${page.fx.preparing.done + 1} of ${page.fx.preparing.of})…`
                : `${page.fx.cutouts} wallpaper${page.fx.cutouts === 1 ? "" : "s"} cut out. Each one is cut out the first time it's set and kept; Cut out all does the rest now, in the background. Fast takes a second or two and under 1 GB a picture; Finer draws cleaner outlines but takes half a minute and over 3 GB each.`
                    + (page.fxMsg ? " " + page.fxMsg : "")

            Row {
                spacing: 8

                ActionButton {
                    visible: !page.fx.model && page.fx.imports && !page.fxBusy
                    primary: true
                    icon: "\u{F01DA}"
                    text: "Download"
                    onClicked: page.fxDo(["setup", "fast"])
                }

                ActionButton {
                    visible: (!!page.fx.model && page.fx.imports || !page.fx.imports && page.fx.plain) && !page.fx.preparing && !page.fxBusy
                    text: "Cut out all"
                    onClicked: page.fxDo(["prepare"])
                }

                ActionButton {
                    visible: page.fx.cutouts > 0 && !page.fx.preparing && !page.fxBusy
                    text: "Forget them"
                    onClicked: page.fxDo(["clear"])
                }

                Label {
                    visible: page.fxBusy && !page.fx.preparing
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Downloading…"
                    color: Theme.textMuted
                }
            }

            // which model (downloaded when first picked)
            below: Chips {
                visible: !!page.fx.model && page.fx.imports
                options: [{ label: "Fast", value: "fast" }, { label: "Finer (slow, 3+ GB)", value: "fine" }]
                value: page.fx.model ?? "fast"
                onPicked: v => page.fxDo(["setup", v])
            }
        }

        SettingRow {
            icon: "\u{F0266}"
            title: "A plain colour"
            text: "Instead of a picture; the colours follow it as they would a picture's."

            below: Row {
                spacing: 8

                Repeater {
                    model: ["#000000", "#1c1c1c", "#3a3a3a", "#f2f2f2", "#d71921", "#1f3a5f", "#2f4f3a", "#5b3a29"]

                    Rectangle {
                        id: plain

                        required property string modelData

                        width: 30
                        height: 30
                        radius: 9
                        color: modelData
                        border.width: plainArea.containsMouse ? 2 : 1
                        border.color: plainArea.containsMouse ? Look.accent : Theme.withAlpha(Theme.text, 0.25)

                        MouseArea {
                            id: plainArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.run([Paths.script("wallpaper/wall-menu.sh"), "solid", plain.modelData])
                        }
                    }
                }
            }
        }
    }

    // ── Brightness ──
    // read on open, from the OSD, and every 3 s while shown (not right after a drag)
    property real brightness: -1
    property real brightnessMoved: 0

    Connections {
        target: Notifs
        function onOsd(kind, icon, label, text, value) {
            if (kind === "brightness" && value >= 0)
                page.brightness = value / 100;
        }
    }

    Timer {
        interval: 3000
        running: page.shown
        repeat: true
        onTriggered: if (Date.now() - page.brightnessMoved > 1500) readBrightness.running = true
    }

    Process {
        id: readBrightness
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            // "intel_backlight,backlight,500,50%,1000"
            onStreamFinished: {
                const f = text.trim().split(",");
                page.brightness = f.length >= 5 ? parseInt(f[2]) / parseInt(f[4]) : -1;
            }
        }
    }

    Timer {
        id: applyBrightness
        property int pending: 50
        interval: 120
        onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "set", pending + "%"])
    }

    Section {
        title: "Brightness"
        visible: page.brightness >= 0

        SettingRow {
            icon: "\u{F00DF}"
            title: "Screen brightness"
            text: "Also on the brightness keys."

            below: Slider {
                // the wheel scrolls the page, not this
                wheelAdjusts: false
                width: parent.width
                icon: "\u{F00DE}"
                fill: Look.accent
                fillContent: Look.accentInk
                value: page.brightness
                onMoved: v => {
                    page.brightness = v;
                    page.brightnessMoved = Date.now();
                    applyBrightness.pending = Math.max(1, Math.round(v * 100));
                    applyBrightness.restart();
                }
            }
        }
    }

    // ── Night light ───────────────────────────────────────────────────────
    Section {
        title: "Night light"
        note: NightSchedule.mode === "sun" ? "Sunset and sunrise come from the weather for where you are (wttr.in); until it has them, 18:30 and 06:30."
            : NightSchedule.mode === "custom" ? "It switches on and off at these times; a change by hand (Super+N) lasts until the next one."
            : ""

        SettingRow {
            icon: "\u{F0594}"
            title: "Night light"
            text: Toggles.nightlight ? "On · " + Toggles.nightTemp + " K, " + Toggles.nightGamma + " % bright" : "A warmer, dimmer screen for the evening (Super+N)."

            Toggle {
                checked: Toggles.nightlight
                onToggled: Toggles.flip("nightlight")
            }
        }

        // the Controls card's quick picks (cards/Controls.qml), here too
        SettingRow {
            title: "Presets"

            below: Flow {
                width: parent.width
                spacing: 6

                Repeater {
                    model: [["Candle", 2000], ["Warm", 3000], ["Soft", 4000], ["Mild", 5000]]

                    Choice {
                        required property var modelData
                        text: modelData[0] + " · " + modelData[1] + " K"
                        selected: Toggles.nightlight && Toggles.nightTemp === modelData[1]
                        fill: Look.accent
                        fillContent: Look.accentInk
                        onClicked: {
                            Quickshell.execDetached({
                                command: [Paths.script("system/nightlight.sh"), "set", String(modelData[1])],
                                environment: { NIGHTLIGHT_QUIET: "1" }
                            });
                            Toggles.refreshSoon();
                        }
                    }
                }

                Repeater {
                    model: [70, 80]

                    Choice {
                        required property int modelData
                        text: "Gamma " + modelData + "%"
                        selected: Toggles.nightlight && Toggles.nightGamma === modelData
                        fill: Look.accent
                        fillContent: Look.accentInk
                        onClicked: {
                            Quickshell.execDetached({
                                command: [Paths.script("system/nightlight.sh"), "gamma", String(modelData)],
                                environment: { NIGHTLIGHT_QUIET: "1" }
                            });
                            Toggles.refreshSoon();
                        }
                    }
                }
            }
        }

        SettingRow {
            title: "Warmth"
            text: "Lower is warmer: 6500 K is no change."

            // follows Toggles.nightTemp; shows the drag while dragging
            below: Slider {
                id: warmth

                property int pending: 0
                property real held: -1

                // the wheel scrolls the page, not this
                wheelAdjusts: false

                width: parent.width
                icon: "\u{F0594}"
                value: held >= 0 ? held : (6500 - Toggles.nightTemp) / 5000
                valueText: Math.round((6500 - value * 5000) / 100) * 100 + " K"
                fill: Theme.tertiary
                fillContent: Theme.tertiaryContent
                onMoved: v => {
                    held = v;
                    pending = Math.round((6500 - v * 5000) / 100) * 100;
                    applyWarmth.restart();
                    letGo.restart();
                }

                // Long enough for the night light's state to be read back.
                Timer {
                    id: letGo
                    interval: 1500
                    onTriggered: warmth.held = -1
                }

                Timer {
                    id: applyWarmth
                    interval: 150
                    onTriggered: {
                        Quickshell.execDetached({
                            command: [Paths.script("system/nightlight.sh"), "set", String(warmth.pending)],
                            environment: { NIGHTLIGHT_QUIET: "1" }
                        });
                        Toggles.refreshSoon();
                    }
                }
            }
        }

        SettingRow {
            title: "Brightness while on"
            text: "The night light also dims what's drawn (gamma): 100 % is no dimming. The screen's own brightness, above, stays as it is."

            below: Chips {
                options: [100, 90, 80, 70, 60, 50].map(g => ({ label: g + " %", value: g }))
                value: Toggles.nightGamma
                onPicked: g => {
                    Quickshell.execDetached({
                        command: [Paths.script("system/nightlight.sh"), "gamma", String(g)],
                        environment: { NIGHTLIGHT_QUIET: "1" }
                    });
                    Toggles.refreshSoon();
                }
            }
        }

        SettingRow {
            icon: "\u{F0F5E}"
            title: "Schedule"
            text: NightSchedule.mode === "sun" ? "Today " + NightSchedule.from + " → " + NightSchedule.to
                : NightSchedule.mode === "custom" ? Prefs.nightFrom + " → " + Prefs.nightTo
                : "Only when you switch it on."

            below: Column {
                width: parent.width
                spacing: 10

                Chips {
                    options: [
                        { label: "Off", value: "off" },
                        { label: "Sunset to sunrise", value: "sun" },
                        { label: "Custom times", value: "custom" }
                    ]
                    value: Prefs.nightSchedule
                    onPicked: v => Prefs.nightSchedule = v
                }

                Row {
                    visible: Prefs.nightSchedule === "custom"
                    spacing: 10

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "From"
                        color: Theme.textMuted
                    }

                    TimeField {
                        anchors.verticalCenter: parent.verticalCenter
                        time: Prefs.nightFrom
                        onEdited: t => Prefs.nightFrom = t
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 6
                        text: "to"
                        color: Theme.textMuted
                    }

                    TimeField {
                        anchors.verticalCenter: parent.verticalCenter
                        time: Prefs.nightTo
                        onEdited: t => Prefs.nightTo = t
                    }
                }
            }
        }
    }

    // ── OSD ──
    Section {
        title: "OSD"
        note: "What shows when you change the volume or the brightness, mute the mic, warm the screen or press Caps Lock."

        SettingRow {
            icon: "\u{F0E0F}"
            title: "Look"
            text: Prefs.osdLook === "omarchy" ? "Omarchy's: a square box low in the middle of the screen, with an accent border and a thin bar."
                : Prefs.osdLook === "end4" ? "end-4's: a rounded card under the bar, the icon in a circle, the name and value over a Material bar."
                : "A pill under the bar (in the dynamic island when it shows). Styles with their own (Pacman) keep theirs."

            below: Chips {
                options: [
                    { label: "Pill", value: "pill" },
                    { label: "Omarchy", value: "omarchy" },
                    { label: "end-4", value: "end4" }
                ]
                value: Prefs.osdLook === "omarchy" || Prefs.osdLook === "end4" ? Prefs.osdLook : "pill"
                onPicked: look => {
                    Prefs.osdLook = look;
                    // show it at once, at the volume's level
                    const v = Math.round(Audio.volume * 100);
                    Notifs.osd("volume", v === 0 ? "\uF026" : v < 50 ? "\uF027" : "\uF028", "Volume", v + "%", v);
                }
            }
        }

        SettingRow {
            icon: "\u{F0954}"
            title: "How long it stays"
            text: "After the last change."

            below: Chips {
                options: [1000, 1500, 2000, 3000].map(ms => ({ label: (ms / 1000) + " s", value: ms }))
                value: Prefs.osdMs
                onPicked: ms => Prefs.osdMs = ms
            }
        }

        SettingRow {
            icon: "\u{F0632}"
            title: "Caps Lock"
            text: "Show when Caps Lock goes on or off."

            Toggle {
                checked: Prefs.capsLockOsd
                onToggled: Prefs.capsLockOsd = !Prefs.capsLockOsd
            }
        }

        SettingRow {
            title: "See it"

            ActionButton {
                text: "Show it"
                onClicked: Notifs.osd("volume", "\u{F057E}", "Volume", "Test", 60)
            }
        }
    }

    // ── Theme ──
    // colours, animations, lock, terminal: each runs its own script
    property string scheme: ""
    property string transition: "trace"
    // what doesn't take the wallpaper's colours (wall-menu.sh targets)
    property var targetsOff: []
    // the window ring's second colour (hyprland/anim.lua)
    property string ringSecond: "secondary"
    // wall-fx.py --status: { imports, model, cutouts, preparing }
    property var fx: ({})
    property bool fxBusy: false
    property string fxMsg: ""

    function fxDo(args) {
        fxBusy = true;
        fxMsg = "";
        fxRun.exec([Paths.script("wallpaper/wall-fx.py")].concat(args));
        if (args[0] === "prepare")
            Qt.callLater(() => fxStatus.running = true);
    }

    Process {
        id: fxStatus
        command: [Paths.script("wallpaper/wall-fx.py"), "--status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.fx = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: fxRun
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.fxMsg = JSON.parse(text.trim().split("\n").pop()).msg ?? "";
                } catch (e) {}
                page.fxBusy = false;
                fxStatus.running = true;
            }
        }
    }

    // the count and what's being cut out, while it prepares
    Timer {
        interval: 3000
        repeat: true
        running: !!page.fx.preparing && page.visible
        onTriggered: fxStatus.running = true
    }
    property string preset: ""
    // your own colour schemes (wall-menu.sh mine), and the maker's choices
    property var mine: []
    property string seed: "#3a86ff"
    property string seedStyle: "tonal-spot"
    readonly property bool seedOk: /^#[0-9a-fA-F]{6}$/.test(seed)
    // the scheme the maker would make, in the mode in use: { role: "#hex" }
    property var preview: ({})
    onSeedChanged: previewSoon.restart()
    // the preview follows the mode too
    Connections {
        target: Toggles
        function onDarkChanged() {
            previewSoon.restart();
        }
    }
    onSeedStyleChanged: previewSoon.restart()
    property string animation: ""
    property var animations: []
    property string lockStyle: ""
    property string zshStyle: ""
    property string fastfetch: ""
    property var fastfetchLooks: []

    function run(cmd) {
        Quickshell.execDetached(cmd);
        reread.restart();
    }

    // the maker's preview: matugen's scheme for the colour, not saved
    Timer {
        id: previewSoon
        interval: 200
        onTriggered: {
            if (!page.seedOk || previewProc.running)
                return;
            previewProc.command = ["matugen", "color", "hex", page.seed, "--type", "scheme-" + page.seedStyle,
                "--mode", Toggles.dark ? "dark" : "light", "--dry-run", "--json", "hex"];
            previewProc.running = true;
        }
    }
    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(text).colors;
                    const mode = Toggles.dark ? "dark" : "light";
                    const out = {};
                    for (const k in c)
                        out[k] = c[k][mode]?.color ?? c[k].default?.color;
                    page.preview = out;
                } catch (e) {}
            }
        }
    }
    Process {
        id: pasteColour
        command: ["sh", "-c", "wl-paste -n 2>/dev/null | head -c 64"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /#?([0-9a-fA-F]{6})\b/.exec(text);
                if (m)
                    page.seed = "#" + m[1].toLowerCase();
            }
        }
    }

    // the colour scheme picker closed: what it left in use
    property string lastCard: ""
    Connections {
        target: Bus
        function onCardChanged() {
            if (page.lastCard === "themes" && Bus.card !== "themes" && !read.running)
                read.running = true;
            page.lastCard = Bus.card;
        }
    }

    // What each script has now, in one go: KEY=VALUE lines.
    Process {
        id: read
        command: ["sh", "-c", `
            echo "scheme=$("$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh" scheme)"
            echo "transition=$("$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh" transition)"
            echo "preset=$("$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh" preset)"
            echo "ring=$(cat "$HOME/.local/state/auch/ring-second" 2>/dev/null)"
            echo "targetsoff=$("$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh" targets | tr '\\n' ' ')"
            echo "mine=$("$HOME/.config/hypr/scripts/wallpaper/wall-menu.sh" mine | tr '\\n' ' ')"
            echo "animation=$(cat "$HOME/.local/state/hypr/animation" 2>/dev/null)"
            echo "animations=$(cd "$HOME/.config/hypr/animations" 2>/dev/null && ls *.lua 2>/dev/null | sed 's/\\.lua$//' | tr '\\n' ' ')"
            echo "lock=$(cat "$HOME/.local/state/auch/lock-style" 2>/dev/null)"
            echo "zsh=$(cat "$HOME/.config/zsh/zsh_theme_mode" 2>/dev/null)"
            l=$(readlink "$HOME/.config/fastfetch/config.jsonc"); l=\${l##*/config_}; echo "fastfetch=\${l%.jsonc}"
            echo "looks=$("$HOME/.config/hypr/scripts/look/fastfetch-look.sh" --list 2>/dev/null | tr '\\n' ' ')"
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i < 0)
                        continue;
                    const k = line.slice(0, i), v = line.slice(i + 1).trim();
                    if (k === "scheme") page.scheme = v;
                    else if (k === "transition") page.transition = v || "trace";
                    else if (k === "preset") page.preset = v;
                    else if (k === "targetsoff") page.targetsOff = v.split(" ").filter(x => x);
                    else if (k === "ring") page.ringSecond = v || "secondary";
                    else if (k === "mine") page.mine = v.split(" ").filter(x => x);
                    else if (k === "animation") page.animation = v || "smoothsnap";
                    else if (k === "animations") page.animations = v.split(" ").filter(x => x);
                    else if (k === "lock") page.lockStyle = v || "onmeds";
                    else if (k === "zsh") page.zshStyle = v;
                    else if (k === "fastfetch") page.fastfetch = v;
                    else if (k === "looks") page.fastfetchLooks = v.split(" ").filter(x => x);
                }
            }
        }
    }

    // After a change, read the state back (the scripts take a moment).
    Timer {
        id: reread
        interval: 1500
        onTriggered: read.running = true
    }

    // ── Idle ──
    // nothing happens while media plays or caffeine is on
    property var times: ({})
    property bool busy: false

    // chip set: "ac" or "battery" (after dux-shell)
    property string idleFor: "ac"
    function idleValue(key) {
        return idleFor === "battery" ? (times.battery?.[key] ?? times[key] ?? "") : (times[key] ?? "");
    }
    function setIdle(key, seconds) {
        const t = Object.assign({}, times);
        if (idleFor === "battery")
            t.battery = Object.assign({}, times.battery ?? {}, { [key]: seconds });
        else
            t[key] = seconds;
        times = t;
        busy = true;
        idle.exec([Paths.script("system/idle.sh"), "set", key, String(seconds)].concat(idleFor === "battery" ? ["battery"] : []));
    }

    function setLockPlaying(on) {
        times = Object.assign({}, times, { lockPlaying: on });
        busy = true;
        idle.exec([Paths.script("system/idle.sh"), "lockplaying", on ? "on" : "off"]);
    }

    function minutes(list) {
        return list.map(m => ({ label: m === 0 ? "Never" : m < 60 ? m + " min" : (m / 60) + " h", value: m * 60 }));
    }

    // app-colours.sh: how the apps stand, and VS Code on / off
    Process {
        id: appsStatus
        command: [Paths.script("look/app-colours.sh"), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const a = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf(":");
                    if (i < 0)
                        continue;
                    const k = line.slice(0, i).trim(), v = line.slice(i + 1).trim();
                    if (k === "vscode") {
                        a.vscode = v;
                        a.vscodeOn = v.includes("in use");
                    } else if (k === "discord")
                        a.discord = v.startsWith("Vencord");
                    else if (k === "spotify")
                        a.spotify = v.startsWith("spicetify");
                    else if (k === "obsidian")
                        a.obsidian = v.startsWith("vaults");
                }
                page.apps = a;
            }
        }
    }
    Process {
        id: appsSet
        onExited: appsStatus.running = true
    }

    // zen-theme.sh: status (JSON), or on / off (then status again)
    Process {
        id: rotation
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim().split("\n").pop());
                    if (d && Array.isArray(d.schedule))
                        page.rot = d;
                } catch (e) {}
            }
        }
    }

    Process {
        id: zen
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim().split("\n").pop());
                    page.zenFound = d.zen;
                    page.zenOn = d.on;
                } catch (e) {
                    // on / off print a sentence: ask how it stands now
                    zenAgain.running = true;
                }
            }
        }
    }
    Process {
        id: zenAgain
        command: [Paths.script("look/zen-theme.sh"), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim());
                    page.zenFound = d.zen;
                    page.zenOn = d.on;
                } catch (e) {}
            }
        }
    }

    Process {
        id: idle
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.times = JSON.parse(text.trim().split("\n").pop());
                } catch (e) {}
                page.busy = false;
            }
        }
    }

    Section {
        title: "Caffeine"

        SettingRow {
            icon: "\u{F0176}"
            title: "Stay awake"
            text: Toggles.caffeine ? (Toggles.caffeineUntil > 0 ? "On · " + Toggles.left() : "On, until you switch it off.") : "Keep the screen on and unlocked for now."

            Toggle {
                checked: Toggles.caffeine
                onToggled: Toggles.flip("caffeine")
            }
        }
    }

    Section {
        title: "When idle"
        note: "Each counts from your last key press or mouse move. Locking needs your password to get back in, so “Never” there leaves the laptop open to anyone."

        SettingRow {
            icon: "\u{F0079}"
            title: "Times for"
            text: (page.times.onBattery ? "On battery now. " : "On the charger now. ") + (Object.keys(page.times.battery ?? {}).length ? "The battery has times of its own; the rest are the charger's." : "The battery has none of its own: the charger's go for both.")

            ActionButton {
                visible: Object.keys(page.times.battery ?? {}).length > 0
                text: "Battery as the charger"
                onClicked: {
                    page.times = Object.assign({}, page.times, { battery: {} });
                    idle.exec([Paths.script("system/idle.sh"), "unset", "all", "battery"]);
                }
            }

            below: Chips {
                options: [{ label: "On the charger", value: "ac", icon: "\u{F0084}" }, { label: "On battery", value: "battery", icon: "\u{F0079}" }]
                value: page.idleFor
                onPicked: v => page.idleFor = v
            }
        }

        SettingRow {
            icon: "\u{F00DE}"
            title: "Dim the screen"
            text: "And switch the keyboard light off."

            below: Chips {
                options: page.minutes([0, 1, 2, 3, 5, 10])
                value: page.idleValue("dim")
                onPicked: s => page.setIdle("dim", s)
            }
        }

        SettingRow {
            icon: "\u{F033E}"
            title: "Lock"

            below: Chips {
                options: page.minutes([0, 2, 3, 5, 10, 15, 30])
                value: page.idleValue("lock")
                onPicked: s => page.setIdle("lock", s)
            }
        }

        SettingRow {
            icon: "\u{F075A}"
            title: "Lock while something plays"
            text: (page.times.lockPlaying ?? false)
                ? "On: the screen locks on time; music keeps playing behind the lock, which has its controls."
                : "Off: nothing locks while music or a video plays (a silent background tab counts too), so the laptop can stay open while you're away."

            Toggle {
                checked: page.times.lockPlaying ?? false
                onToggled: page.setLockPlaying(!(page.times.lockPlaying ?? false))
            }
        }

        SettingRow {
            icon: "\u{F0379}"
            title: "Turn the screen off"
            text: "Any key or mouse move brings it back."

            below: Chips {
                options: page.minutes([0, 3, 5, 8, 10, 15, 30])
                value: page.idleValue("screen")
                onPicked: s => page.setIdle("screen", s)
            }
        }

        SettingRow {
            icon: "\u{F04B2}"
            title: "Suspend"
            text: "Locks first."

            below: Chips {
                options: page.minutes([0, 15, 30, 60, 120])
                value: page.idleValue("suspend")
                onPicked: s => page.setIdle("suspend", s)
            }
        }
    }

    Section {
        SettingRow {
            title: "Back to the defaults"
            text: "Dim after 3 min, lock after 5, screen off after 8, never suspend."

            ActionButton {
                text: "Reset"
                onClicked: {
                    page.busy = true;
                    idle.exec([Paths.script("system/idle.sh"), "reset"]);
                }
            }
        }
    }

    // ── Motion ────────────────────────────────────────────────────────────
    Section {
        title: "Animations"
        note: "Also Super+Ctrl+A. Applies at once and stays after a reload."

        SettingRow {
            icon: "\u{F0D3E}"
            title: "Animation preset"
            text: "How windows, workspaces and layers move."

            below: Chips {
                options: page.animations
                value: page.animation
                onPicked: a => {
                    page.animation = a;
                    page.run([Paths.script("look/change-animation.sh"), a]);
                }
            }
        }
    }

    // ── Lock screen ───────────────────────────────────────────────────────
    Section {
        title: "Lock screen"

        SettingRow {
            icon: "\u{F033E}"
            title: "Look"
            text: "Also Super+Shift+L. “Try it” locks for 5 s; the password unlocks it sooner. Auto: the desktop style's own."

            ActionButton {
                text: "Try it"
                onClicked: Quickshell.execDetached(["qs", "ipc", "call", "lock", "test"])
            }

            below: Chips {
                options: [
                    { label: "Auto", value: "auto" },
                    { label: "onmeds", value: "onmeds" },
                    { label: "Spyms", value: "spyms" },
                    { label: "Aluminium", value: "aluminium" },
                    { label: "Tahoe", value: "tahoe" },
                    { label: "Pacman", value: "pacman" },
                    { label: "Eclipse", value: "eclipse" },
                    { label: "Cypher", value: "cypher" },
                    { label: "Terminal", value: "terminal" },
                    { label: "TV room", value: "tvroom" }
                ]
                value: page.lockStyle || "auto"
                onPicked: s => {
                    page.lockStyle = s;
                    page.run([Paths.script("look/change-lockscreen.sh"), s]);
                }
            }
        }

        // after end-4's "also unlock the keyring"
        SettingRow {
            icon: "\u{F0306}"
            title: "Unlock the keyring too"
            text: "The password that unlocks the screen also opens your keyring (gnome-keyring), so apps that keep a password or key there don't ask for it again. Only a keyring whose password is your login password; one with its own stays locked, and a notification says so once. To change a keyring's password: Seahorse (sudo pacman -S seahorse), right-click the keyring, Change password."

            Toggle {
                checked: Prefs.lockKeyring
                onToggled: Prefs.lockKeyring = !Prefs.lockKeyring
            }
        }

        SettingRow {
            icon: "\u{F0209}"
            title: "Over your windows"
            text: "The lock shows what was on screen, blurred past reading, instead of the wallpaper. A small snapshot is kept only while locked, in your runtime folder, and deleted when you unlock."

            Toggle {
                checked: Prefs.lockSnapshot
                onToggled: Prefs.lockSnapshot = !Prefs.lockSnapshot
            }
        }

        SettingRow {
            icon: "\u{F0954}"
            title: "Clock"
            text: "On the onmeds look: the big time, or the cookie clock (after end-4's)."

            below: Chips {
                options: [
                    { label: "Digital", value: "digital" },
                    { label: "Cookie", value: "cookie" }
                ]
                value: Prefs.lockClock
                onPicked: v => Prefs.lockClock = v
            }
        }

        // after serpantinum's lock layout editor (lock/LockArrange.qml)
        SettingRow {
            icon: "\u{F0A68}"
            title: "Arrange the onmeds look"
            text: Object.keys(Prefs.lockLayout ?? {}).length ? "Its clock and password bar are where you put them. Arrange shows the look to move them again; Put back there returns them."
                : "Drag its clock and password bar where you want them, on the look shown as it would lock (nothing locks)."

            ActionButton {
                text: "Arrange…"
                onClicked: Bus.card = "lockarrange"
            }
        }

        // after end-4's lock screen settings
        SettingRow {
            icon: "\u{F0622}"
            title: "Clock in the middle"
            text: "On the onmeds and Spyms looks: the time and date in the middle of the screen, not high up. The other looks keep theirs where their style has it (Cypher's is in the middle already)."

            Toggle {
                checked: Prefs.lockClockMiddle
                onToggled: Prefs.lockClockMiddle = !Prefs.lockClockMiddle
            }
        }

        SettingRow {
            icon: "\u{F09A9}"
            title: "The “Locked” line"
            text: "onmeds's “Locked” under the clock and Cypher's “// SESSION ENCRYPTED” at the top: shown or not, or words of your own (a name, a number to call if it's found). Anyone at the screen can read them."

            Toggle {
                checked: Prefs.lockLine
                onToggled: Prefs.lockLine = !Prefs.lockLine
            }

            below: TextField {
                visible: Prefs.lockLine
                text: Prefs.lockLineText
                placeholder: "The look's own words"
                saveButton: true
                onEdited: t => Prefs.lockLineText = t
            }
        }

        SettingRow {
            icon: "\u{F0595}"
            title: "Glance card"
            text: "Top right on the lock screen: the weather, the battery and the notifications waiting."

            Toggle {
                checked: Prefs.lockGlance
                onToggled: Prefs.lockGlance = !Prefs.lockGlance
            }
        }

        SettingRow {
            icon: "\u{F09AA}"
            title: "Lyrics on the lock screen"
            text: "The words of the song playing, line by line, under what's playing (beside the cover on the Music look). Only songs with timed lyrics on LRCLIB."

            Toggle {
                checked: Prefs.lockLyrics
                onToggled: Prefs.lockLyrics = !Prefs.lockLyrics
            }
        }

        SettingRow {
            icon: "\u{F009A}"
            title: "Notifications on the lock screen"
            text: "Anyone at the screen can read what shows here. How many: the count and the apps' names."

            below: Chips {
                options: [{ label: "Nothing", value: "off" }, { label: "How many", value: "count" }, { label: "Titles too", value: "full" }]
                value: Prefs.lockNotifications
                onPicked: v => Prefs.lockNotifications = v
            }
        }

        SettingRow {
            icon: "\u{F009B}"
            title: "Silent while locked"
            text: "Popups wait in the notification card instead of passing unseen behind the lock; unlocking turns it off again (if it wasn't on already)."

            Toggle {
                checked: Prefs.lockDnd
                onToggled: Prefs.lockDnd = !Prefs.lockDnd
            }
        }
    }

    // ── Power menu ────────────────────────────────────────────────────────
    Section {
        title: "Power menu"

        SettingRow {
            icon: "\u{F0425}"
            title: "Look"
            text: Prefs.powerLook === "jarvis"
                ? "Jarvis: a HUD over the whole screen, a ring of the ways out round the clock, the machine's numbers, the session, the network and a log in the corners."
                : "Tiles: a greeting and one big tile for each way out, over the dimmed screen."

            ActionButton {
                text: "Try it"
                onClicked: {
                    Bus.settingsOpen = false;
                    Bus.card = "power";
                }
            }

            below: Chips {
                options: [{ label: "Tiles", value: "tiles" }, { label: "Jarvis", value: "jarvis" }]
                value: Prefs.powerLook
                onPicked: v => Prefs.powerLook = v
            }
        }
    }

    // ── Terminal ──────────────────────────────────────────────────────────
    Section {
        title: "Terminal"
        note: "New kitty windows pick these up; open ones keep theirs (Super+Alt+T cycles the style too)."

        SettingRow {
            icon: "\u{F018D}"
            title: "Prompt and kitty style"

            below: Chips {
                options: ["onmeds", "eclipse", "prompt", "dash", "cypher"]
                value: page.zshStyle
                onPicked: s => {
                    page.zshStyle = s;
                    page.run(["lua", Paths.script("look/zsh-theme.lua"), s]);
                }
            }
        }

        SettingRow {
            icon: "\u{F08C7}"
            title: "Fastfetch look"
            text: "Each desktop style has its own; a pick here is kept for the one in use."

            below: Chips {
                options: page.fastfetchLooks
                value: page.fastfetch
                onPicked: l => {
                    page.fastfetch = l;
                    page.run([Paths.script("look/fastfetch-look.sh"), l]);
                }
            }
        }
    }

    // ── Dynamic wallpapers: import a .heic, and the sets there are ─────────
    property string dynMsg: ""
    // [{ name, kind, frames, now, active, following }] (dynamic-wall.py list)
    property var dynSets: []
    // new schedule: name, rows ({ time, path }), row being picked
    property bool makeOpen: false
    property string makeName: ""
    property var makeSlots: [{ time: "07:00", path: "" }, { time: "12:00", path: "" }, { time: "18:00", path: "" }, { time: "21:00", path: "" }]
    property int slotPicking: -1
    function setSlot(i, key, value) {
        page.makeSlots = page.makeSlots.map((x, j) => j === i ? Object.assign({}, x, { [key]: value }) : x);
    }
    function makeIt() {
        if (dynRun.running)
            return;
        const name = page.makeName.trim();
        const rows = page.makeSlots.filter(x => x.path !== "");
        if (!/^[A-Za-z0-9 _-]+$/.test(name)) {
            page.dynMsg = "Give it a name first (letters, digits, - or _).";
            return;
        }
        if (rows.length < 2 || rows.some(x => !/^\d{1,2}:\d{2}$/.test(x.time))) {
            page.dynMsg = "At least two pictures, each with a time as HH:MM.";
            return;
        }
        page.dynMsg = "Making it…";
        dynRun.exec([Paths.script("wallpaper/dynamic-wall.py"), "make", name].concat(rows.map(x => x.time + "=" + x.path)));
    }
    FileDialog {
        id: slotFile

        title: "A picture for this time of day"
        currentFolder: "file://" + Wallpapers.dir
        nameFilters: ["Pictures (*.png *.jpg *.jpeg *.webp *.bmp *.gif *.heic *.avif)"]
        onAccepted: if (page.slotPicking >= 0) page.setSlot(page.slotPicking, "path", decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")))
    }
    function dynDo(args) {
        page.dynMsg = "";
        dynRun.exec([Paths.script("wallpaper/dynamic-wall.py")].concat(args));
    }
    FileDialog {
        id: heicFile

        title: "A dynamic wallpaper (.heic)"
        currentFolder: "file://" + Quickshell.env("HOME") + "/Downloads"
        nameFilters: ["Dynamic wallpapers (*.heic *.HEIC)"]
        onAccepted: {
            page.dynMsg = "Splitting it…";
            dynRun.exec([Paths.script("wallpaper/dynamic-wall.py"), "import", decodeURIComponent(String(selectedFile).replace(/^file:\/\//, ""))]);
        }
    }
    Process {
        id: dynRun
        stdout: StdioCollector {
            onStreamFinished: {
                // an import says what it found; use, stop and remove need no words
                try {
                    const d = JSON.parse(text.trim().split("\n").pop());
                    if (d.frames !== undefined)
                        page.dynMsg = (page.makeOpen ? "Made " : "Imported ") + d.name + ": " + d.frames + " pictures" + (d.kind === "plain" ? " (no schedule in it: Use shows the first)" : ", by " + (d.kind === "solar" ? "the sun" : d.kind === "h24" ? "the hour" : "dark or light mode")) + ". Use puts it up.";
                } catch (e) {}
                dynList.running = true;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") page.dynMsg = text.trim().split("\n").pop()
        }
    }
    // a set taken up, or another wallpaper picked: what's in use, again
    Connections {
        target: Wallpapers
        function onCurrentChanged() {
            dynList.running = true;
        }
    }
    Process {
        id: dynList
        running: true
        command: [Paths.script("wallpaper/dynamic-wall.py"), "list"]
        stdout: StdioCollector {
            onStreamFinished: page.dynSets = text.split("\n").filter(l => l.trim()).map(l => {
                try {
                    return JSON.parse(l);
                } catch (e) {
                    return null;
                }
            }).filter(x => x && Array.isArray(x.frames))
        }
    }

    // the "Choose file…" picker: any picture in the home folder
    FileDialog {
        id: wallFile

        title: "A picture for the wallpaper"
        currentFolder: "file://" + Quickshell.env("HOME")
        nameFilters: ["Pictures (*.png *.jpg *.jpeg *.webp *.gif *.bmp)"]
        onAccepted: Wallpapers.apply(decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")))
    }

    // ── Desktop widgets ───────────────────────────────────────────────────
    Section {
        title: "Widgets"

        SettingRow {
            icon: "\u{F0E80}"
            title: "Drop shelf"
            text: "Drag files to the middle of the screen's right edge: a shelf holds them until you drag them on to where they go (Super+Alt+Z shows it)."

            Toggle {
                checked: Prefs.dropShelf
                onToggled: Prefs.dropShelf = !Prefs.dropShelf
            }
        }

        SettingRow {
            icon: "\u{F0E09}"
            title: "Right-click on the desktop"
            text: "A menu: a few wallpapers to pick from, a random one, all of them, edit the widgets, the desktop style, a terminal, your files and Settings."

            Toggle {
                checked: Prefs.desktopMenu
                onToggled: Prefs.desktopMenu = !Prefs.desktopMenu
            }
        }

        SettingRow {
            icon: "\u{F072C}"
            title: "Desktop widgets"
            text: "A clock, music, the weather, gauges, a picture… on the wallpaper, under your windows. Super+Shift+D edits them."

            ActionButton {
                text: "Edit widgets"
                onClicked: {
                    Bus.settingsOpen = false;
                    WidgetStore.editing = Hyprland.focusedMonitor?.name ?? "";
                }
            }
        }
    }

    // ── The clocks' looks (Prefs.clock*, Prefs.cookie*) ───────────────────
    readonly property var weights: ({ 100: "Thin", 200: "Extra light", 300: "Light", 400: "Regular", 500: "Medium", 600: "Semibold", 700: "Bold", 800: "Extra bold", 900: "Black" })

    Section {
        title: "Digital clock"
        note: "The clock widget's digital style. Its 24 h or 12 h is General → Time's."

        SettingRow {
            icon: "\u{F0976}"
            title: "end-4's look"
            text: "No card: the time light, straight on the wallpaper, in a tint of the accent, the date and quote close under it; the cookie clock gets its quote in a pill. Reads best over a calm part of the picture. Off keeps the card."

            Toggle {
                checked: Prefs.clockEnd4
                onToggled: Prefs.clockEnd4 = !Prefs.clockEnd4
            }
        }

        SettingRow {
            visible: Prefs.clockEnd4
            icon: "\u{F0262}"
            title: "Line up with the screen's side"
            text: "In the left or right third of the screen the date and quote sit flush left or right under the time."

            Toggle {
                checked: Prefs.clockAdaptive
                onToggled: Prefs.clockAdaptive = !Prefs.clockAdaptive
            }
        }

        SettingRow {
            icon: "\u{F00F6}"
            title: "Show the date"

            Toggle {
                checked: Prefs.clockWidgetDate
                onToggled: Prefs.clockWidgetDate = !Prefs.clockWidgetDate
            }
        }

        SettingRow {
            icon: "\u{F0CDC}"
            title: "Hours over minutes"

            Toggle {
                checked: Prefs.clockVertical
                onToggled: Prefs.clockVertical = !Prefs.clockVertical
            }
        }

        SettingRow {
            icon: "\u{F05D8}"
            title: "Roll in each new minute"

            Toggle {
                checked: Prefs.clockAnimate
                onToggled: Prefs.clockAnimate = !Prefs.clockAnimate
            }
        }

        SettingRow {
            icon: "\u{F0B34}"
            title: "Font"
            text: Prefs.clockEnd4 ? "Any installed font's name; empty for end-4's, Google Sans Flex." : "Any installed font's name; empty for the theme's."

            below: TextField {
                text: Prefs.clockEnd4 ? Prefs.clockBareFont : Prefs.clockFont
                placeholder: Prefs.clockEnd4 ? "Google Sans Flex" : Theme.font
                onEdited: t => {
                    if (Prefs.clockEnd4)
                        Prefs.clockBareFont = t;
                    else
                        Prefs.clockFont = t;
                }
            }
        }

        SettingRow {
            icon: "\u{F0264}"
            title: "Weight"

            Stepper {
                value: Prefs.clockEnd4 ? Prefs.clockBareWeight : Prefs.clockWeight
                from: 100
                to: 900
                step: Prefs.clockEnd4 ? 50 : 100
                text: page.weights[value] ?? value
                onStepped: v => {
                    if (Prefs.clockEnd4)
                        Prefs.clockBareWeight = v;
                    else
                        Prefs.clockWeight = v;
                }
            }
        }

        SettingRow {
            icon: "\u{F0757}"
            title: "Quote"
            text: "A line under the digital clock and the lock screen's; with end-4's look, a pill under the cookie clock too."

            Toggle {
                checked: Prefs.clockQuoteOn
                onToggled: Prefs.clockQuoteOn = !Prefs.clockQuoteOn
            }

            below: TextField {
                visible: Prefs.clockQuoteOn
                text: Prefs.clockQuote
                placeholder: "Something to read each time you look"
                onEdited: t => Prefs.clockQuote = t
            }
        }
    }

    Section {
        title: "Cookie clock"
        note: "The clock widget's cookie style, and the lock screen's when Lock screen → Clock is Cookie. With end-4's look on (Digital clock), the widget's quote shows in a pill under it."

        SettingRow {
            title: "Preview"

            below: Item {
                width: parent.width
                height: 180

                SystemClock {
                    id: previewClock
                    precision: SystemClock.Seconds
                    enabled: page.visible
                }

                E4CookieClock {
                    anchors.centerIn: parent
                    width: 170
                    height: 170
                    date: previewClock.date
                }
            }
        }

        SettingRow {
            icon: "\u{F0450}"
            title: "end-4's choices"
            text: "Back to their clock as it comes: 14 sides, the full dial, the time in the middle, fill and medium hands, no second hand, the day and month in bubbles; no hour marks, not turning."

            ActionButton {
                text: "Use them"
                onClicked: Prefs.cookieDefaults()
            }
        }

        SettingRow {
            icon: "\u{F0198}"
            title: "Sides"
            text: "The scallops round the edge."

            Stepper {
                value: Prefs.cookieSides
                from: 4
                to: 24
                onStepped: v => Prefs.cookieSides = v
            }
        }

        SettingRow {
            icon: "\u{F1A88}"
            title: "Sine wave edge"
            text: "end-4's first cookie: a circle with a gentle wave round it, in place of the scallops."

            Toggle {
                checked: Prefs.cookieSine
                onToggled: Prefs.cookieSine = !Prefs.cookieSine
            }
        }

        SettingRow {
            icon: "\u{F0467}"
            title: "Turn slowly"

            Toggle {
                checked: Prefs.cookieRotate
                onToggled: Prefs.cookieRotate = !Prefs.cookieRotate
            }
        }

        SettingRow {
            // only with the dots or the full dial, as in end-4's clock
            enabled: Prefs.cookieDial === "dots" || Prefs.cookieDial === "full"
            opacity: enabled ? 1 : 0.4
            icon: "\u{F046D}"
            title: "Hour marks"
            text: "A short bar inside each hour."

            Toggle {
                checked: Prefs.cookieHourMarks
                onToggled: Prefs.cookieHourMarks = !Prefs.cookieHourMarks
            }
        }

        SettingRow {
            // not with the numbers dial, as in end-4's clock
            enabled: Prefs.cookieDial !== "numbers"
            opacity: enabled ? 1 : 0.4
            icon: "\u{F03A0}"
            title: "The time in the middle"
            text: "The hours over the minutes, large and faint, under the hands."

            Toggle {
                checked: Prefs.cookieDigits
                onToggled: Prefs.cookieDigits = !Prefs.cookieDigits
            }
        }

        Repeater {
            model: [
                { key: "cookieDial", icon: "\u{F1978}", title: "Dial", options: [["none", "None"], ["dots", "Dots"], ["full", "Full"], ["numbers", "Numbers"]] },
                { key: "cookieHourHand", icon: "\u{F0150}", title: "Hour hand", options: [["none", "None"], ["classic", "Classic"], ["hollow", "Hollow"], ["fill", "Fill"]] },
                { key: "cookieMinuteHand", icon: "\u{F0150}", title: "Minute hand", options: [["none", "None"], ["classic", "Classic"], ["thin", "Thin"], ["medium", "Medium"], ["bold", "Bold"]] },
                { key: "cookieSecondHand", icon: "\u{F0150}", title: "Second hand", options: [["none", "None"], ["classic", "Classic"], ["line", "Line"], ["dot", "Dot"]] },
                { key: "cookieDate", icon: "\u{F00ED}", title: "Date", options: [["none", "None"], ["bubble", "Bubble"], ["border", "Round the edge"], ["rect", "Label"]] }
            ]

            delegate: SettingRow {
                id: cookieRow

                required property var modelData

                icon: modelData.icon
                title: modelData.title

                below: Chips {
                    options: cookieRow.modelData.options.map(o => ({ label: o[1], value: o[0] }))
                    value: Prefs[cookieRow.modelData.key]
                    onPicked: v => Prefs[cookieRow.modelData.key] = v
                }
            }
        }
    }

    // ── Scale ──
    // applies at once and reverts after 15 s unless kept
    property string trialMonitor: ""
    property string trialFrom: ""
    property int trialLeft: 0
    // what's on trial: "scale", "mode" (resolution and refresh) or "position"
    property string trialKind: "scale"

    // a monitor's mode now, as display.sh takes it: "1920x1080@60.01"
    function modeOf(m) {
        const o = m.lastIpcObject ?? {};
        return (o.width ?? m.width) + "x" + (o.height ?? m.height) + "@" + Number(o.refreshRate ?? 60).toFixed(2);
    }

    function setMode(name, mode) {
        Quickshell.execDetached([Paths.script("system/display.sh"), "mode", name, mode]);
        refreshMonitors.restart();
    }

    function setPosition(name, pos) {
        Quickshell.execDetached([Paths.script("system/display.sh"), "position", name, pos]);
        refreshMonitors.restart();
    }

    function tryMode(monitor, mode) {
        if (modeOf(monitor) === mode)
            return;
        if (trialMonitor === "") {
            trialMonitor = monitor.name;
            trialFrom = modeOf(monitor);
            trialKind = "mode";
        }
        trialLeft = 15;
        countdown.restart();
        setMode(monitor.name, mode);
    }

    function tryPosition(monitor, pos) {
        if (trialMonitor === "") {
            trialMonitor = monitor.name;
            trialFrom = (monitor.lastIpcObject?.x ?? 0) + "x" + (monitor.lastIpcObject?.y ?? 0);
            trialKind = "position";
        }
        trialLeft = 15;
        countdown.restart();
        setPosition(monitor.name, pos);
    }

    // where `m` goes to sit `side` of `other`, in Hyprland's (scaled) pixels
    function beside(m, other, side) {
        const o = other.lastIpcObject ?? {}, w = (m.width / m.scale), h = (m.height / m.scale);
        const ow = other.width / other.scale, oh = other.height / other.scale, ox = o.x ?? 0, oy = o.y ?? 0;
        const at = side === "right" ? [ox + ow, oy] : side === "left" ? [ox - w, oy] : side === "above" ? [ox, oy - h] : [ox, oy + oh];
        return Math.round(at[0]) + "x" + Math.round(at[1]);
    }

    function setScale(name, scale) {
        Quickshell.execDetached([Paths.script("system/display.sh"), "scale", name, String(scale)]);
        refreshMonitors.restart();
    }

    // Hyprland doesn't announce a new scale; look again once it has reloaded.
    Timer {
        id: refreshMonitors
        interval: 1200
        onTriggered: Hyprland.refreshMonitors()
    }

    function tryScale(monitor, scale) {
        if (Math.abs(monitor.scale - scale) < 0.001)
            return;
        if (trialMonitor === "") {
            trialMonitor = monitor.name;
            trialFrom = String(monitor.scale);
            trialKind = "scale";
        }
        trialLeft = 15;
        countdown.restart();
        setScale(monitor.name, scale);
    }

    function keepScale() {
        countdown.stop();
        trialMonitor = "";
    }

    function revertScale() {
        countdown.stop();
        if (trialMonitor !== "") {
            if (trialKind === "mode")
                setMode(trialMonitor, trialFrom);
            else if (trialKind === "position")
                setPosition(trialMonitor, trialFrom);
            else
                setScale(trialMonitor, trialFrom);
        }
        trialMonitor = "";
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            page.trialLeft -= 1;
            if (page.trialLeft <= 0)
                page.revertScale();
        }
    }

    // ── Density (Theme.density) ───────────────────────────────────────────
    Section {
        title: "Density"
        note: "Not the scale (Monitors, below): only the bar, its controls and the text, a size smaller or larger. onmeds's bar follows it all; the other styles' bars keep their own sizes, their text follows."

        SettingRow {
            icon: "\u{F0E6B}"
            title: "How roomy"

            below: Chips {
                options: [{ label: "Compact", value: "compact" }, { label: "Regular", value: "regular" }, { label: "Comfortable", value: "comfortable" }]
                value: Prefs.density
                onPicked: v => Prefs.density = v
            }
        }
    }

    // ── Font (Theme.font; after end-4's Interface → fonts) ─────────────────
    Section {
        visible: Style.onmeds
        title: "Font"
        note: "The shell's text in the onmeds style: the bar, the cards, the menus, Settings. Only fonts you have show; the other styles keep their own."

        SettingRow {
            icon: "\u{F0B34}"
            title: "Typeface"

            below: Chips {
                options: [{ label: "Inter (its own)", value: "" }].concat(["Google Sans Flex", "Geist", "Space Grotesk", "Noto Sans", "Oxanium"]
                    .filter(f => Qt.fontFamilies().includes(f)).map(f => ({ label: f, value: f })))
                value: Prefs.uiFont
                onPicked: v => Prefs.uiFont = v
            }
        }
    }

    // ── Quick settings (the onmeds bar's gear: cards/Controls.qml) ───────
    Section {
        title: "Quick settings"
        note: "The card from the gear on the onmeds bar. To change the volume or brightness by scrolling at a screen corner: General → Hot corners."

        SettingRow {
            icon: "\u{F0570}"
            title: "Tiles across"
            text: "Cells in a row: a wide tile takes two. The card gets wider with more, so the tiles keep their size."

            below: Chips {
                options: [4, 5, 6].map(n => ({ label: String(n), value: n }))
                value: Prefs.quickCols
                onPicked: n => Prefs.quickCols = n
            }
        }

        SettingRow {
            icon: "\u{F0766}"
            title: "Round buttons"
            text: "Every tile a small round button, the name when you point at it: more in a page. The sizes you gave them come back when this is off."

            Toggle {
                checked: Prefs.quickRound
                onToggled: Prefs.quickRound = !Prefs.quickRound
            }
        }

        SettingRow {
            icon: "\u{F00DF}"
            title: "Brightness slider"
            text: "Above the volume (only with a screen whose brightness can be set)."

            Toggle {
                checked: Prefs.quickBrightness
                onToggled: Prefs.quickBrightness = !Prefs.quickBrightness
            }
        }

        SettingRow {
            icon: "\u{F036C}"
            title: "Microphone slider"
            text: "Under the volume; its icon mutes the microphone."

            Toggle {
                checked: Prefs.quickMicSlider
                onToggled: Prefs.quickMicSlider = !Prefs.quickMicSlider
            }
        }
    }

    // ── Overview (Super+Tab's grid of workspaces; after end-4's) ──────────
    Section {
        title: "Overview"

        SettingRow {
            icon: "\u{F0570}"
            title: "Workspaces across"

            Stepper {
                value: Prefs.overviewColumns
                from: 2
                to: 8
                onStepped: v => Prefs.overviewColumns = v
            }
        }

        SettingRow {
            icon: "\u{F0A18}"
            title: "Size of each"

            below: Chips {
                options: [{ label: "Small", value: 220 }, { label: "Medium", value: 300 }, { label: "Large", value: 380 }]
                value: Prefs.overviewTile
                onPicked: v => Prefs.overviewTile = v
            }
        }
    }

    Section {
        title: "Monitors"
        note: "Scale: bigger than 1 draws everything larger; Hyprland rounds a scale that doesn't fit the screen evenly to one that does. Each change reloads Hyprland's settings and goes back by itself unless you keep it."

        // OLED care (services/Wellbeing.qml's shift)
        SettingRow {
            icon: "\u{F0379}"
            title: "OLED care"
            text: "Move the bar's contents and the desktop widgets by a pixel every two minutes, round a small square, so nothing stays on the same pixels for hours. Fade when idle (Appearance) and turning the screen off when idle (When idle, above) help too."

            Toggle {
                checked: Prefs.oledShift
                onToggled: Prefs.oledShift = !Prefs.oledShift
            }
        }

        SettingRow {
            icon: "\u{F0379}"
            title: "Arrangement"
            text: "Which screens show and how: the laptop's only, the same picture on all (a projector), one wide desktop, or the other screens only; and arrangements you save (Desk, Projector), which come back by themselves when their screens are plugged in. Super+Ctrl+D, or the laptop's display key."

            ActionButton {
                icon: "\u{F0379}"
                text: "Screens…"
                primary: true
                onClicked: Bus.card = "screens"
            }
        }

        Repeater {
            model: Hyprland.monitors.values

            delegate: SettingRow {
                required property var modelData

                icon: "\u{F0379}"
                title: modelData.name + (modelData.description ? " · " + modelData.description : "")
                text: modelData.width + "×" + modelData.height + " at " + Number(modelData.scale).toFixed(2).replace(/\.?0+$/, "")
                    + ": like " + Math.round(modelData.width / modelData.scale) + "×" + Math.round(modelData.height / modelData.scale)

                below: Column {
                    id: monitorBox

                    readonly property var mon: modelData
                    readonly property var modes: {
                        const seen = [], out = [];
                        for (const m of (mon.lastIpcObject?.availableModes ?? [])) {
                            const v = String(m).replace(/Hz$/, "");
                            const r = /^(\d+)x(\d+)@([\d.]+)$/.exec(v);
                            if (!r || seen.includes(v))
                                continue;
                            seen.push(v);
                            out.push({ label: r[1] + "×" + r[2] + " · " + Math.round(Number(r[3])) + " Hz", value: r[1] + "x" + r[2] + "@" + Number(r[3]).toFixed(2) });
                        }
                        return out;
                    }
                    readonly property var others: Hyprland.monitors.values.filter(o => o.name !== mon.name)

                    width: parent.width
                    spacing: 10

                    Label {
                        text: "Scale"
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }

                    Chips {
                        options: [1, 1.2, 1.25, 1.5, 1.6, 2]
                        value: [1, 1.2, 1.25, 1.5, 1.6, 2].find(s => Math.abs(s - monitorBox.mon.scale) < 0.01) ?? ""
                        onPicked: s => page.tryScale(monitorBox.mon, s)
                    }

                    Label {
                        visible: monitorBox.modes.length > 0
                        text: "Resolution and refresh"
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }

                    Chips {
                        visible: monitorBox.modes.length > 0
                        options: monitorBox.modes
                        value: page.modeOf(monitorBox.mon)
                        onPicked: v => page.tryMode(monitorBox.mon, v)
                    }

                    Label {
                        visible: monitorBox.others.length > 0
                        text: "Where it sits"
                        font.pixelSize: 11
                        color: Theme.textMuted
                    }

                    Flow {
                        visible: monitorBox.others.length > 0
                        width: parent.width
                        spacing: 6

                        Choice {
                            text: "Automatic"
                            onClicked: page.tryPosition(monitorBox.mon, "auto")
                        }

                        Repeater {
                            model: monitorBox.others.length ? [].concat(...monitorBox.others.map(o => ["left", "right", "above", "below"].map(side => ({ o: o, side: side })))) : []

                            Choice {
                                required property var modelData
                                text: modelData.side.charAt(0).toUpperCase() + modelData.side.slice(1) + (modelData.side === "left" || modelData.side === "right" ? " of " : " ") + modelData.o.name
                                onClicked: page.tryPosition(monitorBox.mon, page.beside(monitorBox.mon, modelData.o, modelData.side))
                            }
                        }
                    }
                }
            }
        }

        // Keep it, or go back.
        SettingRow {
            visible: page.trialMonitor !== ""
            icon: "\u{F0450}"
            title: page.trialKind === "mode" ? "Keep this resolution?" : page.trialKind === "position" ? "Keep it there?" : "Keep this scale?"
            text: "Going back to " + page.trialFrom + " in " + page.trialLeft + " s."

            Row {
                spacing: 8

                ActionButton {
                    text: "Go back"
                    onClicked: page.revertScale()
                }

                ActionButton {
                    text: "Keep"
                    primary: true
                    onClicked: page.keepScale()
                }
            }
        }
    }
}
