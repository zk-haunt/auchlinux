pragma Singleton
import QtQuick
import Quickshell
import qs.common

// The tools: the tools card's tiles and the bar's tool buttons. Each opens a
// script's menu (`open`) or a shell card (`card`); `status` is the tile's
// one-line state, `glyph` the bar button's icon. Settings → Appearance →
// Tools hides them or pins them to the bar.
Singleton {
    id: root

    // ours, then the plugins' (names not taken)
    readonly property var all: builtIn.concat(Plugins.tools.filter(t => !builtIn.some(b => b.name === t.name)))
    readonly property var builtIn: [
        { name: "Updates", glyph: "\u{F06B0}", status: ["system/updates.sh", "--status"], open: ["system/updates.sh"] },
        { name: "Music", glyph: "\u{F0388}", status: ["audio/music-menu.sh", "--status"], open: ["audio/music-menu.sh"], page: "music" },
        { name: "Recognise music", glyph: "\u{F147D}", status: ["audio/music-recognize.sh", "--status"], open: ["audio/music-recognize.sh"], page: "recognize" },
        { name: "Notes", glyph: "\u{F039A}", status: ["apps/notes-menu.sh", "--status"], open: ["apps/notes-menu.sh"] },
        { name: "Timer", glyph: "\u{F051B}", card: "timer", icon: "\u{F051B}" },
        { name: "Draw", glyph: "\u{F0F49}", card: "draw", icon: "\u{F0F49}", summary: "Sketch, then save or copy" },
        { name: "Capture", glyph: "\u{F0100}", card: "capture", icon: "\u{F0100}", summary: "Screenshot or record the screen" },
        { name: "Replay", glyph: "\u{F044A}", status: ["capture/replay.sh", "--status"], open: ["capture/replay.sh"] },
        { name: "Equalizer", glyph: "\u{F0BBA}", status: ["audio/eq.sh", "--status"], open: ["audio/eq.sh", "toggle"], page: "equalizer" },
        { name: "Network", glyph: "\u{F05A9}", status: ["network/net-menu.sh", "--status"], open: ["network/net-menu.sh"], page: "network" },
        { name: "AppArmor", glyph: "\u{F0498}", status: ["security/security-menu.sh", "--status", "apparmor"], open: ["security/security-menu.sh", "apparmor"], page: "apparmor" },
        { name: "Lynis", glyph: "\u{F0483}", status: ["security/lynis-menu.sh", "--status"], open: ["security/lynis-menu.sh"], page: "lynis" },
        { name: "Logs", glyph: "\u{F0219}", status: ["security/security-menu.sh", "--status", "logs"], open: ["security/security-menu.sh", "logs"], page: "logs" },
        { name: "Virus scan", glyph: "\u{F0565}", status: ["security/virus-menu.sh", "--status"], open: ["security/virus-menu.sh"], page: "virus" },
        { name: "Clean-up", glyph: "\u{F00E2}", status: ["system/system-menu.sh", "--status"], open: ["system/system-menu.sh"], page: "cleanup" },
        { name: "Report IP/URL", glyph: "\u{F0026}", status: ["security/report-menu.sh", "--status"], open: ["security/report-menu.sh"], page: "report" },
        { name: "Phone", glyph: "\u{F011C}", status: ["phone/phone-menu.sh", "--status"], open: ["phone/phone-menu.sh"], page: "phone" },
        { name: "USB drives", glyph: "\u{F0553}", status: ["system/usb-drives.sh", "--status"], open: ["system/usb-drives.sh"] },
        { name: "Quick Share", glyph: "\u{F0497}", status: ["network/quick-share.sh", "--status"], open: ["network/quick-share.sh"] },
        { name: "File shares", glyph: "\u{F024B}", status: ["network/smb-shares.sh", "--status"], open: ["network/smb-shares.sh"], page: "shares" },
        { name: "Wallpaper", glyph: "\u{F0E09}", status: ["wallpaper/wall-menu.sh", "--status"], open: ["wallpaper/wall-menu.sh"] },
        { name: "Quick links", glyph: "\u{F0339}", icon: "\u{F0339}", page: "links", summary: "Your sites, a click away" },
        { name: "Servers", glyph: "\u{F048B}", status: ["apps/dev-servers.py", "--status"], page: "servers" },
        { name: "Games", glyph: "\u{F0297}", card: "games", icon: "\u{F0297}", summary: "Eleven little games · Super+Y" }
    ]

    // in onmeds the timer, notes and updates live in the clock card, so they
    // leave the tools
    readonly property var available: all.filter(e => !Style.onmeds || !(e.card === "timer" || ["Notes", "Updates"].includes(e.name)))
    readonly property var inCard: available.filter(e => !(Prefs.toolsHidden ?? []).includes(e.name))
    readonly property var onBar: available.filter(e => (Prefs.toolsOnBar ?? []).includes(e.name))

    // the Phone page where Settings puts it: the right panel or the tools card;
    // again closes it
    function openPhone() {
        // the app window: open, bring back from the tray, or close
        if (Prefs.phonePlace === "window" || Bus.phoneApp) {
            if (Bus.phoneApp && Bus.phoneAppMin) {
                Bus.phoneAppMin = false;
            } else {
                Bus.phoneApp = !Bus.phoneApp;
                Bus.phoneAppMin = false;
            }
            Bus.card = "";
            return;
        }
        if (Prefs.phonePlace === "center") {
            if (Bus.card === "hub" && Bus.cardPage === "phone") {
                Bus.card = "";
                return;
            }
            Bus.show("hub");
            Bus.cardPage = "phone";
        } else {
            Bus.toggleCard("phone");
        }
    }

    // move the Phone page into its own window and back (Ctrl+D). Its tab goes
    // along in phoneMoving, which keeps adb's server running across the move.
    property string phoneMoving: ""

    function phoneToWindow(tab) {
        phoneMoving = tab || "overview";
        phoneMoved.restart();
        Bus.card = "";
        Bus.phoneAppMin = false;
        Bus.phoneApp = true;
    }

    function phoneFromWindow(tab) {
        phoneMoving = tab || "overview";
        phoneMoved.restart();
        Bus.phoneApp = false;
        Bus.phoneAppMin = false;
        if (Prefs.phonePlace === "center") {
            Bus.show("hub");
            Bus.cardPage = "phone";
        } else {
            Bus.show("phone");
        }
    }

    // no page took it: forgotten
    Timer {
        id: phoneMoved
        interval: 5000
        onTriggered: root.phoneMoving = ""
    }

    function open(entry) {
        if (entry.page === "phone") {
            openPhone();
            return;
        }
        if (entry.card) {
            Bus.show(entry.card);
            return;
        }
        // a tools card page of its own
        if (entry.page) {
            Bus.show("hub");
            Bus.cardPage = entry.page;
            return;
        }
        // so its menu's Back comes here
        Bus.rememberForMenu();
        Bus.card = "";
        Run.app([Paths.script(entry.open[0])].concat(entry.open.slice(1)));
    }

    function setInCard(name, on) {
        const rest = (Prefs.toolsHidden ?? []).filter(n => n !== name);
        Prefs.toolsHidden = on ? rest : rest.concat([name]);
    }

    function setOnBar(name, on) {
        const rest = (Prefs.toolsOnBar ?? []).filter(n => n !== name);
        Prefs.toolsOnBar = on ? rest.concat([name]) : rest;
    }
}
