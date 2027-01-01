import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services

// auchlinux: Settings' Mouse, Window, Effects, Input and System pages
QtObject {
    component MouseSettings: Ui.AppContainer {
        id: root

        property var availableCursors: []

        Process {
            id: fetchCursorsProc

            command: ["sh", "-c", "find /usr/share/icons ~/.local/share/icons ~/.icons -type d -name 'cursors' 2>/dev/null | awk -F'/' '{print $(NF-1)}' | sort -u"]
            Component.onCompleted: running = true

            stdout: SplitParser {
                onRead: (data) => {
                    if (data) {
                        let lines = data.split('\n').map((x) => {
                            return x.trim();
                        }).filter((x) => {
                            return x !== "";
                        });
                        let arr = root.availableCursors.slice();
                        let changed = false;
                        lines.forEach((l) => {
                            if (arr.indexOf(l) === -1) {
                                arr.push(l);
                                changed = true;
                            }
                        });
                        if (arr.indexOf(SettingsService.cursorTheme) === -1 && SettingsService.cursorTheme) {
                            arr.unshift(SettingsService.cursorTheme);
                            changed = true;
                        }
                        if (changed)
                            root.availableCursors = arr;

                    }
                }
            }

        }

        Ui.AppGroup {
            title: "Pointer & DPI"
            icon: "cursor"

            Form.SettingSpinBox {
                label: "Pointer Sensitivity (DPI Speed)"
                description: "Relative speed of the mouse pointer (-1.0 slow to 1.0 fast)"
                from: -1
                to: 1
                stepSize: 0.05
                value: HyprlandService.mouseSensitivity
                defaultValue: 0
                decimals: 2
                onMoved: (val) => {
                    HyprlandService.mouseSensitivity = Number(val.toFixed(2));
                }
            }

            Form.SettingSegmented {
                label: "Acceleration Profile"
                description: "Flat disables acceleration for consistent 1:1 hardware tracking"
                model: [{
                    "text": "Flat (Raw 1:1)",
                    "value": "flat"
                }, {
                    "text": "Adaptive",
                    "value": "adaptive"
                }]
                currentValue: HyprlandService.mouseAccelProfile === "flat" ? "flat" : "adaptive"
                onActivated: (val) => {
                    HyprlandService.mouseAccelProfile = val;
                }
            }

            Form.SettingToggle {
                id: leftHandedToggle

                label: "Left-Handed Mouse"
                description: "Swap primary left and right click buttons"
                checked: HyprlandService.mouseLeftHanded
                onCheckedChanged: {
                    if (checked !== HyprlandService.mouseLeftHanded)
                        HyprlandService.mouseLeftHanded = checked;

                }

                Binding {
                    target: leftHandedToggle
                    property: "checked"
                    value: HyprlandService.mouseLeftHanded
                }

            }

        }

        Ui.AppGroup {
            title: "Scrolling & Navigation"
            icon: "reload"

            Form.SettingToggle {
                id: naturalScrollToggle

                label: "Natural Scrolling"
                description: "Invert scroll wheel direction"
                checked: HyprlandService.mouseNaturalScroll
                onCheckedChanged: {
                    if (checked !== HyprlandService.mouseNaturalScroll)
                        HyprlandService.mouseNaturalScroll = checked;

                }

                Binding {
                    target: naturalScrollToggle
                    property: "checked"
                    value: HyprlandService.mouseNaturalScroll
                }

            }

            Form.SettingSpinBox {
                label: "Scroll Speed Factor"
                description: "Multiplier for mouse scroll wheel velocity"
                from: 0.2
                to: 3
                stepSize: 0.1
                defaultValue: 1
                suffix: "x"
                decimals: 1
                value: HyprlandService.mouseScrollFactor
                onMoved: (val) => {
                    HyprlandService.mouseScrollFactor = Number(val.toFixed(1));
                }
            }

        }

        Ui.AppGroup {
            title: "Cursor & Focus"
            icon: "cursor"

            Form.ThemedSelect {
                id: cursorSelect

                function updateSelection() {
                    for (let i = 0; i < root.availableCursors.length; i++) {
                        if (root.availableCursors[i] === SettingsService.cursorTheme) {
                            cursorSelect.currentIndex = i;
                            return ;
                        }
                    }
                }

                label: "Cursor Theme"
                description: "System-wide mouse pointer theme"
                comboWidth: 260
                searchable: true
                model: root.availableCursors
                Component.onCompleted: updateSelection()
                onModelChanged: updateSelection()
                onActivated: (index) => {
                    let newTheme = model[index];
                    if (SettingsService.cursorTheme !== newTheme)
                        SettingsService.cursorTheme = newTheme;

                }

                Connections {
                    function onCursorThemeChanged() {
                        cursorSelect.updateSelection();
                    }

                    target: SettingsService
                }

            }

            Form.SettingSegmented {
                label: "Cursor Size"
                description: "Size of the mouse cursor in pixels"
                model: [{
                    "text": "24",
                    "value": 24
                }, {
                    "text": "32",
                    "value": 32
                }, {
                    "text": "48",
                    "value": 48
                }, {
                    "text": "64",
                    "value": 64
                }]
                currentValue: SettingsService.cursorSize
                onActivated: (value) => {
                    SettingsService.cursorSize = value;
                }
            }

            Form.SettingSpinBox {
                label: "Hide Cursor Timeout"
                description: "Seconds before idle cursor disappears (0 to keep visible)"
                from: 0
                to: 60
                stepSize: 1
                decimals: 0
                allowOff: true
                offText: "Never"
                suffix: "s"
                value: HyprlandService.cursorInactiveTimeout
                defaultValue: 5
                onMoved: (val) => {
                    HyprlandService.cursorInactiveTimeout = Math.round(val);
                }
            }

            Form.SettingSegmented {
                label: "Window Focus Behavior"
                description: "Whether window focus follows cursor movement or requires click"
                model: [{
                    "text": "Follow Mouse",
                    "value": 1
                }, {
                    "text": "Click to Focus",
                    "value": 0
                }]
                currentValue: HyprlandService.mouseFollowMouse
                onActivated: (val) => {
                    HyprlandService.mouseFollowMouse = val;
                }
            }

        }

        Ui.AppGroup {
            title: "Touchpad"
            icon: "touchpad"

            Form.SettingToggle {
                id: tapToClickToggle

                label: "Tap to Click"
                description: "Tap the surface with one finger to click"
                checked: HyprlandService.touchpadTapToClick
                onCheckedChanged: {
                    if (checked !== HyprlandService.touchpadTapToClick)
                        HyprlandService.touchpadTapToClick = checked;

                }

                Binding {
                    target: tapToClickToggle
                    property: "checked"
                    value: HyprlandService.touchpadTapToClick
                }

            }

            Form.SettingToggle {
                id: touchpadNaturalScrollToggle

                label: "Touchpad Natural Scroll"
                description: "Two-finger scrolling moves content in finger direction"
                checked: HyprlandService.touchpadNaturalScroll
                onCheckedChanged: {
                    if (checked !== HyprlandService.touchpadNaturalScroll)
                        HyprlandService.touchpadNaturalScroll = checked;

                }

                Binding {
                    target: touchpadNaturalScrollToggle
                    property: "checked"
                    value: HyprlandService.touchpadNaturalScroll
                }

            }

            Form.SettingToggle {
                id: disableWhileTypingToggle

                label: "Disable While Typing"
                description: "Prevent accidental touchpad clicks while typing on keyboard"
                checked: HyprlandService.touchpadDisableWhileTyping
                onCheckedChanged: {
                    if (checked !== HyprlandService.touchpadDisableWhileTyping)
                        HyprlandService.touchpadDisableWhileTyping = checked;

                }

                Binding {
                    target: disableWhileTypingToggle
                    property: "checked"
                    value: HyprlandService.touchpadDisableWhileTyping
                }

            }

        }
    }

    component WindowSettings: Ui.AppContainer {
        id: windowRoot

        property var monitors: []
        // monitor modes and scales go through auch's display.sh, which monitor.lua reads
        readonly property string display: Quickshell.shellDir + "/../hypr/scripts/system/display.sh"

        function refreshMonitors() {
            if (!monitorsProc.running)
                monitorsProc.running = true;

        }

        function monitorModeLabel(mode) {
            let clean = mode.replace("Hz", "");
            let parts = clean.split("@");
            let resolution = parts[0].split("x").join(" × ");
            if (parts.length < 2)
                return resolution;

            let refresh = parseFloat(parts[1]);
            return resolution + " · " + (isNaN(refresh) ? parts[1] : Math.round(refresh) + " Hz");
        }

        function parseMonitors(text) {
            try {
                let list = JSON.parse(text);
                if (!Array.isArray(list))
                    return ;

                let parsed = [];
                for (let i = 0; i < list.length; i++) {
                    let monitor = list[i];
                    if (monitor.disabled)
                        continue;

                    let rawModes = monitor.availableModes || [];
                    let currentWidth = monitor.width + "x" + monitor.height;
                    let currentIndex = 0;
                    for (let j = 0; j < rawModes.length; j++) {
                        let parts = rawModes[j].replace("Hz", "").split("@");
                        if (parts[0] !== currentWidth)
                            continue;

                        if (parts.length < 2 || Math.abs(parseFloat(parts[1]) - monitor.refreshRate) < 0.5) {
                            currentIndex = j;
                            break;
                        }
                    }
                    parsed.push({
                        "name": monitor.name,
                        "description": monitor.description || "",
                        "rawModes": rawModes,
                        "modes": rawModes.map(windowRoot.monitorModeLabel),
                        "currentIndex": currentIndex,
                        "scale": monitor.scale
                    });
                }
                windowRoot.monitors = parsed;
            } catch (e) {
                console.error("Could not parse hyprctl monitors: " + e);
            }
        }

        Component.onCompleted: refreshMonitors()

        Ui.AppGroup {
            title: "Monitors"
            icon: "monitor"

            Ui.ThemedText {
                visible: windowRoot.monitors.length === 0
                text: "No active monitors detected."
                customSize: Constants.sizeXs + 3
                color: Theme.muted
            }

            Repeater {
                model: windowRoot.monitors

                delegate: Form.ThemedSelect {
                    label: modelData.name
                    description: modelData.description !== "" ? modelData.description : "Resolution and refresh rate"
                    comboWidth: 260
                    model: modelData.modes
                    currentIndex: modelData.currentIndex
                    onActivated: (index) => {
                        let mode = modelData.rawModes[index];
                        monitorApplyProc.command = [windowRoot.display, "mode", modelData.name, mode.replace("Hz", "")];
                        monitorApplyProc.running = false;
                        monitorApplyProc.running = true;
                    }
                }

            }

        }

        Ui.AppGroup {
            title: "Display Scaling"
            icon: "monitor"

            // each monitor's own scale, saved by display.sh (Settings → Display in the auch shell too)
            Repeater {
                model: windowRoot.monitors

                delegate: Form.SettingSegmented {
                    label: modelData.name
                    description: "Wayland display scaling"
                    model: [{
                        "text": "100%",
                        "value": 1
                    }, {
                        "text": "125%",
                        "value": 1.25
                    }, {
                        "text": "150%",
                        "value": 1.5
                    }, {
                        "text": "200%",
                        "value": 2
                    }]
                    currentValue: modelData.scale
                    onActivated: (value) => {
                        monitorApplyProc.command = [windowRoot.display, "scale", modelData.name, "" + value];
                        monitorApplyProc.running = false;
                        monitorApplyProc.running = true;
                    }
                }

            }

        }

        Ui.AppGroup {
            title: "Window Geometry & Tiling"
            icon: "window"

            Form.SettingSpinBox {
                label: "Window Rounding"
                from: 0
                to: 40
                stepSize: 1
                value: HyprlandService.hyprRounding
                defaultValue: 32
                suffix: "px"
                onMoved: (val) => {
                    HyprlandService.hyprRounding = Math.round(val);
                }
            }

            Form.SettingSpinBox {
                label: "Gaps In"
                description: "Modifying this may break the Convex Style layout"
                from: 0
                to: 20
                stepSize: 1
                value: HyprlandService.hyprGapsIn
                defaultValue: 4
                suffix: "px"
                onMoved: (val) => {
                    HyprlandService.hyprGapsIn = Math.round(val);
                }
            }

            Form.SettingSpinBox {
                label: "Gaps Out"
                description: "Modifying this may break the Convex Style layout"
                from: 0
                to: 40
                stepSize: 1
                value: HyprlandService.hyprGapsOut
                defaultValue: Constants.sizeXs
                suffix: "px"
                onMoved: (val) => {
                    HyprlandService.hyprGapsOut = Math.round(val);
                }
            }

            Form.SettingSpinBox {
                label: "Border Size"
                from: 0
                to: 10
                stepSize: 1
                value: HyprlandService.hyprBorderSize
                defaultValue: 2
                suffix: "px"
                onMoved: (val) => {
                    HyprlandService.hyprBorderSize = Math.round(val);
                }
            }

        }

        Process {
            id: monitorsProc

            command: ["hyprctl", "monitors", "-j"]
            onExited: (code) => {
                if (code === 0)
                    windowRoot.parseMonitors(monitorsStdout.text);

            }

            stdout: StdioCollector {
                id: monitorsStdout
            }

        }

        Process {
            id: monitorApplyProc

            onExited: (code) => {
                if (code === 0)
                    windowRoot.refreshMonitors();

            }
        }
    }

    component EffectsSettings: Ui.AppContainer {
        id: root

        Ui.AppGroup {
            title: "Animations"
            icon: "sparkles"

            Form.SettingSpinBox {
                label: "Global Animation Speed"
                description: "Control UI transition and fade speed"
                from: 0
                to: 2
                stepSize: 0.1
                value: HyprlandService.enableAnimations ? HyprlandService.animationSpeedFactor : 0
                suffix: "x"
                decimals: 1
                allowOff: true
                offText: "Off"
                onMoved: (val) => {
                    if (val <= 0.001) {
                        HyprlandService.enableAnimations = false;
                    } else {
                        if (!HyprlandService.enableAnimations)
                            HyprlandService.enableAnimations = true;

                        HyprlandService.animationSpeedFactor = Number(val.toFixed(1));
                    }
                }
            }

        }

        Ui.AppGroup {
            title: "Compositor Effects"
            icon: "hyprland"

            Form.SettingSpinBox {
                label: "Global Opacity"
                description: "Transparency of windows and shell"
                from: 50
                to: 100
                stepSize: 5
                value: HyprlandService.hyprActiveOpacity
                defaultValue: 100
                suffix: "%"
                onMoved: (val) => {
                    let intVal = Math.round(val);
                    HyprlandService.hyprActiveOpacity = intVal;
                    HyprlandService.hyprInactiveOpacity = intVal;
                    HyprlandService.applyHyprlandSettings();
                    Theme.bgOpacity = intVal / 100;
                    Theme.saveScheme();
                }
            }

            Form.SettingToggle {
                id: blurToggle

                label: "Enable Window & Panel Blur"
                description: "Off by default: blurring the shell surfaces costs frame time on integrated GPUs"
                onCheckedChanged: {
                    if (checked !== HyprlandService.hyprBlur)
                        HyprlandService.hyprBlur = checked;

                }

                Binding on checked {
                    value: HyprlandService.hyprBlur
                }

            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeMd
                enabled: HyprlandService.hyprBlur
                opacity: enabled ? 1 : 0.5

                Form.SettingSpinBox {
                    label: "Blur Size"
                    from: 1
                    to: 15
                    stepSize: 1
                    value: HyprlandService.hyprBlurSize
                    defaultValue: 6
                    onMoved: (val) => {
                        HyprlandService.hyprBlurSize = Math.round(val);
                    }
                }

                Form.SettingSpinBox {
                    label: "Blur Passes"
                    from: 1
                    to: 10
                    stepSize: 1
                    value: HyprlandService.hyprBlurPasses
                    defaultValue: 4
                    onMoved: (val) => {
                        HyprlandService.hyprBlurPasses = Math.round(val);
                    }
                }

            }

            Form.SettingToggle {
                id: shadowToggle

                label: "Enable Window & Shell Shadows"
                onCheckedChanged: {
                    if (checked !== HyprlandService.hyprShadow)
                        HyprlandService.hyprShadow = checked;

                }

                Binding on checked {
                    value: HyprlandService.hyprShadow
                }

            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeMd
                enabled: HyprlandService.hyprShadow
                opacity: enabled ? 1 : 0.5

                Form.SettingSpinBox {
                    label: "Shadow Range"
                    from: 1
                    to: 60
                    stepSize: 1
                    value: HyprlandService.hyprShadowRange
                    defaultValue: 20
                    suffix: "px"
                    onMoved: (val) => {
                        HyprlandService.hyprShadowRange = Math.round(val);
                    }
                }

                Form.SettingSpinBox {
                    label: "Shadow Render Power"
                    from: 1
                    to: 4
                    stepSize: 1
                    value: HyprlandService.hyprShadowRenderPower
                    defaultValue: 2
                    onMoved: (val) => {
                        HyprlandService.hyprShadowRenderPower = Math.round(val);
                    }
                }

            }

        }
    }

    component InputAndClipboardSettings: Ui.AppContainer {
        id: root

        readonly property var layoutDefinitions: [
            { code: "us", name: "English (US)" },
            { code: "gb", name: "English (UK)" },
            { code: "latam", name: "Spanish (LatAm)" },
            { code: "es", name: "Spanish (ES)" },
            { code: "ara", name: "Arabic" },
            { code: "fr", name: "French (AZERTY)" },
            { code: "ca", name: "French (Canada)" },
            { code: "de", name: "German (QWERTZ)" },
            { code: "it", name: "Italian" },
            { code: "pt", name: "Portuguese" },
            { code: "br", name: "Portuguese (Brazil)" },
            { code: "ru", name: "Russian" },
            { code: "ua", name: "Ukrainian" },
            { code: "tr", name: "Turkish" },
            { code: "se", name: "Swedish" },
            { code: "no", name: "Norwegian" },
            { code: "dk", name: "Danish" },
            { code: "fi", name: "Finnish" },
            { code: "cz", name: "Czech" },
            { code: "gr", name: "Greek" },
            { code: "il", name: "Hebrew" }
        ]

        readonly property var layoutNameMap: {
            let map = {};
            for (let i = 0; i < layoutDefinitions.length; i++) {
                map[layoutDefinitions[i].code] = layoutDefinitions[i].name;
            }
            return map;
        }

        Ui.AppGroup {
            title: "Keyboard Layouts"
            icon: "keyboard"
            showDividers: false
            // Each row draws its own divider, so the gap between rows matches the
            // gap around the divider instead of the default 24px rhythm.
            contentSpacing: Constants.sizeSm

            Repeater {
                model: SettingsService.enabledKbLayouts

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Constants.sizeSm

                    Form.SettingRowTemplate {
                        label: root.layoutNameMap[modelData] || modelData
                        description: index === 0 ? "Primary Layout" : ("Layout " + (index + 1))

                        Ui.SvgIconButton {
                            icon: "trash"
                            visible: SettingsService.enabledKbLayouts.length > 1
                            onClicked: {
                                let layouts = [...SettingsService.enabledKbLayouts];
                                let idx = layouts.indexOf(modelData);
                                if (idx !== -1) {
                                    layouts.splice(idx, 1);
                                    SettingsService.enabledKbLayouts = layouts;
                                }
                            }
                        }
                    }

                    Ui.Divider {
                        Layout.fillWidth: true
                        visible: true
                    }
                }
            }

            Form.ThemedSelect {
                label: "Add Layout"
                description: "Select a language to add"
                searchable: true
                comboWidth: 200
                model: ["None"].concat(root.layoutDefinitions.map(d => d.name))
                currentIndex: 0
                onActivated: (index) => {
                    if (index === 0) return;

                    let code = root.layoutDefinitions[index - 1].code;
                    if (SettingsService.enabledKbLayouts.indexOf(code) === -1) {
                        let layouts = [...SettingsService.enabledKbLayouts];
                        layouts.push(code);
                        SettingsService.enabledKbLayouts = layouts;
                    }

                    currentIndex = Qt.binding(() => 0);
                }
            }
        }
    }

    component SystemInfo: Ui.AppContainer {
        id: root

        property string osName: SystemStats.osName
        property string hostModel: SystemStats.hostModel
        property string kernel: SystemStats.kernel
        property string hostname: SystemStats.hostname
        property string username: SystemStats.username
        property string shell: SystemStats.shell
        property string wm: SystemStats.wm
        property string packages: SystemStats.packages
        property string display: SystemStats.display
        property string cpuModel: SystemStats.cpuModel
        property string cpuCores: SystemStats.cpuCores
        property string memTotal: SystemStats.memTotal
        property string diskTotal: SystemStats.diskTotal
        property string gpuName: SystemStats.gpuName

        // System Overview Hero Card
        Ui.Card {
            Layout.fillWidth: true
            contentPadding: Constants.sizeLg
            cardRadius: Constants.sizeSm
            useBorder: true

            RowLayout {
                spacing: Constants.sizeLg

                Ui.AnimatedEclipse {
                    iconSize: Constants.size5Xl
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Constants.size2Xs

                    Ui.ThemedText {
                        text: root.username + "@" + root.hostname
                        font.weight: Font.Bold
                        customSize: Constants.sizeMd
                        color: Theme.fg
                    }

                    Ui.ThemedText {
                        text: root.osName + (root.kernel !== "" ? (" (" + root.kernel + ")") : "")
                        customSize: Constants.sizeSm
                        color: Theme.muted
                    }

                }

            }

        }

        Ui.AppGroup {
            title: "System Information"
            icon: "info"

            Ui.InfoRow {
                label: "Eclipse"
                value: "v" + Constants.appVersion
            }

            Ui.InfoRow {
                label: "Host Model"
                value: root.hostModel
                visible: root.hostModel !== ""
            }

            Ui.InfoRow {
                label: "OS"
                value: root.osName
            }

            Ui.InfoRow {
                label: "Kernel"
                value: root.kernel
            }

            Ui.InfoRow {
                label: "Desktop / WM"
                value: root.wm
            }

            Ui.InfoRow {
                label: "Shell"
                value: root.shell
            }

            Ui.InfoRow {
                label: "Packages"
                value: root.packages
            }

            Ui.InfoRow {
                label: "Display"
                value: root.display
            }

        }

        Ui.AppGroup {
            title: "Hardware Specifications"
            icon: "cpu"

            Ui.InfoRow {
                label: "Processor"
                value: root.cpuModel
            }

            Ui.InfoRow {
                label: "Cores & Threads"
                value: root.cpuCores
            }

            Ui.InfoRow {
                label: "Installed Memory"
                value: root.memTotal
            }

            Ui.InfoRow {
                label: "Storage (/)"
                value: root.diskTotal
            }

            Ui.InfoRow {
                label: "Graphics"
                value: root.gpuName
                visible: root.gpuName !== "" && root.gpuName !== "None"
            }

        }

        Ui.AppGroup {
            title: "System Updates"
            icon: "update"

            Form.SettingToggle {
                label: "Auto-check System Updates"
                checked: UpdateService.packageManagerChecksEnabled
                onCheckedChanged: UpdateService.packageManagerChecksEnabled = checked
            }

            Form.ThemedSelect {
                enabled: UpdateService.packageManagerChecksEnabled
                opacity: enabled ? 1 : 0.5
                label: "Check Interval"
                description: "Frequency of update checks"
                model: ["1 hour", "6 hours", "12 hours", "24 hours"]
                currentIndex: {
                    let val = UpdateService.packageManagerCheckInterval;
                    if (val === 3.6e+06)
                        return 0;

                    if (val === 2.16e+07)
                        return 1;

                    if (val === 4.32e+07)
                        return 2;

                    if (val === 8.64e+07)
                        return 3;

                    return 3;
                }
                onActivated: (index) => {
                    let intervals = [3.6e+06, 2.16e+07, 4.32e+07, 8.64e+07];
                    UpdateService.packageManagerCheckInterval = intervals[index];
                }
            }

        }
    }
}
