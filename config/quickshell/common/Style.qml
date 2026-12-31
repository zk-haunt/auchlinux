pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The desktop style (onmeds, cypher, eclipse, pacman, spyms, aluminium,
// tahoe) and the table describing each. Ctrl+Alt+W picks one
// (look/change-style.sh writes ~/.local/state/auch/style) and everything
// follows live. An unknown or unready style means onmeds; a syntax error in
// the table stops the shell, so run scripts/extras/qml-check.sh first.
Singleton {
    id: root

    // the word in the file, "" until there is one
    property string requested: ""
    // AUCH_STYLE_DEV=<name> previews a style in a test copy of the shell
    readonly property string dev: /^[a-z]+$/.test(Quickshell.env("AUCH_STYLE_DEV") ?? "") ? Quickshell.env("AUCH_STYLE_DEV") : ""
    readonly property string current: dev !== "" && lookup(dev)?.id === dev ? dev : isReady(requested) ? requested : "onmeds"
    readonly property bool onmeds: current === "onmeds"
    // the style's entry, onmeds' values filled in (null if the table fails)
    readonly property var info: lookup(current)
    readonly property var tokens: info?.tokens ?? ({})
    // the file with the style's bars ("" for onmeds: shell.qml makes those)
    readonly property url chrome: info?.chrome ? Qt.resolvedUrl("../" + info.chrome) : ""

    // a style that is a whole desktop (eclipse): this shell shows nothing of
    // its own, takes no notifications, and forwards panels it has
    readonly property bool headless: info?.headless === true

    // colours a running chrome hands over so our panels match it:
    // { palette, font, pillW, pillH }
    property var chromeLook: null

    // the styles whose panels grow out of the bar: onmeds and eclipse
    readonly property bool morphs: onmeds || current === "eclipse"

    // the chrome listens for this (styles/eclipse/Chrome.qml)
    signal forwarded(string how, string widget)

    // open the chrome's own panel for `name` (how: "toggle" or "open");
    // true if it went there
    function forward(name, how) {
        const map = info?.forward ?? {};
        if (!headless || !Object.prototype.hasOwnProperty.call(map, name))
            return false;
        forwarded(how === "open" ? "open" : "toggle", map[name]);
        return true;
    }

    // no prototype, so an id like "constructor" finds nothing
    property var cache: Object.create(null)

    // style `id` with onmeds' values filled in; unknown ids are onmeds
    function lookup(id) {
        try {
            if (cache[id])
                return cache[id];
            const base = styles.onmeds;
            const known = Object.prototype.hasOwnProperty.call(styles, id);
            const s = known ? styles[id] : base;
            const merged = Object.assign({}, base, s);
            merged.id = known ? id : "onmeds";
            merged.routes = s.routes || {};
            merged.tokens = Object.assign({}, base.tokens, s.tokens || {});
            cache[id] = merged;
            return merged;
        } catch (e) {
            console.warn("Style: the style table failed, so it's onmeds:", e);
            return null;
        }
    }

    // the picker's order; styles not named go last
    readonly property var order: ["onmeds", "cypher", "eclipse", "pacman", "spyms", "aluminium", "tahoe"]

    // the ids that can be picked
    function readyList() {
        try {
            const rank = k => order.indexOf(k) < 0 ? order.length : order.indexOf(k);
            return Object.keys(styles).filter(k => styles[k].ready === true).sort((a, b) => rank(a) - rank(b));
        } catch (e) {
            return ["onmeds"];
        }
    }

    function isReady(id) {
        return id !== "" && readyList().includes(id);
    }

    // what panel `name` opens in this style: { card, page }
    function route(name) {
        const routes = info?.routes ?? {};
        const r = Object.prototype.hasOwnProperty.call(routes, name) ? routes[name] : null;
        if (!r)
            return { card: name, page: "" };
        if (typeof r === "string")
            return { card: r, page: "" };
        return { card: r.card ?? name, page: r.page ?? "" };
    }

    function take(text) {
        const word = String(text ?? "").trim();
        // empty while the file is written, or not a word: keep the old one
        if (/^[a-z]+$/.test(word))
            requested = word;
    }

    FileView {
        id: file

        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/auch/style"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.take(text())
    }

    // the workflow (Super+Ctrl+W): "chunky" gives the bar islands a solid edge
    property string workflow: "default"

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr/workflow"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.workflow = text().trim() || "default";
            root.checkBlur();
        }
        onLoadFailed: root.workflow = "default"
    }

    // whether Hyprland blurs behind the shell now (off in game mode and the
    // gaming and powersaver workflows; glass turns nearly solid then).
    // Checked at start, on workflow changes, when a panel opens, every 30 s.
    property bool blur: true

    function checkBlur() {
        if (!blurProbe.running)
            blurProbe.running = true;
    }

    Process {
        id: blurProbe
        command: ["hyprctl", "-j", "getoption", "decoration:blur:enabled"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.blur = JSON.parse(text).bool !== false;
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkBlur()
    }

    // the style at start, for the first bars (not bound to later changes)
    property string initial: ""
    property string initialChrome: ""

    // read at once, so nothing starts in the wrong style
    Component.onCompleted: {
        take(file.text());
        initial = current;
        initialChrome = onmeds ? "" : chrome.toString();
    }

    // `qs ipc call style list` for change-style.sh; switching goes through
    // the script so Hyprland and the shell agree
    IpcHandler {
        target: "style"

        function list(): string {
            return root.readyList().join(" ");
        }

        function current(): string {
            return root.current;
        }
    }

    // ── The style table ───────────────────────────────────────────────────
    // Each style: name (the picker's), ready (pickable), lock (its lock look),
    // chrome (its bars' file), routes (panel name → name or { card, page }),
    // widgets (null: the shared desktop widgets; or { set, defaults }), tokens
    // (Theme's values), and for eclipse headless, forward and taken.
    // onmeds states every token; the others only what differs.
    readonly property var styles: ({
        onmeds: {
            name: "onmeds",
            ready: true,
            lock: "onmeds",
            chrome: "",
            // the clock card (cards/Planner.qml) on the tab each button wants
            routes: {
                timeworld: { card: "calendar", page: "timeworld" },
                calendar: { card: "calendar", page: "calendar" },
                updates: { card: "calendar", page: "updates" },
                todo: { card: "calendar", page: "todo" },
                timer: { card: "calendar", page: "timer" }
            },
            widgets: null,
            tokens: {
                font: "Inter",
                iconFont: "JetBrainsMono Nerd Font Propo",
                monoFont: "JetBrainsMono Nerd Font",
                textSize: 12,
                weight: 500,
                smallSize: 11,
                iconSize: 15,

                // radii and type sizes through Theme.r, fs and pill: px -> px, or null
                radius: null,
                size: null,
                pill: null,
                // the shared cards' corners (Theme.cr): px -> px, or null
                cardRadius: null,

                // the style's own colours by matugen role name, over the wallpaper's;
                // null for all from the wallpaper
                palette: null,

                // room the bars take at each edge, the side panels open from, the corner
                // popups stack in, where the OSD shows, and edges widgets keep clear of
                insets: { top: 40, bottom: 0, left: 0, right: 0 },
                flyoutEdge: "top",
                toast: "topRight",
                osd: "top",
                widgetSafe: { top: 0, bottom: 0, left: 0, right: 0 },
                // corner panels' distance from the screen side, and popup width
                edgeMargin: 10,
                toastWidth: 380,

                // how see-through each kind of surface is
                alpha: { island: 0.92, islandBorder: 0.5, card: 0.97, tile: 0.06, tileHigh: 0.11, hover: 0.08, press: 0.14 },

                // the tool menus: field and row height, row radius, accent bar or tint
                // for the picked row, underline or outline for a focused field
                menu: { field: 50, row: 46, rowRadius: 16, indicator: false, underline: false },

                // the Settings app: its look (onmeds, spyms, pixel, mac, pacman), rows on
                // cards or shared tiles, sidebar colour, page marker, nav and row sizes,
                // title and heading type, Fluent switches
                settings: { look: "onmeds", cards: false, sidebar: true, indicator: false, nav: 44, navRadius: 20, row: 58, title: { size: 24, weight: 700 }, heading: { size: 14, weight: 600, accent: true }, fluentSwitch: false },

                // durations, ms
                fast: 150,
                normal: 250,
                slow: 450
            }
        },

        // spyms: Windows 11. A taskbar along the bottom with Start, the Action
        // Centre and the calendar rising from it; WinUI / Fluent 2 values (MIT):
        // radius 8 and 4, Selawik, a 48 px taskbar. Fonts: install-fonts.sh windows.
        spyms: {
            name: "Spyms",
            ready: true,
            lock: "spyms",
            chrome: "styles/spyms/Chrome.qml",
            routes: {
                launcher: "start",
                controls: "quick",
                media: "quick",
                wifi: { card: "quick", page: "wifi" },
                bluetooth: { card: "quick", page: "bluetooth" },
                mixer: { card: "quick", page: "sound" },
                notifications: "notifycal",
                calendar: "notifycal"
            },
            tokens: {
                font: "Selawik",
                weight: 400,
                radius: function (px) {
                    return px <= 0 ? 0 : px >= 16 ? 8 : 4;
                },
                // Fluent's controls are 4 px rectangles, not pills
                pill: function (h) {
                    return 4;
                },
                insets: { top: 0, bottom: 48, left: 0, right: 0 },
                flyoutEdge: "bottom",
                toast: "bottomRight",
                osd: "bottom",
                widgetSafe: { top: 0, bottom: 48, left: 0, right: 0 },
                edgeMargin: 12,
                toastWidth: 364,
                alpha: { island: 0.9, islandBorder: 0.6, card: 0.96, tile: 0.06, tileHigh: 0.09, hover: 0.085, press: 0.035 },
                // WinUI's text box and list rows, the picked row's 3 × 16 accent bar
                menu: { field: 36, row: 40, rowRadius: 4, indicator: true, underline: true },
                // Windows 11 Settings: a card per setting, the accent bar, semibold titles
                settings: { look: "spyms", cards: true, sidebar: false, indicator: true, nav: 36, navRadius: 4, row: 64, title: { size: 28, weight: 600 }, heading: { size: 14, weight: 600, accent: false }, fluentSwitch: true },
                fast: 167,
                normal: 250,
                slow: 333
            }
        },

        // aluminium: Googlebook OS. A status bar along the top, a taskbar along the
        // bottom, panels dropping from the status bar, the launcher rising from the
        // taskbar; Material 3 Expressive. Fonts: install-fonts.sh aluminium.
        aluminium: {
            name: "Aluminium",
            ready: true,
            lock: "aluminium",
            chrome: "styles/aluminium/Chrome.qml",
            routes: {
                launcher: "gblauncher",
                controls: "gbquick",
                clipboard: "gbclip",
                pins: { card: "gbclip", page: "pins" },
                wifi: { card: "gbquick", page: "wifi" },
                bluetooth: { card: "gbquick", page: "bluetooth" },
                mixer: { card: "gbquick", page: "sound" }
            },
            // its own widgets: the big clock and weather top left, the calendar top
            // right
            widgets: {
                set: "aluminium",
                defaults: [
                    { type: "clock", style: "aluminium", left: 48, top: 64, w: 240 },
                    { type: "weather", style: "aluminium", left: 48, top: 330, w: 320, h: 130 },
                    { type: "calendar", style: "aluminium", right: 48, top: 64, w: 300 }
                ]
            },
            tokens: {
                font: "Google Sans Flex",
                weight: 400,
                insets: { top: 32, bottom: 50, left: 0, right: 0 },
                flyoutEdge: "top",
                toast: "topRight",
                osd: "top",
                widgetSafe: { top: 32, bottom: 50, left: 0, right: 0 },
                edgeMargin: 8,
                toastWidth: 360,
                // opaque, as M3 surfaces are
                alpha: { island: 1, islandBorder: 0, card: 1, tile: 0.06, tileHigh: 0.11, hover: 0.08, press: 0.12 },
                // Settings as ChromeOS's: pill navigation, big rounded cards, M3 switches
                settings: { look: "pixel", cards: false, sidebar: true, indicator: false, nav: 48, navRadius: 24, row: 64, title: { size: 28, weight: 400 }, heading: { size: 14, weight: 500, accent: true }, fluentSwitch: false },
                fast: 200,
                normal: 350,
                slow: 500
            }
        },

        // tahoe: macOS 26. A see-through menu bar, a glass dock that magnifies,
        // glass popovers (Spotlight, Control Centre, Notification Centre). Inter and
        // Phosphor icons (install-fonts.sh tahoe): no Apple fonts or symbols.
        tahoe: {
            name: "Tahoe",
            ready: true,
            lock: "tahoe",
            chrome: "styles/tahoe/Chrome.qml",
            routes: {
                launcher: "macspot",
                controls: "maccc",
                wifi: { card: "maccc", page: "wifi" },
                bluetooth: { card: "maccc", page: "bluetooth" },
                mixer: { card: "maccc", page: "sound" },
                notifications: "macnc",
                calendar: "macnc"
            },
            // a fresh Mac has no widgets: the shared set
            widgets: null,
            tokens: {
                font: "Inter",
                weight: 400,
                textSize: 13,
                insets: { top: 28, bottom: 74, left: 0, right: 0 },
                flyoutEdge: "top",
                toast: "topRight",
                osd: "top",
                widgetSafe: { top: 28, bottom: 74, left: 0, right: 0 },
                edgeMargin: 10,
                toastWidth: 360,
                // glass: see-through, over Hyprland's blur
                alpha: { island: 0.6, islandBorder: 0.35, card: 0.78, tile: 0.08, tileHigh: 0.14, hover: 0.08, press: 0.14 },
                // Settings as System Settings: icon tiles, grouped boxes with hairlines
                settings: { look: "mac", cards: false, sidebar: true, indicator: false, nav: 30, navRadius: 6, row: 44, title: { size: 20, weight: 700 }, heading: { size: 13, weight: 600, accent: false }, fluentSwitch: false },
                fast: 160,
                normal: 240,
                slow: 380
            }
        },

        // pacman: after Nothing OS. A black status bar, a black floating dock with
        // greyscale icons, monochrome with red for what's live. Fonts: Doto and
        // Space Grotesk (install-fonts.sh nothing); Phosphor line icons.
        pacman: {
            name: "Pacman",
            ready: true,
            lock: "pacman",
            chrome: "styles/pacman/Chrome.qml",
            routes: {
                launcher: "ndlauncher",
                controls: "ndquick",
                wifi: { card: "ndquick", page: "wifi" },
                bluetooth: { card: "ndquick", page: "bluetooth" },
                mixer: { card: "ndquick", page: "sound" }
            },
            // its own widgets: the dot-matrix clock and weather top left, the month
            // top right
            widgets: {
                set: "pacman",
                defaults: [
                    { type: "clock", style: "pacman", left: 48, top: 64, w: 340, h: 160 },
                    { type: "weather", style: "pacman", left: 48, top: 244, w: 340, h: 130 },
                    { type: "calendar", style: "pacman", right: 48, top: 64, w: 300 }
                ]
            },
            tokens: {
                font: "Space Grotesk",
                weight: 400,
                insets: { top: 32, bottom: 68, left: 0, right: 0 },
                flyoutEdge: "top",
                toast: "topRight",
                // its own vertical volume bar (styles/pacman/VolumeBar.qml)
                osd: "own",
                widgetSafe: { top: 32, bottom: 68, left: 0, right: 0 },
                edgeMargin: 10,
                toastWidth: 360,
                alpha: { island: 0.95, islandBorder: 0.6, card: 0.97, tile: 0.07, tileHigh: 0.12, hover: 0.08, press: 0.14 },
                // Settings in black and white: dot-matrix title, white pill, dark cards
                settings: { look: "pacman", cards: false, sidebar: true, indicator: false, nav: 44, navRadius: 22, row: 60, title: { size: 34, weight: 800 }, heading: { size: 11, weight: 700, accent: false }, fluentSwitch: false },
                fast: 140,
                normal: 220,
                slow: 360
            }
        },

        // cypher: a netrunner HUD of our own (ideas from cyberarch-dotfiles and
        // Cyberpunk-quickshell; nothing copied). No bar: a HUD drawn over the
        // wallpaper, the deck as launcher, red and cyan on near-black. Fonts:
        // Oxanium and Share Tech Mono (install-fonts.sh cypher). Shared cards go
        // square and outlined (`outlineTiles`).
        cypher: {
            name: "Cypher",
            ready: true,
            lock: "cypher",
            chrome: "styles/cypher/Chrome.qml",
            // the deck for the launcher; the clock card as onmeds' (the timer has its
            // own panel)
            routes: {
                launcher: "deck",
                // the power menu is the deck's Power page
                power: { card: "deck", page: "power" },
                timeworld: { card: "calendar", page: "timeworld" },
                calendar: { card: "calendar", page: "calendar" },
                updates: { card: "calendar", page: "updates" },
                todo: { card: "calendar", page: "todo" }
            },
            // the HUD (CypherHud.qml) stands in for widgets: an empty set of its own
            widgets: { set: "cypher", defaults: [] },
            tokens: {
                font: "Oxanium",
                textSize: 13,
                weight: 500,
                smallSize: 12,
                radius: function (px) {
                    return px <= 0 ? 0 : Math.min(px, 3);
                },
                pill: function (h) {
                    return 3;
                },
                cardRadius: function (px) {
                    return px <= 0 ? 0 : Math.min(px, 3);
                },
                // cy.js's colours as Material roles
                palette: {
                    primary: "#2de2ff",
                    on_primary: "#04141a",
                    primary_container: "#0e3d47",
                    on_primary_container: "#b9f5ff",
                    secondary: "#ff2d3d",
                    secondary_container: "#4a0f16",
                    on_secondary_container: "#ffd0d4",
                    tertiary: "#f5e663",
                    on_tertiary: "#1d1a00",
                    tertiary_container: "#4a4510",
                    on_tertiary_container: "#fff6a8",
                    error: "#ff2d3d",
                    on_error: "#1a0306",
                    error_container: "#5c0f17",
                    on_error_container: "#ffd0d4",
                    surface: "#0a0a0f",
                    surface_container_lowest: "#0a0a0f",
                    surface_container_low: "#0f0f16",
                    surface_container: "#13131c",
                    surface_container_high: "#181822",
                    surface_container_highest: "#20202c",
                    on_surface: "#e6e8ef",
                    on_surface_variant: "#9aa0b2",
                    outline: "#5b6072",
                    outline_variant: "#2a2d3b"
                },
                insets: { top: 56, bottom: 0, left: 0, right: 0 },
                flyoutEdge: "top",
                toast: "topRight",
                osd: "top",
                widgetSafe: { top: 56, bottom: 0, left: 0, right: 0 },
                edgeMargin: 10,
                toastWidth: 380,
                // card tiles outlined in cyan, barely filled
                alpha: { island: 0.94, islandBorder: 0.7, card: 0.97, tile: 0.02, tileHigh: 0.07, hover: 0.08, press: 0.14 },
                outlineTiles: { alpha: 0.42 },
                menu: { field: 44, row: 40, rowRadius: 2, indicator: true, underline: true },
                settings: { look: "onmeds", cards: false, sidebar: true, indicator: true, nav: 40, navRadius: 2, row: 56, title: { size: 28, weight: 700 }, heading: { size: 13, weight: 700, accent: true }, fluentSwitch: false },
                fast: 120,
                normal: 200,
                slow: 360
            }
        },

        // eclipse: t4lentles5/minflair's desktop (styles/eclipse, GPL-3.0, see its
        // NOTICE.md) loaded as the chrome: its bar, panels, notifications and OSD.
        // Keys stay ours: a panel eclipse has opens there (`forward`), the rest
        // (menus, region picker, Alt+Tab, calculator...) here.
        eclipse: {
            name: "Eclipse",
            ready: true,
            // the lock: ours, in Eclipse's look (lock/LockEclipse.qml)
            lock: "eclipse",
            chrome: "styles/eclipse/Chrome.qml",
            headless: true,
            // Eclipse widgets our panels replace, in Eclipse's colours: widget id →
            // panel, or { card, page }
            taken: {
                clipboard: "clipboard",
                powerMenu: "power",
                screenshot: "capture",
                eclipse_keybinds: "keybinds",
                pomodoro: { card: "timer", page: "pomodoro" },
                music: "media",
                systemUsage: "system",
                // the clock: onmeds' clock card on its Calendar tab
                calendar: { card: "calendar", page: "calendar" }
            },
            forward: {
                // the launcher and the file finder grow out of the Convex bar's
                // centre, the controls from its right edge (else they are ours:
                // AppState.takenBy)
                launcher: "launcher",
                files: "files",
                controls: "controlCenter",
                wallpaper: "wallpaper",
                notifications: "notificationsCenter",
                settings: "eclipse_settings",
                bottom: "dashboard"
            },
            widgets: null,
            tokens: {
                // eclipse's bar: Convex 40 px at the top, Island 8 + 34
                insets: { top: 44, bottom: 0, left: 0, right: 0 },
                widgetSafe: { top: 44, bottom: 0, left: 0, right: 0 }
            }
        }
    })
}
