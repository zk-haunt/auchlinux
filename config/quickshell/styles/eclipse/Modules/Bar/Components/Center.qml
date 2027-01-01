import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services
import qs.timer as Desktop
import qs.styles.eclipse.Modules.NotificationCenter

// auchlinux: what the bar's centre shows (pet, weather, Pomodoro, recording,
// notifications), one file for the Convex and Island bars
QtObject {
    // auchlinux: Bubble (zk haunt until 2026-11-25), the desktop's mascot, at the clock in eclipse's bar
    // (Settings → Bar → Centre → zk haunt). The same zk haunt as on the other
    // styles' bars: what it is, its mood and its level are the desktop shell's
    // (~/.local/state/auch/pet.json, written by its services/Pet.qml, read
    // here), and looking after it goes there too (`qs ipc call pet ...`), so
    // it's one pet whichever style is on. Its eyes and a little lean follow the
    // pointer anywhere on the screen (hypr/scripts/shell/cursor-watch.py), it blinks,
    // hops when patted or fed, and sleeps at night or after a nap.
    //
    //   click        pat it          right click   feed it
    //   middle click play with it
    component CenterPet: Item {
        id: root

        property real size: SettingsService.barWidgetHeight - 6
        readonly property string home: Quickshell.env("HOME")

        // ── what the desktop shell keeps (services/Pet.qml) ──────────────────
        property string name: "Bubble"
        property real xp: 0
        property real fed: 0
        property real played: 0
        property real patted: 0
        property real napUntil: 0
        property real now: Date.now()
        property bool seen: false
        readonly property int level: 1 + Math.floor(Math.sqrt(xp / 15))
        readonly property int hour: new Date(now).getHours()
        readonly property bool asleep: now < napUntil || hour >= 23 || hour < 7
        readonly property bool still: asleep || !visible || HyprlandService.isTrueFullscreen || DisplayProfileService.gameModeActive

        // where it looks, -1..1 each way, towards the pointer
        property real lookX: 0
        property real lookY: 0
        property bool blink: false
        property bool happy: false
        property real lastHop: 0

        function hop() {
            lastHop = Date.now();
            happy = true;
            unhappy.restart();
            hopAnim.restart();
        }

        function care(what) {
            hop();
            Quickshell.execDetached(["qs", "ipc", "call", "pet", what]);
        }

        function look(px, py) {
            const win = root.QsWindow.window;
            if (!win)
                return ;

            const scr = win.screen;
            const c = ball.mapToItem(null, ball.width / 2, ball.height / 2);
            const dx = px - ((scr ? scr.x : 0) + c.x);
            const dy = py - ((scr ? scr.y : 0) + c.y);
            const d = Math.sqrt(dx * dx + dy * dy);
            if (d < 1) {
                lookX = 0;
                lookY = 0;
                return ;
            }
            const reach = Math.tanh(d / 260);
            lookX = dx / d * reach;
            lookY = dy / d * reach;
        }

        implicitWidth: size * 1.5
        implicitHeight: SettingsService.barWidgetHeight
        onStillChanged: {
            if (still) {
                lookX = 0;
                lookY = 0;
            }
        }

        Behavior on lookX {
            SmoothedAnimation {
                velocity: 6
            }

        }

        Behavior on lookY {
            SmoothedAnimation {
                velocity: 6
            }

        }

        FileView {
            id: petFile

            path: root.home + "/.local/state/auch/pet.json"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: {
                try {
                    const v = JSON.parse(text());
                    const cared = Math.max(Number(v.fed) || 0, Number(v.played) || 0, Number(v.patted) || 0);
                    const before = Math.max(root.fed, root.played, root.patted);
                    root.name = !v.name || v.name === "zk haunt" ? "Bubble" : v.name;
                    root.xp = Number(v.xp) || 0;
                    root.fed = Number(v.fed) || 0;
                    root.played = Number(v.played) || 0;
                    root.patted = Number(v.patted) || 0;
                    root.napUntil = Number(v.napUntil) || 0;
                    root.now = Date.now();
                    // looked after from somewhere else (the hub on another style)
                    if (root.seen && cared > before && Date.now() - root.lastHop > 2000)
                        root.hop();

                    root.seen = true;
                } catch (e) {
                }
            }
        }

        Timer {
            interval: 60000
            running: true
            repeat: true
            onTriggered: root.now = Date.now()
        }

        // a line "x, y" each time the pointer moves
        Process {
            running: !root.still
            command: ["python3", root.home + "/.config/hypr/scripts/shell/cursor-watch.py"]

            stdout: SplitParser {
                onRead: (line) => {
                    const m = line.match(/^\s*(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)/);
                    if (m)
                        root.look(Number(m[1]), Number(m[2]));

                }
            }

        }

        Timer {
            interval: 3200
            repeat: true
            running: !root.asleep && root.visible
            onTriggered: {
                interval = 2600 + Math.random() * 3500;
                root.blink = true;
                unblink.restart();
            }
        }

        Timer {
            id: unblink

            interval: 130
            onTriggered: root.blink = false
        }

        Timer {
            id: unhappy

            interval: 1300
            onTriggered: root.happy = false
        }

        Item {
            id: ball

            property real lift: 0
            property real breath: 0

            width: root.size
            height: root.size
            x: (root.width - width) / 2
            y: (root.height - height) / 2 + 1
            transform: [
                Scale {
                    origin.x: ball.width / 2
                    origin.y: ball.height
                    xScale: 1 + ball.breath * 0.03
                    yScale: 1 - ball.breath * 0.025
                },
                Translate {
                    y: -ball.lift * root.size * 0.35
                },
                Rotation {
                    origin.x: ball.width / 2
                    origin.y: ball.height
                    angle: root.lookX * 7
                }
            ]

            SequentialAnimation on breath {
                loops: Animation.Infinite
                running: root.visible && !DisplayProfileService.gameModeActive

                NumberAnimation {
                    to: 1
                    duration: root.asleep ? 2400 : 1500
                    easing.type: Easing.InOutSine
                }

                NumberAnimation {
                    to: 0
                    duration: root.asleep ? 2400 : 1500
                    easing.type: Easing.InOutSine
                }

            }

            SequentialAnimation {
                id: hopAnim

                NumberAnimation {
                    target: ball
                    property: "lift"
                    to: 1
                    duration: 150
                    easing.type: Easing.OutQuad
                }

                NumberAnimation {
                    target: ball
                    property: "lift"
                    to: 0
                    duration: 280
                    easing.type: Easing.OutBounce
                }

            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2

                gradient: Gradient {
                    GradientStop {
                        position: 0
                        color: Qt.lighter(Theme.accent, 1.25)
                    }

                    GradientStop {
                        position: 1
                        color: Qt.darker(Theme.accent, 1.15)
                    }

                }

            }

            Repeater {
                model: 2

                Item {
                    required property int index
                    readonly property real w: root.size * 0.17

                    x: ball.width * (index === 0 ? 0.32 : 0.62) - w / 2 + root.lookX * root.size * 0.09
                    y: ball.height * 0.36 + root.lookY * root.size * 0.08
                    width: w
                    height: root.size * 0.25

                    Rectangle {
                        anchors.centerIn: parent
                        visible: !root.asleep && !root.blink && !root.happy
                        width: parent.width
                        height: parent.height
                        radius: width / 2
                        color: Theme.opaqueBg
                    }

                    // shut or happy: a little arc
                    Canvas {
                        property bool up: root.happy
                        property color ink: Theme.opaqueBg

                        anchors.fill: parent
                        visible: root.asleep || root.blink || root.happy
                        onUpChanged: requestPaint()
                        onVisibleChanged: requestPaint()
                        onInkChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d");
                            c.reset();
                            c.strokeStyle = ink;
                            c.lineWidth = Math.max(1.5, width * 0.35);
                            c.lineCap = "round";
                            c.beginPath();
                            if (up)
                                c.arc(width / 2, height * 0.75, width * 0.45, Math.PI * 1.15, Math.PI * 1.85);
                            else
                                c.arc(width / 2, height * 0.3, width * 0.45, Math.PI * 0.15, Math.PI * 0.85);
                            c.stroke();
                        }
                    }

                }

            }

            // no mouth, on purpose
        }

        // asleep: a z drifting up
        Text {
            visible: root.asleep
            x: ball.x + ball.width * 0.9
            text: "z"
            color: Theme.fg
            font.family: Constants.fontFamily
            font.pixelSize: root.size * 0.45
            font.weight: Font.Bold

            SequentialAnimation on y {
                loops: Animation.Infinite
                running: root.asleep && root.visible

                NumberAnimation {
                    from: root.height * 0.45
                    to: -2
                    duration: 1800
                    easing.type: Easing.OutSine
                }

            }

            SequentialAnimation on opacity {
                loops: Animation.Infinite
                running: root.asleep && root.visible

                NumberAnimation {
                    from: 0
                    to: 1
                    duration: 400
                }

                NumberAnimation {
                    to: 0
                    duration: 1400
                }

            }

        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton)
                    root.care("feed");
                else if (mouse.button === Qt.MiddleButton)
                    root.care("play");
                else
                    root.care("pat");
            }
        }
    }

    // auchlinux: the desktop's pomodoro (timer/TimerState.qml, the Timer card) in
    // eclipse's bar centre while a session is on (running, or paused part way):
    // a dot for the phase (the accent while focusing, the second accent on a
    // break) and the time left. A click opens the Timer card (CardHost.qml); a
    // right click pauses or goes on.
    component CenterPomodoro: Item {
        id: root

        readonly property var pomo: Desktop.TimerState
        readonly property bool active: pomo.pomoRunning || pomo.pomoLeft < pomo.phaseLength

        implicitWidth: active ? row.implicitWidth : 0
        implicitHeight: SettingsService.barWidgetHeight
        visible: active

        RowLayout {
            id: row

            anchors.verticalCenter: parent.verticalCenter
            spacing: Constants.size2Xs

            Rectangle {
                implicitWidth: Constants.sizeXs
                implicitHeight: Constants.sizeXs
                radius: width / 2
                color: root.pomo.phase === "focus" ? Theme.accent : Theme.accentComplementary
                opacity: root.pomo.pomoRunning ? 1 : 0.45
                Layout.alignment: Qt.AlignVCenter
            }

            Ui.ThemedText {
                text: root.pomo.clock(root.pomo.pomoRemaining)
                font.bold: true
                color: root.pomo.pomoRunning ? Theme.fg : Theme.muted
                Layout.alignment: Qt.AlignVCenter
            }

        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton)
                    root.pomo.togglePomo();
                else
                    AppState.openWidget("pomodoro");
            }
        }
    }

    // auchlinux: a recording in eclipse's bar's centre: a red dot that pulses
    // and how long it's been going. Any wf-recorder counts, so it's there however
    // the recording was started (eclipse's capture panel, or the desktop's keys:
    // Super+Shift+R, Super+Alt+R, its capture card), and a click stops it
    // (SIGINT, so wf-recorder finishes the file), as eclipse's own does. How long
    // comes from the wf-recorder process's age, checked every second while
    // recording and every 5 s otherwise.
    component CenterRecording: Item {
        id: root

        property bool recording: false
        property int seconds: 0

        // 75 → "1:15", 3725 → "1:02:05"
        function clock(s) {
            const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), r = s % 60;
            return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(r).padStart(2, "0");
        }

        implicitWidth: recording ? row.implicitWidth : 0
        implicitHeight: SettingsService.barWidgetHeight
        visible: recording

        Process {
            id: probe

            command: ["sh", "-c", "p=$(pgrep -xo wf-recorder) && ps -o etimes= -p \"$p\""]

            stdout: StdioCollector {
                onStreamFinished: {
                    const s = parseInt(text.trim());
                    root.recording = !isNaN(s);
                    root.seconds = isNaN(s) ? 0 : s;
                }
            }

        }

        Timer {
            interval: root.recording ? 1000 : 5000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: probe.running = true
        }

        // eclipse's own recorder: no waiting for the next check
        Connections {
            function onRunningChanged() {
                soon.restart();
            }

            target: RecorderService
        }

        Timer {
            id: soon

            interval: 600
            onTriggered: probe.running = true
        }

        Process {
            id: stopper

            command: ["pkill", "-INT", "-x", "wf-recorder"]
            onExited: soon.restart()
        }

        RowLayout {
            id: row

            anchors.verticalCenter: parent.verticalCenter
            spacing: Constants.size2Xs

            Rectangle {
                implicitWidth: Constants.sizeXs
                implicitHeight: Constants.sizeXs
                radius: width / 2
                color: "#e5484d"
                Layout.alignment: Qt.AlignVCenter

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: root.recording

                    NumberAnimation {
                        to: 0.35
                        duration: 700
                    }

                    NumberAnimation {
                        to: 1
                        duration: 700
                    }

                }

            }

            Ui.ThemedText {
                text: root.clock(root.seconds)
                font.bold: true
                color: "#e5484d"
                Layout.alignment: Qt.AlignVCenter
            }

        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: stopper.running = true
        }
    }

    // auchlinux: the weather after the date in eclipse's bar (Settings → Bar →
    // Centre → Weather): an icon and the temperature, from the desktop's
    // hypr/scripts/apps/weather.sh (wttr.in, its place from the desktop's Settings
    // → Services → Weather; it keeps ~/.cache/weather.json at most 15 minutes
    // old, and asks nothing while offline mode is on). Read here whenever that
    // file changes. A click shows what it's like and where, for a few seconds.
    component CenterWeather: Item {
        id: root

        property var now: null
        property string place: ""
        property bool expanded: false
        readonly property string home: Quickshell.env("HOME")
        readonly property bool ready: now !== null
        readonly property int code: Number(now ? now.weatherCode : 0)
        readonly property string condition: now && now.weatherDesc && now.weatherDesc[0] ? String(now.weatherDesc[0].value).trim() : ""
        readonly property bool night: {
            const h = SystemInfoService.currentTime.getHours();
            return h >= 19 || h < 6;
        }

        // wttr.in's (WWO) condition codes → Nerd Font weather icons, as the
        // desktop's services/Weather.qml
        function iconFor(c) {
            if (c === 113)
                return night ? "" : "";

            if (c === 116)
                return night ? "" : "";

            if (c === 119 || c === 122)
                return "";

            if ([143, 248, 260].includes(c))
                return "";

            if ([200, 386, 389, 392, 395].includes(c))
                return "";

            if ([179, 182, 185, 227, 230, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377].includes(c))
                return "";

            if ([176, 263, 266, 281, 284, 293, 296, 353].includes(c))
                return "";

            if (c >= 299)
                return "";

            return night ? "" : "";
        }

        implicitWidth: ready ? row.implicitWidth : 0
        implicitHeight: SettingsService.barWidgetHeight
        visible: ready

        FileView {
            path: root.home + "/.cache/weather.json"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: {
                try {
                    const d = JSON.parse(text());
                    root.now = d.current_condition && d.current_condition[0] ? d.current_condition[0] : null;
                    const a = d.nearest_area && d.nearest_area[0] && d.nearest_area[0].areaName ? d.nearest_area[0].areaName[0] : null;
                    root.place = a ? String(a.value) : "";
                } catch (e) {
                }
            }
        }

        // weather.sh only asks wttr.in when its file is over 15 minutes old
        Process {
            id: update

            command: [root.home + "/.config/hypr/scripts/apps/weather.sh", "update"]
        }

        Timer {
            interval: 15 * 60000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: update.running = true
        }

        Timer {
            id: collapse

            interval: 4000
            onTriggered: root.expanded = false
        }

        RowLayout {
            id: row

            anchors.verticalCenter: parent.verticalCenter
            spacing: Constants.size2Xs

            Text {
                text: root.iconFor(root.code)
                color: Theme.accent
                font.family: "JetBrainsMono Nerd Font Propo"
                font.pixelSize: Math.round(Constants.sizeMd * SettingsService.fontScale)
                Layout.alignment: Qt.AlignVCenter
            }

            Ui.ThemedText {
                text: (root.now ? root.now.temp_C : "") + "°"
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
            }

            Ui.ThemedText {
                text: root.condition + (root.place ? " · " + root.place : "")
                color: Theme.muted
                visible: root.expanded
                Layout.alignment: Qt.AlignVCenter
            }

        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.expanded = !root.expanded;
                if (root.expanded)
                    collapse.restart();

            }
        }
    }

    component BaseNotifLayer: Item {
        id: root

        required property var notificationService
        property string lockScope: "bar"
        property bool isExpandedOpen: false
        property bool isConvex: false
        property int flareW: 0
        property real openProgress: 0
        property bool isRemovingNotif: false
        property real dragOffset: 0
        readonly property bool isHovered: (notifHoverHandler.hovered || notifMouseArea.containsMouse) && root.notifProgress > 0 && root.openProgress === 0
        property bool effectiveHover: false
        readonly property var currentNotifItem: (notificationService && notificationService.activeList && notificationService.activeList.count > 0) ? notificationService.activeList.get(0) : null
        readonly property var currentNotifData: currentNotifItem ? currentNotifItem.notifData : null
        readonly property bool hasActiveNotifications: currentNotifData !== null
        property real notifProgress: 0
        readonly property real notifW: 380 + (flareW * 2)
        readonly property real notifH: {
            let activeContent = activeSlot === "A" ? contentA : contentB;
            let h = activeContent ? activeContent.implicitHeight : 0;
            let extraH = isConvex ? 14 : 4;
            let minH = isConvex ? 76 : 36;
            return Math.max(h + Constants.sizeSm * 2 + extraH, minH);
        }
        property string activeSlot: "A"
        property var notifDataA: null
        property var notifDataB: null
        property bool _isPruning: false
        property real remainingTimeRatio: 1

        function pruneActiveNotifications() {
            if (_isPruning || !notificationService || !notificationService.activeList)
                return ;

            _isPruning = true;
            while (notificationService.activeList.count > 1) {
                let oldItem = notificationService.activeList.get(1);
                if (oldItem && oldItem.notifData)
                    oldItem.notifData.popup = false;

                notificationService.activeList.remove(1);
            }
            _isPruning = false;
        }

        function dismissActiveNotifications() {
            if (notificationService && notificationService.activeList) {
                while (notificationService.activeList.count > 0) {
                    let item = notificationService.activeList.get(0);
                    if (item && item.notifData) {
                        let id = item.notifData.notificationId;
                        if (item.notifData.closed || item.notifData.isTransient)
                            notificationService.dismissNotification(id);
                        else
                            notificationService.activeList.remove(0);
                    } else {
                        notificationService.activeList.remove(0);
                    }
                }
            }
            root.dragOffset = 0;
        }

        function closeNotification() {
            let d = (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData;
            if (root.isRemovingNotif || !currentNotifData || root.effectiveHover || root.isHovered || (d && d.isLocked))
                return ;

            root.isRemovingNotif = true;
            displayTimer.stop();
        }

        function closeNotificationImmediately() {
            unhoverDebounceTimer.stop();
            effectiveHover = false;
            root.isRemovingNotif = true;
            displayTimer.stop();
            root.dragOffset = 0;
            let d = (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData;
            if (d)
                d.unlock(root.lockScope);

            root.isRemovingNotif = false;
            dismissActiveNotifications();
        }

        function restartDisplayTimer() {
            if (!root.isHovered)
                displayTimer.restart();

        }

        onIsRemovingNotifChanged: {
            if (isRemovingNotif)
                removalFallbackTimer.restart();
            else
                removalFallbackTimer.stop();
        }
        onIsHoveredChanged: {
            let d = (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData;
            if (isHovered) {
                unhoverDebounceTimer.stop();
                effectiveHover = true;
                displayTimer.stop();
                if (d)
                    d.lock(root.lockScope);

            } else {
                unhoverDebounceTimer.restart();
            }
        }
        onCurrentNotifDataChanged: {
            Qt.callLater(pruneActiveNotifications);
            if (currentNotifData) {
                root.isRemovingNotif = false;
                root.dragOffset = 0;
                if (!notifDataA && !notifDataB) {
                    activeSlot = "A";
                    notifDataA = currentNotifData;
                    notifDataB = null;
                    slotAHolder.opacity = 1;
                    slotAHolder.scale = 1;
                    slotATranslate.y = 0;
                    slotBHolder.opacity = 0;
                    slotBHolder.scale = 0.98;
                    slotBTranslate.y = 4;
                } else {
                    if (activeSlot === "A") {
                        notifDataB = currentNotifData;
                        activeSlot = "B";
                        contentTransitionAnim.startTransition(false);
                    } else {
                        notifDataA = currentNotifData;
                        activeSlot = "A";
                        contentTransitionAnim.startTransition(true);
                    }
                }
                if (!root.effectiveHover && !root.isHovered) {
                    root.remainingTimeRatio = 1;
                    displayTimer.restart();
                } else {
                    displayTimer.stop();
                    currentNotifData.lock(root.lockScope);
                }
            }
        }
        opacity: {
            if (root.notifProgress <= 0.001)
                return 0;

            if (root.openProgress > 0)
                return Math.min(1, Math.max(0, (0.35 - root.openProgress) / 0.35)) * root.notifProgress;

            return root.notifProgress;
        }
        scale: {
            if (root.openProgress > 0)
                return 0.95 + 0.05 * Math.min(1, Math.max(0, (0.35 - root.openProgress) / 0.35));

            return 0.95 + 0.05 * root.notifProgress;
        }
        visible: opacity > 0.001
        clip: true

        // The active list is normally cleared when the notifProgress animation
        // finishes. If animations are disabled the Behavior never emits
        // runningChanged, leaving the notification active and suppressing every
        // OSD (Caps Lock, volume, brightness) forever.
        Timer {
            id: removalFallbackTimer

            // Matches the longest removal animation; it collapses to 0 when
            // animations are disabled, which is exactly when the Behavior never
            // runs and the notification would stay stuck.
            interval: Constants.animExpressive
            repeat: false
            onTriggered: {
                if (root.isRemovingNotif) {
                    root.isRemovingNotif = false;
                    root.dismissActiveNotifications();
                }
            }
        }

        Timer {
            id: unhoverDebounceTimer

            interval: 350
            repeat: false
            onTriggered: {
                if (!root.isHovered) {
                    root.effectiveHover = false;
                    let d = (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData;
                    if (d) {
                        d.unlock(root.lockScope);
                        root.remainingTimeRatio = (d.progress !== undefined) ? Math.max(0.05, Math.min(1, d.progress)) : 1;
                    } else {
                        root.remainingTimeRatio = 1;
                    }
                    if (hasActiveNotifications && !isRemovingNotif && !isExpandedOpen)
                        displayTimer.restart();

                }
            }
        }

        Connections {
            function onCountChanged() {
                Qt.callLater(pruneActiveNotifications);
            }

            target: (notificationService && notificationService.activeList) ? notificationService.activeList : null
        }

        Connections {
            function onPopupChanged() {
                let d = (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData;
                if (d && !d.popup && !root.effectiveHover && !root.isHovered && !d.isLocked)
                    closeNotification();

            }

            target: (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData
        }

        Timer {
            id: displayTimer

            interval: {
                let d = (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData;
                if (!d)
                    return Math.max(250, Math.round(5500 * root.remainingTimeRatio));

                if (d.urgency === 2)
                    return -1;

                if (d.summary === "Volume" || d.summary === "Brightness" || d.summary === "Microphone")
                    return Math.max(250, Math.round(1800 * root.remainingTimeRatio));

                if (d.summary === "Power Menu")
                    return Math.max(250, Math.round(10000 * root.remainingTimeRatio));

                return Math.max(250, Math.round(5500 * root.remainingTimeRatio));
            }
            repeat: false
            onTriggered: {
                let d = (activeSlot === "A" ? notifDataA : notifDataB) || currentNotifData;
                if (!root.effectiveHover && !root.isHovered && (!d || !d.isLocked))
                    closeNotification();

            }
        }

        HoverHandler {
            id: notifHoverHandler

            enabled: root.notifProgress > 0 && root.openProgress === 0
        }

        MouseArea {
            id: notifMouseArea

            z: 50
            anchors.fill: parent
            enabled: root.notifProgress > 0 && root.openProgress === 0
            hoverEnabled: enabled
            cursorShape: (root.notifProgress > 0 && root.openProgress === 0) ? Qt.PointingHandCursor : Qt.ArrowCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => {
                if (root.openProgress > 0) {
                } else if (root.notifProgress > 0) {
                    closeNotificationImmediately();
                }
            }
        }

        DragHandler {
            id: dragHandler

            target: null
            xAxis.enabled: root.notifProgress > 0 && root.openProgress === 0
            yAxis.enabled: root.notifProgress > 0 && root.openProgress === 0
            onTranslationChanged: {
                if (root.notifProgress === 0 || root.openProgress > 0)
                    return ;

                if (Math.abs(translation.x) > Math.abs(translation.y))
                    root.dragOffset = translation.x;
                else if (translation.y < -15)
                    closeNotification();
            }
            onActiveChanged: {
                if (!active) {
                    if (Math.abs(root.dragOffset) > root.width / 4)
                        closeNotificationImmediately();
                    else
                        snapBackAnim.restart();
                }
            }
        }

        NumberAnimation {
            id: snapBackAnim

            target: root
            property: "dragOffset"
            to: 0
            duration: Constants.animFast
            easing.type: Easing.OutBack
        }

        Item {
            id: slotAHolder

            anchors.fill: parent
            opacity: 1
            scale: 1
            visible: opacity > 0.001

            NotificationCenter.NotificationDelegateContent {
                id: contentA

                anchors.fill: parent
                notifData: root.notifDataA
                isConvex: root.isConvex
            }

            transform: Translate {
                id: slotATranslate

                y: 0
            }

        }

        Item {
            id: slotBHolder

            anchors.fill: parent
            opacity: 0
            scale: 0.98
            visible: opacity > 0.001

            NotificationCenter.NotificationDelegateContent {
                id: contentB

                anchors.fill: parent
                notifData: root.notifDataB
                isConvex: root.isConvex
            }

            transform: Translate {
                id: slotBTranslate

                y: 4
            }

        }

        ParallelAnimation {
            id: contentTransitionAnim

            property bool targetIsA: true

            function startTransition(toA) {
                targetIsA = toA;
                restart();
            }

            NumberAnimation {
                target: contentTransitionAnim.targetIsA ? slotBHolder : slotAHolder
                property: "opacity"
                to: 0
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: contentTransitionAnim.targetIsA ? slotBHolder : slotAHolder
                property: "scale"
                to: 0.98
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: contentTransitionAnim.targetIsA ? slotBTranslate : slotATranslate
                property: "y"
                to: -4
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

            SequentialAnimation {
                PauseAnimation {
                    duration: Constants.animFast / 5
                }

                ParallelAnimation {
                    NumberAnimation {
                        target: contentTransitionAnim.targetIsA ? slotAHolder : slotBHolder
                        property: "opacity"
                        to: 1
                        duration: Constants.animSlow
                        easing.type: Easing.OutCubic
                    }

                    NumberAnimation {
                        target: contentTransitionAnim.targetIsA ? slotAHolder : slotBHolder
                        property: "scale"
                        to: 1
                        duration: Constants.animSlow
                        easing.type: Easing.OutQuint
                    }

                    NumberAnimation {
                        target: contentTransitionAnim.targetIsA ? slotATranslate : slotBTranslate
                        property: "y"
                        to: 0
                        duration: Constants.animSlow
                        easing.type: Easing.OutQuint
                    }

                }

            }

        }

        transform: Translate {
            x: root.dragOffset
        }
    }
}
