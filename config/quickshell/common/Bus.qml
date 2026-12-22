pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Shared shell state: shell.qml's IPC handler sets it, the bars read it.
// Scripts reach it through `auch-shell.sh` (e.g. `auch-shell.sh refresh notes`).
Singleton {
    id: root

    // re-run the status script of that name now
    signal refresh(string name)
    // tahoe's minimise (Super+M): pours the front window into the dock
    signal macMinimize

    // Ctrl+Escape hides and shows the bar
    property bool barVisible: true
    // the blurred webcam (capture/webcam-fx.py), this session only
    property bool webcamBlur: false
    // a wallpaper transition is drawing; the subject layer waits for it
    property bool wallFxRunning: false
    // locked: the live wallpaper rests
    property bool locked: false
    // the on-screen keyboard (Super+Ctrl+K)
    property bool osk: false
    // the keypress display (Super+Alt+K), this session only
    property bool keyCast: false

    // game mode: the bar keeps its essentials, the rest hides and stops polling
    property bool minimal: false

    // The card open under the bar ("" for none; one at a time): "launcher",
    // "controls", "notifications", "clipboard", "power", "drawer-left", "menu"
    // (a tool script's menu) and the rest. Styles may route a name to a panel
    // of their own (toggleCard, show); `card` is what is really open.
    property string card: ""
    // the page a route asked for in that panel ("" for its first)
    // text the launcher opens with, once (the pet's Ask box)
    property string launcherText: ""
    // the pointer over the empty desktop, for the 3D wallpaper:
    // { screen, x, y (0..1), at (ms) }
    property var deskPointer: null
    // text the QR page starts with (clipboard Alt+Q, launcher >qr)
    property string qrText: ""
    // a snip just copied, for the preview card in the corner
    property string snip: ""
    // a right-click on the empty desktop, { screen, x, y }, for its menu
    property var desktopMenuAt: null
    // memory is short (MemoryGuard): the heavy parts pause
    property bool memoryTight: false
    // a window to pin live (`bar livepin`)
    property var livePin: null
    // bumped to take every live pin down
    property int livePinClear: 0
    // a saved Wi-Fi to show as a join code on the QR page, once
    property string qrWifi: ""
    // the Phone app window: open, and minimised to the tray
    property bool phoneApp: false
    property bool phoneAppMin: false
    // dictation (Super+Alt+V): "listening", "writing" or ""
    property string dictation: ""
    property string cardPage: ""
    // what the region picker does with the area: "lens", "text", "qr", "copy",
    // "edit", "record" or "recordsound"
    property string regionAction: "lens"
    // the screen-share picker's request: the JSON file screen-share.sh wrote
    property string shareRequest: ""
    // with several screens: the one with the picker's keys, the one under the
    // pointer, and the one with the magic pen card
    property string regionKeys: ""
    property string regionCard: ""
    // the tab the mixer opens on, once ("inputs" from the mic tile)
    property string mixerTab: ""
    // Hyprland's submap: "passthrough" while shortcuts are off (Super+Escape)
    property string submap: ""

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "submap")
                submap = event.data;
        }
    }

    // a desktop widget shows system stats: SysStats reads more often
    property bool desktopStats: false

    // an edge drawer: the screen it came out on ("" the focused one), and
    // whether the pointer pulled it (then it goes back when the pointer leaves)
    property string drawerScreen: ""
    property bool drawerHover: false
    // (drawerHover is forgotten when another card opens or the drawer goes
    // back in, so a drawer opened by a key stays)

    // what "drawer-left"/"drawer-right" opens: the drawer in onmeds, the
    // style's own panel elsewhere, or nothing when that edge is off
    function drawerTarget(name) {
        const kind = name === "drawer-left" ? Prefs.edgeLeft : name === "drawer-right" ? Prefs.edgeRight : "";
        if (kind !== "controls" && kind !== "inbox")
            return "";
        return Style.onmeds ? name : kind === "controls" ? "controls" : "notifications";
    }

    // the Settings app: open, and its page (kept between opens)
    property bool settingsOpen: false
    property string settingsPage: "welcome"
    // the bottom hub's tab (Super+B), kept between opens
    property string bottomTab: "media"
    // the monitor focused when the card opened; the card stays there
    property string cardScreen: ""

    // the Tabs look: where the open card lies along the bar, so its tab
    // widens to hold it; null while none shows
    property var frameSpan: null

    // Back buttons: the cards the front one was opened from ({ card, page },
    // last at the end). The bar's own buttons start afresh; closing forgets.
    property var trail: []
    // the Tools card shows its own back arrow, so the card's back row hides
    property bool hubPaged: false
    readonly property var cardNames: ({ "drawer-left": "the drawer", "drawer-right": "the drawer", controls: "Controls", hub: "Tools", calendar: "the clock", notifications: "Notifications", media: "Music", mixer: "Mixer", wifi: "Wi-Fi", bluetooth: "Bluetooth", system: "System", timer: "Timer", capture: "Capture", launcher: "Apps", power: "Power", bottom: "the hub", pet: "the pet", tray: "the tray" })

    function backName() {
        const prev = trail[trail.length - 1];
        return prev ? (cardNames[prev.card] ?? prev.card.charAt(0).toUpperCase() + prev.card.slice(1)) : "";
    }

    // the card a tool's menu was opened from, for the menu's Back
    property var menuFrom: null

    function menuFromName() {
        return menuFrom ? (cardNames[menuFrom.card] ?? menuFrom.card) : "";
    }

    function rememberForMenu() {
        menuFrom = card !== "" ? { card: card, page: cardPage, at: Date.now() } : null;
    }

    // back to that card (the menu is cancelled first)
    function reopen(from) {
        menuFrom = null;
        if (!from)
            return;
        if (from.card.startsWith("drawer-"))
            drawerHover = false;
        cardPage = from.page;
        card = from.card;
    }

    // one step back; false when there's nowhere to go
    function back() {
        if (trail.length === 0)
            return false;
        const prev = trail[trail.length - 1];
        trail = trail.slice(0, -1);
        // a drawer coming back stays put
        if (prev.card.startsWith("drawer-"))
            drawerHover = false;
        cardPage = prev.page;
        card = prev.card;
        return true;
    }

    // ── Cards opened by hovering (frame looks, Prefs.frameHoverCards) ──
    // Resting on a bar button opens its card; leaving both bar and card closes
    // it; a click on its button keeps it open.
    property bool hoverCard: false
    property bool barHovered: false
    property bool cardHovered: false
    property string hoverWant: ""
    property bool openingByHover: false
    // the card open before this one, so a frame card can grow out of it
    property string lastCard: ""
    property string prevCard: ""
    // each frame card's depth and bar item, as last shown
    property var cardDepths: ({})

    function hoverEnter(name) {
        if (!Theme.barFrame || !Prefs.frameHoverCards || !name)
            return;
        if (card !== "" && hoverCard) {
            if (card !== Style.route(name).card)
                openByHover(name);
            return;
        }
        if (card !== "")
            return;
        hoverWant = name;
        hoverDelay.restart();
    }

    function hoverLeave(name) {
        if (hoverWant === name) {
            hoverWant = "";
            hoverDelay.stop();
        }
    }

    function openByHover(name) {
        // hoverCard first, so the card never grabs focus
        openingByHover = true;
        hoverCard = true;
        show(name);
        openingByHover = false;
    }

    // a bar button's click: keeps a card opened by hover, else toggles
    function clickCard(name) {
        hoverDelay.stop();
        if (hoverCard && card === Style.route(name).card) {
            hoverCard = false;
            return;
        }
        toggleCard(name);
    }

    property Timer hoverDelay: Timer {
        interval: 260
        onTriggered: if (root.hoverWant !== "" && root.card === "") root.openByHover(root.hoverWant)
    }

    property Timer hoverClose: Timer {
        interval: 450
        running: root.hoverCard && root.card !== "" && !root.barHovered && !root.cardHovered
        onTriggered: root.card = ""
    }

    onCardChanged: {
        prevCard = lastCard;
        lastCard = card;
        if (!openingByHover)
            hoverCard = false;
        if (card === "")
            cardHovered = false;
        if (card !== "") {
            cardScreen = Hyprland.focusedMonitor?.name ?? "";
            // (a tool's menu is a card too, and keeps it)
            if (card !== "menu")
                menuFrom = null;
        }
        else {
            cardPage = "";
            trail = [];
        }
        if (card !== "" && !card.startsWith("drawer-")) {
            drawerScreen = "";
            drawerHover = false;
        }
    }

    // the window switcher: "windows" (Super+Tab) to search, "alttab" and
    // "alttab-back" to flip (letting go of Alt picks); again while open moves on
    property string switcherMode: "super"   // "super" or "alt"
    signal cycleWindows(int by)

    // whether card `name` is on screen, under the bar or as a bottom hub tab
    function showing(name) {
        return card === name || (card === "bottom" && bottomTab === name);
    }

    // the bottom hub on `tab` (again closes it); other styles open that tab's
    // own panel
    function toggleBottom(tab) {
        // eclipse: Super+B is its dashboard
        if (Style.headless && Style.forward(tab || "bottom", "toggle"))
            return;
        if (!Style.onmeds) {
            toggleCard(tab || bottomTab);
            return;
        }
        if (tab && tab !== bottomTab) {
            bottomTab = tab;
            show("bottom");
        } else {
            toggleCard("bottom");
        }
    }

    // open panel `name` the way the style shows it; again closes it
    function toggleCard(name) {
        if (name.startsWith("drawer-")) {
            name = drawerTarget(name);
            if (name === "")
                return;
        }
        // a style with its own desktop (eclipse) opens it there
        if (Style.forward(name, "toggle"))
            return;
        if (name === "windows" || name === "alttab" || name === "alttab-back") {
            if (card === "windows") {
                cycleWindows(name === "alttab-back" ? -1 : 1);
            } else {
                switcherMode = name === "windows" ? "super" : "alt";
                card = "windows";
            }
            return;
        }
        const to = Style.route(name);
        trail = [];
        if (card === to.card && cardPage === to.page) {
            card = "";
        } else {
            cardPage = to.page;
            card = to.card;
        }
    }

    // open panel `name` the way the style shows it, open or not
    function show(name) {
        if (name.startsWith("drawer-")) {
            name = drawerTarget(name);
            if (name === "")
                return;
        }
        if (Style.forward(name, "open"))
            return;
        const to = Style.route(name);
        // opened from inside the front card: remember it for Back
        if (card !== "" && card !== to.card)
            trail = trail.concat([{ card: card, page: cardPage }]).slice(-8);
        cardPage = to.page;
        card = to.card;
    }
}
