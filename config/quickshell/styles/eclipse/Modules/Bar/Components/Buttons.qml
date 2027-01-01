import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services

// auchlinux: the bar's buttons, workspaces and music bars, one file
QtObject {
    component BarButton: Rectangle {
        id: root

        property var widget: null
        property string widgetId: ""
        property string icon: ""
        property int iconSize: Constants.sizeLg
        property int fontSize: Constants.sizeSm
        property color iconColor: Theme.fg
        property bool hasBackground: false
        property color backgroundColor: Theme.bgSecondary
        property color hoverBackgroundColor: Theme.bgTertiary

        implicitHeight: hasBackground ? SettingsService.barWidgetHeight : (svgIcon.implicitHeight > 0 ? svgIcon.implicitHeight : iconSize)
        implicitWidth: hasBackground ? height : (svgIcon.implicitWidth > 0 ? svgIcon.implicitWidth : iconSize)
        Layout.preferredHeight: hasBackground ? SettingsService.barWidgetHeight : implicitHeight
        Layout.preferredWidth: implicitWidth
        radius: DisplayProfileService.gameModeActive ? 0 : (hasBackground ? height / 2 : Constants.sizeLg)
        color: hasBackground ? ((mouseArea.containsMouse || mouseArea.pressed) ? hoverBackgroundColor : backgroundColor) : "transparent"
        border.width: (DisplayProfileService.gameModeActive && hasBackground) ? 1 : 0
        border.color: (DisplayProfileService.gameModeActive && hasBackground) ? Theme.border : "transparent"
        scale: DisplayProfileService.gameModeActive ? 1 : (mouseArea.pressed ? 0.95 : (mouseArea.containsMouse ? 1.05 : 1))

        Ui.SvgIcon {
            id: svgIcon

            anchors.centerIn: parent
            icon: root.icon
            iconSize: root.iconSize
            flat: true
            iconColor: (!root.hasBackground && mouseArea.containsMouse) ? Theme.accent : root.iconColor
        }

        MouseArea {
            id: mouseArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.widgetId !== "")
                    AppState.toggleWidget(root.widgetId);
                else if (root.widget)
                    root.widget.isOpen = !root.widget.isOpen;
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutBack
            }

        }
    }

    component PowerButton: BarButton {
        icon: "power"
        iconSize: Constants.sizeLg
        iconColor: Theme.fg
        hasBackground: true
        widgetId: "powerMenu"
    }

    component ClockButton: Rectangle {
        id: root

        // auchlinux: scrolled so far, towards the next notch
        property real wheelAcc: 0
        property bool isHovered: mouseArea.containsMouse
        property bool isPressed: mouseArea.pressed

        color: "transparent"
        implicitWidth: mainLayout.implicitWidth
        implicitHeight: mainLayout.implicitHeight
        width: implicitWidth
        height: implicitHeight
        scale: DisplayProfileService.gameModeActive ? 1 : (isPressed ? 0.95 : (isHovered ? 1.02 : 1))

        MouseArea {
            id: mouseArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            onClicked: AppState.toggleWidget("calendar")
            // auchlinux: scrolling on the time goes through the workspaces
            // (Settings → Bar → Centre → Scroll)
            onWheel: (wheel) => {
                if (!SettingsService.centerScroll) {
                    wheel.accepted = false;
                    return ;
                }
                const d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : -wheel.angleDelta.x;
                // a notch at a time (a touchpad sends many small steps)
                root.wheelAcc += d;
                if (Math.abs(root.wheelAcc) < 120)
                    return ;

                const down = root.wheelAcc < 0;
                root.wheelAcc = 0;
                Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + (down ? "e+1" : "e-1") + "\" })");

            }
        }

        RowLayout {
            id: mainLayout

            anchors.centerIn: parent
            spacing: 0

            Ui.ThemedText {
                id: baseTimeText

                text: {
                    const t = SystemInfoService.shownTime;
                    if (SettingsService.clock24h)
                        return Qt.formatDateTime(t, "HH:mm");

                    const h = t.getHours() % 12 || 12;
                    const m = t.getMinutes().toString().padStart(2, "0");
                    return h + ":" + m;
                }
                font.bold: true
            }

            Ui.ThemedText {
                id: secondsText

                text: Qt.formatDateTime(SystemInfoService.shownTime, ":ss")
                font.bold: true
                opacity: SettingsService.clockSeconds ? 1 : 0
                Layout.preferredWidth: SettingsService.clockSeconds ? implicitWidth : 0
                clip: true

                Behavior on Layout.preferredWidth {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Constants.animNormal
                    }

                }

            }

            Ui.ThemedText {
                id: apText

                text: " " + (SystemInfoService.shownTime.getHours() >= 12 ? "PM" : "AM")
                font.bold: true
                visible: !SettingsService.clock24h
            }

            Item {
                Layout.preferredWidth: SettingsService.clockShowDate ? Constants.sizeXs : 0

                Behavior on Layout.preferredWidth {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

            }

            Ui.ThemedText {
                text: ""
                opacity: SettingsService.clockShowDate ? 1 : 0
                Layout.preferredWidth: SettingsService.clockShowDate ? implicitWidth : 0
                clip: true
                customSize: Constants.sizeXs - 2

                Behavior on Layout.preferredWidth {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Constants.animNormal
                    }

                }

            }

            Item {
                Layout.preferredWidth: SettingsService.clockShowDate ? Constants.sizeXs : 0

                Behavior on Layout.preferredWidth {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

            }

            Ui.ThemedText {
                id: dateText

                text: Qt.formatDateTime(SystemInfoService.shownTime, "ddd, d MMM")
                color: Theme.muted
                opacity: SettingsService.clockShowDate ? 1 : 0
                Layout.preferredWidth: SettingsService.clockShowDate ? implicitWidth : 0
                clip: true

                Behavior on Layout.preferredWidth {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Constants.animNormal
                    }

                }

            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutBack
            }

        }
    }

    component ControlCenterButton: Rectangle {
        id: root

        property var notificationService: null
        property var controlCenterWidget: null
        property bool isHovered: mouseArea.containsMouse
        property bool isPressed: mouseArea.pressed
        readonly property bool isActive: AppState.isWidgetOpen("controlCenter")

        implicitHeight: SettingsService.barWidgetHeight
        implicitWidth: height
        width: implicitWidth
        height: implicitHeight
        Layout.preferredHeight: implicitHeight
        Layout.preferredWidth: implicitWidth
        Layout.alignment: Qt.AlignVCenter
        color: isActive ? Theme.bgAccent : (isHovered ? Theme.bgSecondary : "transparent")
        radius: DisplayProfileService.gameModeActive ? 0 : height / 2
        visible: true
        scale: DisplayProfileService.gameModeActive ? 1 : (isPressed ? 0.92 : (isHovered ? 1.05 : 1))

        Ui.SvgIcon {
            id: tuneIcon

            anchors.centerIn: parent
            icon: "tune"
            iconColor: root.isActive ? Theme.accent : Theme.fg
            iconSize: Constants.sizeLg
            flat: true

            Behavior on iconColor {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        MouseArea {
            id: mouseArea

            z: 10
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                AppState.toggleWidget("controlCenter");
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutBack
            }

        }
    }

    component MediaButton: Rectangle {
        id: root

        readonly property bool hasPlayer: MprisService.activePlayer !== null
        readonly property bool isPlaying: MprisService.isPlaying
        readonly property string trackTitle: hasPlayer ? (MprisService.activePlayer.trackTitle || "").trim() : ""
        readonly property string trackArtist: hasPlayer ? (MprisService.activePlayer.trackArtist || "").trim() : ""
        readonly property bool rawHasMedia: hasPlayer && (trackTitle !== "" || trackArtist !== "")
        property bool hasMedia: rawHasMedia
        property string lastTrackTitle: ""
        property string lastTrackArtist: ""
        readonly property string displayTitle: trackTitle !== "" ? trackTitle : (hideDebounceTimer.running ? lastTrackTitle : "")
        readonly property string displayArtist: trackArtist !== "" ? trackArtist : (hideDebounceTimer.running ? lastTrackArtist : "")
        // auchlinux: scrolled so far, towards the next notch
        property real wheelAcc: 0
        property bool isHovered: mouseArea.containsMouse
        property bool isPressed: mouseArea.pressed
        readonly property bool isCenteredBar: SettingsService.barIslandMode
        readonly property real fullWidth: Math.min(300, contentRow.implicitWidth)

        onTrackTitleChanged: {
            if (trackTitle !== "")
                lastTrackTitle = trackTitle;

        }
        onTrackArtistChanged: {
            if (trackArtist !== "")
                lastTrackArtist = trackArtist;

        }
        onRawHasMediaChanged: {
            if (rawHasMedia) {
                hideDebounceTimer.stop();
                hasMedia = true;
            } else {
                hideDebounceTimer.restart();
            }
        }
        implicitHeight: SettingsService.barWidgetHeight
        height: parent && parent.height > 0 ? parent.height : implicitHeight
        implicitWidth: hasMedia ? fullWidth : 0
        width: implicitWidth
        opacity: hasMedia ? 1 : 0
        visible: hasMedia || opacity > 0.001
        clip: true
        color: "transparent"
        scale: DisplayProfileService.gameModeActive ? 1 : (isPressed ? 0.95 : (isHovered ? 1.02 : 1))

        Timer {
            id: hideDebounceTimer

            interval: 350
            repeat: false
            onTriggered: {
                if (!root.rawHasMedia)
                    root.hasMedia = false;

            }
        }

        MouseArea {
            id: mouseArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    if (root.hasPlayer)
                        MprisService.activePlayer.togglePlaying();
                    else
                        MprisService.launchPlayer();
                } else {
                    AppState.toggleWidget("music");
                }
            }
            // auchlinux: scrolling on the music turns the volume up or down, as
            // the volume keys do (the desktop's hypr/scripts/audio/volume.sh)
            // (Settings → Bar → Centre → Scroll)
            onWheel: (wheel) => {
                if (!SettingsService.centerScroll) {
                    wheel.accepted = false;
                    return ;
                }
                const d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : -wheel.angleDelta.x;
                // a notch at a time (a touchpad sends many small steps)
                root.wheelAcc += d;
                if (Math.abs(root.wheelAcc) < 120)
                    return ;

                const up = root.wheelAcc > 0;
                root.wheelAcc = 0;
                Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/audio/volume.sh", up ? "up" : "down"]);

            }
        }

        RowLayout {
            id: contentRow

            anchors.centerIn: parent
            spacing: Constants.size2Xs

            MiniCavaBars {
                id: visualizerRow

                visible: root.hasMedia
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: visible ? implicitWidth : 0
                Layout.rightMargin: Constants.size2Xs
                opacity: MprisService.isPlaying ? 1 : 0.45

                Behavior on opacity {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutCubic
                    }

                }

            }

            Ui.ThemedText {
                id: artistText

                visible: root.hasMedia && root.displayArtist !== ""
                text: root.displayArtist
                elide: Text.ElideRight
                Layout.maximumWidth: root.displayTitle !== "" ? 100 : 200
                Layout.preferredWidth: Math.min(implicitWidth, Layout.maximumWidth)
            }

            Ui.ThemedText {
                id: separatorText

                visible: root.hasMedia && root.displayArtist !== "" && root.displayTitle !== ""
                text: "-"
                customSize: Constants.sizeMd
                font.bold: false
                color: Theme.accent
            }

            Ui.ThemedText {
                id: titleText

                visible: root.hasMedia && root.displayTitle !== ""
                text: root.displayTitle
                elide: Text.ElideRight
                Layout.maximumWidth: root.displayArtist !== "" ? 120 : 200
                Layout.preferredWidth: Math.min(implicitWidth, Layout.maximumWidth)
            }

        }

        Behavior on opacity {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutBack
            }

        }
    }

    component NotificationsButton: Rectangle {
        id: root

        property var notificationService: null
        property var notificationsCenterWidget: null
        property bool isHovered: mouseArea.containsMouse
        property bool isPressed: mouseArea.pressed
        readonly property bool isActive: AppState.isWidgetOpen("notificationsCenter")

        implicitHeight: SettingsService.barWidgetHeight
        implicitWidth: height
        width: implicitWidth
        height: implicitHeight
        Layout.preferredHeight: implicitHeight
        Layout.preferredWidth: implicitWidth
        Layout.alignment: Qt.AlignVCenter
        color: isActive ? Theme.bgAccent : (isHovered ? Theme.bgSecondary : "transparent")
        radius: DisplayProfileService.gameModeActive ? 0 : height / 2
        visible: true
        scale: DisplayProfileService.gameModeActive ? 1 : (isPressed ? 0.92 : (isHovered ? 1.05 : 1))

        NotificationsIcon {
            id: notifIcon

            anchors.centerIn: parent
            notificationService: root.notificationService
            iconColor: root.isActive ? Theme.accent : ((notificationService && notificationService.dndEnabled) ? Theme.muted : Theme.fg)

            Behavior on iconColor {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        MouseArea {
            id: mouseArea

            z: 10
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                AppState.toggleWidget("notificationsCenter");
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutBack
            }

        }
    }

    component NotificationsIcon: Ui.SvgIcon {
        property var notificationService

        icon: (notificationService && notificationService.unreadCount > 0) ? "bell-dot" : "bell"
        iconColor: (notificationService && notificationService.dndEnabled) ? Theme.muted : Theme.fg
        iconSize: Constants.sizeLg
        flat: true
    }

    component MiniCavaBars: Row {
        id: root

        property int barCount: 4
        property real barWidth: Constants.size3Xs
        property real maxBarHeight: Constants.sizeLg
        property real minBarHeight: Constants.size3Xs + 1
        property real barRadius: Constants.size3Xs - 1
        property color barColor: Theme.accent
        property bool isPlaying: MprisService.isPlaying

        function getBandValue(bandIdx) {
            if (!MprisService.cavaData || MprisService.cavaData.length === 0)
                return 0;

            let total = MprisService.cavaData.length;
            let bucketSize = Math.max(1, Math.floor(total / root.barCount));
            let start = bandIdx * bucketSize;
            let end = (bandIdx === root.barCount - 1) ? total : Math.min(total, start + bucketSize);
            let maxVal = 0;
            let sum = 0;
            for (let i = start; i < end; i++) {
                let v = MprisService.cavaData[i] || 0;
                if (v > maxVal)
                    maxVal = v;

                sum += v;
            }
            let count = end - start;
            let avg = count > 0 ? (sum / count) : 0;
            return Math.round(maxVal * 0.7 + avg * 0.3);
        }

        spacing: Constants.size3Xs
        height: maxBarHeight
        width: implicitWidth

        Repeater {
            model: root.barCount

            Item {
                required property int index

                width: root.barWidth
                height: root.maxBarHeight

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (parent.height - height) / 2
                    width: root.barWidth
                    height: {
                        if (!root.isPlaying || SystemInfoService.powerProfile === "power-saver")
                            return root.minBarHeight;

                        let v = root.getBandValue(index);
                        return Math.max(root.minBarHeight, Math.min(root.maxBarHeight, root.minBarHeight + (v / 100) * (root.maxBarHeight - root.minBarHeight)));
                    }
                    radius: root.barRadius
                    color: root.barColor

                    Behavior on height {
                        NumberAnimation {
                            duration: Constants.animUltraFast
                            easing.type: Easing.OutQuad
                        }

                    }

                }

            }

        }
    }

    component RecordingIndicator: Item {
        id: root

        property int animationDuration: HyprlandService.enableAnimations ? Constants.animExpressive : 0
        property int customHeight: 0
        readonly property int actualHeight: customHeight > 0 ? customHeight : SettingsService.barWidgetHeight
        readonly property var easeCurve: [0.25, 0.1, 0.25, 1, 1, 1]
        readonly property var overshotCurve: [0.13, 0.99, 0.29, 1.05, 1, 1]

        implicitWidth: contentRow.implicitWidth + 24
        implicitHeight: actualHeight
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: actualHeight
        visible: opacity > 0.001
        clip: true
        states: [
            State {
                name: "running"
                when: RecorderService.running

                PropertyChanges {
                    target: root
                    Layout.preferredWidth: container.width
                    opacity: 1
                }

            },
            State {
                name: "hidden"
                when: !RecorderService.running

                PropertyChanges {
                    target: root
                    Layout.preferredWidth: 0
                    opacity: 0
                }

            }
        ]
        transitions: [
            Transition {
                from: "hidden"
                to: "running"

                NumberAnimation {
                    property: "Layout.preferredWidth"
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuint
                }

                NumberAnimation {
                    property: "opacity"
                    duration: Constants.animFast
                    easing.type: Easing.Linear
                }

            },
            Transition {
                from: "running"
                to: "hidden"

                NumberAnimation {
                    property: "Layout.preferredWidth"
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuint
                }

                NumberAnimation {
                    property: "opacity"
                    duration: Constants.animFast
                    easing.type: Easing.Linear
                }

            }
        ]

        Item {
            anchors.fill: parent
            clip: true

            Item {
                id: container

                width: innerRect.width
                height: innerRect.height
                anchors.centerIn: parent

                Rectangle {
                    id: innerRect

                    property bool isHovered: clickArea.containsMouse
                    property bool isPressed: clickArea.pressed

                    width: contentRow.implicitWidth + 16
                    height: root.actualHeight
                    color: (isHovered || isPressed) ? Theme.bgTertiary : Theme.bgSecondary
                    radius: height / 2
                    scale: isPressed ? 0.95 : (isHovered ? 1.02 : 1)

                    Row {
                        id: contentRow

                        anchors.centerIn: parent
                        spacing: Constants.sizeXs

                        Rectangle {
                            width: Constants.sizeXs
                            height: Constants.sizeXs
                            radius: height / 2
                            color: Theme.accentComplementary
                            anchors.verticalCenter: parent.verticalCenter

                            SequentialAnimation on opacity {
                                running: RecorderService.running && Constants.durationFactor > 0
                                loops: Animation.Infinite

                                NumberAnimation {
                                    to: 0.3
                                    duration: Math.round(200 * Constants.durationFactor)
                                    easing.type: Easing.OutSine
                                }

                                NumberAnimation {
                                    to: 1
                                    duration: Math.round(200 * Constants.durationFactor)
                                    easing.type: Easing.InSine
                                }

                                PauseAnimation {
                                    duration: Math.round(600 * Constants.durationFactor)
                                }

                            }

                        }

                        Ui.ThemedText {
                            id: timeText

                            text: RecorderService.formattedTime()
                            color: Theme.fg
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                    }

                    MouseArea {
                        id: clickArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            RecorderService.toggle([]);
                        }
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Constants.animFast
                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutBack
                        }

                    }

                }

            }

        }
    }

    component Workspaces: Item {
        id: root

        property color bgColor: Theme.bgSecondary
        property bool compact: false
        property int customHeight: compact ? 20 : SettingsService.barWidgetHeight
        property real containerPadding: compact ? 8 : 10
        property int dotSpacing: compact ? 5 : 6
        readonly property int dotHeight: compact ? 6 : 8
        readonly property int activePillWidth: compact ? 18 : 24
        readonly property int activeWsId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
        readonly property int maxOccupiedWsId: {
            let maxId = 1;
            if (Hyprland.workspaces && Hyprland.workspaces.values) {
                const list = Hyprland.workspaces.values;
                for (let i = 0; i < list.length; i++) {
                    const ws = list[i];
                    if (!ws || ws.id <= 0)
                        continue;

                    let hasWins = false;
                    if (ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0)
                        hasWins = true;

                    if (!hasWins && Hyprland.toplevels && Hyprland.toplevels.values)
                        hasWins = Hyprland.toplevels.values.some((top) => {
                        return top && top.workspace && top.workspace.id === ws.id;
                    });

                    if (hasWins && ws.id > maxId)
                        maxId = ws.id;

                }
            }
            if (Hyprland.toplevels && Hyprland.toplevels.values) {
                for (let j = 0; j < Hyprland.toplevels.values.length; j++) {
                    const top = Hyprland.toplevels.values[j];
                    if (top && top.workspace && top.workspace.id > maxId)
                        maxId = top.workspace.id;

                }
            }
            return maxId;
        }
        readonly property int visibleWorkspaceCount: Math.min(SettingsService.numberOfWorkspaces, Math.max(Math.max(activeWsId, maxOccupiedWsId) + 1, 5))

        function handleWheel(wheel) {
            const currentId = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1;
            const targetId = wheel.angleDelta.y > 0 ? (currentId - 1) : (currentId + 1);
            if (targetId >= 1 && targetId <= 10)
                Hyprland.dispatch('hl.dsp.focus({workspace=' + targetId + '})');

        }

        implicitHeight: customHeight
        height: customHeight
        Layout.preferredHeight: customHeight
        Layout.preferredWidth: implicitWidth
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: Math.round(hLayout.implicitWidth + (root.bgColor === "transparent" ? 0 : (containerPadding * 2)))
        width: implicitWidth

        Rectangle {
            id: bgContainer

            anchors.fill: parent
            color: root.bgColor
            radius: DisplayProfileService.gameModeActive ? 0 : height / 2
            visible: root.bgColor !== "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        MouseArea {
            id: wheelArea

            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: (wheel) => {
                return root.handleWheel(wheel);
            }
        }

        Row {
            id: hLayout

            anchors.centerIn: parent
            spacing: root.dotSpacing

            Repeater {
                model: SettingsService.numberOfWorkspaces

                Item {
                    id: wsSlot

                    readonly property int wsId: index + 1
                    readonly property bool isVisibleSlot: wsId <= root.visibleWorkspaceCount
                    readonly property var workspace: Hyprland.workspaces.values.find((ws) => {
                        return ws.id === wsId;
                    })
                    readonly property bool isActive: root.activeWsId === wsId
                    readonly property bool hasActualWindows: {
                        if (workspace && workspace.toplevels && workspace.toplevels.values) {
                            if (workspace.toplevels.values.length > 0)
                                return true;

                        }
                        if (Hyprland.toplevels && Hyprland.toplevels.values)
                            return Hyprland.toplevels.values.some((top) => {
                            return top && top.workspace && top.workspace.id === wsId;
                        });

                        return false;
                    }
                    readonly property bool hasWindows: hasActualWindows
                    readonly property bool isHovered: mouseAreaH.containsMouse

                    visible: opacity > 0.001
                    opacity: isVisibleSlot ? 1 : 0
                    height: root.dotHeight
                    width: isActive ? root.activePillWidth : root.dotHeight

                    Rectangle {
                        id: dotItem

                        anchors.centerIn: parent
                        height: root.dotHeight
                        width: parent.width
                        radius: DisplayProfileService.gameModeActive ? 0 : height / 2
                        color: {
                            if (wsSlot.isActive)
                                return Theme.accent;

                            if (wsSlot.hasWindows)
                                return wsSlot.isHovered ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.95) : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.65);

                            return wsSlot.isHovered ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.45) : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.22);
                        }
                        scale: mouseAreaH.pressed ? 0.85 : (wsSlot.isHovered && !wsSlot.isActive ? 1.2 : 1)

                        Behavior on color {
                            ColorAnimation {
                                duration: Constants.animFast
                            }

                        }

                        Behavior on scale {
                            NumberAnimation {
                                duration: Constants.animFast
                                easing.type: Easing.OutQuad
                            }

                        }

                    }

                    MouseArea {
                        id: mouseAreaH

                        anchors.centerIn: parent
                        width: Math.max(parent.width, 14)
                        height: Math.max(parent.height, 18)
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Hyprland.dispatch('hl.dsp.focus({workspace=' + wsSlot.wsId + '})')
                        onWheel: (wheel) => {
                            return root.handleWheel(wheel);
                        }
                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: Constants.animNormal
                            easing.type: Easing.OutCubic
                        }

                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

            }

        }

        Connections {
            function onRawEvent(event) {
                if (!event || !event.name)
                    return ;

                const ev = event.name;
                if (ev === "openwindow" || ev === "closewindow" || ev === "movewindowv2" || ev === "createworkspacev2" || ev === "destroyworkspacev2")
                    refreshDebounce.restart();

            }

            target: Hyprland
        }

        Timer {
            id: refreshDebounce

            interval: 100
            repeat: false
            onTriggered: Hyprland.refreshWorkspaces()
        }
    }
}
