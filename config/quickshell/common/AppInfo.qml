pragma Singleton
import QtQuick
import Quickshell

// An app's name and icon for a window, shared by the bar's app pill and
// the window switcher
Singleton {
    id: root

    // bumped when the desktop entries load, so bindings look names up again
    readonly property int generation: DesktopEntries.applications.values.length

    function entry(appId) {
        return appId ? DesktopEntries.heuristicLookup(appId) : null;
    }

    // "Zen Browser"; "org.kde.dolphin" → "Dolphin" without a desktop entry
    function name(appId) {
        const e = entry(appId);
        if (e?.name)
            return e.name;
        const last = (appId || "").split(".").pop();
        return last.charAt(0).toUpperCase() + last.slice(1);
    }

    function icon(appId) {
        return Quickshell.iconPath(entry(appId)?.icon || appId || "", "application-x-executable");
    }

    // a title without the app's name at its end; "" if that leaves nothing
    function title(text, appName) {
        let t = (text || "").replace(/\s+/g, " ").trim();
        for (const sep of [" \u2014 ", " – ", " - ", " | ", ": "]) {
            if (appName && t.endsWith(sep + appName)) {
                t = t.slice(0, t.length - sep.length - appName.length).trim();
                break;
            }
        }
        return t.toLowerCase() === (appName || "").toLowerCase() ? "" : t;
    }
}
