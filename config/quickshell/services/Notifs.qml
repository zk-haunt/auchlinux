pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import Quickshell.Wayland
import qs.common

// Notification server: everything goes to history and (unless silenced) a
// popup, except volume/brightness/mic/night-light bubbles (the OSD) and
// other synchronous ones, which replace the last with the same tag.
Singleton {
    id: root

    // held by the server
    readonly property var live: serverLoader.item ? serverLoader.item.trackedNotifications.values : []
    // newest first
    readonly property var list: Array.from(live).reverse()
    readonly property int count: live.length
    // grouped by app [{ key, app, items }], newest first
    readonly property var groups: {
        const out = [], at = {};
        for (const n of list) {
            const key = String(n.desktopEntry || n.appName || "notification").toLowerCase();
            if (at[key] === undefined) {
                at[key] = out.length;
                out.push({ key: key, app: n.appName || n.desktopEntry || "Notification", items: [] });
            }
            out[at[key]].items.push(n);
        }
        return out;
    }

    // a group's Clear
    function dismissAll(items) {
        for (const n of (items ?? []).slice())
            n?.dismiss();
    }
    // fullscreen window in front; Prefs.fullscreenPopups: "small" strip,
    // "hold" (last three after; critical never waits), "normal"
    readonly property bool fullscreen: ToplevelManager.activeToplevel?.fullscreen ?? false
    readonly property string fullscreenMode: ["small", "hold", "normal"].includes(Prefs.fullscreenPopups) ? Prefs.fullscreenPopups : "small"
    readonly property bool slim: fullscreen && fullscreenMode !== "normal"
    property var held: []
    onFullscreenChanged: if (!fullscreen && held.length > 0) {
        const live = Array.from(root.live);
        const back = held.filter(n => live.includes(n)).slice(-3);
        held = [];
        popups = popups.concat(back);
    }
    property alias dnd: persist.dnd
    property alias dndByLock: persist.dndByLock
    // silent while screen sharing (Prefs.shareDnd), restored after
    property alias dndByShare: persist.dndByShare
    // same for game mode
    property alias dndByGame: persist.dndByGame
    Connections {
        target: Bus
        function onMinimalChanged() {
            if (Bus.minimal && !root.dnd) {
                root.dnd = true;
                root.dndByGame = true;
            } else if (!Bus.minimal && root.dndByGame) {
                root.dndByGame = false;
                root.dnd = false;
            }
        }
    }
    readonly property bool sharing: (Privacy.screen?.length ?? 0) > 0
    onSharingChanged: {
        if (sharing && Prefs.shareDnd && !dnd) {
            dnd = true;
            dndByShare = true;
        } else if (!sharing && dndByShare) {
            dndByShare = false;
            dnd = false;
        }
    }
    // popups showing now, oldest first
    property var popups: []

    // arrival times ("now" after a reload)
    readonly property var arrivedAt: new Map()
    function arrival(n) {
        return arrivedAt.get(n) ?? Date.now();
    }
    // dismissed ones leave the map
    onCountChanged: {
        const live = Array.from(root.live);
        for (const n of Array.from(arrivedAt.keys()))
            if (!live.includes(n))
                arrivedAt.delete(n);
    }

    // OSD level: 0-100+, or -1 (mute)
    signal osd(string kind, string icon, string label, string text, int value)
    // for pacman's Glyph
    signal arrived(var n)

    readonly property var osdTags: ["volume", "brightness", "microphone", "nightlight"]

    // replying in a popup: it keeps the keyboard
    property bool replying: false

    // popup screen: Settings' pick if connected, else focused
    function popupsOn(name) {
        const pick = Prefs.notifScreen;
        if (pick !== "" && Quickshell.screens.some(s => s.name === pick))
            return name === pick;
        return Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === name;
    }

    // ── Per-app rules and quiet hours ──
    // an app's rule: "quiet", "off" or "" (expired = none)
    function ruleFor(app) {
        const r = (Prefs.notifRules ?? {})[app ?? ""];
        if (!r || (r.until && r.until < Date.now()))
            return "";
        return r.mode ?? "";
    }
    // set for `minutes` (0 = always); "" removes
    function setRule(app, mode, minutes) {
        if (!app)
            return;
        const next = Object.assign({}, Prefs.notifRules ?? {});
        if (mode === "")
            delete next[app];
        else
            next[app] = { mode: mode, until: minutes > 0 ? Date.now() + minutes * 60000 : 0 };
        // expired ones go
        for (const k of Object.keys(next))
            if (next[k].until && next[k].until < Date.now())
                delete next[k];
        Prefs.notifRules = next;
    }
    // inside the quiet hours, checked each minute
    property bool quietNow: false
    function checkQuiet() {
        const q = Prefs.quietHours ?? {};
        if (!q.on) {
            quietNow = false;
            return;
        }
        const now = new Date();
        const m = now.getHours() * 60 + now.getMinutes();
        const at = t => {
            const p = String(t ?? "").split(":");
            return Number(p[0]) * 60 + Number(p[1] ?? 0);
        };
        const a = at(q.from), b = at(q.to);
        quietNow = a <= b ? m >= a && m < b : m >= a || m < b;
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkQuiet()
    }
    Connections {
        target: Prefs
        function onQuietHoursChanged() {
            root.checkQuiet();
        }
    }

    readonly property bool islandShows: Style.onmeds && (Prefs.dynamicIsland || Theme.barTabs) && Bus.barVisible && !Theme.barVertical && !Bus.minimal
    // island OSD only in the pill look
    readonly property bool islandOsd: islandShows && Prefs.osdLook !== "omarchy" && Prefs.osdLook !== "end4"
    // not while sharing (the island is captured)
    readonly property bool islandTakes: islandShows && Prefs.islandNotifs && !fullscreen && !sharing

    function tagOf(n) {
        return n.hints["x-canonical-private-synchronous"] || n.hints["x-dunst-stack-tag"] || "";
    }

    function removePopup(n) {
        popups = popups.filter(p => p !== n);
    }

    function clearAll() {
        for (const n of Array.from(root.live))
            n.dismiss();
        popups = [];
    }

    PersistentProperties {
        id: persist
        reloadableId: "notifications"
        property bool dnd: false
        // the lock set DND, so unlock clears it
        property bool dndByLock: false
        property bool dndByShare: false
        property bool dndByGame: false
    }

    // Server only while this shell draws the desktop (eclipse has its own);
    // change-style.sh restarts across that switch, as the name isn't released.
    LazyLoader {
        id: serverLoader

        active: !Style.headless

        NotificationServer {
            id: server

            keepOnReload: true
            persistenceSupported: true
            bodySupported: true
            // markup and links advertised (some apps escape only then); shown via Markup.body()
            bodyMarkupSupported: true
            bodyHyperlinksSupported: true
            bodyImagesSupported: false
            actionsSupported: true
            // inline replies (Telegram, KDE Connect...)
            inlineReplySupported: true
            actionIconsSupported: false
            imageSupported: true

            onNotification: n => {
                const tag = root.tagOf(n);
                if (root.osdTags.includes(tag)) {
                    const value = n.hints["value"];
                    root.osd(tag, Markup.iconOf(n.summary), Markup.valueOf(n.summary), Markup.plain(n.body), value === undefined ? -1 : Number(value));
                    return; // untracked: Quickshell drops it
                }
                if (tag) {
                    for (const old of Array.from(server.trackedNotifications.values)) {
                        if (old !== n && root.tagOf(old) === tag)
                            old.dismiss();
                    }
                }
                // rule "off": dropped
                const rule = root.ruleFor(n.appName);
                if (rule === "off" && n.urgency !== NotificationUrgency.Critical)
                    return;
                n.tracked = true;
                root.arrivedAt.set(n, Date.now());
                // quiet: kept, no popup
                const quiet = (rule === "quiet" || root.quietNow) && n.urgency !== NotificationUrgency.Critical;
                if (!quiet && (!root.dnd || n.urgency === NotificationUrgency.Critical)) {
                    if (root.fullscreen && root.fullscreenMode === "hold" && n.urgency !== NotificationUrgency.Critical)
                        root.held = root.held.concat([n]);
                    else if (!(root.islandTakes && n.urgency !== NotificationUrgency.Critical))
                        root.popups = root.popups.concat([n]);
                    root.arrived(n);
                }
            }
        }
    }
}
