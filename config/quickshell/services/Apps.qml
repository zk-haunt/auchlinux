pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common
import "../launcher/engines.js" as Engines

// Launcher index: desktop entries by name, generic name, keywords, category,
// description; ranked by use. ">" lists actions (after Caelestia). Prefixes
// (after prism-shell; keys set in Settings > Services > Launcher):
//   @ windows   : emoji   = maths   $ shell   # web   y YouTube
//   w wallpapers   ; clipboard   j Japanese   ? help
// Late answers send `updated` and the launcher asks again.
Singleton {
    id: root

    signal updated
    // bumped on `updated`
    property int revision: 0
    onUpdated: revision++

    readonly property var all: DesktopEntries.applications.values.filter(e => !e.noDisplay)
    // id -> launch count
    property var usage: ({})

    // Levenshtein (a swap counts once), gives up past `most`
    function distance(a, b, most) {
        if (Math.abs(a.length - b.length) > most)
            return most + 1;
        let prev2 = null, prev = [];
        for (let j = 0; j <= b.length; j++)
            prev.push(j);
        for (let i = 1; i <= a.length; i++) {
            const row = [i];
            let best = i;
            for (let j = 1; j <= b.length; j++) {
                const cost = a[i - 1] === b[j - 1] ? 0 : 1;
                let d = Math.min(prev[j] + 1, row[j - 1] + 1, prev[j - 1] + cost);
                if (prev2 && i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1])
                    d = Math.min(d, prev2[j - 2] + 1);
                row.push(d);
                best = Math.min(best, d);
            }
            if (best > most)
                return most + 1;
            prev2 = prev;
            prev = row;
        }
        return prev[b.length];
    }

    // typo match: each word near a name word's start (1 off per 4 letters)
    function nearly(name, q) {
        const words = name.split(/[\s\-_.]+/).filter(w => w);
        return q.split(/\s+/).filter(w => w).every(t => {
            const most = t.length >= 8 ? 2 : t.length >= 4 ? 1 : 0;
            return most > 0 && words.some(w => distance(t, w.slice(0, t.length), most) <= most
                || distance(t, w.slice(0, t.length + 1), most) <= most
                || (t.length > 1 && distance(t, w.slice(0, t.length - 1), most) <= most));
        });
    }

    function score(entry, q) {
        const name = entry.name.toLowerCase();
        const match = Prefs.launcherMatch;
        let s = 0;
        if (name === q)
            s = 1000;
        else if (name.startsWith(q))
            s = 800;
        else if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q)))
            s = 600;
        else if (name.includes(q))
            s = 400;
        else if ([entry.genericName, entry.id].some(f => (f || "").toLowerCase().includes(q)))
            s = 300;
        else if (Array.from(entry.keywords).some(k => k.toLowerCase().startsWith(q)))
            s = 250;
        else if (Array.from(entry.categories).some(c => c.toLowerCase().startsWith(q)) || (entry.comment || "").toLowerCase().includes(q))
            s = 150;
        else if (match === "typos" && nearly(name, q))
            s = 120;
        else if (match !== "exact") {
            // letters in order ("ffx" -> Firefox), weak
            let i = 0;
            for (const ch of name) {
                if (ch === q[i])
                    i++;
                if (i === q.length)
                    break;
            }
            if (i === q.length)
                s = 50;
        }
        return s;
    }

    // ── Actions (">") ──
    function script(name, args) {
        Quickshell.execDetached([Paths.script(name)].concat(args ?? []));
    }

    function card(name) {
        Qt.callLater(() => Bus.toggleCard(name));
    }

    function action(id, name, comment, icon, run, words) {
        return { id: "action:" + id, name: name, comment: comment, genericName: "", icon: icon, keywords: words ?? [], categories: [], action: run };
    }

    readonly property var actions: [
        action("dark", "Dark mode", "Everything dark, in the wallpaper's colours", "weather-clear-night", () => script("wallpaper/wall-menu.sh", ["mode", "dark"]), ["theme", "night"]),
        action("light", "Light mode", "Everything light, in the wallpaper's colours", "weather-clear", () => script("wallpaper/wall-menu.sh", ["mode", "light"]), ["theme", "day"]),
        action("random", "Random wallpaper", "One from the wallpaper folder", "preferences-desktop-wallpaper", () => script("wallpaper/wall-menu.sh", ["random"]), ["wallpaper", "shuffle"]),
        action("wall", "Wallpaper…", "Type its name after it: >wall forest", "preferences-desktop-wallpaper", () => card("wallpaper"), ["wallpaper", "picker"]),
        action("scheme", "Colour scheme style…", "tonal-spot, vibrant, expressive, fidelity, content, rainbow, fruit-salad, neutral, monochrome", "preferences-desktop-color", () => script("shell/auch-shell.sh", ["settings", "display"]), ["colours", "palette"]),
        action("colours", "Colour scheme…", "Try each live and keep one (Super+Ctrl+T), or type it: >colours dracula", "preferences-desktop-color", () => card("themes"), ["palette", "theme", "colors", "schemes"]),
        action("style", "Desktop style…", "onmeds, cypher, eclipse, pacman, spyms, aluminium, tahoe", "preferences-desktop-theme", () => script("look/change-style.sh"), ["look", "theme"]),
        action("lock", "Lock", "The lock screen", "system-lock-screen", () => Quickshell.execDetached(["systemd-run", "--user", "--scope", "--quiet", "--collect", Paths.script("system/lock.sh")]), ["screen"]),
        action("sleep", "Sleep", "Suspend (your hooks first)", "system-suspend", () => Quickshell.execDetached(Hooks.before("suspending", ["systemctl", "suspend"])), ["suspend"]),
        action("settings", "Settings", "The shell's settings", "preferences-system", () => script("shell/auch-shell.sh", ["settings"]), ["preferences"]),
        action("emoji", "Emoji", "The emoji picker", "face-smile", () => card("emoji"), ["smiley"]),
        action("glyph", "Glyphs", "Nerd Font icons", "accessories-character-map", () => card("glyph"), ["icons", "nerd"]),
        action("clipboard", "Clipboard", "The clipboard history", "edit-paste", () => card("clipboard"), ["history", "paste"]),
        action("window", "Window info", "The focused window, live, and what Hyprland knows about it", "preferences-system-windows", () => card("windowinfo"), ["class", "rule"]),
        action("night", "Night light", "Warmer at night, on or off", "redshift", () => Toggles.flip("nightlight"), ["warm", "blue light"]),
        action("silent", "Silent", "Do not disturb, on or off", "notification-disabled", () => { Notifs.dnd = !Notifs.dnd; }, ["dnd", "notifications"]),
        action("offline", "Offline mode", "The shell sends nothing out, on or off", "network-offline", () => Toggles.flip("offline"), ["network"]),
        action("keyboard", "On-screen keyboard", "Types into the window in front (Super+Ctrl+K)", "input-keyboard", () => { Bus.osk = !Bus.osk; }, ["osk", "type"]),
        action("shelf", "Drop shelf", "Files kept for a moment (drag files to the right edge)", "folder-download", () => card("shelf"), ["dropover", "files"]),
        action("equalizer", "Equalizer", "Bands, presets and Auto (the tools card)", "multimedia-audio-player", () => { Bus.show("hub"); Bus.cardPage = "equalizer"; }, ["eq", "sound"]),
        action("gamebar", "Game bar", "Performance, sound, capture and music panels (Super+`)", "applications-games", () => card("gamebar"), ["fps", "overlay"]),
        action("vpn", "VPN…", "Your VPN profiles: >vpn, then Enter connects or disconnects one", "network-vpn", () => script("network/vpn.sh", ["toggle"]), ["wireguard", "tunnel"]),
        action("qr", "QR code…", "Type the text after it: >qr https://example.org", "view-barcode-qr", () => qr(""), ["qrcode", "barcode", "share"]),
        action("link", "Links…", "Your links: >link, then Enter opens one (Super+I keeps them)", "web-browser", () => Bus.show("snippets"), ["links", "bookmarks", "sites"]),
        action("pin", "Pin the clipboard's picture", "Over everything, games too (Super+Alt+I shows or hides it)", "image-x-generic", () => PinnedPicture.fromClipboard(), ["picture", "image", "float", "overlay"]),
        action("pinfile", "Pin a picture file…", "Over everything, games too", "image-x-generic", () => PinnedPicture.choose(), ["picture", "image", "float", "overlay"]),
        action("unpin", "Take the pinned picture down", "Or let clicks pass through it: Super+Alt+Shift+I", "image-x-generic", () => PinnedPicture.remove(), ["picture", "image", "remove"])
    ]

    function qr(text) {
        Bus.qrText = text;
        Bus.show("hub");
        Bus.cardPage = "qr";
    }

    // VPN profiles, read on ">vpn"
    property var vpns: []

    Process {
        id: vpnList
        command: [Paths.script("network/vpn.sh"), "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.vpns = JSON.parse(text);
                } catch (e) {}
            }
        }
    }
    readonly property var powerActions: [
        action("shutdown", "Shut down", "Your hooks first, then the apps closed", "system-shutdown", () => Quickshell.execDetached(Hooks.before("shutting_down", [Paths.script("system/session.sh"), "poweroff"])), ["power off"]),
        action("restart", "Restart", "Your hooks first, then the apps closed", "system-reboot", () => Quickshell.execDetached(Hooks.before("rebooting", [Paths.script("system/session.sh"), "reboot"])), ["reboot"]),
        action("logout", "Log out", "Your hooks first, then the apps closed", "system-log-out", () => Quickshell.execDetached(Hooks.before("logging_out", [Paths.script("system/session.sh"), "logout"])), ["exit", "session"])
    ]

    function actionQuery(text) {
        const words = text.trim().toLowerCase().split(/\s+/).filter(w => w);
        const verb = words[0] ?? "", rest = words.slice(1).join(" ");
        // verb plus text: its choices
        if (verb === "wall" || verb === "wallpaper") {
            // prime the picker's folder read
            if (Wallpapers.allFiles.length === 0)
                Qt.callLater(Wallpapers.refresh);
            const hits = Wallpapers.files.filter(f => Wallpapers.name(f).toLowerCase().includes(rest)).slice(0, 30);
            return hits.map(f => action("wall:" + f, Wallpapers.name(f), f.replace(Paths.home, "~"), "image-x-generic", () => script("wallpaper/wall-menu.sh", ["apply", f]), []));
        }
        if (verb === "scheme")
            return ["tonal-spot", "vibrant", "expressive", "fidelity", "content", "rainbow", "fruit-salad", "neutral", "monochrome"].filter(x => x.includes(rest))
                .map(x => action("scheme:" + x, x.replace("-", " "), "Build the colours this way", "preferences-desktop-color", () => script("wallpaper/wall-menu.sh", ["scheme", x]), []));
        if (verb === "colours" || verb === "colors" || verb === "palette") {
            if (!schemesWanted)
                schemesWanted = true;
            return [["", "The wallpaper's colours"]].concat(schemes.map(x => [x.name, x.label]))
                .filter(x => x[1].toLowerCase().includes(rest) || x[0].includes(rest))
                .map(x => action("colours:" + (x[0] || "wallpaper"), x[1], x[0] ? "A ready-made colour scheme, everywhere" : "Back to colours from the wallpaper", "preferences-desktop-color", () => script("wallpaper/wall-menu.sh", ["preset", x[0] || "off"]), []));
        }
        if (verb === "vpn" && !vpnList.running)
            vpnList.running = true;   // read now, so the list is there by the next key
        if (verb === "vpn" && (words.length > 1 || text.endsWith(" "))) {
            return vpns.filter(v => v.name.toLowerCase().includes(rest))
                .map(v => action("vpn:" + v.name, v.name, v.active ? "Connected: Enter disconnects" : "Off: Enter connects (" + v.type + ")",
                    v.active ? "network-vpn" : "network-vpn-disconnected", () => script("network/vpn.sh", [v.active ? "down" : "up", v.name]), []));
        }
        if ((verb === "link" || verb === "links") && (words.length > 1 || text.endsWith(" "))) {
            return Snippets.items.filter(s => Snippets.isLink(s) && (s.title + " " + s.text).toLowerCase().includes(rest))
                .map(s => action("link:" + s.id, Snippets.plainTitle(s) || Snippets.autoTitle(s.text), s.text.trim(), "web-browser", () => Snippets.open(s), []));
        }
        if (verb === "qr" && (words.length > 1 || text.endsWith(" "))) {
            const said = text.trim().replace(/^qr\s*/i, "");
            return [action("qr:" + said, said ? "QR code of “" + (said.length > 60 ? said.slice(0, 60) + "…" : said) + "”" : "QR code…", "Enter shows it in the tools card: copy or save the picture", "view-barcode-qr", () => qr(said), [])];
        }
        if (verb === "style")
            return ["onmeds", "cypher", "eclipse", "pacman", "spyms", "aluminium", "tahoe"].filter(x => x.includes(rest))
                .map(x => action("style:" + x, x, "Switch the desktop style (Ctrl+Alt+W)", "preferences-desktop-theme", () => script("look/change-style.sh", [x]), []));
        const all = actions.concat(Prefs.launcherPowerActions ? powerActions : []);
        const q = words.join(" ");
        if (q === "")
            return all;
        return all.map(a => ({ a: a, s: score(a, q) })).filter(r => r.s > 0).sort((x, y) => y.s - x.s).map(r => r.a);
    }

    // ── Prefixes ──
    // id, default keys, what it searches, example ("%" = keys), icon
    readonly property var builtinPrefixes: [
        { id: "windows", key: "@", name: "Open windows", hint: "%term: switch to it", icon: "preferences-system-windows" },
        { id: "emoji", key: ":", name: "Emoji", hint: "%heart: type it into the window you were in", icon: "face-smile" },
        { id: "maths", key: "=", name: "Maths", hint: "%12*7, %5 km in miles: Enter copies the answer", icon: "accessories-calculator" },
        { id: "shell", key: "$", name: "Shell command", hint: "%df -h: runs it in a terminal", icon: "utilities-terminal" },
        { id: "web", key: "#", name: "Search the web", hint: "%linux news: in the search engine you picked", icon: "web-browser" },
        { id: "youtube", key: "y ", name: "YouTube", hint: "%lofi: searches YouTube", icon: "youtube" },
        { id: "wallpapers", key: "w ", name: "Wallpapers", hint: "%forest: sets it", icon: "preferences-desktop-wallpaper" },
        { id: "clipboard", key: ";", name: "Clipboard", hint: "%link: pastes it into the window you were in", icon: "edit-paste" },
        { id: "snippets", key: "'", name: "Snippets", hint: "%zoom: Enter copies it, its fill-ins filled (Super+I has them all)", icon: "accessories-text-editor" },
        { id: "japanese", key: "j ", name: "Japanese dictionary", hint: "%猫, %neko, %cat: offline (JMdict)", icon: "accessories-dictionary" },
        { id: "translate", key: "tr ", name: "Translate", hint: "%bonjour tout le monde: into your language (the magic pen's); Enter copies it", icon: "accessories-dictionary" },
        { id: "actions", key: ">", name: "Actions", hint: "%dark, %random, %lock…", icon: "system-run" },
        { id: "help", key: "?", name: "These prefixes", hint: "Type one of them first", icon: "help-about" }
    ]
    // current keys ("" if off)
    function keyFor(id) {
        const mine = (Prefs.launcherPrefixes ?? {})[id];
        return typeof mine === "string" ? mine : (builtinPrefixes.find(p => p.id === id)?.key ?? "");
    }
    // enabled, longest keys first
    readonly property var prefixes: {
        Prefs.launcherPrefixes;
        return builtinPrefixes.map(p => Object.assign({}, p, { key: keyFor(p.id) }))
            .filter(p => p.key !== "")
            .sort((a, b) => b.key.length - a.key.length);
    }
    // why `key` can't be a prefix, or ""
    function keyProblem(id, key) {
        if (key === "")
            return "";
        if (/^\s/.test(key))
            return "It can't start with a space.";
        if (key.length > 3)
            return "Three characters at most.";
        // "y" alone would catch apps starting with y
        if (/^[A-Za-z0-9]+$/.test(key))
            return "Letters and figures need a space after them (" + key + " ), or every app starting so would be caught.";
        const other = prefixes.find(p => p.id !== id && (p.key.startsWith(key) || key.startsWith(p.key)));
        return other ? "“" + other.key.trim() + "” is " + other.name + "'s: the two would clash." : "";
    }

    // prefix id of `text`, or ""
    function prefixIdOf(text) {
        const lead = text.replace(/^\s+/, "");
        for (const p of prefixes)
            if (lead.startsWith(p.key))
                return p.id;
        return "";
    }

    // prefix keys of `text`, or ""
    function prefixOf(text) {
        const id = prefixIdOf(text);
        return id ? keyFor(id) : "";
    }

    function open(url) {
        Quickshell.execDetached(["xdg-open", url]);
    }

    // colour presets, read on first >colours
    property var schemes: []
    property bool schemesWanted: false

    FileView {
        path: root.schemesWanted ? (Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config") + "/matugen/presets/index.json" : ""
        printErrors: false
        onLoaded: {
            try {
                root.schemes = JSON.parse(text());
                root.updated();
            } catch (e) {}
        }
    }

    // emoji.tsv, read on first ":"
    property var emoji: []
    property bool emojiWanted: false

    FileView {
        id: emojiFile
        path: root.emojiWanted ? Paths.script("clipboard/data/emoji.tsv") : ""
        printErrors: false
        onLoaded: {
            const list = [];
            for (const line of emojiFile.text().split("\n")) {
                const f = line.split("\t");
                if (f.length >= 4 && f[0])
                    list.push({ ch: f[0], name: f[2], words: (f[2] + " " + f[3]).toLowerCase() });
            }
            root.emoji = list;
            root.updated();
        }
    }

    Connections {
        target: Lookup.jdict
        function onArrived() {
            root.updated();
        }
    }

    Connections {
        target: Lookup.translate
        function onArrived() {
            root.updated();
        }
    }

    Connections {
        target: Calc
        function onResultChanged() {
            root.updated();
        }
        function onErrorChanged() {
            root.updated();
        }
    }

    // clipboard texts, read on ";" and each open after
    property bool clipWanted: false

    Connections {
        target: Clipboard
        function onEntriesChanged() {
            if (root.clipWanted)
                root.updated();
        }
    }

    function prefixQuery(p, rest) {
        const q = rest.trim();
        const ql = q.toLowerCase();
        if (p === "help")
            return prefixes.slice().sort((a, b) => builtinPrefixes.findIndex(x => x.id === a.id) - builtinPrefixes.findIndex(x => x.id === b.id))
                .filter(x => x.id !== "help")
                .map(x => action("help:" + x.id, x.key.trim() + "   " + x.name, x.hint.split("%").join(x.key), x.icon, () => {
                    // Enter runs the search
                    Bus.launcherText = x.key;
                    Qt.callLater(() => Bus.show("launcher"));
                }, []));
        if (p === "clipboard") {
            if (!clipWanted || (!Clipboard.loading && Clipboard.entries.length === 0)) {
                clipWanted = true;
                Qt.callLater(Clipboard.refresh);
            }
            const texts = Clipboard.visibleEntries.filter(e => !e.image && !e.binary && e.text !== "");
            const hits = (ql ? texts.filter(e => e.text.toLowerCase().includes(ql)) : texts).slice(0, 40);
            if (hits.length === 0)
                return [action("clip:none", Clipboard.loading ? "…" : ql ? "Nothing copied with “" + q + "”" : "Nothing copied yet", "Texts you copy are kept here (Super+V has the pictures too)", "edit-paste", () => {}, [])];
            return hits.map(e => action("clip:" + e.id, e.text, "Enter pastes it into the window you were in; it's copied too", "edit-paste", () => Clipboard.use(e, false), []));
        }
        if (p === "snippets") {
            // snippets, most used first
            const found = Snippets.matches(q, true).slice(0, 40);
            if (found.length === 0)
                return [action("snip:none", Snippets.items.length ? "No snippet with “" + q + "”" : "No snippets yet", "Super+I keeps them (Ctrl+N there makes one)", "accessories-text-editor", () => {}, [])];
            return found.map(s => action("snip:" + s.id, Snippets.plainTitle(s) || Snippets.autoTitle(s.text),
                s.text.split("\n").map(l => l.trim()).filter(l => l !== "").join("  ·  "),
                Snippets.isLink(s) ? "insert-link" : "accessories-text-editor", () => Snippets.deliver(s, null, "copy"), []));
        }
        if (p === "windows") {
            return Hyprland.toplevels.values.filter(t => t.address).map(t => {
                const o = t.lastIpcObject ?? {};
                const cls = t.wayland?.appId || o.class || o.initialClass || "";
                const name = AppInfo.name(cls) || cls;
                const title = t.title || o.title || "";
                const ws = t.workspace?.name ?? o.workspace?.name ?? "";
                const addr = t.address.startsWith("0x") ? t.address : "0x" + t.address;
                return action("window:" + addr, title || name, name + (ws ? "  ·  workspace " + (ws.startsWith("special:") ? ws.slice(8) : ws) : ""), AppInfo.icon(cls),
                    () => Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.focus({ window = "address:${addr}" })` : `focuswindow address:${addr}`), [cls, title]);
            }).filter(a => !ql || (a.name + " " + a.comment).toLowerCase().includes(ql));
        }
        if (p === "emoji") {
            if (!emojiWanted)
                emojiWanted = true;
            if (!ql)
                return [action("emoji:hint", "Type a name", ":heart, :fire, :thumbs up", "face-smile", () => {}, [])];
            return emoji.filter(e => e.words.includes(ql)).sort((a, b) => (b.name.toLowerCase().startsWith(ql) ? 1 : 0) - (a.name.toLowerCase().startsWith(ql) ? 1 : 0)).slice(0, 40)
                .map(e => action("emoji:" + e.ch, e.ch + "   " + e.name, "Enter types it; it's copied too", "", () => {
                    Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy; command -v wtype >/dev/null && { sleep 0.3; wtype "$1"; }', "sh", e.ch]);
                }, []));
        }
        if (p === "maths") {
            if (!q)
                return [action("calc:hint", "Type a sum", "12*7, 2^10, 5 km in miles, 30% of 250", "accessories-calculator", () => {}, [])];
            if (Calc.expression !== q)
                Calc.evaluate(q);
            const done = Calc.answeredFor === q;
            const answer = done ? (Calc.error ? Calc.error : (Calc.approximate ? "≈ " : "= ") + Calc.result) : "…";
            return [action("calc:" + q, answer, done && !Calc.error ? q + "   ·   Enter copies it" : q, "accessories-calculator", () => {
                if (done && !Calc.error) {
                    Calc.copy(Calc.result);
                    Calc.remember();
                }
            }, [])];
        }
        if (p === "shell") {
            if (!q)
                return [action("shell:hint", "Type a command", "It runs in a terminal that stays open", "utilities-terminal", () => {}, [])];
            return [
                action("shell:" + q, q, "Run it in a terminal (stays open)", "utilities-terminal",
                    () => Quickshell.execDetached(["kitty", "--hold", "sh", "-c", q]), []),
                action("shell-quiet:" + q, q, "Run it without a window", "system-run",
                    () => Quickshell.execDetached(["sh", "-c", q]), [])
            ];
        }
        if (p === "web") {
            const e = Engines.byId(Prefs.searchEngine);
            return q ? [action("web:" + q, q, "Search " + e.label, "web-browser", () => open(Engines.url(e.id, q)), [])]
                : [action("web:hint", "Type what to look up", "Searches " + e.label, "web-browser", () => {}, [])];
        }
        if (p === "youtube")
            return q ? [action("yt:" + q, q, "Search YouTube", "youtube", () => open(Engines.url("youtube", q)), [])]
                : [action("yt:hint", "Type what to look up", "Searches YouTube", "youtube", () => {}, [])];
        if (p === "wallpapers")
            return actionQuery("wall " + q);
        if (p === "translate") {
            // Ollama, else translate-shell
            if (!q)
                return [action("tr:hint", "Type what to translate", "Into " + (Qt.locale(Prefs.magicTranslateTo).nativeLanguageName || Prefs.magicTranslateTo) + " (Settings → Services → Magic pen) · Ollama on this machine first, else translate-shell", "accessories-dictionary", () => {}, [])];
            Lookup.translate.look(q);
            const ready = Lookup.translate.answered === q.trim();
            if (ready && Lookup.translate.error)
                return [action("tr:error", "It didn't translate", Lookup.translate.error, "accessories-dictionary", () => {}, [])];
            return [action("tr:" + q, ready ? Lookup.translate.answer : "…", ready ? q + "   ·   Enter copies it" : "Translating", "accessories-dictionary", () => Lookup.translate.copy(), [])];
        }
        if (p === "japanese") {
            // JMdict (EDRDG, CC BY-SA 4.0)
            if (!q)
                return [action("jd:hint", "Type a word", "In kanji or kana (猫, ねこ), romaji (neko) or English (cat) · JMdict, EDRDG, CC BY-SA 4.0", "accessories-dictionary", () => {}, [])];
            Lookup.jdict.look(q);
            if (Lookup.jdict.missing)
                return [action("jd:setup", "Set up the Japanese dictionary", "Enter downloads JMdict (12 MB, checked) and builds it, in a terminal: about a minute, once", "accessories-dictionary", () => Lookup.jdict.setup(), [])];
            if (Lookup.jdict.results.length === 0)
                return [action("jd:none", Lookup.jdict.answered === q ? "Nothing for “" + q + "”" : "…", Lookup.jdict.answered === q ? "Try the reading in kana or romaji, or an English word" : "Looking it up", "accessories-dictionary", () => {}, [])];
            return Lookup.jdict.results.map(r => action("jd:" + r.id, r.word + (r.reading && r.reading !== r.word ? "   " + r.reading : ""),
                r.meaning, "accessories-dictionary", () => Quickshell.execDetached(["wl-copy", "--", r.word]), []));
        }
        return [];
    }

    // matches, best first; empty: all by use
    function query(text) {
        root.revision;
        const lead = text.replace(/^\s+/, "");   // (no trimStart in Qt's JS)
        const p = prefixIdOf(lead);
        if (p === "actions")
            return actionQuery(lead.slice(keyFor(p).length));
        if (p)
            return prefixQuery(p, lead.slice(keyFor(p).length));
        const q = text.trim().toLowerCase();
        const used = e => root.usage[e.id] || 0;
        // a link: open it or its QR code
        const link = /^(https?:\/\/|www\.)[^\s"'<>`]+$/.test(text.trim()) ? (text.trim().startsWith("www.") ? "https://" : "") + text.trim() : "";
        if (link !== "") {
            const host = link.replace(/^https?:\/\/(www\.)?/, "").split(/[\/?#]/)[0];
            return [action("url:" + link, "Open " + host, link, "web-browser", () => open(link), []),
                    action("urlqr:" + link, "QR code of this link", "To scan with a phone (the tools card's QR code)", "view-barcode-qr", () => qr(link), [])];
        }
        if (q === "")
            return root.all.slice().sort((a, b) => used(b) - used(a) || a.name.localeCompare(b.name));
        return root.all.map(e => ({ e: e, s: score(e, q) }))
            .filter(r => r.s > 0)
            .sort((a, b) => (b.s + Math.min(used(b.e), 50) * 4) - (a.s + Math.min(used(a.e), 50) * 4) || a.e.name.localeCompare(b.e.name))
            .map(r => r.e);
    }

    // quick apps (Super+R, spyms' Start pins)
    function isFavourite(entry) {
        return !!entry && (Prefs.favourites ?? []).includes(entry.id);
    }
    function setFavourite(entry, on) {
        if (!entry || entry.action)
            return;
        const before = Prefs.favourites ?? [];
        const rest = before.filter(id => id !== entry.id);
        Prefs.favourites = on ? rest.concat([entry.id]) : rest;
        if (!on && before.includes(entry.id))
            Undo.offer((entry.name || "App") + " taken out of quick apps", () => Prefs.favourites = before);
    }

    function launch(entry) {
        if (entry?.action) {
            Bus.card = "";
            entry.action();
            return;
        }
        Run.desktop(entry.id);
        const next = Object.assign({}, root.usage);
        next[entry.id] = (next[entry.id] || 0) + 1;
        root.usage = next;
        usageFile.setText(JSON.stringify(next));
    }

    FileView {
        id: usageFile
        path: Quickshell.statePath("launcher-usage.json")
        printErrors: false
        onLoaded: {
            try {
                root.usage = JSON.parse(usageFile.text());
            } catch (e) {}
        }
    }
}
