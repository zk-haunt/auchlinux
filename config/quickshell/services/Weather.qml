pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Weather from wttr.in via apps/weather.sh, which keeps ~/.cache/weather.json
// fresh; this reads the file whenever it changes. The place: a city, a
// point, where the laptop is (from nearby Wi-Fi), else wttr.in's guess from
// the IP. Metric units only.
Singleton {
    id: root

    property var data: null
    readonly property var now: data?.current_condition?.[0] ?? null
    readonly property bool ready: now !== null

    readonly property string unit: "°C"
    readonly property int temp: Number(now?.temp_C ?? 0)
    readonly property int feelsLike: Number(now?.FeelsLikeC ?? 0)
    readonly property int humidity: Number(now?.humidity ?? 0)
    readonly property string condition: now?.weatherDesc?.[0]?.value?.trim() ?? ""
    readonly property string icon: iconFor(Number(now?.weatherCode ?? 0), night, condition)
    // night: between sunset and sunrise (else 7 pm to 6 am), for the moon icon
    property real clock: Date.now()
    readonly property bool night: {
        const t = new Date(clock);
        if (sunrise && sunset)
            return t < sunrise || t > sunset;
        return t.getHours() >= 19 || t.getHours() < 6;
    }
    // the place asked for: a city, "lat,lon", "@here", or "" for the IP's guess
    readonly property bool pointOk: {
        const la = Number(Prefs.weatherLat), lo = Number(Prefs.weatherLon);
        return Prefs.weatherLat.trim() !== "" && Prefs.weatherLon.trim() !== "" && isFinite(la) && isFinite(lo) && Math.abs(la) <= 90 && Math.abs(lo) <= 180;
    }
    readonly property string asked: Prefs.weatherHere ? "@here" : Prefs.weatherByPoint ? (pointOk ? Number(Prefs.weatherLat) + "," + Number(Prefs.weatherLon) : "") : Prefs.weatherCity.trim()
    // where I am, as weather.sh found it: { lat, lng, accuracy, byIp, networks }
    property var here: null
    // the place's name: the typed city's first part, else wttr.in's nearest
    // place
    readonly property string place: {
        const typed = Prefs.weatherByPoint || Prefs.weatherHere ? "" : Prefs.weatherCity.trim().replace(/^~/, "").split(",")[0].trim();
        if (typed !== "")
            return typed.replace(/\b\w/g, c => c.toUpperCase());
        return data?.nearest_area?.[0]?.areaName?.[0]?.value ?? "";
    }
    // the sky now as a Material Symbols name (aluminium widgets); today's high
    // and low
    readonly property string symbol: symbolFor(Number(now?.weatherCode ?? 0), condition)
    readonly property int high: Number(data?.weather?.[0]?.maxtempC ?? 0)
    readonly property int low: Number(data?.weather?.[0]?.mintempC ?? 0)

    // the details card's figures
    readonly property int uv: Number(now?.uvIndex) || 0
    // the 16-point compass direction the wind comes from
    readonly property string windDir: now?.winddir16Point ?? ""
    readonly property string windText: (Number(now?.windspeedKmph) || 0) + " km/h"
    readonly property string precipText: (Number(now?.precipMM) || 0).toFixed(1) + " mm"
    readonly property string visibilityText: (Number(now?.visibility) || 0) + " km"
    readonly property string pressureText: (Number(now?.pressure) || 0) + " hPa"
    // today's sunrise and sunset as times today; null while unknown
    readonly property var sunrise: astronomy("sunrise")
    readonly property var sunset: astronomy("sunset")
    // when the cache was fetched; null until known
    property var fetched: null

    // the next days: { day, icon, max, min, rain (%) }
    readonly property var days: (data?.weather ?? []).slice(1, 3).map(d => {
        const noon = d.hourly?.[4] ?? d.hourly?.[0] ?? {};
        return {
            day: new Date(d.date + "T12:00:00").toLocaleDateString(Qt.locale("en_GB"), "ddd").toUpperCase(),
            icon: iconFor(Number(noon.weatherCode ?? 0)),
            max: Number(d.maxtempC),
            min: Number(d.mintempC),
            rain: Math.max(0, ...(d.hourly ?? []).map(h => Number(h.chanceofrain) || 0))
        };
    })

    // smog, smoke, haze or dust: code 155, or words that say so
    function hazy(code, desc) {
        return code === 155 || /smog|smoke|haze|hazy|dust|sand|ash/i.test(desc ?? "");
    }

    // WWO condition codes → Nerd Font icons (the moon at night for clear
    // skies; `desc` for unknown codes)
    function iconFor(code, night, desc) {
        if (code === 155)
            return "\uE36D";                                   // smog
        if (code === 113)
            return night ? "\uE32B" : "\uE30D";                // clear night / sunny
        if (code === 116)
            return night ? "\uE379" : "\uE302";                // partly cloudy
        if (code === 119 || code === 122)
            return "\uE312";                                   // cloudy, overcast
        if ([143, 248, 260].includes(code))
            return "\uE313";                                   // mist, fog
        if ([200, 386, 389, 392, 395].includes(code))
            return "\uE31D";                                   // thunder
        if ([179, 182, 185, 227, 230, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377].includes(code))
            return "\uE31A";                                   // snow, sleet, ice
        if ([176, 263, 266, 281, 284, 293, 296, 353].includes(code))
            return "\uE319";                                   // light rain, showers
        if (code >= 299)
            return "\uE318";                                   // rain
        if (hazy(code, desc))
            return "\uE36D";
        return night ? "\uE32B" : "\uE30D";
    }

    // the same codes → Material Symbols names
    function symbolFor(code, desc) {
        const night = root.night;
        if (code === 155)
            return "foggy";
        if (code === 113)
            return night ? "clear_night" : "sunny";
        if (code === 116)
            return night ? "partly_cloudy_night" : "partly_cloudy_day";
        if (code === 119 || code === 122)
            return "cloud";
        if ([143, 248, 260].includes(code))
            return "foggy";
        if ([200, 386, 389, 392, 395].includes(code))
            return "thunderstorm";
        if ([179, 182, 185, 227, 230, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377].includes(code))
            return "weather_snowy";
        if ([176, 263, 266, 281, 284, 293, 296, 353].includes(code))
            return "rainy_light";
        if (code >= 299)
            return "rainy";
        if (hazy(code, desc))
            return "foggy";
        return night ? "clear_night" : "sunny";
    }

    function astronomy(key) {
        const m = /^(\d{1,2}):(\d{2})\s*([AP]M)$/i.exec(data?.weather?.[0]?.astronomy?.[0]?.[key] ?? "");
        if (!m)
            return null;
        const d = new Date();
        d.setHours(Number(m[1]) % 12 + (m[3].toUpperCase() === "PM" ? 12 : 0), Number(m[2]), 0, 0);
        return d;
    }

    // a time as the clock shows it
    function timeText(d) {
        return d ? Qt.formatTime(d, Prefs.clock24h ? "HH:mm" : "hh:mm " + Prefs.ampm) : "--";
    }

    // run the script (it fetches only when stale or the place changed)
    function refresh() {
        // a half-typed point: nothing yet
        if (!Prefs.weatherHere && Prefs.weatherByPoint && !pointOk)
            return;
        update.running = true;
    }

    Connections {
        target: Prefs
        function onWeatherCityChanged() {
            root.refresh();
        }
        function onWeatherByPointChanged() {
            root.refresh();
        }
        function onWeatherHereChanged() {
            root.refresh();
        }
        function onWeatherLatChanged() {
            root.refresh();
        }
        function onWeatherLonChanged() {
            root.refresh();
        }
    }

    Process {
        id: update
        // hand the place over, so a fresh change counts
        command: ["env", "WEATHER_LOCATION=" + root.asked, "WEATHER_MAX_AGE=" + Math.max(5, Prefs.weatherMinutes) * 60, Paths.script("apps/weather.sh"), "update"]
    }

    // the file's modification time is when it was fetched
    Process {
        id: stamp

        command: ["stat", "-c", "%Y", Paths.home + "/.cache/weather.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = Number(text.trim());
                if (s > 0)
                    root.fetched = new Date(s * 1000);
            }
        }
    }

    FileView {
        path: Paths.home + "/.cache/weather.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.data = JSON.parse(text());
                stamp.running = true;
            } catch (e) {}
        }
    }

    FileView {
        path: Paths.home + "/.cache/auch/weather-here.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const h = JSON.parse(text());
                root.here = isFinite(h.lat) && isFinite(h.lng) ? h : null;
            } catch (e) {
                root.here = null;
            }
        }
        onLoadFailed: root.here = null
    }

    // the clock for `night`
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.clock = Date.now()
    }

    // ── Air quality ─────────────────────────────────────────────────────
    // Open-Meteo's PM2.5 and PM10 (~/.cache/weather-air.json). India's CPCB AQI
    // in India (the worse of the two 24 h sub-indices), the US AQI elsewhere.
    // `aqiLevel`: 0 (good) to 5 (severe).
    property var air: null
    // (by Open-Meteo's time zone; wttr.in sometimes omits the country)
    readonly property bool india: /^Asia\/(Kolkata|Calcutta)$/.test(air?.timezone ?? "") || (data?.nearest_area?.[0]?.country?.[0]?.value ?? "") === "India"
    readonly property bool airReady: Prefs.airQuality && air?.current?.pm2_5 != null
    readonly property real pm25: airReady ? Number(air.current.pm2_5) : 0
    readonly property real pm10: airReady ? Number(air.current.pm10 ?? 0) : 0
    readonly property int aqi: !airReady ? 0 : india ? indianAqi() : Math.round(Number(air.current.us_aqi ?? 0))
    readonly property int aqiLevel: !airReady ? 0 : india
        ? (aqi <= 50 ? 0 : aqi <= 100 ? 1 : aqi <= 200 ? 2 : aqi <= 300 ? 3 : aqi <= 400 ? 4 : 5)
        : (aqi <= 50 ? 0 : aqi <= 100 ? 1 : aqi <= 150 ? 2 : aqi <= 200 ? 3 : aqi <= 300 ? 4 : 5)
    readonly property string aqiName: (india ? ["Good", "Satisfactory", "Moderate", "Poor", "Very poor", "Severe"]
        : ["Good", "Moderate", "Unhealthy for some", "Unhealthy", "Very unhealthy", "Hazardous"])[aqiLevel]
    // the usual AQI colours, and the text colour that reads on them
    readonly property color aqiColour: ["#4caf50", "#a5c84f", "#f2d43b", "#f39a32", "#e5483c", "#a8354f"][aqiLevel]
    readonly property color aqiText: aqiLevel >= 4 ? "#ffffff" : "#1c1b1a"

    // the mean of `key` over the last 24 hours
    function dayMean(key) {
        const t = air?.hourly?.time ?? [], v = air?.hourly?.[key] ?? [];
        const now = air?.current?.time ?? "";
        const vals = [];
        for (let i = 0; i < t.length; i++)
            if (t[i] <= now && v[i] != null)
                vals.push(Number(v[i]));
        const day = vals.slice(-24);
        return day.length ? day.reduce((a, b) => a + b, 0) / day.length : Number(air?.current?.[key] ?? 0);
    }

    // CPCB breakpoints: concentration ranges → index ranges
    function subIndex(c, cuts) {
        const idx = [0, 50, 100, 200, 300, 400, 500];
        for (let i = 1; i < cuts.length; i++)
            if (c <= cuts[i])
                return idx[i - 1] + (c - cuts[i - 1]) * (idx[i] - idx[i - 1]) / (cuts[i] - cuts[i - 1]);
        return 500;
    }

    function indianAqi() {
        const p25 = subIndex(dayMean("pm2_5"), [0, 30, 60, 90, 120, 250, 380]);
        const p10 = subIndex(dayMean("pm10"), [0, 50, 100, 250, 350, 430, 510]);
        return Math.min(500, Math.round(Math.max(p25, p10)));
    }

    FileView {
        path: Paths.home + "/.cache/weather-air.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.air = JSON.parse(text());
            } catch (e) {
                root.air = null;
            }
        }
        onLoadFailed: root.air = null
    }

    // very poor or worse: a notification once a day, again if it worsens
    property string warned: ""

    onAqiLevelChanged: Qt.callLater(warnAir)

    function warnAir() {
        if (!Prefs.airWarn || !airReady || aqiLevel < 4 || !warnedFile.read)
            return;
        const today = new Date().toISOString().slice(0, 10);
        const was = warned.split(" ");
        if (was[0] === today && Number(was[1]) >= aqiLevel)
            return;
        warned = today + " " + aqiLevel;
        warnedFile.setText(warned + "\n");
        Quickshell.execDetached(["notify-send", "-a", "Weather", "-i", "weather-fog", "-u", aqiLevel >= 5 ? "critical" : "normal",
            "The air is " + aqiName.toLowerCase() + " (AQI " + aqi + ")",
            "PM2.5 " + Math.round(pm25) + " µg/m³" + (place ? " in " + place : "") + ". Keep the windows shut, and wear a mask (N95) outside."]);
    }

    FileView {
        id: warnedFile

        // read once at start, before any warning
        property bool read: false
        path: Paths.home + "/.cache/auch/air-warned"
        printErrors: false
        onLoaded: {
            root.warned = text().trim();
            read = true;
            root.warnAir();
        }
        onLoadFailed: {
            read = true;
            root.warnAir();
        }
    }

    // re-asked as often as Settings says (weather.sh fetches only when stale)
    Timer {
        interval: Math.max(5, Prefs.weatherMinutes) * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
