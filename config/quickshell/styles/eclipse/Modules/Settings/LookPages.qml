import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services

// auchlinux: Settings' Bar, Personalization and Integrations pages
QtObject {
    component BarSettings: Ui.AppContainer {
        id: barSettingsRoot

        Ui.AppGroup {
            title: "Bar Style"
            icon: "bar"

            Form.SettingSegmented {
                label: "Style"
                description: "Choose between Convex or Island"
                model: [{
                    "text": "Convex",
                    "value": "convex"
                }, {
                    "text": "Island",
                    "value": "island"
                }]
                currentValue: SettingsService.barStyle
                onActivated: (value) => {
                    SettingsService.barStyle = value;
                }
            }

        }

        // ISLAND MODE WIDGETS
        Ui.AppGroup {
            title: "Island Bar Widgets"
            icon: "widgets"
            visible: SettingsService.barIslandMode

            Form.SettingToggle {
                label: "Single Island"
                description: "Show only the center pill with the star, clock and music cava. Workspaces and tray are hidden."
                checked: SettingsService.islandSinglePill
                onCheckedChanged: {
                    SettingsService.islandSinglePill = checked;
                }
            }

            Form.SettingSegmented {
                label: "Right Circular Island"
                description: "Choose what to display in the right circular island (Music cover or Control Center)"
                visible: !SettingsService.islandSinglePill
                model: [{
                    "text": "Auto (Music or Tune)",
                    "value": "auto"
                }, {
                    "text": "Always Music",
                    "value": "music"
                }, {
                    "text": "Always Control Center",
                    "value": "control_center"
                }]
                currentValue: SettingsService.islandRightMode
                onActivated: (value) => {
                    SettingsService.islandRightMode = value;
                }
            }

            Form.SettingToggle {
                label: "Show Workspaces"
                description: "Display interactive workspace indicators in the left island"
                visible: !SettingsService.islandSinglePill
                checked: SettingsService.islandShowWorkspaces
                onCheckedChanged: {
                    SettingsService.islandShowWorkspaces = checked;
                }
            }

            Form.SettingToggle {
                label: "Show System Tray"
                description: "Display system tray icons in the right island"
                visible: !SettingsService.islandSinglePill
                checked: SettingsService.islandShowTray
                onCheckedChanged: {
                    SettingsService.islandShowTray = checked;
                }
            }

        }

        Ui.AppGroup {
            title: "Clock Format"
            icon: "clock"

            Form.SettingToggle {
                label: "24-Hour Time"
                description: "Use 24-hour time format instead of 12-hour AM/PM"
                checked: SettingsService.clock24h
                onCheckedChanged: {
                    SettingsService.clock24h = checked;
                }
            }

            Form.SettingToggle {
                label: "Show Seconds"
                description: "Display seconds on the main clock"
                checked: SettingsService.clockSeconds
                onCheckedChanged: {
                    SettingsService.clockSeconds = checked;
                }
            }

            Form.SettingToggle {
                label: "Show Date"
                description: "Display the current date next to the clock"
                checked: SettingsService.clockShowDate
                onCheckedChanged: {
                    SettingsService.clockShowDate = checked;
                }
            }

        }

        // auchlinux: what's around the clock (Modules/Bar/Components/Center*.qml)
        Ui.AppGroup {
            title: "Centre"
            icon: "widgets"

            Form.SettingToggle {
                label: "The pet"
                description: "The desktop's pet before the time; click to pat, right-click to feed"
                checked: SettingsService.centerPet
                onCheckedChanged: {
                    SettingsService.centerPet = checked;
                }
            }

            Form.SettingToggle {
                label: "Weather"
                description: "The temperature after the date; click it for the sky and place"
                checked: SettingsService.centerWeather
                onCheckedChanged: {
                    SettingsService.centerWeather = checked;
                }
            }

            Form.SettingToggle {
                label: "Scroll"
                description: "On the time: workspaces. On the music: volume"
                checked: SettingsService.centerScroll
                onCheckedChanged: {
                    SettingsService.centerScroll = checked;
                }
            }

        }

        Ui.AppGroup {
            title: "Workspaces"
            icon: "slider"

            Form.SettingSpinBox {
                label: "Number of Workspaces"
                description: "Set the total number of workspaces shown on the bar"
                value: SettingsService.numberOfWorkspaces
                from: 1
                to: 20
                stepSize: 1
                decimals: 0
                suffix: ""
                onMoved: (val) => {
                    SettingsService.numberOfWorkspaces = val;
                }
            }

        }
    }

    component PersonalizationSettings: Ui.AppContainer {
        id: appearanceRoot

        property bool showingDark: true
        property var availableFonts: ["Geist"]
        property string currentFontName: SettingsService.fontFamily || "Geist"
        property int currentFontSize: Math.round(11 * SettingsService.fontScale) || 11

        function applyFont() {
            SettingsService.fontFamily = appearanceRoot.currentFontName;
            SettingsService.applyFont(appearanceRoot.currentFontName, appearanceRoot.currentFontSize);
        }

        onShowingDarkChanged: {
            darkModeToggle.checked = showingDark;
            if (!Theme.generateFromWallpaper) {
                let t = Theme.themes[0];
                let scheme = showingDark ? t.dark : t.light;
                Theme.applyScheme(scheme);
            } else {
                Theme.applyWallpaperTheme(showingDark);
            }
        }
        Component.onCompleted: {
            showingDark = Utils.isDark(Theme.bg);
            darkModeToggle.checked = showingDark;
            if (appearanceRoot.availableFonts.indexOf(appearanceRoot.currentFontName) === -1) {
                let arr = appearanceRoot.availableFonts.slice();
                arr.unshift(appearanceRoot.currentFontName);
                appearanceRoot.availableFonts = arr;
            }
        }

        Connections {
            function onBgChanged() {
                appearanceRoot.showingDark = Utils.isDark(Theme.bg);
            }

            target: Theme
        }

        Connections {
            function onFontFamilyChanged() {
                if (appearanceRoot.currentFontName !== SettingsService.fontFamily)
                    appearanceRoot.currentFontName = SettingsService.fontFamily || "Geist";

            }

            function onFontScaleChanged() {
                appearanceRoot.currentFontSize = Math.round(11 * SettingsService.fontScale) || 11;
            }

            target: SettingsService
        }

        Process {
            id: fetchFontsProc

            command: ["sh", "-c", "fc-list : family | cut -d, -f1 | sort -u"]
            Component.onCompleted: running = true

            stdout: SplitParser {
                onRead: (data) => {
                    if (data) {
                        let lines = data.split('\n').map((x) => {
                            return x.trim();
                        }).filter((x) => {
                            return x !== "";
                        });
                        let arr = appearanceRoot.availableFonts.slice();
                        let changed = false;
                        lines.forEach((l) => {
                            if (arr.indexOf(l) === -1) {
                                arr.push(l);
                                changed = true;
                            }
                        });
                        if (arr.indexOf(appearanceRoot.currentFontName) === -1) {
                            arr.unshift(appearanceRoot.currentFontName);
                            changed = true;
                        }
                        if (changed)
                            appearanceRoot.availableFonts = arr;

                    }
                }
            }

        }

        Ui.AppGroup {
            title: "Color Theme"
            icon: "color-palette"

            Form.SettingToggle {
                label: "Dynamic Colors"
                description: "Generate color scheme from current wallpaper"
                checked: Theme.generateFromWallpaper
                onCheckedChanged: {
                    if (checked !== Theme.generateFromWallpaper) {
                        Theme.generateFromWallpaper = checked;
                        if (checked) {
                            if (WallpaperManager.currentWallpaperPath !== "")
                                Theme.generateTheme(WallpaperManager.currentWallpaperPath);

                        } else {
                            let t = Theme.themes[0];
                            let baseName = Theme.currentScheme.replace(" Light", "");
                            for (let i = 0; i < Theme.themes.length; i++) {
                                if (Theme.themes[i].name === baseName) {
                                    t = Theme.themes[i];
                                    break;
                                }
                            }
                            let scheme = appearanceRoot.showingDark ? t.dark : t.light;
                            Theme.applyScheme(scheme);
                        }
                    }
                }
            }

            Form.ThemedSelect {
                label: "Static Theme"
                description: "Color scheme when dynamic colors are off"
                enabled: !Theme.generateFromWallpaper
                opacity: enabled ? 1 : 0.5
                model: {
                    let m = [];
                    for (let i = 0; i < Theme.themes.length; i++) {
                        m.push(Theme.themes[i].name);
                    }
                    return m;
                }
                currentIndex: {
                    let baseName = Theme.currentScheme.replace(" Light", "");
                    let idx = -1;
                    for (let i = 0; i < Theme.themes.length; i++) {
                        if (Theme.themes[i].name === baseName) {
                            idx = i;
                            break;
                        }
                    }
                    return idx !== -1 ? idx : 0;
                }
                onActivated: (index) => {
                    let t = Theme.themes[index];
                    let scheme = appearanceRoot.showingDark ? t.dark : t.light;
                    Theme.applyScheme(scheme);
                }
            }

            Form.SettingToggle {
                id: darkModeToggle

                label: "Dark Mode"
                description: "Use dark variant of the selected theme"
                onCheckedChanged: {
                    if (appearanceRoot.showingDark !== checked)
                        appearanceRoot.showingDark = checked;

                }
            }

        }

        Ui.AppGroup {
            title: "System Fonts"
            icon: "font"

            Form.ThemedSelect {
                id: fontSelect

                function updateSelection() {
                    for (let i = 0; i < appearanceRoot.availableFonts.length; i++) {
                        if (appearanceRoot.availableFonts[i] === appearanceRoot.currentFontName) {
                            fontSelect.currentIndex = i;
                            return ;
                        }
                    }
                    fontSelect.currentIndex = 0;
                }

                label: "System Font"
                description: "Global font for GTK, Qt and Shell"
                comboWidth: 260
                searchable: true
                model: appearanceRoot.availableFonts
                Component.onCompleted: updateSelection()
                onModelChanged: updateSelection()
                onActivated: (index) => {
                    let newFont = model[index];
                    if (appearanceRoot.currentFontName !== newFont) {
                        appearanceRoot.currentFontName = newFont;
                        appearanceRoot.applyFont();
                    }
                }

                Connections {
                    function onCurrentFontNameChanged() {
                        fontSelect.updateSelection();
                    }

                    target: appearanceRoot
                }

            }

            Form.SettingSpinBox {
                label: "Global Font Scale"
                description: "Scales fonts across Quickshell, GTK and Qt"
                from: 0.7
                to: 2.5
                stepSize: 0.05
                value: SettingsService.fontScale
                suffix: "x"
                decimals: 2
                onMoved: (val) => {
                    let newSize = Math.round(11 * val);
                    if (appearanceRoot.currentFontSize !== newSize) {
                        appearanceRoot.currentFontSize = newSize;
                        SettingsService.fontScale = val;
                        appearanceRoot.applyFont();
                    } else {
                        SettingsService.fontScale = val;
                    }
                }
            }

        }
    }

    component IntegrationsSettings: Ui.AppContainer {
        id: root

        // auchlinux: the desktop's pictures in VS Code (hypr/scripts/look/vscode-bg.sh;
        // the same as the other styles' Settings → Apps → VS Code pictures):
        // { app, ready, back, corner, fade, pictures }
        property var vsc: ({})
        readonly property string vscScript: Quickshell.env("HOME") + "/.config/hypr/scripts/look/vscode-bg.sh"

        function vscDo(args) {
            vscJob.command = [vscScript].concat(args);
            vscJob.running = true;
        }

        Process {
            id: vscRead

            command: [root.vscScript, "--json"]
            running: true

            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        root.vsc = JSON.parse(text);
                    } catch (e) {
                    }
                }
            }

        }

        Process {
            id: vscJob

            onExited: vscRead.running = true
        }

        Ui.AppGroup {
            title: "Default Applications"
            icon: "star"

            Form.ThemedSelect {
                id: playerSelect

                function syncIndex() {
                    let current = SettingsService.musicPlayer;
                    if (!current || current === "")
                        current = "none";

                    let idx = model.indexOf(current);
                    playerSelect.currentIndex = idx !== -1 ? idx : 0;
                }

                label: "Default Music Player"
                description: "Used by media widgets"
                model: {
                    let players = ["none"];
                    for (let i = 0; i < MprisService.availablePlayers.length; i++) {
                        let p = MprisService.availablePlayers[i];
                        if (players.indexOf(p.id) === -1)
                            players.push(p.id);

                    }
                    if (SettingsService.musicPlayer && players.indexOf(SettingsService.musicPlayer) === -1 && SettingsService.musicPlayer !== "custom" && SettingsService.musicPlayer !== "none" && SettingsService.musicPlayer !== "")
                        players.push(SettingsService.musicPlayer);

                    if (players.indexOf("custom") === -1)
                        players.push("custom");

                    return players;
                }
                Component.onCompleted: syncIndex()
                onModelChanged: syncIndex()
                onActivated: (index) => {
                    let player = model[index];
                    if (player === "none") {
                        SettingsService.musicPlayer = "none";
                        SettingsService.musicPlayerCommand = "";
                    } else {
                        SettingsService.musicPlayer = player;
                        if (player !== "custom") {
                            let playerObj = MprisService.getPlayerById(player);
                            if (playerObj)
                                SettingsService.musicPlayerCommand = playerObj.exec;
                            else
                                SettingsService.musicPlayerCommand = player;
                        }
                    }
                }
                textMap: {
                    let map = {
                        "none": "None"
                    };
                    for (let i = 0; i < MprisService.availablePlayers.length; i++) {
                        let p = MprisService.availablePlayers[i];
                        map[p.id] = p.name;
                    }
                    map["custom"] = "Custom Command";
                    return map;
                }
                iconMap: {
                    "spotify": "spotify",
                    "youtube-music": "youtube",
                    "mpd": "music",
                    "kew": "music",
                    "vlc": "music",
                    "mpv": "music",
                    "custom": "terminal"
                }

                Connections {
                    function onMusicPlayerChanged() {
                        playerSelect.syncIndex();
                    }

                    target: SettingsService
                }

                Connections {
                    function onAvailablePlayersChanged() {
                        playerSelect.syncIndex();
                    }

                    target: MprisService
                }

            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeMd
                visible: SettingsService.musicPlayer === "custom"

                ThemedTextField {
                    Layout.fillWidth: true
                    placeholderText: "Command to launch music player..."
                    text: SettingsService.musicPlayerCommand
                    onEditingFinished: {
                        SettingsService.musicPlayerCommand = text;
                    }
                }

            }

        }

        Ui.AppGroup {
            title: "VS Code Pictures"
            icon: "code"
            visible: root.vsc.app === true

            Form.SettingRowTemplate {
                label: root.vsc.ready ? "Set up in VS Code" : "Not set up in VS Code yet"
                description: root.vsc.ready ? "Changes, off too, show after Reload Window" : "Asks for your password once, in a terminal"

                Ui.ThemedButton {
                    text: root.vsc.ready ? "Remove" : "Set up"
                    onClicked: root.vscDo([root.vsc.ready ? "remove" : "setup"])
                }

            }

            Form.SettingToggle {
                label: "Behind the Code"
                description: root.vsc.back ? root.vsc.back.slice(root.vsc.back.lastIndexOf("/") + 1) : "Big and faded, in the middle of the editor"
                checked: !!root.vsc.back
                onToggled: (on) => {
                    root.vscDo(["back", on ? "on" : "off"]);
                }
            }

            Form.SettingToggle {
                label: "In the Corner"
                description: root.vsc.corner ? root.vsc.corner.slice(root.vsc.corner.lastIndexOf("/") + 1) : "Small, at the bottom right"
                checked: !!root.vsc.corner
                onToggled: (on) => {
                    root.vscDo(["corner", on ? "on" : "off"]);
                }
            }

            // how strong each is: 5, 15 or 30 %, or a number of your own
            Repeater {
                model: [
                    { key: "back", cmd: "fade", value: "fade", label: "Strength" },
                    { key: "corner", cmd: "cornerfade", value: "cornerFade", label: "Corner Strength" }
                ]

                ColumnLayout {
                    id: strength

                    required property var modelData
                    readonly property int now: root.vsc[modelData.value] ?? 15

                    Layout.fillWidth: true
                    visible: !!root.vsc[modelData.key]
                    spacing: Constants.sizeXs

                    Form.SettingSegmented {
                        label: strength.modelData.label
                        description: "Lower keeps what's under it readable"
                        model: [{
                            "text": "5%",
                            "value": 5
                        }, {
                            "text": "15%",
                            "value": 15
                        }, {
                            "text": "30%",
                            "value": 30
                        }]
                        currentValue: strength.now
                        onActivated: (value) => {
                            root.vscDo([strength.modelData.cmd, String(value)]);
                        }
                    }

                    ThemedTextField {
                        Layout.fillWidth: true
                        placeholderText: [5, 15, 30].includes(strength.now) ? "Custom strength, 1 to 100" : "Now " + strength.now + "%"
                        onEditingFinished: {
                            const n = parseInt(String(text).replace(/[^0-9]/g, ""));
                            if (n >= 1 && n <= 100)
                                root.vscDo([strength.modelData.cmd, String(n)]);

                            text = "";
                        }
                    }

                }

            }

        }

        Ui.AppGroup {
            title: "Quotes"
            icon: "quote"

            Form.ThemedSelect {
                label: "Quote Category"
                description: "Used by quote widget"
                model: QuoteService.categories
                currentIndex: {
                    let idx = model.indexOf(SettingsService.quoteCategory);
                    return idx !== -1 ? idx : 0;
                }
                onActivated: (index) => {
                    SettingsService.quoteCategory = model[index];
                }
            }

        }

        Ui.AppGroup {
            title: "GitHub Integration"
            icon: "github"
            showDividers: false

            ColumnLayout {
                Layout.fillWidth: true

                Ui.ThemedText {
                    text: "GitHub Username"
                }

                ThemedTextField {
                    Layout.fillWidth: true
                    placeholderText: "octocat"
                    text: SettingsService.githubUsername
                    onEditingFinished: {
                        SettingsService.githubUsername = text;
                    }
                }

            }

            ColumnLayout {
                Layout.fillWidth: true

                Ui.ThemedText {
                    text: "GitHub Personal Access Token"
                }

                ThemedTextField {
                    Layout.fillWidth: true
                    placeholderText: "ghp_xxxxxxxxxxxxxxxxxxxx"
                    isPassword: true
                    text: SettingsService.githubToken
                    onEditingFinished: {
                        SettingsService.githubToken = text;
                    }
                }

            }

        }
    }

    component ThemedTextField: FocusScope {
        id: root

        property int customSize: Constants.sizeSm
        property alias text: textInput.text
        property string label: ""
        property string placeholderText: ""
        property bool isPassword: false
        property bool revealPassword: false
        property bool showSubmitHint: true
        property alias textField: textInput
        property string _savedText: ""

        signal editingFinished()

        Layout.fillWidth: true
        implicitHeight: (label !== "" ? labelText.implicitHeight + Constants.sizeXs : 0) + inputRect.implicitHeight
        Layout.preferredHeight: implicitHeight

        ColumnLayout {
            anchors.fill: parent
            spacing: Constants.sizeXs

            Ui.ThemedText {
                id: labelText

                text: root.label
                font.bold: true
                color: Theme.fg
                visible: root.label !== ""
                customSize: root.customSize
            }

            Rectangle {
                id: inputRect

                Layout.fillWidth: true
                implicitHeight: 34
                Layout.preferredHeight: implicitHeight
                color: Theme.isDark ? Theme.bgSecondary : Theme.bg
                radius: Constants.sizeXs
                border.color: textInput.activeFocus ? Theme.accent : Theme.border
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Constants.sizeSm
                    anchors.rightMargin: Constants.sizeSm
                    spacing: Constants.sizeXs

                    TextField {
                        id: textInput

                        focus: true
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.alignment: Qt.AlignVCenter
                        verticalAlignment: TextInput.AlignVCenter
                        padding: 0
                        placeholderText: root.placeholderText
                        placeholderTextColor: Theme.muted
                        font.family: Constants.fontFamily
                        font.pixelSize: Math.round(root.customSize * SettingsService.fontScale)
                        color: Theme.fg
                        selectByMouse: true
                        echoMode: (root.isPassword && !root.revealPassword) ? TextInput.Password : TextInput.Normal
                        background: null
                        onActiveFocusChanged: {
                            if (activeFocus)
                                root._savedText = text;

                        }
                        onEditingFinished: {
                            root._savedText = text;
                            root.editingFinished();
                        }
                    }

                    Ui.SvgIconButton {
                        icon: root.revealPassword ? "eye" : "eye-off"
                        iconColor: Theme.muted
                        hoverColor: Theme.accent
                        flat: true
                        iconSize: Constants.sizeMd
                        padding: Constants.size2Xs
                        Layout.alignment: Qt.AlignVCenter
                        visible: root.isPassword
                        onClicked: root.revealPassword = !root.revealPassword
                    }

                    Ui.SvgIconButton {
                        icon: "check"
                        iconColor: Theme.accent
                        hoverColor: Theme.fg
                        flat: true
                        iconSize: Constants.sizeMd
                        padding: Constants.size2Xs
                        Layout.alignment: Qt.AlignVCenter
                        visible: root.showSubmitHint && textInput.activeFocus && textInput.text !== root._savedText
                        onClicked: {
                            textInput.focus = false;
                            root.editingFinished();
                        }
                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

        }
    }
}
