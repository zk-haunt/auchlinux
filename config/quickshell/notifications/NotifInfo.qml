import QtQuick
import Quickshell
import qs.common
import qs.services

// A notification as plain data for the styles' own toasts (Toast.qml): app
// name and icon, picture, plain summary and body, age, actions. Pictures only
// from local files, image:// and the icon theme; markup dropped.
QtObject {
    id: root

    property var notification: null
    property real now: Date.now()

    // our scripts' leading glyph becomes the icon
    readonly property string glyph: Markup.iconOf(notification?.summary ?? "")
    readonly property string summary: glyph ? Markup.valueOf(notification?.summary ?? "") : (notification?.summary ?? "")
    readonly property string body: plainText(notification?.body ?? "")
    readonly property string appName: notification?.appName || "Notification"
    readonly property bool critical: (notification?.urgency ?? 0) === 2

    // its own icon, else its desktop entry's
    readonly property string iconSource: {
        AppInfo.generation;   // again once the app list has loaded
        return iconUrl(notification?.appIcon) || iconUrl(AppInfo.entry(notification?.desktopEntry ?? "")?.icon);
    }
    // image:// or a local file only
    readonly property string imageSource: {
        const s = notification?.image ?? "";
        if (s.startsWith("image://") || s.startsWith("file://"))
            return s;
        return s.startsWith("/") ? fileUrl(s) : "";
    }

    readonly property var defaultAction: notification?.actions.find(a => a.identifier === "default") ?? null
    // other actions; unlabelled ones skipped
    readonly property var buttons: notification?.actions.filter(a => a.identifier !== "default" && a.text !== "") ?? []

    // "now", "5 min", "2 h".
    readonly property string age: {
        const s = Math.floor((now - Notifs.arrival(notification)) / 1000);
        return s < 60 ? "now" : s < 3600 ? Math.floor(s / 60) + " min" : Math.floor(s / 3600) + " h";
    }

    property Timer ticker: Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    // run, then dismiss unless the app keeps it
    function invoke(action) {
        const n = notification;
        if (!n || !action)
            return;
        // read first: it may close as the action runs
        const keep = n.resident;
        action.invoke();
        if (!keep)
            n.dismiss();
    }

    function dismiss() {
        notification?.dismiss();
    }

    // local path as an escaped file:// URL
    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    // theme icon by name, or a local file; nothing else
    function iconUrl(name) {
        const s = String(name ?? "");
        if (s.startsWith("/"))
            return fileUrl(s);
        if (s.startsWith("file://"))
            return s;
        if (s === "" || s.includes(":"))
            return "";
        return Quickshell.iconPath(s, true);
    }

    // body without markup: breaks to newlines, tags dropped, entities decoded once
    function plainText(s) {
        const named = { amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " " };
        return String(s)
            .replace(/<br\s*\/?>/gi, "\n")
            .replace(/<\/?[a-zA-Z][^<>]*>/g, "")
            .replace(/&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z]+);/g, (m, e) => {
                if (e[0] !== "#")
                    return Object.prototype.hasOwnProperty.call(named, e) ? named[e] : m;
                const cp = e[1] === "x" || e[1] === "X" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
                return cp > 0 && cp <= 0x10ffff ? String.fromCodePoint(cp) : m;
            })
            .trim();
    }
}
