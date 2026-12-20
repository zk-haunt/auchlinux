import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// The dynamic island (Settings → Appearance; onmeds' bar, after prism-shell's):
// one pill in the middle of the bar that changes shape for what's going on,
// most pressing first:
//
//   osd     a volume, brightness, mic, night light or Caps Lock change: its
//           icon, a level bar and the value (Notifs.osd), for 1.6 s
//   notif   a new notification (Notifs.arrived, unless critical): the app's
//           picture, the title and a line of it, up to two of its buttons;
//           5 s (longer while the pointer is on it), one after another
//   live    a live activity (services/Activities.qml): the screen being
//           recorded or packages being updated (over the music), downloads
//           not finished or a build running (under it); a click: stop the
//           recording, the updates tab, the Downloads folder
//   media   something playing: the cover, the title and artist, a visualiser
//   idle    the weather: its icon and the temperature (hidden without it)
//
// It changes shape the way the Eclipse style's island does (styles/eclipse,
// IslandCenterPill.qml): one progress, `morph`, from what showed to what
// shows now. The width eases across, what showed is gone in the first 15 %,
// and the new one fades and grows in over the rest. A click: the controls,
// the notification's own action (else the notifications card), the music
// card, the weather. While it shows, the corner pop-ups and the volume
// pop-up stay away (Notifs.islandTakes / islandShows).
Item {
    id: root

    // the OSD's last change
    property string osdIcon: ""
    property string osdLabel: ""
    property string osdText: ""
    property int osdValue: -1
    property bool osdOn: false
    // the sound pushed past 100 %: red, as the OSD and the mixer show it
    readonly property bool osdOver: osdValue > 100

    // notifications waiting their turn, and the one showing
    property var queue: []
    property var notif: null

    // what plays is already the title of the window in front (a video in the
    // browser): the bar's app shows those words, so the island keeps to the
    // cover and the visualiser
    readonly property bool titleShown: {
        const t = (Media.player?.trackTitle ?? "").trim().toLowerCase();
        const w = (Hyprland.activeToplevel?.title ?? "").toLowerCase();
        return t.length > 3 && w.includes(t);
    }

    // the live activity showing: an urgent one over the music, a quiet one under it
    readonly property var live: Activities.urgent[0] ?? (Media.lately ? null : Activities.quiet[0] ?? null)
    readonly property string mode: osdOn ? "osd" : notif ? "notif" : live ? "live" : Media.lately ? "media" : Weather.ready ? "idle" : ""

    readonly property real wantWidth: mode === "osd" ? 230
        : mode === "notif" ? Math.min(420, notifRow.implicitWidth + 28)
        : mode === "live" ? Math.min(330, liveRow.implicitWidth + 28)
        : mode === "media" ? Math.min(330, mediaRow.implicitWidth + 28)
        : mode === "idle" ? idleRow.implicitWidth + 28 : 0

    // live activities are looked for while the island shows
    readonly property bool looking: Notifs.islandShows
    // counted once whatever order these come in (a change can come before
    // onCompleted while the item is put in place)
    property bool activitiesCounted: false
    function countActivities(on) {
        if (on !== activitiesCounted) {
            Activities.users += on ? 1 : -1;
            activitiesCounted = on;
        }
    }
    onLookingChanged: countActivities(looking)
    Component.onCompleted: {
        countActivities(looking);
        morphMode = mode;
    }
    Component.onDestruction: countActivities(false)

    function showNext() {
        if (queue.length === 0) {
            notif = null;
            notifTimer.stop();
            return;
        }
        notif = queue[0];
        queue = queue.slice(1);
        notifTimer.restart();
    }

    function imageOf(n) {
        if (!n)
            return "";
        const pick = n.image || n.appIcon;
        if (!pick)
            return "";
        if (pick.startsWith("/"))
            return "file://" + pick;
        if (pick.startsWith("file://") || pick.startsWith("image://"))
            return pick;
        if (pick.includes("://"))
            return "";
        return Quickshell.iconPath(pick, true);
    }

    function invoke(action) {
        const n = notif;
        action.invoke();
        if (n && !n.resident)
            n.dismiss();
        showNext();
    }

    // ── The morph ─────────────────────────────────────────────────────────
    // what showed before the last change, and the width it had then
    property string fromMode: ""
    property real fromWidth: dot
    property real morph: 1
    // nothing to show: a dot, which fades as it shrinks
    readonly property real dot: Theme.barHeight
    // the width wanted, eased when it changes within one mode (a longer
    // notification, a new song)
    property real settled: wantWidth
    Behavior on settled {
        enabled: root.morph >= 1
        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuint }
    }
    readonly property real toWidth: mode === "" ? dot : settled

    onModeChanged: {
        fromWidth = width;
        fromMode = morph < 0.15 ? fromMode : morphMode;
        morphMode = mode;
        morphAnim.stop();
        // the OSD comes in fast and goes a little slower; the rest take
        // their time, decelerating
        const quick = mode === "osd" || fromMode === "osd" || mode === "";
        morphAnim.duration = mode === "osd" ? Theme.fast : quick ? Theme.normal : Theme.slow;
        morphAnim.easing.type = quick ? Easing.OutCubic : Easing.OutQuint;
        morph = 0;
        morphAnim.start();
    }
    // the mode the morph heads to (kept apart from mode, so onModeChanged can
    // still read the one before)
    property string morphMode: ""

    NumberAnimation {
        id: morphAnim
        target: root
        property: "morph"
        to: 1
    }

    // a part's opacity: the one coming in after the first 15 %, the one
    // going out within it
    function fade(m) {
        if (m === mode)
            return Math.max(0, Math.min(1, (morph - 0.15) / 0.85));
        if (m === fromMode)
            return Math.max(0, 1 - morph / 0.15);
        return 0;
    }
    // and its size: the one coming in grows from 94 %
    function grow(m) {
        return m === mode ? 0.94 + 0.06 * Math.max(0, Math.min(1, (morph - 0.15) / 0.85)) : 1;
    }

    visible: Notifs.islandShows && (mode !== "" || morphAnim.running)
    width: fromWidth + (toWidth - fromWidth) * morph
    implicitWidth: width
    implicitHeight: Theme.barHeight
    opacity: mode === "" ? 1 - morph : fromMode === "" ? Math.min(1, morph / 0.3) : 1

    Connections {
        target: Notifs
        function onOsd(kind, icon, label, text, value) {
            if (!Notifs.islandOsd)
                return;
            root.osdIcon = icon;
            root.osdLabel = label;
            root.osdText = text;
            root.osdValue = value;
            root.osdOn = true;
            osdTimer.restart();
        }
        function onArrived(n) {
            if (!Notifs.islandTakes || n.urgency === NotificationUrgency.Critical)
                return;
            root.queue = root.queue.concat([n]);
            if (!root.notif)
                root.showNext();
        }
    }

    // a notification dismissed elsewhere leaves the island too
    Connections {
        target: root.notif
        ignoreUnknownSignals: true
        function onClosed() {
            root.showNext();
        }
    }

    Timer {
        id: osdTimer
        interval: 1600
        onTriggered: root.osdOn = false
    }

    Timer {
        id: notifTimer
        interval: 5000
        onTriggered: {
            if (mouse.containsMouse)
                restart();
            else
                root.showNext();
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.mode === "notif" && root.notif?.urgency === NotificationUrgency.Critical ? Theme.errorContainer
            : Theme.barLines || Theme.barTabs ? "transparent" : Theme.islandFill
        border.color: Theme.barLines || Theme.barTabs ? "transparent" : root.mode === "osd" && root.osdOver ? Theme.withAlpha(Theme.error, 0.7)
            : root.mode === "osd" || root.mode === "notif" ? Theme.withAlpha(Theme.primary, 0.6) : Theme.islandBorder
        border.width: 1
        clip: true

        Behavior on border.color {
            ColorAnimation { duration: Theme.normal }
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: mouse.pressed ? Theme.pressLayer : Theme.hoverLayer
            opacity: mouse.containsMouse ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: Theme.fast }
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => {
                if (root.mode === "notif") {
                    if (m.button === Qt.RightButton) {
                        root.notif?.dismiss();
                        root.showNext();
                        return;
                    }
                    const def = root.notif?.actions.find(a => a.identifier === "default");
                    if (def)
                        root.invoke(def);
                    else {
                        Bus.toggleCard("notifications");
                        root.showNext();
                    }
                } else if (root.mode === "media") {
                    if (m.button === Qt.RightButton)
                        Media.player?.togglePlaying();
                    else
                        Bus.toggleCard("media");
                } else if (root.mode === "live") {
                    Activities.open(root.live);
                } else if (root.mode === "osd") {
                    Bus.toggleCard("controls");
                } else {
                    Bus.toggleCard("calendar");
                }
            }
        }

        // ── idle: the weather ─────────────────────────────────────────────
        Row {
            id: idleRow
            anchors.centerIn: parent
            spacing: 6
            opacity: root.fade("idle")
            scale: root.grow("idle")
            visible: opacity > 0

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.icon
                font.pixelSize: 15
                color: Theme.primary
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.temp + Weather.unit
                font.pixelSize: 12
            }
        }

        // ── live: an activity going on ────────────────────────────────────
        Row {
            id: liveRow
            anchors.centerIn: parent
            spacing: 7
            opacity: root.fade("live")
            scale: root.grow("live")
            visible: opacity > 0

            // a dot that breathes: it's going on
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 4
                color: root.live?.kind === "record" ? Theme.error : Theme.primary

                SequentialAnimation on opacity {
                    running: root.mode === "live"
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 700 }
                    NumberAnimation { to: 1; duration: 700 }
                }
            }

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: root.live?.icon ?? ""
                font.pixelSize: 15
                color: root.live?.kind === "record" ? Theme.error : Theme.primary
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 250)
                text: root.live?.text ?? ""
                elide: Text.ElideMiddle
                font.pixelSize: 12
            }
        }

        // ── media: cover, title, visualiser ───────────────────────────────
        Row {
            id: mediaRow
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(6, (parent.width - width) / 2)
            spacing: 8
            opacity: root.fade("media")
            scale: root.grow("media")
            visible: opacity > 0

            ClippingRectangle {
                id: cover

                anchors.verticalCenter: parent.verticalCenter
                width: Theme.barHeight - 8
                height: width
                radius: width / 2
                color: Theme.tileFillHigh

                Image {
                    anchors.fill: parent
                    source: Media.art
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 64
                    asynchronous: true
                }

                // a turn every 12 s, a 1.5° step with each of the
                // visualiser's readings (20 a second, services/Media.qml), so
                // both move in the same redraws of the bar: a smooth
                // animation here redrew it every frame for as long as music
                // played, and a timer of its own added frames between
                Connections {
                    target: Media
                    enabled: Media.playing && root.mode === "media"
                    function onLevelsChanged() {
                        cover.rotation = (cover.rotation + 1.5) % 360;
                    }
                }
            }

            // what's playing: from the player (plain text); left out while
            // the window in front already says it
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.titleShown
                width: Math.min(implicitWidth, 200)
                text: (Media.player?.trackTitle ?? "") + (Media.player?.trackArtist ? "  ·  " + Media.player.trackArtist : "")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: 12
            }

            Visualizer {
                anchors.verticalCenter: parent.verticalCenter
                color: Prefs.musicArtColours ? Media.artAccent : Theme.primary
                opacity: Media.playing ? 1 : 0.5
            }
        }

        // ── osd: icon, level, value ───────────────────────────────────────
        Row {
            anchors.centerIn: parent
            spacing: 10
            opacity: root.fade("osd")
            scale: root.grow("osd")
            visible: opacity > 0

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: root.osdIcon
                font.pixelSize: 15
                color: root.osdOver ? Theme.error : Theme.primary
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.osdValue >= 0
                width: 120
                height: 6
                radius: 3
                color: Theme.tileFillHigh

                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, root.osdValue / 100))
                    height: parent.height
                    radius: 3
                    color: root.osdOver ? Theme.error : Theme.primary

                    Behavior on width {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }
                }
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.osdValue >= 0 ? root.osdValue + "%" : root.osdLabel + (root.osdText ? "  " + root.osdText : "")
                textFormat: Text.PlainText
                color: root.osdOver ? Theme.error : Theme.text
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }

        // ── notif: picture, title, a line, buttons ────────────────────────
        Row {
            id: notifRow
            anchors.verticalCenter: parent.verticalCenter
            x: 6
            spacing: 8
            opacity: root.fade("notif")
            scale: root.grow("notif")
            visible: opacity > 0

            IconImage {
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: Theme.barHeight - 10
                source: root.imageOf(root.notif)
                visible: source !== ""
            }

            // a notification's text: from an app (plain text)
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 240)
                text: (root.notif?.summary ?? "") + (root.notif?.body ? "  ·  " + Markup.plain(root.notif.body).replace(/\s+/g, " ") : "")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: 12
                color: root.notif?.urgency === NotificationUrgency.Critical ? Theme.errorContainerContent : Theme.text
            }

            Repeater {
                model: (root.notif?.actions ?? []).filter(a => a.identifier !== "default").slice(0, 2)

                Rectangle {
                    id: button

                    required property var modelData

                    anchors.verticalCenter: parent.verticalCenter
                    width: buttonLabel.implicitWidth + 18
                    height: Theme.barHeight - 10
                    radius: height / 2
                    color: buttonArea.containsMouse ? Theme.primary : Theme.tileFillHigh

                    Label {
                        id: buttonLabel
                        anchors.centerIn: parent
                        text: button.modelData.text
                        textFormat: Text.PlainText
                        font.pixelSize: 11
                        color: buttonArea.containsMouse ? Theme.primaryContent : Theme.text
                    }

                    MouseArea {
                        id: buttonArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.invoke(button.modelData)
                    }
                }
            }
        }
    }
}
