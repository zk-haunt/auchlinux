import QtQuick
import Quickshell
import Quickshell.Io
import qs.styles.eclipse.Core
pragma Singleton

Item {
    id: settingsService

    property bool settingsLoaded: false
    property string packageManagerMode: "install"
    property var enabledKbLayouts: ["us", "latam"]
    property string githubUsername: ""
    property string githubToken: ""
    property string musicPlayer: "none"
    property string musicPlayerCommand: ""
    property bool isSettingsLoading: settingsLoader.running
    property string quoteCategory: "All"
    property string fontFamily: "Geist"
    property real fontScale: 1
    property real hyprScale: 1
    property bool clock24h: true
    property bool clockSeconds: false
    property bool clockShowDate: true
    property string cursorTheme: "Bibata-Modern-Classic"
    property int cursorSize: Constants.size2Xl
    property string barStyle: "convex"
    property bool barIslandMode: barStyle === "island"
    property bool barConvexMode: barStyle === "convex"
    property string islandRightMode: "auto"
    property bool islandShowWorkspaces: false
    property bool islandShowTray: false
    property bool islandSinglePill: false
    readonly property int barWidgetHeight: 28
    property int numberOfWorkspaces: 10
    // auchlinux: the bar's centre (Settings → Bar → Centre): zk haunt before the
    // time, the weather after the date, scrolling on the time and the music
    // (workspaces, volume), and the to-do list under the calendar
    property bool centerPet: true
    property bool centerWeather: true
    property bool centerScroll: true

    function saveSettings() {
        saveTimer.restart();
    }

    function load() {
        if (!settingsLoaded && !isSettingsLoading)
            settingsLoader.running = true;

    }

    // auchlinux: the cursor and font are the desktop's, set through its own
    // pickers (hypr/scripts/look/gtk-theme-picker.sh cursor NAME SIZE,
    // gtk-font-picker.sh FAMILY SIZE), only when changed here. At start this
    // takes the desktop's cursor (adoptDesktopCursor) instead of applying its
    // own saved one, and its font stays its panels' until changed.
    property bool _adopting: false

    function applyCursor(theme, size) {
        let t = theme !== undefined ? theme : cursorTheme;
        let s = size !== undefined ? size : cursorSize;
        applyCursorProc.command = [Quickshell.env("HOME") + "/.config/hypr/scripts/look/gtk-theme-picker.sh", "cursor", t, s.toString()];
        applyCursorProc.running = false;
        applyCursorProc.running = true;
    }

    function applyFont(font, size) {
        let f = font !== undefined ? font : fontFamily;
        let s = size !== undefined ? size : Math.round(11 * fontScale);
        applyFontProc.command = [Quickshell.env("HOME") + "/.config/hypr/scripts/look/gtk-font-picker.sh", f, s.toString()];
        applyFontProc.running = false;
        applyFontProc.running = true;
    }

    function adoptDesktopCursor() {
        desktopCursorProc.running = false;
        desktopCursorProc.running = true;
    }

    Component.onCompleted: {
        load();
    }
    onEnabledKbLayoutsChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onGithubUsernameChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onGithubTokenChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onMusicPlayerChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onMusicPlayerCommandChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onQuoteCategoryChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onFontFamilyChanged: {
        if (settingsLoaded) {
            saveSettings();
            applyFont(fontFamily, Math.round(11 * fontScale));
        }
    }
    onFontScaleChanged: {
        if (settingsLoaded) {
            saveSettings();
            applyFont(fontFamily, Math.round(11 * fontScale));
        }
    }
    onHyprScaleChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onClock24hChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onClockSecondsChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onClockShowDateChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onCursorThemeChanged: {
        if (settingsLoaded && !_adopting) {
            saveSettings();
            applyCursor(cursorTheme, cursorSize);
        }
    }
    onCursorSizeChanged: {
        if (settingsLoaded && !_adopting) {
            saveSettings();
            applyCursor(cursorTheme, cursorSize);
        }
    }
    onBarStyleChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandRightModeChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandShowWorkspacesChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandShowTrayChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onIslandSinglePillChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onNumberOfWorkspacesChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onCenterPetChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onCenterWeatherChanged: {
        if (settingsLoaded)
            saveSettings();

    }
    onCenterScrollChanged: {
        if (settingsLoaded)
            saveSettings();

    }

    Timer {
        id: saveTimer

        interval: 500
        repeat: false
        onTriggered: {
            let data = {
                "performanceInterval": SystemInfoService.performanceInterval,
                "powerProfile": SystemInfoService.powerProfile,
                "packageManagerChecksEnabled": UpdateService.packageManagerChecksEnabled,
                "packageManagerCheckInterval": UpdateService.packageManagerCheckInterval,
                "enabledKbLayouts": settingsService.enabledKbLayouts,
                "animationSpeedFactor": HyprlandService.animationSpeedFactor,
                "githubUsername": settingsService.githubUsername,
                "githubToken": settingsService.githubToken,
                "musicPlayer": settingsService.musicPlayer,
                "musicPlayerCommand": settingsService.musicPlayerCommand,
                "nightLightActive": DisplayProfileService.nightLightActive,
                "caffeineActive": DisplayProfileService.caffeineActive,
                "nightLightTemperature": DisplayProfileService.nightLightTemperature,
                "keyboardLayout": HyprlandService.keyboardLayout,
                "wpAutoShuffle": HyprlandService.wpAutoShuffle,
                "wpShuffleInterval": HyprlandService.wpShuffleInterval,
                "wpEnableTransitions": HyprlandService.wpEnableTransitions,
                "wpTransitionType": HyprlandService.wpTransitionType,
                "wpTransitionPos": HyprlandService.wpTransitionPos,
                "wpTransitionStep": HyprlandService.wpTransitionStep,
                "wpTransitionFps": HyprlandService.wpTransitionFps,
                "wpTransitionAngle": HyprlandService.wpTransitionAngle,
                "wpResizeMode": HyprlandService.wpResizeMode,
                "wpCropGravity": HyprlandService.wpCropGravity,
                "micMuted": AudioService.micMuted,
                "micVolume": AudioService.micVolume,
                "quoteCategory": settingsService.quoteCategory,
                "fontFamily": settingsService.fontFamily,
                "fontScale": settingsService.fontScale,
                "hyprScale": settingsService.hyprScale,
                "clock24h": settingsService.clock24h,
                "clockSeconds": settingsService.clockSeconds,
                "clockShowDate": settingsService.clockShowDate,
                "cursorTheme": settingsService.cursorTheme,
                "cursorSize": settingsService.cursorSize,
                "barStyle": settingsService.barStyle,
                "islandRightMode": settingsService.islandRightMode,
                "islandShowWorkspaces": settingsService.islandShowWorkspaces,
                "islandShowTray": settingsService.islandShowTray,
                "islandSinglePill": settingsService.islandSinglePill,
                "numberOfWorkspaces": settingsService.numberOfWorkspaces,
                "centerPet": settingsService.centerPet,
                "centerWeather": settingsService.centerWeather,
                "centerScroll": settingsService.centerScroll
            };
            // auchlinux: no SDDM copy in /var/tmp (the login screen isn't eclipse's here)
            settingsSaver.running = false;
            settingsSaver.command = ["sh", "-c", "umask 077 && mkdir -p ~/.cache/auch/eclipse && cat << 'EOF' > ~/.cache/auch/eclipse/settings_prefs.json.tmp
" + JSON.stringify(data) + "
EOF
mv -f ~/.cache/auch/eclipse/settings_prefs.json.tmp ~/.cache/auch/eclipse/settings_prefs.json
chmod 600 ~/.cache/auch/eclipse/settings_prefs.json"];
            settingsSaver.running = true;
        }
    }

    Process {
        id: settingsLoader

        command: ["cat", Quickshell.env("HOME") + "/.cache/auch/eclipse/settings_prefs.json"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                let raw = settingsOutput.text ? settingsOutput.text.trim() : "";
                if (raw.length > 0) {
                    try {
                        let prefs = JSON.parse(raw);
                        // auchlinux: the power profile that's on now (the other
                        // styles change it too), not the one saved last here
                        SystemInfoService.adoptProfile();
                        if (prefs.performanceInterval !== undefined)
                            SystemInfoService.performanceInterval = prefs.performanceInterval;

                        if (prefs.packageManagerChecksEnabled !== undefined)
                            UpdateService.packageManagerChecksEnabled = prefs.packageManagerChecksEnabled;

                        if (prefs.packageManagerCheckInterval !== undefined)
                            UpdateService.packageManagerCheckInterval = prefs.packageManagerCheckInterval;

                        if (prefs.animationSpeedFactor !== undefined)
                            HyprlandService.animationSpeedFactor = prefs.animationSpeedFactor;

                        if (prefs.githubUsername !== undefined)
                            settingsService.githubUsername = prefs.githubUsername;

                        if (prefs.githubToken !== undefined)
                            settingsService.githubToken = prefs.githubToken;

                        if (prefs.musicPlayer !== undefined)
                            settingsService.musicPlayer = prefs.musicPlayer;

                        if (prefs.musicPlayerCommand !== undefined)
                            settingsService.musicPlayerCommand = prefs.musicPlayerCommand;

                        // auchlinux: the night light's on or off is the desktop's
                        // (DisplayProfileService asks nightlight.sh), not the saved one

                        if (prefs.caffeineActive !== undefined)
                            DisplayProfileService.caffeineActive = prefs.caffeineActive;

                        if (prefs.nightLightTemperature !== undefined)
                            DisplayProfileService.nightLightTemperature = prefs.nightLightTemperature;

                        if (prefs.keyboardLayout !== undefined)
                            HyprlandService.keyboardLayout = prefs.keyboardLayout;

                        if (prefs.enabledKbLayouts !== undefined)
                            settingsService.enabledKbLayouts = prefs.enabledKbLayouts;

                        if (prefs.wpAutoShuffle !== undefined)
                            HyprlandService.wpAutoShuffle = prefs.wpAutoShuffle;

                        if (prefs.wpShuffleInterval !== undefined)
                            HyprlandService.wpShuffleInterval = prefs.wpShuffleInterval;

                        if (prefs.wpEnableTransitions !== undefined)
                            HyprlandService.wpEnableTransitions = prefs.wpEnableTransitions;

                        if (prefs.wpTransitionType !== undefined)
                            HyprlandService.wpTransitionType = prefs.wpTransitionType;

                        if (prefs.wpTransitionPos !== undefined)
                            HyprlandService.wpTransitionPos = prefs.wpTransitionPos;

                        if (prefs.wpTransitionStep !== undefined)
                            HyprlandService.wpTransitionStep = prefs.wpTransitionStep;

                        if (prefs.wpTransitionFps !== undefined)
                            HyprlandService.wpTransitionFps = prefs.wpTransitionFps;

                        if (prefs.wpTransitionAngle !== undefined)
                            HyprlandService.wpTransitionAngle = prefs.wpTransitionAngle;

                        if (prefs.wpResizeMode !== undefined)
                            HyprlandService.wpResizeMode = prefs.wpResizeMode;

                        if (prefs.wpCropGravity !== undefined)
                            HyprlandService.wpCropGravity = prefs.wpCropGravity;

                        if (prefs.micVolume !== undefined && AudioService.hasPhysicalMic)
                            AudioService.setMicVolume(prefs.micVolume);

                        if (prefs.micMuted !== undefined && AudioService.hasPhysicalMic)
                            AudioService.setMicMuted(prefs.micMuted);

                        if (prefs.quoteCategory !== undefined)
                            settingsService.quoteCategory = prefs.quoteCategory;

                        if (prefs.fontFamily !== undefined)
                            settingsService.fontFamily = prefs.fontFamily;

                        if (prefs.fontScale !== undefined)
                            settingsService.fontScale = prefs.fontScale;

                        if (prefs.hyprScale !== undefined) {
                            settingsService.hyprScale = prefs.hyprScale;
                            // auchlinux: not applied again at start: the
                            // monitors' scales are Settings → Display's (monitor.lua)
                        }
                        if (prefs.clock24h !== undefined)
                            settingsService.clock24h = prefs.clock24h;

                        if (prefs.clockSeconds !== undefined)
                            settingsService.clockSeconds = prefs.clockSeconds;

                        if (prefs.clockShowDate !== undefined)
                            settingsService.clockShowDate = prefs.clockShowDate;

                        if (prefs.cursorTheme !== undefined)
                            settingsService.cursorTheme = prefs.cursorTheme;

                        if (prefs.cursorSize !== undefined)
                            settingsService.cursorSize = prefs.cursorSize;

                        if (prefs.barStyle !== undefined) {
                            if (prefs.barStyle === "island")
                                settingsService.barStyle = "island";
                            else
                                settingsService.barStyle = "convex";
                        }
                        if (prefs.islandRightMode !== undefined)
                            settingsService.islandRightMode = prefs.islandRightMode;

                        if (prefs.islandShowWorkspaces !== undefined)
                            settingsService.islandShowWorkspaces = prefs.islandShowWorkspaces;

                        if (prefs.islandShowTray !== undefined)
                            settingsService.islandShowTray = prefs.islandShowTray;

                        if (prefs.islandSinglePill !== undefined)
                            settingsService.islandSinglePill = prefs.islandSinglePill;

                        if (prefs.numberOfWorkspaces !== undefined)
                            settingsService.numberOfWorkspaces = prefs.numberOfWorkspaces;

                        if (prefs.centerPet !== undefined)
                            settingsService.centerPet = prefs.centerPet;

                        if (prefs.centerWeather !== undefined)
                            settingsService.centerWeather = prefs.centerWeather;

                        if (prefs.centerScroll !== undefined)
                            settingsService.centerScroll = prefs.centerScroll;

                    } catch (e) {
                        console.error("Error loading settings: " + e);
                        SystemInfoService.adoptProfile();
                    }
                } else {
                    SystemInfoService.adoptProfile();
                    settingsService.saveSettings();
                }
            } else {
                SystemInfoService.adoptProfile();
                settingsService.saveSettings();
            }
            settingsService.settingsLoaded = true;
            settingsService.adoptDesktopCursor();
            HyprlandService.triggerStartupTimer();
        }

        stdout: StdioCollector {
            id: settingsOutput
        }

    }

    Process {
        id: settingsSaver
    }

    // the desktop's cursor theme and size, shown in Settings → Mouse
    Process {
        id: desktopCursorProc

        command: ["sh", "-c", "gsettings get org.gnome.desktop.interface cursor-theme; gsettings get org.gnome.desktop.interface cursor-size"]

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").map((l) => l.replace(/'/g, "").trim());
                settingsService._adopting = true;
                if (lines[0])
                    settingsService.cursorTheme = lines[0];
                const n = parseInt(lines[1]);
                if (n > 0)
                    settingsService.cursorSize = n;
                settingsService._adopting = false;
            }
        }

    }

    Process {
        id: applyCursorProc
    }

    Process {
        id: applyFontProc
    }

}
