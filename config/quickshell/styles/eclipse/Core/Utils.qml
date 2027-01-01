pragma Singleton
import QtQuick

// auchlinux: Eclipse's small helpers (were Core/Utils/*Utils.qml)
QtObject {
    function isDark(color) {
        let brightness = color.r * 0.299 + color.g * 0.587 + color.b * 0.114;
        return brightness <= 0.5;
    }

    // app, title and message of a notification (chat apps put the sender in the body)
    function parseNotification(notifData) {
        if (!notifData)
            return {
            "app": "",
            "title": "",
            "message": ""
        };

        let app = (notifData.appName || "").trim();
        let sum = (notifData.summary || "").trim();
        let body = (notifData.body || "").trim();
        let isGenericApp = sum.toLowerCase().includes("whatsapp") || (app !== "" && sum.toLowerCase() === app.toLowerCase());
        // Case 1: summary is generic (e.g. "WhatsApp Web", "WhatsApp") and body contains sender + message separated by newline
        if (isGenericApp && body.includes("\n")) {
            let lines = body.split("\n").filter(function(l) {
                return l.trim().length > 0;
            });
            if (lines.length >= 2)
                return {
                "app": sum !== "" ? sum : app,
                "title": lines[0].trim(),
                "message": lines.slice(1).join("\n").trim()
            };

        }
        // Case 2: summary is generic and body has "Sender: Message"
        if (isGenericApp && body.includes(": ")) {
            let colonIdx = body.indexOf(": ");
            let sender = body.substring(0, colonIdx).trim();
            let msg = body.substring(colonIdx + 2).trim();
            if (sender.length > 0 && msg.length > 0)
                return {
                "app": sum !== "" ? sum : app,
                "title": sender,
                "message": msg
            };

        }
        // Case 3: We have a valid appName distinct from summary and System
        let hasDistinctApp = app !== "" && app !== "System" && app.toLowerCase() !== sum.toLowerCase();
        return {
            "app": hasDistinctApp ? app : (sum.toLowerCase().includes("whatsapp") ? sum : ""),
            "title": sum,
            "message": body
        };
    }

    function toDate(value) {
        if (value === undefined || value === null)
            return null;

        if (value instanceof Date)
            return isNaN(value.getTime()) ? null : value;

        let numeric = Number(value);
        if (isNaN(numeric))
            return null;

        // Accept both seconds and milliseconds since epoch.
        return new Date(numeric < 1e+10 ? numeric * 1000 : numeric);
    }

    function timeAgo(value, now) {
        let date = toDate(value);
        let current = toDate(now);
        if (!date || !current)
            return "...";

        let diff = Math.floor((current.getTime() - date.getTime()) / 1000);
        if (diff < 0)
            diff = 0;

        if (diff < 60)
            return "Just now";

        if (diff < 3600)
            return Math.floor(diff / 60) + "m ago";

        if (diff < 86400)
            return Math.floor(diff / 3600) + "h ago";

        return Math.floor(diff / 86400) + "d ago";
    }
}
