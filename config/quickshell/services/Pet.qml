pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Bar pet and hub (after dhrruvsharma's mochi): mood, a line, tricks,
// Lately, and reminders as systemd timers. Saved in pet.json. A family
// (after impasto, GPL-3.0): one out at a time (the fields below), `family`
// holds all; Settings > Appearance > Pets or `qs ipc call pet visit|leave KIND`.
Singleton {
    id: root

    // Bubble unless renamed (old "zk haunt" -> Bubble)
    readonly property string defaultName: "Bubble"
    readonly property var oldNames: ["zk haunt"]
    property string name: defaultName
    property real fed: 0
    property real played: 0
    property real patted: 0
    property real napUntil: 0
    // taught tricks: [{ name, icon, cmd }]
    property var taught: []
    // removed built-ins, by name
    property var hidden: []
    // recent tricks, newest first
    property var lately: []
    property string line: "mrrp!"
    property bool loaded: false
    // names kept while out of the family: kind -> name
    property var names: ({})

    // ── Family ──
    // Bubble (id "haunt" for old data) and Drift; impasto's others still drawable.
    readonly property var species: [
        { id: "haunt", label: "Bubble" },
        { id: "drift", label: "Drift", ears: "droop" }
    ]
    readonly property var coats: ({ drift: "#89b4fa" })
    function kindOf(id) {
        return species.find(k => k.id === id) ?? species[0];
    }
    function has(id) {
        return members.some(r => r.kind === id);
    }
    // family name, else given, else its own
    function nameOf(id) {
        const r = members.find(m => m.kind === id);
        return r ? r.name : names[id] || kindOf(id).label;
    }
    function setName(id, text) {
        const t = String(text ?? "").trim().slice(0, 24);
        if (t === "")
            return;
        const i = members.findIndex(m => m.kind === id);
        if (i >= 0)
            rename(i, t);
        else {
            names = Object.assign({}, names, { [id]: t });
            save.restart();
        }
    }

    // creature and hatch time (0: egg)
    property string kind: "haunt"
    property real hatchedAt: 1
    readonly property bool egg: hatchedAt === 0
    // [{ kind, name, fed, played, patted, napUntil, hatchedAt }]
    property var family: []
    property int active: 0

    function record() {
        return { kind: kind, name: name, fed: fed, played: played, patted: patted, napUntil: napUntil, hatchedAt: hatchedAt };
    }
    // family with the current one updated
    readonly property var members: {
        const now = record();
        return family.length ? family.map((r, i) => i === active ? now : r) : [now];
    }
    function bringOut(i) {
        const list = members;
        if (i === active || i < 0 || i >= list.length)
            return;
        const r = list[i];
        family = list;
        active = i;
        kind = r.kind;
        name = r.name;
        fed = r.fed || 0;
        played = r.played || 0;
        patted = r.patted || 0;
        napUntil = r.napUntil || 0;
        hatchedAt = r.hatchedAt || 0;
        now = Date.now();
        say(egg ? ["…", "*wobble*"] : ["hi again!", "my turn!", "mrrp!"]);
        hopped();
        save.restart();
    }

    function visit(id) {
        if (!species.some(k => k.id === id) || members.some(r => r.kind === id))
            return false;
        family = members.concat([{ kind: id, name: names[id] || kindOf(id).label, fed: 0, played: 0, patted: 0, napUntil: 0, hatchedAt: Date.now() }]);
        save.restart();
        return true;
    }

    function leave(id) {
        const i = members.findIndex(r => r.kind === id);
        // never the last one
        if (i < 0 || members.length < 2)
            return false;
        // out on the bar: another takes its place first
        if (i === active)
            bringOut(i === 0 ? 1 : 0);
        names = Object.assign({}, names, { [id]: members[i].name });
        const list = members.filter((r, j) => j !== i);
        if (active > i)
            active = active - 1;
        family = list;
        save.restart();
        return true;
    }

    function rename(i, text) {
        const t = String(text ?? "").trim().slice(0, 24);
        if (t === "")
            return;
        if (i === active) {
            name = t;
        } else {
            family = members.map((r, j) => j === i ? Object.assign({}, r, { name: t }) : r);
        }
        const k = members[i]?.kind;
        if (k)
            names = Object.assign({}, names, { [k]: t });
        save.restart();
    }

    function hatch() {
        if (!egg)
            return;
        hatchedAt = Date.now();
        if (name === "Egg")
            name = kindOf(kind).label;
        say(["*crack*… hi!", "I hatched!", "hello, world!"]);
    }

    // a tick a minute
    property real now: Date.now()

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    readonly property real hunger: fed ? Math.max(0, Math.min(1, (now - fed) / (6 * 3600000))) : 0.6
    readonly property real boredom: Math.max(0, Math.min(1, (now - Math.max(played, patted, fed)) / (4 * 3600000)))
    readonly property bool napping: now < napUntil
    // only Nap puts it to sleep
    readonly property bool asleep: napping
    readonly property string mood: egg ? "egg" : asleep ? "asleep" : hunger > 0.85 ? "hungry" : boredom > 0.85 ? "bored" : hunger < 0.4 && boredom < 0.4 ? "happy" : "content"

    // a hop on the bar
    signal hopped

    // ── Built-in tricks ──
    // card: a shell panel (Bus.show); cmd: a command
    readonly property var builtins: [
        { name: "Terminal", icon: "\u{F018D}", cmd: "kitty" },
        { name: "Files", icon: "\u{F024B}", card: "files" },
        { name: "Browser", icon: "\u{F059F}", cmd: "xdg-open https://" },
        { name: "Screenshot", icon: "\u{F0104}", cmd: "qs ipc call bar region copy" },
        { name: "Wallpapers", icon: "\u{F0E09}", card: "wallpaper" },
        { name: "Control", icon: "\u{F0493}", card: "controls" },
        { name: "Clipboard", icon: "\u{F0147}", card: "clipboard" },
        { name: "Calendar", icon: "\u{F00ED}", card: "calendar" },
        { name: "Styles", icon: "\u{F03D8}", cmd: "~/.config/hypr/scripts/look/change-style.sh" },
        { name: "Lock", icon: "\u{F033E}", cmd: "~/.config/hypr/scripts/system/lock.sh" }
    ]
    readonly property var tricks: builtins.filter(t => !hidden.includes(t.name)).concat(taught)

    function run(t) {
        if (!t)
            return;
        Bus.card = "";
        if (t.card)
            Bus.show(t.card);
        else if (t.cmd)
            Quickshell.execDetached(["sh", "-c", t.cmd]);
        remember(t.name);
    }

    function remember(what) {
        lately = [what].concat(lately.filter(x => x !== what)).slice(0, 6);
        save.restart();
    }

    function teach(name, cmd, icon) {
        name = String(name ?? "").trim();
        cmd = String(cmd ?? "").trim();
        if (!name || !cmd)
            return false;
        taught = taught.filter(t => t.name !== name).concat([{ name: name, icon: icon || "\u{F0E09}", cmd: cmd }]);
        say(["got it!", "new trick!", "ooh"]);
        save.restart();
        return true;
    }

    // taught: removed; built-in: hidden (Edit restores)
    function forget(name) {
        if (taught.some(t => t.name === name))
            taught = taught.filter(t => t.name !== name);
        else if (!hidden.includes(name))
            hidden = hidden.concat([name]);
        save.restart();
    }

    function bringBack() {
        hidden = [];
        save.restart();
    }

    // ── Care ──────────────────────────────────────────────────────────────
    function say(lines) {
        line = lines[Math.floor(Math.random() * lines.length)];
    }

    function wake() {
        if (napping) {
            napUntil = 0;
            say(["huh? I'm up", "*yawn*"]);
            save.restart();
        }
    }

    function pat() {
        now = Date.now();
        if (egg) {
            say(["*wobble*", "…", "*tap tap*"]);
            hopped();
            return;
        }
        patted = now;
        say(asleep ? ["zz… mm", "*purrs in its sleep*"] : ["purr…", "mrrp!", "♥", "hehe"]);
        save.restart();
        hopped();
    }

    function feed() {
        now = Date.now();
        hatch();
        wake();
        say(hunger < 0.15 ? ["I'm full!", "no more, thanks"] : ["nom nom", "yum!", "thank you!"]);
        fed = now;
        save.restart();
        hopped();
    }

    function play() {
        now = Date.now();
        hatch();
        wake();
        played = now;
        say(["wheee!", "again!", "hehe!", "catch!"]);
        save.restart();
        hopped();
    }

    function nap() {
        if (egg)
            return;
        now = Date.now();
        napUntil = now + 20 * 60000;
        say(["zzz…", "five more minutes"]);
        save.restart();
    }

    // "10m tea", "in 1h call mum": a notification then; false if no time
    function remind(text) {
        const m = String(text ?? "").trim().replace(/^remind( me)?\s+/i, "").replace(/^in\s+/i, "").match(/^(\d+)\s*(s|sec|secs|m|min|mins|h|hr|hrs|hours?|minutes?|seconds?)\b\s*(.*)$/i);
        if (!m)
            return false;
        const n = Number(m[1]), u = m[2].toLowerCase()[0];
        const secs = u === "h" ? n * 3600 : u === "m" ? n * 60 : n;
        const what = m[3].trim() || "you asked me to remind you";
        Quickshell.execDetached(["systemd-run", "--user", "--quiet", "--collect", "--on-active=" + secs + "s",
            "notify-send", "-a", name, "-i", "alarm-symbolic", name + " reminds you", what]);
        say(["I'll tell you!", "got it", "on it!"]);
        remember("Remind me");
        return true;
    }

    // `qs ipc call pet pat|feed|play|nap` (eclipse reads pet.json too)
    IpcHandler {
        target: "pet"

        function pat(): void {
            root.pat();
        }
        function feed(): void {
            root.feed();
        }
        function play(): void {
            root.play();
        }
        function nap(): void {
            root.nap();
        }
        // creature shown before the egg hatches
        function visit(kind: string): string {
            return root.visit(kind) ? kind + " joined the family" : "no: not one of " + root.species.map(k => k.id).join(", ") + ", or already in the family";
        }
        function leave(kind: string): string {
            return root.leave(kind) ? kind + " left the family" : "no: not in the family, or the last one (one always stays)";
        }
    }

    // ── Kept on disk ──────────────────────────────────────────────────────
    FileView {
        id: file
        path: Paths.home + "/.local/state/auch/pet.json"
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(file.text());
                root.name = !v.name || root.oldNames.includes(v.name) ? root.defaultName : v.name;
                root.fed = Number(v.fed) || 0;
                root.played = Number(v.played) || 0;
                root.patted = Number(v.patted) || 0;
                root.napUntil = Number(v.napUntil) || 0;
                const n = v.names && typeof v.names === "object" ? Object.assign({}, v.names) : {};
                if (root.oldNames.includes(n.haunt))
                    delete n.haunt;
                for (const k of Object.keys(n))
                    if (!root.species.some(sp => sp.id === k))
                        delete n[k];
                root.names = n;
                root.taught = Array.isArray(v.taught) ? v.taught : [];
                root.hidden = Array.isArray(v.hidden) ? v.hidden : [];
                root.lately = Array.isArray(v.lately) ? v.lately : [];
                root.kind = v.kind || "haunt";
                root.hatchedAt = v.hatchedAt === undefined ? 1 : Number(v.hatchedAt) || 0;
                // (drops old `xp`, unoffered pets, old default name)
                const fam = Array.isArray(v.family) ? v.family.filter(r => r && r.kind && root.species.some(k => k.id === r.kind)).map(r => {
                    const c = Object.assign({}, r);
                    delete c.xp;
                    if (c.kind === "haunt" && root.oldNames.includes(c.name))
                        c.name = root.defaultName;
                    return c;
                }) : [];
                // current one by kind; else Bubble or the first left
                let a = fam.findIndex(r => r.kind === root.kind);
                if (a < 0 && fam.length) {
                    a = Math.max(0, fam.findIndex(r => r.kind === "haunt"));
                    const r = fam[a];
                    root.kind = r.kind;
                    root.name = r.name;
                    root.fed = r.fed || 0;
                    root.played = r.played || 0;
                    root.patted = r.patted || 0;
                    root.napUntil = r.napUntil || 0;
                    root.hatchedAt = r.hatchedAt || 1;
                } else if (a < 0) {
                    a = 0;
                    root.kind = "haunt";
                }
                root.family = fam;
                root.active = a;
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }

    Timer {
        id: save
        interval: 400
        onTriggered: if (root.loaded)
            file.setText(JSON.stringify({ name: root.name, fed: root.fed, played: root.played, patted: root.patted, napUntil: root.napUntil, kind: root.kind, hatchedAt: root.hatchedAt, taught: root.taught, hidden: root.hidden, lately: root.lately, family: root.members, active: root.active, names: root.names }, null, 1))
    }
}
