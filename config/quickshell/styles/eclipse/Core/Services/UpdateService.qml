import QtQuick
import Quickshell
import Quickshell.Io
pragma Singleton

Item {
    id: updateService

    property bool isSystemUpdating: false
    property bool packageManagerChecksEnabled: true
    property int packageManagerCheckInterval: 3.6e+06
    property string pacmanUpdatesCount: "..."
    property string aurUpdatesCount: "..."
    readonly property bool isCheckingUpdates: statusProc.running || refreshProc.running

    // auchlinux: the counts are the desktop's (hypr/scripts/system/updates.sh,
    // as the bar's update icon has them): --status reads its cache and
    // re-checks in the background when that is stale; refresh checks now.
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/system/updates.sh"

    function readCounts() {
        statusProc.running = false;
        statusProc.running = true;
    }

    signal checkUpdates()

    onPackageManagerChecksEnabledChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onPackageManagerCheckIntervalChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

    }
    onIsSystemUpdatingChanged: {
        if (!updateService.isSystemUpdating) {
            updateService.pacmanUpdatesCount = "...";
            updateService.aurUpdatesCount = "...";
            checkDelayTimer.start();
        }
    }
    onCheckUpdates: {
        refreshProc.running = false;
        refreshProc.running = true;
    }

    Process {
        id: statusProc

        command: [updateService.script, "--status"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const tip = JSON.parse(text).tooltip || "";
                    const pac = tip.match(/pacman: (\d+)/);
                    const aur = tip.match(/AUR: (\d+)/);
                    updateService.pacmanUpdatesCount = pac ? pac[1] : "0";
                    updateService.aurUpdatesCount = aur ? aur[1] : "0";
                } catch (e) {
                }
            }
        }

    }

    Process {
        id: refreshProc

        command: [updateService.script, "refresh"]
        onExited: updateService.readCounts()
    }

    Process {
        id: checkLockProc

        command: ["test", "-f", "/var/lib/pacman/db.lck"]
        onExited: (code) => {
            updateService.isSystemUpdating = (code === 0);
        }
    }

    Timer {
        id: lockCheckTimer

        interval: updateService.isSystemUpdating || AppState.activeWidget === "packageManager" ? 1500 : 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            checkLockProc.running = true;
        }
    }

    Timer {
        id: hourlyUpdateTimer

        interval: updateService.packageManagerCheckInterval
        running: updateService.packageManagerChecksEnabled
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            updateService.readCounts();
        }
    }

    Timer {
        id: checkDelayTimer

        interval: 800
        repeat: false
        onTriggered: {
            updateService.readCounts();
        }
    }

}
