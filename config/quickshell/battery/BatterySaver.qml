pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common

// Battery saver (switch in the stats card): unplugged, the power profile goes
// to Powersave (power-profiles-daemon also drops CPU boost); plugged in, back
// to what it was unless you changed it meanwhile. A notification says when it
// acts. Kept in battery-saver.json, so a reboot on battery still restores it.
Singleton {
    id: root

    // The stats card's switch.
    property bool enabled: true
    // while in charge, what to go back to: { profile } (old saves may hold an unused boost); else null
    property var saved: null
    readonly property bool active: saved !== null
    readonly property bool onBattery: UPower.onBattery

    // wait for UPower to settle: just after start it can briefly say "on AC"
    property bool ready: false
    property bool loaded: false

    function setEnabled(on) {
        enabled = on;
        save();
        check();
    }

    function save() {
        store.setText(JSON.stringify({ enabled: root.enabled, saved: root.saved }));
    }

    function notify(text) {
        Quickshell.execDetached(["notify-send", "-a", "Battery saver", "-u", "low", "Battery saver", text]);
    }

    function check() {
        if (!ready || !loaded)
            return;
        if (enabled && onBattery && !saved)
            engage();
        else if (saved && (!onBattery || !enabled))
            release();
    }

    function engage() {
        saved = { profile: PowerProfiles.profile };
        PowerProfiles.profile = PowerProfile.PowerSaver;
        save();
        notify("On battery: Powersave, with CPU boost off. Plug in and it goes back.");
    }

    function release() {
        const s = saved;
        saved = null;
        save();
        // Only what is still as the saver left it.
        if (PowerProfiles.profile === PowerProfile.PowerSaver && s.profile !== undefined)
            PowerProfiles.profile = s.profile;
        if (onBattery)
            notify("Off: the profile stays as it is now.");
        else
            notify("Plugged in: the power profile is back as before.");
    }

    onOnBatteryChanged: check()

    FileView {
        id: store
        path: Quickshell.statePath("battery-saver.json")
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(store.text());
                root.enabled = d.enabled !== false;
                root.saved = d.saved ?? null;
            } catch (e) {}
            root.loaded = true;
            root.check();
        }
        onLoadFailed: {
            root.loaded = true;
            root.check();
        }
    }

    Timer {
        interval: 4000
        running: true
        onTriggered: {
            root.ready = true;
            root.check();
        }
    }
}
