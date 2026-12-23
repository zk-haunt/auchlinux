pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common

// Taskbar/dock apps (spyms, aluminium, tahoe): pinned first, then apps with
// windows, one entry each. Launch via the desktop entry, focus via the window.
Singleton {
    id: root

    readonly property var toplevels: ToplevelManager.toplevels.values
    readonly property var activeToplevel: ToplevelManager.activeToplevel

    // [{ key, entry, appId, name, icon, pinned, windows, active }]
    // key: desktop entry id, or "app:<app id>"
    readonly property var apps: build(Prefs.pinned, toplevels, activeToplevel, AppInfo.generation)

    // last focus time per window
    property var focusedAt: new Map()

    onActiveToplevelChanged: if (activeToplevel) focusedAt.set(activeToplevel, Date.now())
    onToplevelsChanged: {
        for (const w of Array.from(focusedAt.keys()))
            if (!toplevels.includes(w))
                focusedAt.delete(w);
    }

    function build(pins, tops) {
        const byKey = new Map();
        const order = [];
        const add = (key, entry, appId) => {
            let a = byKey.get(key);
            if (!a) {
                a = {
                    key: key,
                    entry: entry,
                    appId: appId,
                    name: entry?.name || AppInfo.name(appId),
                    icon: Quickshell.iconPath(entry?.icon || appId || "", "application-x-executable"),
                    pinned: false,
                    windows: [],
                    active: false
                };
                byKey.set(key, a);
                order.push(a);
            }
            return a;
        };
        for (const id of pins ?? []) {
            const e = DesktopEntries.byId(id);
            if (e)
                add(e.id, e, "").pinned = true;
        }
        for (const t of tops) {
            const e = AppInfo.entry(t.appId);
            const a = add(e ? e.id : "app:" + (t.appId || "?"), e, t.appId);
            a.windows.push(t);
            if (t.activated)
                a.active = true;
        }
        return order;
    }

    // the app's last focused window
    function latest(app) {
        let best = null;
        let at = -1;
        for (const w of app.windows) {
            const t = focusedAt.get(w) ?? 0;
            if (t > at) {
                at = t;
                best = w;
            }
        }
        return best;
    }

    // click: open, else raise its latest window, or cycle if in front
    function activate(app) {
        if (!app)
            return;
        if (app.windows.length === 0) {
            launch(app);
            return;
        }
        if (app.active && app.windows.length > 1) {
            const i = app.windows.findIndex(w => w.activated);
            app.windows[(i + 1) % app.windows.length].activate();
            return;
        }
        latest(app)?.activate();
    }

    // middle click: new window via the desktop entry
    function launch(app) {
        if (app?.entry)
            Apps.launch(app.entry);
    }

    function closeAll(app) {
        for (const w of app?.windows ?? [])
            w.close();
    }

    function isPinned(app) {
        return !!app?.entry && (Prefs.pinned ?? []).includes(app.entry.id);
    }

    function pin(app) {
        if (!app?.entry || isPinned(app))
            return;
        Prefs.pinned = (Prefs.pinned ?? []).concat([app.entry.id]);
    }

    function unpin(app) {
        if (!app?.entry)
            return;
        const before = Prefs.pinned ?? [];
        Prefs.pinned = before.filter(id => id !== app.entry.id);
        Undo.offer((app.entry.name || "App") + " unpinned", () => Prefs.pinned = before);
    }

    // pin or unpin a desktop entry (launcher right-click)
    function isPinnedEntry(entry) {
        return !!entry && (Prefs.pinned ?? []).includes(entry.id);
    }
    function setPinnedEntry(entry, on) {
        if (!entry)
            return;
        const before = Prefs.pinned ?? [];
        const rest = before.filter(id => id !== entry.id);
        Prefs.pinned = on ? rest.concat([entry.id]) : rest;
        if (!on && before.includes(entry.id))
            Undo.offer((entry.name || "App") + " unpinned", () => Prefs.pinned = before);
    }
}
