import QtQuick
import Quickshell
import Quickshell.Io
import qs.styles.eclipse.Core.Services
pragma Singleton

Item {
    id: displayProfileService

    property bool nightLightActive: false
    property int nightLightTemperature: 4500
    property bool caffeineActive: false
    property bool gameModeActive: false
    property bool gameModeDaemonDetected: false
    property bool autoActivatedByDaemon: false
    readonly property string gameModeSubtitle: {
        if (!gameModeActive)
            return "Off";

        if (gameModeDaemonDetected)
            return "Playing (gamemoded)";

        return "Max Perf & Scanout";
    }

    // auchlinux: the desktop's night light (hypr/scripts/system/nightlight.sh: its
    // hyprsunset unit, Super+N) rather than a hyprsunset of its own, which
    // the `pkill hyprsunset` that turned it off would have shared with it.
    property bool _nightSyncing: false
    readonly property string _nightScript: Quickshell.env("HOME") + "/.config/hypr/scripts/system/nightlight.sh"

    function applyNightLight(state) {
        if (_nightSyncing)
            return ;

        nightLightProc.running = false;
        nightLightProc.command = state ? [_nightScript, "set", displayProfileService.nightLightTemperature.toString()] : [_nightScript, "off"];
        nightLightProc.running = true;
    }

    function applyCaffeine(state) {
        caffeineProc.running = false;
        if (state)
            caffeineProc.running = true;

    }

    // auchlinux: game mode is the desktop's (hypr/scripts/system/game-mode.sh, Super+G):
    // this follows it (gameModeActive is what game-mode.sh status says) and
    // turns it on or off, rather than a look and power profile of its own
    readonly property string _gameScript: Quickshell.env("HOME") + "/.config/hypr/scripts/system/game-mode.sh"
    property bool _gameSyncing: false
    property bool _daemonWas: false

    function applyGameMode(enable) {
        gameModeProc.running = false;
        gameModeProc.command = [_gameScript, enable ? "on" : "off"];
        gameModeProc.running = true;
    }

    Component.onCompleted: {
        nightSyncTimer.start();
    }
    onNightLightActiveChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

        applyNightLight(nightLightActive);
    }
    onNightLightTemperatureChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

        if (nightLightActive)
            applyNightLight(true);

    }
    onCaffeineActiveChanged: {
        if (SettingsService.settingsLoaded)
            SettingsService.saveSettings();

        applyCaffeine(caffeineActive);
    }
    onGameModeActiveChanged: {
        if (!_gameSyncing)
            applyGameMode(gameModeActive);

    }

    Timer {
        id: gameDaemonPollTimer

        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!checkGameDaemonProc.running)
                checkGameDaemonProc.running = true;

        }
    }

    Process {
        id: checkGameDaemonProc

        command: [displayProfileService._gameScript, "status"]

        stdout: SplitParser {
            onRead: (data) => {
                if (!data)
                    return ;

                try {
                    let info = JSON.parse(data.trim());
                    let d = displayProfileService;
                    d.gameModeDaemonDetected = info.gamemoded;
                    // a game asking gamemoded turns it on, and off again when
                    // it's done if it was that; turned off by hand, it stays off
                    if (info.gamemoded && !d._daemonWas && !info.on) {
                        d.autoActivatedByDaemon = true;
                        d.applyGameMode(true);
                    } else if (!info.gamemoded && d._daemonWas && info.on && d.autoActivatedByDaemon) {
                        d.autoActivatedByDaemon = false;
                        d.applyGameMode(false);
                    }
                    d._daemonWas = info.gamemoded;
                    if (!info.on)
                        d.autoActivatedByDaemon = false;

                    if (info.on !== d.gameModeActive) {
                        d._gameSyncing = true;
                        d.gameModeActive = info.on;
                        d._gameSyncing = false;
                    }
                } catch (e) {
                }
            }
        }

    }

    Process {
        id: gameModeProc

        onExited: () => {
            if (!checkGameDaemonProc.running)
                checkGameDaemonProc.running = true;

        }
    }

    Process {
        id: nightLightProc
    }

    // auchlinux: on or off as the desktop's night light is now, once the
    // saved settings are in, and without setting it again
    Timer {
        id: nightSyncTimer

        interval: 1500
        onTriggered: nightStatusProc.running = true
    }

    Process {
        id: nightStatusProc

        command: [displayProfileService._nightScript, "is-on"]
        onExited: (code) => {
            displayProfileService._nightSyncing = true;
            displayProfileService.nightLightActive = (code === 0);
            displayProfileService._nightSyncing = false;
        }
    }

    Process {
        id: caffeineProc

        command: ["systemd-inhibit", "--what=idle", "--who=quickshell", "--why=Keep screen active", "--mode=block", "sleep", "infinity"]
    }

}
