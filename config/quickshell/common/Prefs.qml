pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The shell's settings (the Settings app, Super+S), saved to settings.json on
// every change and reloaded when the file changes. Settings a script owns
// (idle, night light, wallpaper colours) stay in that script.
Singleton {
    id: root

    // ── Bar ────────────────────────────────────────────────────────────────
    property alias clock24h: adapter.clock24h
    // seconds on the bar clock, and on the Timeworld clocks
    property alias clockSeconds: adapter.clockSeconds
    property alias clockSecondsWorld: adapter.clockSecondsWorld
    property alias clockDate: adapter.clockDate
    // show a Timeworld city's time instead (IANA zone, "" for here), under a
    // name of your own ("" for the zone's)
    property alias clockZone: adapter.clockZone
    property alias clockPlace: adapter.clockPlace
    // onmeds' bar edge: "top", "bottom", "left" or "right" (icons only at a side)
    property alias barEdge: adapter.barEdge
    // its corners ("float", "rect", "frame", "tabs"), groups ("pills", "lines")
    // and hiding by itself
    property alias barCorner: adapter.barCorner
    property alias barGroups: adapter.barGroups
    property alias barAutoHide: adapter.barAutoHide
    // how long a hiding bar, taskbar or dock waits after the pointer leaves,
    // ms; 0 for its own default
    property alias autoHideAfter: adapter.autoHideAfter
    // "pills" (numbers), "dots", "stars" or "bubbles"
    property alias workspaceStyle: adapter.workspaceStyle
    // the bar clock in a dot-matrix font
    property alias clockDots: adapter.clockDots
    property alias workspaceIcons: adapter.workspaceIcons
    property alias workspaceIconTint: adapter.workspaceIconTint
    // the bell's badge: a count, or a dot
    property alias notifCount: adapter.notifCount
    // tools hidden from the tools card, and tools pinned to the bar
    property alias toolsHidden: adapter.toolsHidden
    property alias toolsOnBar: adapter.toolsOnBar
    // the tools shield button on the bar
    property alias toolsButton: adapter.toolsButton
    property alias toolsInControls: adapter.toolsInControls
    property alias barTodo: adapter.barTodo
    property alias bellAutoHide: adapter.bellAutoHide
    // the tray: one-colour icons, and which icons stay out of the overflow
    property alias trayTint: adapter.trayTint
    property alias trayPinNew: adapter.trayPinNew
    property alias trayPinned: adapter.trayPinned
    property alias trayUnpinned: adapter.trayUnpinned
    // quick settings tiles per style, { style: [ids] }
    property alias quickTiles: adapter.quickTiles
    // onmeds' quick settings: columns, round tiles, extra sliders
    property alias quickCols: adapter.quickCols
    property alias quickRound: adapter.quickRound
    property alias quickBrightness: adapter.quickBrightness
    property alias quickMicSlider: adapter.quickMicSlider
    // tooltips open on a click on their control instead of on hover
    property alias tooltipClick: adapter.tooltipClick
    // the Settings app's page list folded to a rail of icons
    property alias settingsRail: adapter.settingsRail

    // ── Settings → General ────────────────────────────────────────────────
    // earbang protection: volume jumps capped at earbangStep %, never past
    // volumeLimit % (off: up to 150 %)
    property alias earbang: adapter.earbang
    property alias earbangStep: adapter.earbangStep
    property alias volumeLimit: adapter.volumeLimit
    // battery warnings (%) and suspend; batteryFull 101 never says "charged"
    property alias batteryLow: adapter.batteryLow
    property alias batteryCritical: adapter.batteryCritical
    property alias batterySuspend: adapter.batterySuspend
    property alias batterySuspendAt: adapter.batterySuspendAt
    property alias batteryFull: adapter.batteryFull
    // sounds with the battery's warnings and the timer's / pomodoro's ends
    property alias soundBattery: adapter.soundBattery
    property alias soundTimer: adapter.soundTimer
    // sidebar tabs: AI "yes", "local" or "no"; Anime "yes", "closet" or "no"
    property alias aiPolicy: adapter.aiPolicy
    property alias animePolicy: adapter.animePolicy
    // work safety: no pictures in the clipboard history, no anime/ wallpapers
    property alias clipHideImages: adapter.clipHideImages
    // the clipboard's preview pane
    property alias clipPreview: adapter.clipPreview
    property alias wallHideBooru: adapter.wallHideBooru
    // what the Anime tab copies skips the clipboard history
    property alias clipSkipAnime: adapter.clipSkipAnime
    // no NSFW anywhere; the Anime tab loads only when asked
    property alias noNsfw: adapter.noNsfw
    property alias animeNoAutoload: adapter.animeNoAutoload

    // ── Settings → Services ───────────────────────────────────────────────
    // the weather's place ("" to guess from the IP)
    property alias weatherCity: adapter.weatherCity
    // weather refresh, minutes
    property alias weatherMinutes: adapter.weatherMinutes
    // keybinds sheet symbols (⇧ ⌃ ⌥), the overview's size, and onmeds' font
    // ("" for Inter)
    property alias keySymbols: adapter.keySymbols
    // the screen popups show on ("" for the focused one)
    property alias notifScreen: adapter.notifScreen
    // each window keeps its own keyboard layout
    property alias layoutPerWindow: adapter.layoutPerWindow
    // plugins switched off, by folder name
    property alias pluginsOff: adapter.pluginsOff
    // frame looks: resting on a bar button opens its card
    property alias frameHoverCards: adapter.frameHoverCards
    // keypress display: "shortcuts" or "all"
    property alias keyDisplayMode: adapter.keyDisplayMode
    // bedtime nudge { on, at } and the OLED pixel shift
    property alias bedtime: adapter.bedtime
    property alias oledShift: adapter.oledShift
    // per-app notification rules { mode: "quiet" or "off", until }, and quiet
    // hours
    property alias notifRules: adapter.notifRules
    property alias quietHours: adapter.quietHours
    // keybinds sheet: the Super key's glyph and the key size
    property alias keySuper: adapter.keySuper
    property alias keySize: adapter.keySize
    property alias overviewColumns: adapter.overviewColumns
    property alias overviewTile: adapter.overviewTile
    property alias uiFont: adapter.uiFont
    // weather by coordinates instead of a city
    property alias weatherByPoint: adapter.weatherByPoint
    property alias weatherLat: adapter.weatherLat
    property alias weatherLon: adapter.weatherLon
    // weather where the laptop is (nearby Wi-Fi, via beaconDB)
    property alias weatherHere: adapter.weatherHere
    // the clock card's detailed weather
    property alias weatherDetails: adapter.weatherDetails
    // air quality beside the weather, and a warning when it's very poor
    property alias airQuality: adapter.airQuality
    property alias airWarn: adapter.airWarn
    // web search: engine, ask each time (Super+Alt+D), search from the launcher
    property alias searchEngine: adapter.searchEngine
    property alias searchAsk: adapter.searchAsk
    property alias launcherWeb: adapter.launcherWeb
    // launcher matching: "exact", "fuzzy" or "typos"
    property alias launcherMatch: adapter.launcherMatch
    // launcher prefixes you changed, { id: chars } ("" turns one off)
    property alias launcherPrefixes: adapter.launcherPrefixes
    // music recognition: listen to "desktop" or "mic", for how many seconds
    property alias musicSource: adapter.musicSource
    property alias musicSeconds: adapter.musicSeconds
    // the Anime tab's user agent ("" for the default)
    property alias userAgent: adapter.userAgent
    // region picker: draw a loop instead of a box
    property alias regionCircle: adapter.regionCircle
    // and its guides, outline width, padding and window outlines
    property alias regionGuides: adapter.regionGuides
    property alias regionStroke: adapter.regionStroke
    property alias regionPadding: adapter.regionPadding
    property alias regionHints: adapter.regionHints
    // save folders ("" for the default); the capture and wallpaper scripts
    // read them too
    property alias wallpaperDir: adapter.wallpaperDir
    property alias screenshotDir: adapter.screenshotDir
    property alias recordingDir: adapter.recordingDir
    property alias animeSaveDir: adapter.animeSaveDir
    property alias drawingDir: adapter.drawingDir
    property alias webcamDir: adapter.webcamDir
    // stats refresh, seconds (only while something shows them)
    property alias statsInterval: adapter.statsInterval
    // "pm" instead of "PM"
    property alias clockLowerAmPm: adapter.clockLowerAmPm
    // random wallpaper source (a Booru site id)
    property alias wallRandomSite: adapter.wallRandomSite
    // and whether it may be NSFW
    property alias wallRandomNsfw: adapter.wallRandomNsfw
    // no NSFW switch for the random wallpaper at all
    property alias noNsfwWallpapers: adapter.noNsfwWallpapers
    // desktop widgets move by dragging
    property alias widgetsDraggable: adapter.widgetsDraggable
    // the onmeds lock screen's clock: "digital" (the big time) or "cookie"
    property alias lockClock: adapter.lockClock
    // the lock screen over a blurred snapshot of your windows
    property alias lockSnapshot: adapter.lockSnapshot
    // the onmeds and spyms lock looks' clock in the middle of the screen
    property alias lockClockMiddle: adapter.lockClockMiddle
    // the onmeds lock's moved clock and password bar, as screen fractions
    property alias lockLayout: adapter.lockLayout
    // the line under the lock clock: shown, and its text ("" for the look's)
    property alias lockLine: adapter.lockLine
    property alias lockLineText: adapter.lockLineText

    // ── Settings → Display → Widgets: the clocks' looks ───────────────────
    // the digital clock widget: font, weight, date, stacked hours, roll
    property alias clockFont: adapter.clockFont
    property alias clockWeight: adapter.clockWeight
    property alias clockWidgetDate: adapter.clockWidgetDate
    property alias clockVertical: adapter.clockVertical
    property alias clockAnimate: adapter.clockAnimate
    // a quote under the digital and lock clocks
    property alias clockQuoteOn: adapter.clockQuoteOn
    property alias clockQuote: adapter.clockQuote
    // end-4's bare digital clock: font, weight, and lined up with its side
    property alias clockEnd4: adapter.clockEnd4
    property alias clockBareFont: adapter.clockBareFont
    property alias clockBareWeight: adapter.clockBareWeight
    property alias clockAdaptive: adapter.clockAdaptive
    // the cookie clock (E4CookieClock.qml explains each); defaults are end-4's
    property alias cookieSides: adapter.cookieSides
    property alias cookieSine: adapter.cookieSine
    property alias cookieRotate: adapter.cookieRotate
    property alias cookieHourMarks: adapter.cookieHourMarks
    property alias cookieDigits: adapter.cookieDigits
    property alias cookieDial: adapter.cookieDial
    property alias cookieHourHand: adapter.cookieHourHand
    property alias cookieMinuteHand: adapter.cookieMinuteHand
    property alias cookieSecondHand: adapter.cookieSecondHand
    property alias cookieDate: adapter.cookieDate
    // hide anime wallpapers on public Wi-Fi
    property alias wallSafety: adapter.wallSafety
    readonly property string ampm: adapter.clockLowerAmPm ? "ap" : "AP"
    // workspaces always shown, even empty
    property alias workspaces: adapter.workspaces

    // ── Several at once ────────────────────────────────────────────────────
    // Several changes saved once, after the last (separate saves would race):
    // setAll({ cookieSides: 14, cookieDial: "full" })
    property bool batching: false
    function setAll(values) {
        root.batching = true;
        for (const key in values)
            root[key] = values[key];
        root.batching = false;
        file.writeAdapter();
    }

    // end-4's cookie clock choices (Settings → Display → Cookie clock)
    function cookieDefaults() {
        setAll({
            cookieSides: 14,
            cookieSine: false,
            cookieRotate: false,
            cookieHourMarks: false,
            cookieDigits: true,
            cookieDial: "full",
            cookieHourHand: "fill",
            cookieMinuteHand: "medium",
            cookieSecondHand: "none",
            cookieDate: "bubble"
        });
    }

    // ── Notifications and the OSD ──────────────────────────────────────────
    // popup seconds, normal and low urgency (an app's own timeout wins)
    property alias popupSeconds: adapter.popupSeconds
    property alias popupLowSeconds: adapter.popupLowSeconds
    property alias capsLockOsd: adapter.capsLockOsd
    property alias osdMs: adapter.osdMs
    // the OSD's look: "pill", "omarchy" or "end4"
    property alias osdLook: adapter.osdLook
    // the wallpaper zoomed and slid with the workspace
    property alias wallParallax: adapter.wallParallax
    property alias wallParallaxZoom: adapter.wallParallaxZoom
    // the 3D wallpaper, and its depth in px
    property alias wallDepth: adapter.wallDepth
    property alias wallDepthStrength: adapter.wallDepthStrength

    // ── Quick apps (Super+R) ───────────────────────────────────────────────
    // quick apps: desktop entry ids, in order
    property alias favourites: adapter.favourites
    // shown as "tiles" or a "ring"
    property alias quickAppsLook: adapter.quickAppsLook
    // quick links [{ name, url }]
    property alias quickLinks: adapter.quickLinks
    // apps pinned to a taskbar or dock (spyms, aluminium, tahoe)
    property alias pinned: adapter.pinned
    // the dock (tahoe, pacman): hiding and magnifying
    property alias dockAutoHide: adapter.dockAutoHide
    property alias dockMagnify: adapter.dockMagnify
    // tahoe's dock: icon size, magnify amount, minimise effect, bounce, dots;
    // and the menu bar's hiding
    property alias dockSize: adapter.dockSize
    property alias dockMagnifyAmount: adapter.dockMagnifyAmount
    property alias dockMinimize: adapter.dockMinimize
    property alias dockBounce: adapter.dockBounce
    property alias dockIndicators: adapter.dockIndicators
    property alias menuBarHide: adapter.menuBarHide
    // the spyms and aluminium taskbars: hiding
    property alias taskbarAutoHide: adapter.taskbarAutoHide
    // pacman's Glyph lights under the dock
    property alias glyphLights: adapter.glyphLights
    // the magic pen (Super+Ctrl+S): search target, where pages open, custom
    // URL, translate language, Ollama model, OCR languages
    property alias magicTarget: adapter.magicTarget
    property alias magicOpen: adapter.magicOpen
    property alias magicCustomUrl: adapter.magicCustomUrl
    property alias magicTargets: adapter.magicTargets
    property alias density: adapter.density
    property alias glassTint: adapter.glassTint
    property alias clickRipple: adapter.clickRipple
    property alias lockLyrics: adapter.lockLyrics
    property alias notesPaper: adapter.notesPaper
    property alias shakeFind: adapter.shakeFind
    property alias webcamBlurStrength: adapter.webcamBlurStrength
    property alias magicHistory: adapter.magicHistory
    property alias magicTranslateTo: adapter.magicTranslateTo
    property alias magicModel: adapter.magicModel
    property alias magicOcrLangs: adapter.magicOcrLangs
    // emoji skin tone, 0 (yellow) to 5 (dark)
    property alias emojiTone: adapter.emojiTone
    // silent while locked
    property alias lockDnd: adapter.lockDnd
    // the lock password also unlocks gnome-keyring
    property alias lockKeyring: adapter.lockKeyring
    // silent while sharing the screen
    property alias shareDnd: adapter.shareDnd
    // dark mode schedule: "off", "sun" or "custom" (darkFrom to darkTo)
    property alias themeSchedule: adapter.themeSchedule
    // the music card's accent from the cover
    property alias musicArtColours: adapter.musicArtColours
    // rounded screen corners' radius (0 off)
    property alias screenCorners: adapter.screenCorners
    // The line a hidden bar leaves (drawers/EdgeLine.qml)
    property alias edgeLine: adapter.edgeLine
    // onmeds' dynamic island: music, volume and brightness, new notifications
    property alias dynamicIsland: adapter.dynamicIsland
    // the Phone page's AI "What is this?" for apps
    property alias phoneAi: adapter.phoneAi
    // a phone in the tray while one is connected
    property alias phoneTray: adapter.phoneTray
    // where the Phone page opens: "right" (its own panel) or "center"
    property alias phonePlace: adapter.phonePlace
    // the Phone page looks up every address's owner by itself
    property alias phoneWhoisAuto: adapter.phoneWhoisAuto
    // the Phone page's Gemini key hint
    property alias phoneGeminiHint: adapter.phoneGeminiHint
    // mount USB drives as they're plugged in
    property alias usbAutomount: adapter.usbAutomount
    // AppArmor alerts as notifications
    property alias securityAlerts: adapter.securityAlerts
    // the pet on the bar
    property alias barPet: adapter.barPet
    // the pet hub's Care row
    property alias petCare: adapter.petCare
    // wallpaper picker: "strip" or "grid"; sorted by "name", "colour" or
    // "newest"
    property alias wallPickerView: adapter.wallPickerView
    property alias wallPickerSort: adapter.wallPickerSort
    // the power menu: "tiles" or "jarvis"
    property alias powerLook: adapter.powerLook
    // live wallpaper ("" off, or "space"): mood, world, motion
    property alias liveWallpaper: adapter.liveWallpaper
    property alias liveMood: adapter.liveMood
    property alias liveSeed: adapter.liveSeed
    property alias liveMotion: adapter.liveMotion
    // Space's parts, and its scene: "hills", "sea" or "city"
    property alias liveParts: adapter.liveParts
    property alias liveScene: adapter.liveScene
    // grain (0 to 0.3) and where: "glass", "wallpaper" or "everything"
    property alias grain: adapter.grain
    property alias grainWhere: adapter.grainWhere
    // Wallhaven filters: categories and purity, "1" or "0" each
    property alias wallhavenCats: adapter.wallhavenCats
    property alias wallhavenPurity: adapter.wallhavenPurity
    property alias islandNotifs: adapter.islandNotifs
    // where the game bar's panels were left
    property alias gameBarPanels: adapter.gameBarPanels
    // how dark the screen goes behind the game bar
    property alias gameBarDim: adapter.gameBarDim
    // the crosshair: on, style, colour, size, and without fullscreen too
    property alias crosshair: adapter.crosshair
    property alias crosshairStyle: adapter.crosshairStyle
    property alias crosshairColor: adapter.crosshairColor
    property alias crosshairSize: adapter.crosshairSize
    property alias crosshairAlways: adapter.crosshairAlways
    // a Valorant crosshair code (style "code")
    property alias crosshairCode: adapter.crosshairCode
    // the pinned picture { path, screen, x, y, w, alpha, through, shown }
    property alias pinnedPicture: adapter.pinnedPicture
    // tahoe's glass: "liquid", "frosted" or "clear"
    property alias macGlass: adapter.macGlass
    // a menu on right-clicking the desktop
    property alias desktopMenu: adapter.desktopMenu
    // the drop shelf, and what it holds
    property alias dropShelf: adapter.dropShelf
    property alias shelfItems: adapter.shelfItems
    // launcher app folders [{ name, apps }]
    property alias appFolders: adapter.appFolders
    property alias darkFrom: adapter.darkFrom
    property alias darkTo: adapter.darkTo
    // popups over a fullscreen window: "small", "hold" or "normal"
    property alias fullscreenPopups: adapter.fullscreenPopups
    // your own bar items [{ id, command, every, click, on }]
    property alias barItems: adapter.barItems
    // calendar marks: holidays ("auto": the time zone's country), faiths,
    // observances, your .ics feeds
    property alias holidayCountry: adapter.holidayCountry
    property alias holidayFaiths: adapter.holidayFaiths
    property alias holidayObservances: adapter.holidayObservances
    property alias calendarFeeds: adapter.calendarFeeds
    // Bluetooth pairing prompts in the shell
    property alias btPairInShell: adapter.btPairInShell
    // aluminium's lively status bar, and its drifting colours
    property alias gbLively: adapter.gbLively
    property alias gbFlow: adapter.gbFlow
    // hot corners: each corner's action, and the delay in ms
    property alias hotCorners: adapter.hotCorners
    property alias hotCornerDelay: adapter.hotCornerDelay
    // the launcher's ">" power actions (off, so a stray Enter can't)
    property alias launcherPowerActions: adapter.launcherPowerActions
    // the lock's glance card, and what it says: "off", "count" or "full"
    property alias lockGlance: adapter.lockGlance
    property alias lockNotifications: adapter.lockNotifications

    // ── Night light schedule ───────────────────────────────────────────────
    // "off", "sun" or "custom" (nightFrom to nightTo)
    property alias nightSchedule: adapter.nightSchedule
    property alias nightFrom: adapter.nightFrom
    property alias nightTo: adapter.nightTo

    // ── Edge drawers (drawers/) ─────────────────────────────────────────────
    // what each edge pulls out ("controls", "inbox", "off"), and the delay, ms
    property alias edgeLeft: adapter.edgeLeft
    property alias edgeRight: adapter.edgeRight
    property alias edgeDelay: adapter.edgeDelay

    // ── Wellbeing ──────────────────────────────────────────────────────────
    property alias screenTime: adapter.screenTime
    // a break reminder after this many minutes (0 off)
    property alias breakMinutes: adapter.breakMinutes
    property alias eyeBreaks: adapter.eyeBreaks
    // focus mode: silent notifications, and optional background noise
    property alias focusSilent: adapter.focusSilent
    property alias focusNoise: adapter.focusNoise
    property alias focusNoiseKind: adapter.focusNoiseKind
    property alias focusNoiseVolume: adapter.focusNoiseVolume

    FileView {
        id: file

        path: Quickshell.statePath("settings.json")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: if (!root.batching) writeAdapter()
        // The first run: write the defaults, so the file is there to read.
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: adapter

            property bool clock24h: true
            property bool clockSeconds: false
            property bool clockSecondsWorld: false
            property bool clockDate: false
            property string clockZone: ""
            property string clockPlace: ""
            property string barEdge: "top"
            property string barCorner: "float"
            property string barGroups: "pills"
            property bool barAutoHide: false
            property int autoHideAfter: 0
            property string workspaceStyle: "pills"
            property bool clockDots: false
            property bool workspaceIcons: false
            property bool workspaceIconTint: false
            property bool notifCount: true
            property var toolsHidden: []
            property var toolsOnBar: []
            // off on a fresh install: the controls card's Tools button opens them
            property bool toolsButton: false
            property bool toolsInControls: true
            property bool barTodo: false
            property bool bellAutoHide: false
            property bool trayTint: false
            property bool trayPinNew: true
            property var trayPinned: []
            property var trayUnpinned: []
            property var quickTiles: ({})
            property int quickCols: 4
            property bool quickRound: false
            property bool quickBrightness: false
            property bool quickMicSlider: false
            property bool tooltipClick: false
            property bool settingsRail: false
            property bool earbang: true
            property int earbangStep: 10
            property int volumeLimit: 100
            property int batteryLow: 30
            property int batteryCritical: 15
            property bool batterySuspend: true
            property int batterySuspendAt: 10
            property int batteryFull: 101
            property bool soundBattery: true
            property bool soundTimer: true
            property string aiPolicy: "yes"
            property string animePolicy: "yes"
            property bool clipHideImages: false
            property bool clipPreview: true
            property bool wallHideBooru: false
            property bool clipSkipAnime: true
            property bool noNsfw: true
            property bool animeNoAutoload: true
            property string weatherCity: ""
            property int weatherMinutes: 15
            property bool keySymbols: false
            property string keySuper: "arch"
            property string notifScreen: ""
            property bool layoutPerWindow: true
            property var pluginsOff: []
            property bool frameHoverCards: true
            property string keyDisplayMode: "shortcuts"
            property var bedtime: ({ on: false, at: "23:30" })
            property bool oledShift: false
            property var notifRules: ({})
            property var quietHours: ({ on: false, from: "22:00", to: "07:00" })
            property string keySize: "medium"
            property int overviewColumns: 5
            property int overviewTile: 300
            property string uiFont: ""
            property bool weatherByPoint: false
            property string weatherLat: ""
            property string weatherLon: ""
            property bool weatherHere: false
            property bool weatherDetails: false
            property bool airQuality: true
            property bool airWarn: true
            property string searchEngine: "google"
            property bool searchAsk: true
            property bool launcherWeb: true
            property string launcherMatch: "fuzzy"
            property var launcherPrefixes: ({})
            property string musicSource: "desktop"
            property int musicSeconds: 25
            property string userAgent: ""
            property bool regionCircle: false
            property bool regionGuides: true
            property int regionStroke: 2
            property int regionPadding: 0
            property bool regionHints: false
            property string wallpaperDir: ""
            property string screenshotDir: ""
            property string recordingDir: ""
            property string animeSaveDir: ""
            property string drawingDir: ""
            property string webcamDir: ""
            property int statsInterval: 2
            property bool clockLowerAmPm: false
            property string wallRandomSite: "konachan"
            property bool wallRandomNsfw: false
            property bool noNsfwWallpapers: true
            property bool widgetsDraggable: true
            property string lockClock: "digital"
            property bool lockSnapshot: false
            property bool lockClockMiddle: false
            property var lockLayout: ({})
            property bool lockLine: true
            property string lockLineText: ""
            property string clockFont: ""
            property int clockWeight: 700
            property bool clockWidgetDate: true
            property bool clockVertical: false
            property bool clockAnimate: true
            property bool clockQuoteOn: false
            property string clockQuote: ""
            property bool clockEnd4: false
            property string clockBareFont: ""
            property int clockBareWeight: 350
            property bool clockAdaptive: true
            property int cookieSides: 14
            property bool cookieSine: false
            property bool cookieRotate: false
            property bool cookieHourMarks: false
            property bool cookieDigits: true
            property string cookieDial: "full"
            property string cookieHourHand: "fill"
            property string cookieMinuteHand: "medium"
            property string cookieSecondHand: "none"
            property string cookieDate: "bubble"
            property bool wallSafety: false
            property int workspaces: 4

            property int popupSeconds: 8
            property int popupLowSeconds: 5
            property bool capsLockOsd: true
            property int osdMs: 1500
            property string osdLook: "pill"
            property bool wallParallax: false
            property real wallParallaxZoom: 1.1
            property bool wallDepth: false
            property real wallDepthStrength: 14

            // a fresh install's quick apps (install-pac-nsetup.sh installs them)
            property string quickAppsLook: "tiles"
            property var quickLinks: []
            property var favourites: ["app.zen_browser.zen", "code-oss", "discord", "org.telegram.desktop", "com.spotify.Client"]
            property var pinned: ["org.kde.dolphin", "app.zen_browser.zen", "kitty", "code-oss", "spotify", "discord"]
            property bool dockAutoHide: false
            property bool dockMagnify: true
            property real dockSize: 1
            property real dockMagnifyAmount: 1.8
            property string dockMinimize: "genie"
            property bool dockBounce: true
            property bool dockIndicators: true
            property string menuBarHide: "never"
            property bool taskbarAutoHide: false
            property bool glyphLights: true
            property string magicTarget: "google"
            property string magicOpen: "browser"
            property string magicCustomUrl: ""
            // the pen's targets as changed, [] for the built-in list
            property var magicTargets: []
            // Settings → Display → Density: compact, regular or comfortable
            property string density: "regular"
            // Settings → Display → Glass tint: 0 (off) to 0.2
            property real glassTint: 0
            // a ripple where the desktop is clicked
            property bool clickRipple: true
            // the words of the song on the lock screen, line by line (LockMedia)
            property bool lockLyrics: true
            // the to-do card's notes as pastel paper in handwriting (cards/TodoList.qml)
            property bool notesPaper: true
            // shake the mouse to find the pointer
            property bool shakeFind: false
            // the webcam blur's strength
            property int webcamBlurStrength: 12
            property bool magicHistory: false
            property string magicTranslateTo: "en"
            property string magicModel: ""
            property string magicOcrLangs: "eng"
            property int emojiTone: 0
            property bool lockDnd: true
            property bool lockKeyring: false
            property bool shareDnd: true
            property string themeSchedule: "off"
            property bool musicArtColours: true
            property int screenCorners: 0
            property bool edgeLine: true
            property bool dynamicIsland: true
            property bool phoneAi: true
            property bool phoneTray: true
            property string phonePlace: "right"
            property bool phoneWhoisAuto: false
            property bool phoneGeminiHint: true
            property bool usbAutomount: true
            property bool securityAlerts: true
            property bool barPet: true
            property bool petCare: true
            property string wallPickerView: "strip"
            property string wallPickerSort: "name"
            property string powerLook: "tiles"
            property string liveWallpaper: ""
            property string liveMood: "dusk"
            property var liveParts: ({ stars: true, shooting: true, ships: true, trees: true, rocks: true, traveller: true })
            property string liveScene: "hills"
            property real liveSeed: 1
            property bool liveMotion: true
            property real grain: 0.02
            property string grainWhere: "glass"
            property string wallhavenCats: "110"
            property string wallhavenPurity: "100"
            property bool islandNotifs: true
            property var gameBarPanels: ({})
            property real gameBarDim: 0.35
            property bool crosshair: false
            property string crosshairStyle: "cross"
            property string crosshairColor: "#3cff7a"
            property int crosshairSize: 24
            property bool crosshairAlways: false
            property string crosshairCode: ""
            property var pinnedPicture: ({})
            property string macGlass: "liquid"
            property bool desktopMenu: true
            property bool dropShelf: true
            property var shelfItems: []
            property var appFolders: []
            property string darkFrom: "19:00"
            property string darkTo: "07:00"
            property string fullscreenPopups: "small"
            property var barItems: []
            property string holidayCountry: "auto"
            property var holidayFaiths: []
            property bool holidayObservances: false
            property var calendarFeeds: []
            property bool btPairInShell: true
            property bool gbLively: true
            property bool gbFlow: true
            property var hotCorners: ({ topLeft: "none", topRight: "none", bottomLeft: "none", bottomRight: "none" })
            property int hotCornerDelay: 200
            property bool launcherPowerActions: false
            property bool lockGlance: true
            property string lockNotifications: "count"

            property string nightSchedule: "off"
            property string nightFrom: "21:00"
            property string nightTo: "07:00"

            property string edgeLeft: "controls"
            property string edgeRight: "inbox"
            property int edgeDelay: 300

            property bool screenTime: true
            property int breakMinutes: 0
            // 20-20-20 eye breaks
            property bool eyeBreaks: false
            property bool focusSilent: true
            // background noise in a pomodoro focus: rain, cafe or brown
            property bool focusNoise: false
            property string focusNoiseKind: "rain"
            property int focusNoiseVolume: 40
        }
    }
}
