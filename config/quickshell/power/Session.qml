pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services

// Leaving the session (lock, suspend, log out, restart, shut down, hibernate,
// firmware setup), the uptime, and `warnings`. Restart, shut down and log out
// refuse while pacman works, unless `force`.
Singleton {
    id: root

    property bool canHibernate: false
    property bool canFirmware: false
    property real uptime: 0          // seconds
    // [{ kind: "packages" | "download", text }], read on open
    property var warnings: []

    function run(action, force) {
        const cmds = {
            // its own scope: lock.sh may restart the shell
            lock: ["systemd-run", "--user", "--scope", "--quiet", "--collect", Paths.script("system/lock.sh")],
            suspend: ["systemctl", "suspend"],
            hibernate: ["systemctl", "hibernate"],
            // apps close first (hyprshutdown), then system/session.sh
            logout: [Paths.script("system/session.sh"), "logout"],
            restart: [Paths.script("system/session.sh"), "reboot"],
            shutdown: [Paths.script("system/session.sh"), "poweroff"],
            firmware: [Paths.script("system/session.sh"), "firmware"]
        };
        // your hooks first, waited for
        const events = { suspend: "suspending", hibernate: "suspending", logout: "logging_out", restart: "rebooting", shutdown: "shutting_down", firmware: "rebooting" };
        let cmd = cmds[action];
        if (!cmd)
            return;
        if (!force && ["restart", "shutdown", "logout", "firmware"].includes(action))
            cmd = ["sh", "-c", 'if pidof -q pacman yay paru pikaur makepkg || [ -e /var/lib/pacman/db.lck ]; then notify-send -a "Power" -u critical "Not now" "Packages are being installed or updated. Wait until it is done, or use the power menu, which can go anyway."; exit 1; fi; exec "$@"', "sh"].concat(cmd);
        Quickshell.execDetached(events[action] ? Hooks.before(events[action], cmd) : cmd);
    }

    function uptimeText() {
        const m = Math.floor(uptime / 60), h = Math.floor(m / 60), d = Math.floor(h / 24);
        if (d > 0)
            return `${d} ${d === 1 ? "day" : "days"} ${h % 24} h`;
        if (h > 0)
            return `${h} h ${m % 60} min`;
        return `${m} min`;
    }

    function refresh() {
        uptimeFile.reload();
        caps.running = true;
        warn.running = true;
    }

    // package managers at work, downloads still being written
    Process {
        id: warn
        command: ["sh", "-c", 'p=$(pidof -s pacman yay paru pikaur makepkg 2>/dev/null); if [ -n "$p" ] || [ -e /var/lib/pacman/db.lck ]; then printf "packages\t%s\n" "$(cat /proc/$p/comm 2>/dev/null || echo pacman)"; fi; n=$(find "$HOME/Downloads" -maxdepth 1 \( -name "*.part" -o -name "*.crdownload" -o -name "*.download" \) 2>/dev/null | wc -l); [ "$n" -gt 0 ] && printf "download\t%s\n" "$n"; d=$(pidof -s aria2c yt-dlp wget 2>/dev/null); [ -n "$d" ] && printf "download\t%s\n" "$(cat /proc/$d/comm 2>/dev/null)"; true']
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const [kind, what] = line.split("\t");
                    if (kind === "packages")
                        out.push({ kind: kind, text: (what || "pacman") + " is installing or updating packages: stopping it now can leave the system unable to start." });
                    else if (kind === "download" && /^\d+$/.test(what ?? ""))
                        out.push({ kind: kind, text: what + (what === "1" ? " download isn't" : " downloads aren't") + " finished in Downloads." });
                    else if (kind === "download")
                        out.push({ kind: kind, text: what + " is still downloading." });
                }
                root.warnings = out;
            }
        }
    }

    FileView {
        id: uptimeFile
        path: "/proc/uptime"
        onLoaded: root.uptime = parseFloat(uptimeFile.text()) || 0
    }

    // logind: "yes" or "challenge" means it can
    Process {
        id: caps
        command: ["sh", "-c", "for m in CanHibernate CanRebootToFirmwareSetup; do busctl --json=short call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager $m; echo; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ok = l => {
                    try {
                        return ["yes", "challenge"].includes(JSON.parse(l).data[0]);
                    } catch (e) {
                        return false;
                    }
                };
                const lines = text.split("\n").filter(l => l.trim());
                root.canHibernate = ok(lines[0] ?? "");
                root.canFirmware = ok(lines[1] ?? "");
            }
        }
    }
}
