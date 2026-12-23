pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.common

// Fires desktop events for your hooks (shell/hooks.sh), once per change;
// the lock and power menu fire their own.
Singleton {
    id: root

    // run EVENT's hooks, with ENV ({ NAME: value })
    function fire(event, env) {
        const e = {};
        for (const k in env ?? {})
            e["AUCH_" + k] = String(env[k]);
        Quickshell.execDetached({ command: [Paths.script("shell/hooks.sh"), event], environment: e });
    }

    // run EVENT's hooks, wait, then CMD
    function before(event, cmd) {
        return [Paths.script("shell/hooks.sh"), "--then", event].concat(cmd);
    }

    property bool ready: false

    Timer {
        interval: 4000
        running: true
        onTriggered: {
            root.style = Style.current;
            root.dark = Theme.dark;
            root.wallpaper = Wallpapers.current;
            root.charge = Battery.charging ? "charging" : Battery.full ? "full" : "discharging";
            root.percent = Battery.percent;
            root.profile = root.profileName();
            root.wifi = Toggles.wifi;
            root.bt = Bluetooth.defaultAdapter?.enabled ?? false;
            root.dnd = Notifs.dnd;
            root.caffeine = Toggles.caffeine;
            root.mic = Privacy.mic.join(",");
            root.camera = Privacy.camera.join(",");
            root.screen = Privacy.screen.join(",");
            root.ready = true;
            if (!once.started) {
                once.started = true;
                root.fire("started");
            }
        }
    }

    // once per login
    PersistentProperties {
        id: once
        reloadableId: "hooks"
        property bool started: false
    }

    function profileName() {
        const p = PowerProfiles.profile;
        return p === PowerProfile.PowerSaver ? "power-saver" : p === PowerProfile.Performance ? "performance" : "balanced";
    }

    property string style
    property bool dark
    property string wallpaper
    property string charge
    property int percent
    property string profile
    property bool wifi
    property bool bt
    property bool dnd
    property bool caffeine
    property string mic
    property string camera
    property string screen

    // "<kind>_started" with the apps, "<kind>_stopped"
    function apps(kind, list, last) {
        const now = list.join(",");
        if (now === last)
            return last;
        if (now !== "" && last === "")
            fire(kind + "_started", { APPS: now });
        else if (now === "" && last !== "")
            fire(kind + "_stopped", { APPS: last });
        return now;
    }

    Connections {
        target: Style
        enabled: root.ready
        function onCurrentChanged() {
            if (Style.current !== root.style) {
                root.fire("style_changed", { STYLE: Style.current, STYLE_PREVIOUS: root.style });
                root.style = Style.current;
            }
        }
    }

    Connections {
        target: Theme
        enabled: root.ready
        function onDarkChanged() {
            if (Theme.dark !== root.dark) {
                root.dark = Theme.dark;
                root.fire("theme_mode_changed", { MODE: Theme.dark ? "dark" : "light" });
            }
        }
    }

    Connections {
        target: Wallpapers
        enabled: root.ready
        function onCurrentChanged() {
            if (Wallpapers.current !== root.wallpaper && Wallpapers.current !== "") {
                root.wallpaper = Wallpapers.current;
                root.fire("wallpaper_changed", { WALLPAPER: Wallpapers.current });
            }
        }
    }

    Connections {
        target: Battery
        enabled: root.ready && Battery.present
        function onPercentChanged() {
            if (Battery.percent !== root.percent) {
                root.percent = Battery.percent;
                root.fire("battery_percentage_changed", { BATTERY_PERCENT: Battery.percent, BATTERY_STATE: root.charge });
            }
        }
        function onChargingChanged() {
            root.chargeState();
        }
        function onFullChanged() {
            root.chargeState();
        }
    }

    function chargeState() {
        const now = Battery.charging ? "charging" : Battery.full ? "full" : "discharging";
        if (now !== charge) {
            charge = now;
            fire("battery_" + now, { BATTERY_PERCENT: Battery.percent, BATTERY_STATE: now });
        }
    }

    Connections {
        target: PowerProfiles
        enabled: root.ready
        function onProfileChanged() {
            const now = root.profileName();
            if (now !== root.profile) {
                root.fire("power_profile_changed", { POWER_PROFILE: now, POWER_PROFILE_PREVIOUS: root.profile });
                root.profile = now;
            }
        }
    }

    Connections {
        target: Toggles
        enabled: root.ready
        function onWifiChanged() {
            if (Toggles.wifi !== root.wifi) {
                root.wifi = Toggles.wifi;
                root.fire(Toggles.wifi ? "wifi_enabled" : "wifi_disabled");
            }
        }
        function onCaffeineChanged() {
            if (Toggles.caffeine !== root.caffeine) {
                root.caffeine = Toggles.caffeine;
                root.fire(Toggles.caffeine ? "caffeine_enabled" : "caffeine_disabled");
            }
        }
    }

    Connections {
        target: Bluetooth.defaultAdapter
        enabled: root.ready
        function onEnabledChanged() {
            const now = Bluetooth.defaultAdapter?.enabled ?? false;
            if (now !== root.bt) {
                root.bt = now;
                root.fire(now ? "bluetooth_enabled" : "bluetooth_disabled");
            }
        }
    }

    Connections {
        target: Notifs
        enabled: root.ready
        function onDndChanged() {
            if (Notifs.dnd !== root.dnd) {
                root.dnd = Notifs.dnd;
                root.fire(Notifs.dnd ? "dnd_enabled" : "dnd_disabled");
            }
        }
    }

    Connections {
        target: Privacy
        enabled: root.ready
        function onMicChanged() {
            root.mic = root.apps("mic", Privacy.mic, root.mic);
        }
        function onCameraChanged() {
            root.camera = root.apps("camera", Privacy.camera, root.camera);
        }
        function onScreenChanged() {
            root.screen = root.apps("screen_share", Privacy.screen, root.screen);
        }
    }
}
