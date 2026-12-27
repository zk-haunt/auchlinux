//@ pragma UseQApplication
//@ pragma ShellId auch
//@ pragma IconTheme Tela-circle-dracula

// Deployed to ~/.config/quickshell (apply-config.sh), run by quickshell.service
// via shell/auch-shell.sh. Edits reload at once.
//
//   bar/ top bar            bottomhub/ Super+B hub    settings/ Super+S
//   snippets/ Super+I       desktop/ widgets, wallpaper fx
//   network/ Wi-Fi, BT      capture/ screenshots, recording
//   polkit/ admin prompt    cards/ centre drop-downs
//   launcher/               apps/ quick apps (Super+R)
//   calc/ Super+C           clipboard/ Super+V, emoji, glyphs
//   power/ Super+Backspace  windows/ Alt+Tab, Super+Tab, pins, kill mode
//   battery/ saver          timer/ timer, stopwatch, pomodoro
//   draw/ canvas            drawers/ edge drawers
//   files/ Super+Shift+E    lock/ lock screen
//   menu/ scripts' menus    wallpaper/ picker
//   notifications/ popups   osd/
//   services/ data          widgets/ parts
//   common/ theme, paths, state
//   styles/ other styles (Ctrl+Alt+W)
//
// Eclipse (styles/eclipse, minflair's desktop): while up this shell draws
// nothing of its own (Style.headless) but keeps menus, pickers, Alt+Tab,
// overview and polkit; keys for eclipse's panels go there (Style.forward).
// UseQApplication: tray menus need it.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.apps
import qs.battery
import qs.bar
import qs.bottomhub
import qs.calc
import qs.capture
import qs.games
import qs.clipboard
import qs.common
import qs.desktop
import qs.draw
import qs.drawers
import qs.files
import qs.keybinds
import qs.launcher
import qs.lock
import qs.magicpen
import qs.menu
import qs.network
import qs.notifications
import qs.osd
import qs.themes
// import qs.pie   (pie menu off for now; see the block below)
import qs.polkit
import qs.power
import qs.services
import qs.settings
import qs.snippets
import qs.sidebar
import qs.tools
import qs.timer
import qs.wallpaper
import qs.windows
// styles' folders, so their files find each other
import qs.styles.spyms as SpymsStyle
import qs.styles.aluminium as AluminiumStyle
import qs.styles.tahoe as TahoeStyle
import qs.styles.pacman as PacmanStyle
import qs.styles.cypher as CypherStyle
import qs.styles.eclipse as EclipseStyle

