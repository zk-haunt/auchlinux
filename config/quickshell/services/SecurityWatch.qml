pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// AppArmor reports as they come (Settings → Services → Security alerts),
// from the journal (audit records only once harden-system.sh turns on
// journald's audit socket). A burst becomes one notification, each program
// at most once in half an hour; Open shows the AppArmor page.
Singleton {
    id: root

    // program → when it was last reported (ms)
    property var told: ({})
    // the burst being gathered: program → { n, kind, op, name }
    property var burst: ({})

    function take(line) {
        let e;
        try {
            e = JSON.parse(line);
        } catch (err) {
            return;
        }
        const m = typeof e.MESSAGE === "string" ? e.MESSAGE : "";
        const kind = (m.match(/apparmor="([A-Z]+)"/) ?? [])[1] ?? "";
        if (!["DENIED", "ALLOWED", "KILLED"].includes(kind))
            return;
        const field = k => (m.match(new RegExp(" " + k + "=\"([^\"]*)\"")) ?? [])[1] ?? "";
        const who = field("profile") || field("comm") || "a program";
        const b = Object.assign({}, burst);
        const was = b[who] ?? { n: 0 };
        b[who] = { n: was.n + 1, kind: kind, op: field("operation"), name: field("name") };
        burst = b;
        if (!gather.running)
            gather.start();
    }

    function tell() {
        const now = Date.now();
        const t = Object.assign({}, told);
        const lines = [];
        let blocked = false;
        for (const who in burst) {
            const r = burst[who];
            if (r.kind !== "ALLOWED")
                blocked = true;
            if (now - (t[who] ?? 0) < 30 * 60 * 1000)
                continue;
            t[who] = now;
            const what = [r.op, r.name].filter(s => s !== "").join(" ");
            lines.push(`${who}: ${what || "something"}` + (r.n > 1 ? ` (${r.n} times)` : ""));
        }
        told = t;
        burst = ({});
        Bus.refresh("sec");
        if (lines.length === 0)
            return;
        const title = blocked ? "󰒃  AppArmor blocked something" : "󰒃  AppArmor would have blocked something";
        const body = lines.slice(0, 4).join("\n") + (lines.length > 4 ? `\n…and ${lines.length - 4} more` : "")
            + (blocked ? "" : "\nLog-only: nothing was stopped.");
        Quickshell.execDetached([Paths.script("security/security-menu.sh"), "alert", "apparmor", title, body, blocked ? "normal" : "low"]);
    }

    Timer {
        id: gather
        interval: 4000
        onTriggered: root.tell()
    }

    Process {
        id: follow
        running: Prefs.securityAlerts
        command: ["journalctl", "-f", "-n", "0", "-q", "-o", "json", "_TRANSPORT=kernel", "_TRANSPORT=audit", "--grep", "apparmor=\"(DENIED|ALLOWED|KILLED)\""]
        stdout: SplitParser {
            onRead: line => root.take(line)
        }
        // journald restarted: follow it again
        onExited: if (Prefs.securityAlerts)
            again.restart()
    }

    Timer {
        id: again
        interval: 5000
        onTriggered: follow.running = Prefs.securityAlerts
    }
}
