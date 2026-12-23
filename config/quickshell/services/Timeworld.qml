pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Planner's Timeworld cities (after Samsung Clock): { zone, name } in
// timeworld.json. Zone offsets come from `date` (on open and hourly); a city
// picked for the bar (Prefs.clockZone) moves every clock. Search: places of
// 15,000+ (timeworld-cities.tsv, GeoNames, offline), other names, zones.
Singleton {
    id: root

    // { zone, name }, in the order added
    property var cities: [
        { zone: "Europe/London", name: "London" },
        { zone: "America/New_York", name: "New York" },
        { zone: "Asia/Tokyo", name: "Tokyo" }
    ]
    // their zones, each once
    readonly property var zones: cities.map(c => c.zone).filter((z, i, all) => all.indexOf(z) === i)
    property bool loaded: false
    // zone -> minutes east of UTC; "" = local
    property var offsets: ({})
    property string localZone: ""
    // zones and places for search, read on first open
    property var allZones: []
    property var places: []

    // the clocks' city once its offset is known, else ""
    readonly property string clockZone: Prefs.clockZone !== "" && offsets[Prefs.clockZone] !== undefined ? Prefs.clockZone : ""
    readonly property string clockCity: clockZone ? (Prefs.clockPlace || cityOf(clockZone)) : ""

    // `date` in the clocks' city
    function shown(date) {
        return clockZone ? wallTime(clockZone, date.getTime()) : date;
    }

    function onClock(c) {
        return Prefs.clockZone !== "" && Prefs.clockZone === c.zone && (Prefs.clockPlace || cityOf(Prefs.clockZone)) === c.name;
    }

    // set the clocks' city; again or null: back to local
    function showOnClock(c) {
        const off = !c || onClock(c);
        Prefs.clockZone = off ? "" : c.zone;
        Prefs.clockPlace = off || c.name === cityOf(c.zone) ? "" : c.name;
    }

    Connections {
        target: Prefs
        function onClockZoneChanged() {
            root.refresh();
        }
    }

    // "America/Argentina/Buenos_Aires" → "Buenos Aires", "America"
    function cityOf(zone) {
        return String(zone).split("/").pop().replace(/_/g, " ");
    }

    function regionOf(zone) {
        const p = String(zone).split("/");
        return p.length > 1 ? p[0].replace(/_/g, " ") : "";
    }

    function same(a, b) {
        return a.zone === b.zone && a.name === b.name;
    }

    function has(c) {
        return cities.some(x => same(x, c));
    }

    function add(c) {
        if (!c?.zone || has(c))
            return;
        cities = cities.concat([{ zone: c.zone, name: c.name || cityOf(c.zone) }]);
        save.restart();
        refresh();
    }

    function remove(c) {
        if (onClock(c))
            showOnClock(null);
        cities = cities.filter(x => !same(x, c));
        save.restart();
    }

    // drag to `to`
    function move(from, to) {
        if (from === to || from < 0 || from >= cities.length)
            return;
        const list = cities.slice();
        const c = list.splice(from, 1)[0];
        list.splice(Math.max(0, Math.min(list.length, to)), 0, c);
        cities = list;
        save.restart();
    }

    function refresh() {
        offsetsProc.running = false;
        offsetsProc.running = true;
    }

    function loadAll() {
        if (!allZones.length)
            listProc.running = true;
        if (!places.length)
            placesFile.path = Quickshell.shellDir.replace(/\/$/, "") + "/services/timeworld-cities.tsv";
    }

    // lower case, no accents: "Zürich" finds "zurich"
    function fold(s) {
        return String(s).normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
    }

    // search (max 60): exact, other names, prefixes, rest, zones; skips added.
    // [{ zone, name, detail }]
    function search(text) {
        const q = fold(text).trim().replace(/\s+/g, " ");
        if (q === "")
            return [];
        const words = q.split(" ");
        const ranked = [[], [], [], [], []];
        for (const p of places) {
            if (!words.every(w => p.key.includes(w)))
                continue;
            let rank = 4, alias = "";
            if (p.fold === q || p.foldAlt === q) {
                rank = 0;
            } else if (p.fold.startsWith(q) || p.foldAlt.startsWith(q)) {
                rank = 2;
            } else if (p.foldAliases.length) {
                let j = p.foldAliases.indexOf(q);
                if (j >= 0) {
                    rank = 1;
                } else if ((j = p.foldAliases.findIndex(a => a.startsWith(q))) >= 0) {
                    rank = 3;
                } else if (!words.every(w => (p.fold + " " + p.foldAlt + " " + fold(p.country)).includes(w))) {
                    // only another name has it
                    j = p.foldAliases.findIndex(a => words.some(w => a.includes(w)));
                }
                if (j >= 0)
                    alias = p.aliases[j];
            }
            if (ranked[rank].length < 60)
                ranked[rank].push({ p: p, alias: alias });
            if (ranked[0].length + ranked[1].length + ranked[2].length >= 60)
                break;
        }
        const out = [];
        for (const r of [].concat(...ranked)) {
            const p = r.p, zoneCity = cityOf(p.zone);
            const c = {
                zone: p.zone,
                name: p.name,
                detail: (r.alias ? "(" + r.alias + ")  " : "") + p.country + (fold(zoneCity) !== p.fold ? " · " + zoneCity + " time" : "")
            };
            if (!has(c))
                out.push(c);
        }
        for (const z of allZones) {
            const c = { zone: z, name: cityOf(z), detail: regionOf(z) };
            if (words.every(w => fold(z.replace(/_/g, " ")).includes(w)) && !has(c) && !out.some(o => same(o, c)))
                out.push(c);
        }
        return out.slice(0, 60);
    }

    // time in `zone` at `ms` as a Date read via local fields; null until offsets
    function wallTime(zone, ms) {
        const off = offsets[zone], here = offsets[""];
        if (off === undefined || here === undefined)
            return null;
        return new Date(ms + (off - here) * 60000);
    }

    // zone, offset (+0530); first line is local ("")
    Process {
        id: offsetsProc
        command: ["sh", "-c", "printf '\\t%s\\t%s\\n' \"$(readlink -f /etc/localtime | sed 's|.*/zoneinfo/||')\" \"$(date +%z)\"; for z; do printf '%s\\t\\t%s\\n' \"$z\" \"$(TZ=\":$z\" date +%z)\"; done", "sh"].concat(root.zones, Prefs.clockZone !== "" && !root.zones.includes(Prefs.clockZone) ? [Prefs.clockZone] : [])
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                for (const line of text.split("\n")) {
                    const [zone, name, off] = line.split("\t");
                    const m = /^([+-])(\d\d)(\d\d)$/.exec(off ?? "");
                    if (!m)
                        continue;
                    map[zone] = (m[1] === "-" ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3]));
                    if (zone === "")
                        root.localZone = name;
                }
                root.offsets = map;
            }
        }
    }

    Process {
        id: listProc
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector {
            onStreamFinished: root.allZones = text.split("\n").filter(z => z.includes("/"))
        }
    }

    // name, plain spelling, country, zone, other names; biggest first
    FileView {
        id: placesFile
        printErrors: false
        onLoaded: {
            const out = [];
            for (const line of text().split("\n")) {
                if (line === "" || line.startsWith("#"))
                    continue;
                const [name, alt, country, zone, others] = line.split("\t");
                if (!zone)
                    continue;
                const f = root.fold(name), fa = alt ? root.fold(alt) : "";
                const aliases = others ? others.split("|") : [];
                const fas = aliases.map(a => root.fold(a));
                out.push({ name: name, country: country, zone: zone, fold: f, foldAlt: fa, aliases: aliases, foldAliases: fas, key: [f, fa, root.fold(country)].concat(fas).join(" ") });
            }
            root.places = out;
        }
    }

    Timer {
        interval: 3600 * 1000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    // ── Kept across restarts ──────────────────────────────────────────────
    Timer {
        id: save
        interval: 300
        onTriggered: if (root.loaded) file.setText(JSON.stringify({ cities: root.cities }, null, 1) + "\n")
    }

    // read as { cities: [...] }, or the older { zones: [...] }
    FileView {
        id: file
        path: Quickshell.statePath("timeworld.json")
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(file.text());
                if (Array.isArray(v?.cities))
                    root.cities = v.cities.filter(c => typeof c?.zone === "string").map(c => ({ zone: c.zone, name: typeof c.name === "string" && c.name ? c.name : root.cityOf(c.zone) }));
                else if (Array.isArray(v?.zones))
                    root.cities = v.zones.filter(z => typeof z === "string").map(z => ({ zone: z, name: root.cityOf(z) }));
                root.loaded = true;
            } catch (e) {
                console.warn("timeworld: timeworld.json doesn't read, left alone:", e);
            }
            root.refresh();
        }
        onLoadFailed: {
            root.loaded = true;
            root.refresh();
        }
    }
}