ShellRoot {
    id: root

    // current style and its chrome file ("" for onmeds); switched a tick late so
    // no card is torn down while its bar holds it
    property string chromeStyle: Style.initial
    // start page follows the desktop
    readonly property string startPage: StartPage.dir
    property string chromeUrl: Style.initialChrome

    // bars failed to load: back to onmeds via the script
    function checkChrome() {
        if (root.chromeUrl !== "" && !(chrome.instances[0]?.item)) {
            console.warn("shell: the", root.chromeStyle, "style's bars didn't load; back to onmeds");
            Quickshell.execDetached([Paths.script("look/change-style.sh"), "onmeds"]);
        }
    }

    // seldom-used windows are made on open and dropped 2 min after closing
    // (OnDemand, ~15 MB each). Launcher, Alt+Tab, menus, pickers, polkit and
    // popups stay made.

    // onmeds' bar on every screen; other styles bring their own
    Variants {
        model: root.chromeStyle === "onmeds" ? Quickshell.screens : []

        Bar {}
    }

    Variants {
        model: Style.headless ? [] : Quickshell.screens

        Popups {}
    }

    Variants {
        model: Style.headless ? [] : Quickshell.screens

        Osd {}
    }

    Variants {
        model: Quickshell.screens

        Launcher {}
    }

    Variants {
        model: Quickshell.screens

        MenuWindow {}
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "wallpaper"

            WallpaperPicker {}
        }
    }

    // shake to find the pointer (shake-find.py); rests in fullscreen
    Process {
        id: shakeFind
        readonly property bool wanted: Prefs.shakeFind && !Notifs.fullscreen
        running: wanted
        command: ["python3", Paths.script("shell/shake-find.py")]
        // exited by itself: retry in a minute
        onExited: if (wanted) shakeAgain.restart()
    }
    Timer {
        id: shakeAgain
        interval: 60000
        // rebound, so it keeps following the setting
        onTriggered: shakeFind.running = Qt.binding(() => shakeFind.wanted)
    }

    // webcam blur (webcam-fx.py): camera on only while running
    Process {
        id: webcamFx
        running: Bus.webcamBlur
        command: ["python3", Paths.script("capture/webcam-fx.py"), "run", "--blur", String(Prefs.webcamBlurStrength)]
        onExited: code => {
            // ended by itself (camera busy, no virtual camera)
            if (Bus.webcamBlur) {
                Bus.webcamBlur = false;
                Quickshell.execDetached(["notify-send", "-a", "Webcam blur", "-i", "camera-web", "Webcam blur stopped", "The camera or the Blurred Camera device wasn't there (Settings → Services → Webcam blur)."]);
            }
        }
    }

    // games (Super+Y)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "games"

            GamesWindow {}
        }
    }

    // screen-share picker (screen-share.sh calls `bar sharePick`)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "share"

            SharePicker {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "apps"

            QuickApps {}
        }
    }

    // kill mode (Super+Shift+K)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "kill"

            KillMode {}
        }
    }

    // colour picker (Super+Shift+C)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "colorpicker"

            ColorPicker {}
        }
    }

    // crosshair, only while on
    Variants {
        model: Quickshell.screens

        Scope {
            id: crossScreen

            required property ShellScreen modelData

            LazyLoader {
                active: Prefs.crosshair

                Crosshair {
                    modelData: crossScreen.modelData
                }
            }
        }
    }

    // game bar (Super+`)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "gamebar"

            GameBar {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "draw"

            DrawWindow {}
        }
    }

    // arranging the onmeds lock
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "lockarrange"

            LockArrange {}
        }
    }

    // bedtime nudge
    Variants {
        model: Wellbeing.bedtimeOn ? Quickshell.screens : []

        BedtimeView {}
    }

    // key display (Super+Alt+K)
    Variants {
        model: KeyCast.wanted ? Quickshell.screens : []

        KeyCastView {}
    }

    // display layout (Super+Ctrl+D)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "screens"

            ScreensPicker {}
        }
    }

    // colour scheme picker (Super+Ctrl+T)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "themes"

            ThemePicker {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "calc"

            Calculator {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "clipboard" || Bus.card === "pins"

            ClipboardWindow {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "snippets"

            SnippetsWindow {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "emoji"

            SymbolWindow {
                kind: "emoji"
            }
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "glyph"

            SymbolWindow {
                kind: "glyph"
            }
        }
    }

    Variants {
        model: Quickshell.screens

        WindowSwitcher {}
    }

    // window info (Super+Ctrl+I)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "windowinfo"

            WindowInfo {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "power"

            PowerMenu {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "overview"

            Overview {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "files"

            FileFinder {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "keybinds"

            KeybindsSheet {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "ai" || AiChat.pinned

            LeftSidebar {}
        }
    }

    // edge drawers, made only while wanted (strips live in DesktopWidgets);
    // other styles open their own panel
    Variants {
        model: root.chromeStyle === "onmeds" ? Quickshell.screens : []

        OnDemand {
            when: Bus.card === "drawer-left"

            EdgeDrawer {
                side: "left"
            }
        }
    }

    Variants {
        model: root.chromeStyle === "onmeds" ? Quickshell.screens : []

        OnDemand {
            when: Bus.card === "drawer-right"

            EdgeDrawer {
                side: "right"
            }
        }
    }

    // Phone page on the right (Settings > Appearance)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "phone"

            PhonePanel {}
        }
    }

    // bottom hub: onmeds only
    Variants {
        model: root.chromeStyle === "onmeds" ? Quickshell.screens : []

        OnDemand {
            when: Bus.card === "bottom"

            BottomHub {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "wifi" || Bus.card === "bluetooth"

            NetworkWindow {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "capture"

            CaptureWindow {}
        }
    }

    // screen picker (Super+Shift+A, Super+O, Super+Q)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.card === "region"

            RegionOverlay {}
        }
    }

    // pie menu (Super + middle click; ~/.config/auch/pie.json): off for now.
    // To bring it back: pie/PieMenu.qml from ~/auch/kept-out/pie, the import
    // above, "card pie" in the shortcut list below, and its bind in
    // programnkeys.lua.
    // Variants {
    //     model: Style.headless ? [] : Quickshell.screens
    //
    //     OnDemand {
    //         when: Bus.card === "pie"
    //
    //         PieMenu {}
    //     }
    // }

    // undo toast
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        OnDemand {
            when: Undo.showing
            viaCard: false
            keepFor: 20000

            UndoToast {}
        }
    }

    // live pins (`bar livepin`)
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        LivePins {}
    }

    // pinned picture (Super+Alt+I), only while there is one
    Variants {
        model: Style.headless || !PinnedPicture.has ? [] : Quickshell.screens

        PinnedPictureView {}
    }

    // snip preview: Copy, Save, Edit, Text, Lens (Bus.snip)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.snip !== ""
            viaCard: false

            SnipCard {}
        }
    }

    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Auth.active
            viaCard: false
            keepFor: 60000

            AuthPrompt {}
        }
    }

    // on-screen keyboard
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Bus.osk
            viaCard: false

            OnScreenKeyboard {}
        }
    }

    // drop shelf (right edge)
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        DropShelf {}
    }

    // wallpaper transitions (`wallfx play`), every screen
    WallpaperFx {}

    // live wallpaper
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        LiveWallpaper {}
    }

    // parallax wallpaper
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        ParallaxWallpaper {}
    }

    // 3D depth wallpaper
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        DepthWallpaper {}
    }

    // video wallpaper (no mpvpaper)
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        VideoWallpaper {}
    }

    // grain
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        GrainLayer {}
    }

    // desktop right-click menu
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        DesktopMenu {}
    }

    // screen frame (Corners: Frame)
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        Frame {}
    }

    // rounded corners and the hidden bar's line
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        ScreenCorners {}
    }

    Variants {
        model: Style.headless ? [] : Quickshell.screens

        EdgeLine {}
    }

    // alarm ringing
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: Alarms.ringing !== null
            viaCard: false
            keepFor: 30000

            AlarmRing {}
        }
    }

    // Bluetooth pairing prompts (BtAgent)
    Variants {
        model: Quickshell.screens

        OnDemand {
            when: BtAgent.request !== null
            viaCard: false
            keepFor: 30000

            PairCard {}
        }
    }

    Variants {
        model: Style.headless ? [] : Quickshell.screens

        DesktopWidgets {}
    }

    // hot corners
    Variants {
        model: Style.headless ? [] : Quickshell.screens

        HotCorners {}
    }

    Variants {
        model: Style.headless ? [] : Quickshell.screens

        OnDemand {
            when: WidgetStore.editing !== ""

            WidgetEditor {}
        }
    }

    // one for all screens; a surface per monitor
    LockScreen {}

    // own window on the focused monitor; on demand (dropped at once when
    // memory is short)
    LazyLoader {
        active: Bus.settingsOpen || settingsKeep.running

        SettingsApp {}
    }
    Timer {
        id: settingsKeep
        interval: Bus.memoryTight ? 1 : 120000
    }

    // earbang protection, battery warnings
    Watchers {}

    // your hooks (hooks.sh); singletons start only when read
    readonly property bool hooksReady: Hooks.ready
    // USB automount, listening from the start
    readonly property int drivesSeen: Drives.parts.length
    // AppArmor reports as notifications
    readonly property bool securityWatched: SecurityWatch.told !== null

    // Phone as an app window, while open or in the tray; on demand
    LazyLoader {
        active: Bus.phoneApp || phoneKeep.running

        PhoneApp {}
    }
    Timer {
        id: phoneKeep
        interval: Bus.memoryTight ? 1 : 120000
    }

    // AI chat window (Ctrl+D in the sidebar)
    LazyLoader {
        active: AiChat.detached

        AiWindow {}
    }

    // Alt+Tab, Alt+Shift+Tab, Super+Tab as Hyprland global shortcuts: no
    // process per press, so the switcher is up before Alt is released
    GlobalShortcut {
        name: "alttab"
        description: "Alt+Tab: next window"
        onPressed: Bus.toggleCard("alttab")
    }

    GlobalShortcut {
        name: "alttab-back"
        description: "Alt+Shift+Tab: previous window"
        onPressed: Bus.toggleCard("alttab-back")
    }

    GlobalShortcut {
        name: "overview"
        description: "Super+Tab: the workspace overview"
        onPressed: Bus.toggleCard("overview")
    }

    // other keys the same way: "quickshell:card-launcher" = `auch-shell.sh card launcher`
    Variants {
        model: ["card launcher", "card power", "card calc", "card games", "card clipboard", "card wallpaper", "card kill",
            "card media", "card apps", "card gamebar", "card shelf", "card themes", "card screens",
            "card snippets", "card windowinfo", "card files", "card notifications", "card controls", "card ai",
            "region search", "region translate", "toggle", "todo", "osk", "keys toggle", "pinPicture toggle",
            "pinPicture through", "bottom", "widgets", "settings", "snippet"]

        GlobalShortcut {
            required property string modelData

            name: modelData.replace(" ", "-")
            onPressed: {
                const [call, arg] = modelData.split(" ");
                barIpc[call](arg ?? "");
            }
        }
    }

    // `qs ipc call bar <function> [args]` (auch-shell.sh and keybinds)
    IpcHandler {
        id: barIpc

        target: "bar"

        // re-run a module: sec, updates, caffeine
        function refresh(name: string): void {
            Bus.refresh(name);
        }

        // to-do: add text, or open the planner's To Do tab (Super+Ctrl+N)
        function todo(text: string): void {
            if (text.trim() !== "") {
                Todo.add(text);
                return;
            }
            Bus.cardScreen = Hyprland.focusedMonitor?.name ?? "";
            Bus.cardPage = "todo-add";
            Bus.card = "calendar";
        }

        // on-screen keyboard (Super+Ctrl+K)
        // to-do from eclipse's calendar: tick or remove
        function todoToggle(id: string): void {
            Todo.toggle(id);
        }
        function todoRemove(id: string): void {
            Todo.remove(id);
        }
        function osk(): void {
            Bus.osk = !Bus.osk;
        }

        function toggle(): void {
            Bus.barVisible = !Bus.barVisible;
            // back on screen: refresh status items
            if (Bus.barVisible) {
                for (const name of ["updates", "sec", "caffeine", "notes"])
                    Bus.refresh(name);
            }
        }

        // game mode bar
        function minimal(on: bool): void {
            Bus.minimal = on;
        }

        // toggle a card: launcher, hub, system, media, calendar, notifications,
        // controls, wallpaper, calc, clipboard, pins, alttab(-back), power, overview,
        // apps, files, keybinds, ai, emoji, glyph, windowinfo
        // run the JS garbage collector (`qs ipc call bar collect`)
        function collect(): void {
            gc();
        }

        // tools card on one tool's page (security-menu.sh alert uses it)
        function tool(page: string): void {
            if (!/^[a-z]+$/.test(page))
                return;
            Bus.show("hub");
            Bus.cardPage = page;
        }

        function card(name: string): void {
            Bus.toggleCard(name);
        }

        // screen picker -> ACTION: lens, text, qr, copy, edit, record, recordsound;
        // same action again closes
        // pin the focused window as a live view
        function livepin(): void {
            const t = Hyprland.activeToplevel?.wayland ?? ToplevelManager.activeToplevel;
            if (!t)
                return;
            Bus.livePin = null;
            Bus.livePin = t;
        }

        // dictation state (dictate.sh): "listening", "writing" or ""
        function dictation(state: string): void {
            Bus.dictation = ["listening", "writing"].includes(state) ? state : "";
            if (Bus.dictation !== "" && !Notifs.islandShows)
                Notifs.osd("dictation", "\u{F036C}", "Dictation", state === "listening" ? "Listening… let go to type it" : "Writing…", -1);
        }

        // Phone window: toggle, restore (from tray), close
        function phoneApp(action: string): void {
            if (action === "restore") {
                Bus.phoneApp = true;
                Bus.phoneAppMin = false;
            } else if (action === "close") {
                Bus.phoneApp = false;
                Bus.phoneAppMin = false;
            } else if (Bus.phoneApp && Bus.phoneAppMin) {
                Bus.phoneAppMin = false;
            } else {
                Bus.phoneApp = !Bus.phoneApp;
                Bus.phoneAppMin = false;
            }
        }

        // crosshair on/off
        function crosshair(): void {
            Prefs.crosshair = !Prefs.crosshair;
        }

        // pinned picture: toggle, clip, choose, through, off, or a path
        // selected text as a new snippet (Super+Shift+I)
        function snippet(): void {
            Snippets.fromSelection();
        }

        // key display: toggle, on, off
        function keys(what: string): void {
            // only while Settings → Services → Keypress display allows it
            if (!Prefs.keyDisplay)
                return;
            Bus.keyCast = what === "on" ? true : what === "off" ? false : !Bus.keyCast;
        }

        function pinPicture(what: string): void {
            if (what === "clip")
                PinnedPicture.fromClipboard();
            else if (what === "choose")
                PinnedPicture.choose();
            else if (what === "through")
                PinnedPicture.toggleThrough();
            else if (what === "off")
                PinnedPicture.remove();
            else if (what.startsWith("/"))
                PinnedPicture.set(what);
            else
                PinnedPicture.toggle();
        }

        // desktop preset by name
        function widgetPreset(name: string): void {
            WidgetStore.applyPreset(name);
        }

        // all live pins down
        function livepinClear(): void {
            Bus.livePinClear++;
        }

        // snip preview (screenshot.sh); only from its own folder
        function snip(path: string): void {
            const dir = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/auch-snips/";
            if (!path.startsWith(dir) || path.includes("..") || !path.endsWith(".png"))
                return;
            Bus.snip = "";
            Bus.snip = path;
        }

        // screen-share picker; REQUEST: its JSON file
        function sharePick(request: string): void {
            Bus.shareRequest = request;
            Hyprland.refreshToplevels();
            Bus.card = "share";
        }

        function region(action: string): void {
            const a = ["lens", "search", "translate", "text", "qr", "copy", "edit", "record", "recordsound"].includes(action) ? action : "lens";
            if (Bus.card === "region" && Bus.regionAction === a) {
                Bus.card = "";
                return;
            }
            Bus.regionAction = a;
            Hyprland.refreshToplevels();
            Bus.card = "region";
        }

        // bottom hub on a tab ("" = last); again closes
        function bottom(tab: string): void {
            Bus.toggleBottom(tab);
        }

        // Settings (Super+S), optionally on a page
        // widget editor (Super+Shift+D); again closes
        function widgets(): void {
            WidgetStore.editing = WidgetStore.editing ? "" : (Hyprland.focusedMonitor?.name ?? "");
        }

        function settings(page: string): void {
            // eclipse: its own Settings
            if (Style.forward("settings", "toggle"))
                return;
            if (page) {
                Bus.settingsPage = page;
                Bus.settingsOpen = true;
            } else {
                Bus.settingsOpen = !Bus.settingsOpen;
            }
        }
    }

    // ── Desktop styles ──
    // last, so a reload hands each window above back to its slot

    // other styles' chrome (styles/<name>/Chrome.qml); a fresh loader per style
    Variants {
        id: chrome

        model: root.chromeUrl !== "" ? [root.chromeUrl] : []

        LazyLoader {
            required property string modelData

            source: modelData
            active: true
        }
    }

    Connections {
        target: Bus
        function onSettingsOpenChanged() {
            if (!Bus.settingsOpen)
                settingsKeep.restart();
        }
        function onPhoneAppChanged() {
            if (!Bus.phoneApp)
                phoneKeep.restart();
        }
    }

    Connections {
        target: Style
        function onCurrentChanged() {
            Bus.card = "";
            WidgetStore.editing = "";
            Qt.callLater(() => {
                root.chromeStyle = Style.current;
                root.chromeUrl = Style.onmeds ? "" : Style.chrome.toString();
                Qt.callLater(root.checkChrome);
            });
        }
    }

    // started now, not on first use: notification server, menu socket, battery
    // saver, timer, night light, screen time, polkit, data counter, BT agent,
    // calendar days
    Component.onCompleted: {
        Qt.callLater(root.checkChrome);
        Notifs.count;
        // for its IPC even without a bar (eclipse)
        Pet.loaded;
        Todo.loaded;
        Menus.open;
        BatterySaver.enabled;
        TimerState.anyRunning;
        NightSchedule.mode;
        Wellbeing.todayKey;
        Auth.active;
        DataUsage.today;
        BtAgent.ready;
        CalendarDays.days;
        Equalizer.state;
        MemoryGuard.short;
        // so a profile change reapplies boost before the stats card opens
        CpuBoost.state;
    }
}
