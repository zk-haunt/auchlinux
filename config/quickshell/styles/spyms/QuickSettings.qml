import QtQuick
import Quickshell.Services.UPower
import Quickshell.Widgets
import qs.common
import qs.mixer
import qs.network
import qs.services
import qs.widgets
import "fluent.js" as F

// The Action Centre: Windows 11's quick settings over the taskbar's right end,
// from its Wi-Fi / sound / battery button (Super+Shift+Z; Super+Alt+M too):
//   playing    when a player has something: cover, title, controls
//   settings   Wi-Fi, Bluetooth, airplane, night light, do not disturb, stay
//              awake (chevrons open pages), brightness, volume, battery, Settings
// Pages (Bus.cardPage): "wifi", "bluetooth", "sound" (WifiCard, BluetoothCard,
// Mixer); the next open is the main page. Names are plain text.
Flyout {
    id: root

    // The page showing: "" (the quick settings), "wifi", "bluetooth" or
    // "sound". It follows Bus.cardPage while this card is open, and keeps
    // the page it had while the flyout slides away.
    property string page: ""
    // Whether this flyout has Brightness polling: hold() and release() go in
    // pairs.
    property bool holdingBrightness: false
    // the cover as onmeds' music card shows it: a local file or the player's
    // web address (Media.art is the local-only one)
    readonly property string art: String(Media.player?.trackArtUrl ?? "")
    // The tallest a page's body gets: 520, less on a screen too short for
    // that over the taskbar (with the media card above, the page's header,
    // and 12 px kept clear at the top).
    readonly property real bodyRoom: {
        const free = root.modelData.height - F.taskbarHeight - 2 * root.pad - 12
            - (Media.present ? media.height + column.spacing : 0)
            - (subPage.topPadding + header.height + subPage.spacing + subPage.bottomPadding);
        return Math.max(160, Math.min(520, free));
    }

    name: "quick"
    align: "right"
    bare: true
    // A Wi-Fi password is typed on the Wi-Fi page.
    keyboardOnDemand: true
    panelWidth: 360
    panelHeight: column.implicitHeight

    // Turn to page `p` ("" for the quick settings; an unknown page is that
    // too). While open, the new page slides in: from the right going into a
    // page, from the left coming back.
    function setPage(p, animate) {
        const next = ["wifi", "bluetooth", "sound"].includes(p) ? p : "";
        if (next === root.page)
            return;
        root.page = next;
        scroller.contentY = 0;
        if (animate) {
            slideIn.from = next === "" ? -32 : 32;
            pageIn.restart();
        } else {
            pageIn.stop();
            slide.opacity = 1;
            slide.x = 0;
        }
    }

    // follow Bus.cardPage while this card is open; checked a moment later, so a
    // panel opening elsewhere doesn't flip this one as it slides away
    function follow() {
        if (Bus.card === root.name)
            root.setPage(Bus.cardPage, root.open);
    }

    // Brightness reads the backlight only while some panel holds it: here,
    // while the main page shows (its slider appears once the first read
    // finds a backlight).
    function syncBrightness() {
        const want = root.open && root.page === "";
        if (want === root.holdingBrightness)
            return;
        root.holdingBrightness = want;
        if (want)
            Brightness.hold();
        else
            Brightness.release();
    }

    onOpenChanged: {
        if (root.open) {
            root.setPage(Bus.cardPage, false);
            // The switches as the system has them now, not as of the last
            // 30 s read.
            Toggles.refresh();
        }
        root.syncBrightness();
    }
    onPageChanged: root.syncBrightness()
    Component.onDestruction: if (root.holdingBrightness) Brightness.release()

    Connections {
        target: Bus
        function onCardPageChanged() {
            Qt.callLater(root.follow);
        }
    }

    Column {
        id: column

        width: root.panelWidth
        spacing: 12

        // ── What's playing ─────────────────────────────────────────────────
        FCard {
            id: media

            width: parent.width
            height: 96
            visible: Media.present

            // The cover, its corners rounded; the note until (or unless) a
            // local cover loads.
            ClippingRectangle {
                id: cover

                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 58
                height: 58
                radius: F.controlRadius
                color: Theme.withAlpha(Theme.text, F.fill.rest)

                FIcon {
                    anchors.centerIn: parent
                    visible: coverImage.status !== Image.Ready
                    name: "music_note_2"
                    size: 24
                    color: Theme.withAlpha(Theme.text, F.fill.secondary)
                }

                Image {
                    id: coverImage

                    anchors.fill: parent
                    visible: status === Image.Ready
                    source: root.art
                    sourceSize: Qt.size(116, 116)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            Column {
                x: cover.x + cover.width + 12
                anchors.verticalCenter: parent.verticalCenter
                width: controls.x - x - 8
                spacing: 2

                // A track without a title shows the player's name.
                Label {
                    width: parent.width
                    text: Media.player?.trackTitle || Media.player?.identity || ""
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }

                Label {
                    width: parent.width
                    visible: text !== ""
                    text: Media.player?.trackArtist ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: Theme.withAlpha(Theme.text, F.fill.secondary)
                }
            }

            Row {
                id: controls

                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                FButton {
                    width: 40
                    height: 40
                    enabled: Media.player?.canGoPrevious ?? false
                    opacity: enabled ? 1 : 0.4
                    onClicked: Media.player?.previous()

                    FIcon {
                        anchors.centerIn: parent
                        name: "previous"
                        filled: true
                    }
                }

                FButton {
                    width: 40
                    height: 40
                    enabled: Media.player?.canTogglePlaying ?? false
                    opacity: enabled ? 1 : 0.4
                    onClicked: Media.player?.togglePlaying()

                    FIcon {
                        anchors.centerIn: parent
                        name: Media.playing ? "pause" : "play"
                        filled: true
                    }
                }

                FButton {
                    width: 40
                    height: 40
                    enabled: Media.player?.canGoNext ?? false
                    opacity: enabled ? 1 : 0.4
                    onClicked: Media.player?.next()

                    FIcon {
                        anchors.centerIn: parent
                        name: "next"
                        filled: true
                    }
                }
            }
        }

        // ── The settings, or one of their pages ────────────────────────────
        FCard {
            width: parent.width
            height: pager.height

            Item {
                id: pager

                width: parent.width
                height: root.page === "" ? mainPage.implicitHeight : subPage.implicitHeight
                // A page sliding in stays inside the card.
                clip: true

                // A page coming in: it fades in as it slides the last 32 px.
                ParallelAnimation {
                    id: pageIn

                    NumberAnimation {
                        target: slide
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: F.enterMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: F.enterCurve
                    }

                    NumberAnimation {
                        id: slideIn

                        target: slide
                        property: "x"
                        to: 0
                        duration: F.enterMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: F.enterCurve
                    }
                }

                Item {
                    id: slide

                    width: parent.width
                    height: parent.height

                    // ── Main page: the tiles, the sliders, the footer ──────
                    Column {
                        id: mainPage

                        width: parent.width
                        visible: root.page === ""

                        Column {
                            width: parent.width
                            topPadding: 20
                            bottomPadding: 20
                            spacing: 20

                            // Three 96 px tiles across, centred: 24 px each side.
                            Grid {
                                x: (parent.width - width) / 2
                                columns: 3
                                spacing: 12

                                // Fluent's wifi_1 is the full-strength glyph.
                                ToggleTile {
                                    icon: Toggles.wifi ? "wifi_1" : "wifi_off"
                                    label: "Wi-Fi"
                                    checked: Toggles.wifi
                                    hasPage: true
                                    onToggled: Toggles.flip("wifi")
                                    onOpened: Bus.cardPage = "wifi"
                                }

                                ToggleTile {
                                    icon: Toggles.bluetooth ? "bluetooth" : "bluetooth_disabled"
                                    label: "Bluetooth"
                                    checked: Toggles.bluetooth
                                    hasPage: true
                                    onToggled: Toggles.flip("bluetooth")
                                    onOpened: Bus.cardPage = "bluetooth"
                                }

                                ToggleTile {
                                    icon: "airplane"
                                    label: "Airplane mode"
                                    checked: Toggles.airplane
                                    onToggled: Toggles.flip("airplane")
                                }

                                ToggleTile {
                                    icon: "weather_moon"
                                    label: "Night light"
                                    checked: Toggles.nightlight
                                    onToggled: Toggles.flip("nightlight")
                                }

                                // Popups held back (critical ones still show).
                                ToggleTile {
                                    icon: "alert_snooze"
                                    label: "Do not disturb"
                                    checked: Notifs.dnd
                                    onToggled: Notifs.dnd = !Notifs.dnd
                                }

                                // Caffeine: no screen-off, no sleep.
                                ToggleTile {
                                    icon: "drink_coffee"
                                    label: "Stay awake"
                                    checked: Toggles.caffeine
                                    onToggled: Toggles.flip("caffeine")
                                }

                                // Dark or light, the whole desktop: the
                                // colours, GTK and the apps that ask
                                // (wall-menu.sh mode). The terminal stays dark.
                                ToggleTile {
                                    icon: "dark_theme"
                                    label: "Dark mode"
                                    checked: Toggles.dark
                                    onToggled: Toggles.flip("dark")
                                }

                                // On while the microphone is live.
                                ToggleTile {
                                    icon: Audio.micMuted ? "mic_off" : "mic"
                                    label: "Microphone"
                                    checked: Audio.hasMic && !Audio.micMuted
                                    onToggled: Audio.toggleMic()
                                }

                                // The power-saver profile; off is balanced.
                                ToggleTile {
                                    icon: "battery_saver"
                                    label: "Energy saver"
                                    checked: PowerProfiles.profile === PowerProfile.PowerSaver
                                    onToggled: PowerProfiles.profile = checked ? PowerProfile.Balanced : PowerProfile.PowerSaver
                                }
                            }

                            // The sliders, 20 px in, each between two 40 px
                            // slots so both tracks line up.
                            Column {
                                x: 20
                                width: parent.width - 40
                                spacing: 8

                                // Brightness, on a screen with a backlight.
                                Item {
                                    width: parent.width
                                    height: 40
                                    visible: Brightness.present

                                    FIcon {
                                        width: 40
                                        height: 40
                                        name: "brightness_low"
                                    }

                                    FSlider {
                                        x: 44
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 88
                                        value: Brightness.value
                                        onMoved: v => Brightness.set(v)
                                    }
                                }

                                // Volume: the speaker mutes and unmutes (muted
                                // shows on the speaker only; the slider keeps
                                // the level); the chevron opens the mixer.
                                Item {
                                    width: parent.width
                                    height: 40

                                    FButton {
                                        width: 40
                                        height: 40
                                        enabled: Audio.hasOutput
                                        opacity: enabled ? 1 : 0.4
                                        onClicked: Audio.toggleMute()

                                        FIcon {
                                            anchors.centerIn: parent
                                            name: Audio.muted || Audio.volume === 0 ? "speaker_mute" : Audio.volume < 0.34 ? "speaker_0" : Audio.volume < 0.67 ? "speaker_1" : "speaker_2"
                                        }
                                    }

                                    // 0-100 %: past 100 % is the mixer's.
                                    FSlider {
                                        x: 44
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 88
                                        enabled: Audio.hasOutput
                                        opacity: enabled ? 1 : 0.4
                                        to: 1
                                        value: Audio.volume / Audio.span
                                        onMoved: v => Audio.setVolume(v * Audio.span)
                                    }

                                    FButton {
                                        anchors.right: parent.right
                                        width: 40
                                        height: 40
                                        onClicked: Bus.cardPage = "sound"

                                        FIcon {
                                            anchors.centerIn: parent
                                            name: "chevron_right"
                                        }
                                    }
                                }
                            }
                        }

                        // The footer: the battery, and Settings. Its icons sit
                        // under the slider rows' (centred 40 px from either
                        // side).
                        Item {
                            width: parent.width
                            height: 48

                            // a footer strip a shade darker (as Windows'), square under the sliders,
                            // rounded with the card's bottom corners
                            Rectangle {
                                x: 1
                                width: parent.width - 2
                                height: parent.height - 1
                                radius: F.radius - 1
                                topLeftRadius: 0
                                topRightRadius: 0
                                color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.5)
                            }

                            Rectangle {
                                x: 1
                                width: parent.width - 2
                                height: 1
                                color: Theme.withAlpha(Theme.text, F.fill.stroke)
                            }

                            FIcon {
                                x: 20
                                width: 40
                                height: parent.height
                                visible: Battery.present
                                name: Battery.charging ? "battery_charge" : "battery_" + Math.max(0, Math.min(10, Math.round(Battery.percent / 10)))
                            }

                            Label {
                                x: 56
                                anchors.verticalCenter: parent.verticalCenter
                                visible: Battery.present
                                text: Battery.percent + "%"
                                font.pixelSize: 13
                            }

                            FButton {
                                anchors.horizontalCenter: parent.right
                                anchors.horizontalCenterOffset: -40
                                anchors.verticalCenter: parent.verticalCenter
                                width: 36
                                height: 36
                                onClicked: {
                                    Bus.card = "";
                                    Bus.settingsOpen = true;
                                }

                                FIcon {
                                    anchors.centerIn: parent
                                    name: "settings"
                                }
                            }
                        }
                    }

                    // ── A page: Wi-Fi, Bluetooth or Sound ──────────────────
                    Column {
                        id: subPage

                        width: parent.width
                        visible: root.page !== ""
                        topPadding: 12
                        bottomPadding: 16
                        spacing: 8

                        // back, the page's name, and what the page's card has by its name (switch,
                        // network menu, 150 % and pavucontrol)
                        Item {
                            id: header

                            x: 8
                            width: parent.width - 16
                            height: 36

                            FButton {
                                id: back

                                width: 36
                                height: 36
                                onClicked: Bus.cardPage = ""

                                FIcon {
                                    anchors.centerIn: parent
                                    name: "chevron_left"
                                }
                            }

                            Column {
                                x: back.width + 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: tools.x - x - 8

                                Label {
                                    width: parent.width
                                    text: ({ wifi: "Wi-Fi", bluetooth: "Bluetooth", sound: "Sound" })[root.page] ?? ""
                                    elide: Text.ElideRight
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                Label {
                                    visible: root.page === "bluetooth" && bluetooth.enabled && (bluetooth.adapter?.discovering ?? false)
                                    width: parent.width
                                    text: "Looking for devices…"
                                    elide: Text.ElideRight
                                    font.pixelSize: Theme.smallSize
                                    color: Theme.textMuted
                                }
                            }

                            Row {
                                id: tools

                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4

                                FButton {
                                    id: boost

                                    visible: root.page === "sound"
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: boostText.implicitWidth + 16
                                    checked: mixer.overdrive
                                    onClicked: mixer.setOverdrive(!mixer.overdrive)

                                    Label {
                                        id: boostText

                                        anchors.centerIn: parent
                                        text: "150%"
                                        font.pixelSize: Theme.smallSize
                                        color: mixer.overdrive ? Theme.primary : Theme.textMuted
                                    }

                                    Tooltip {
                                        target: boost
                                        hovered: boost.hovered
                                        text: mixer.overdrive ? "Sliders go up to 150 %. Click for 100 %" : "Let sliders go past 100 %, up to 150 %"
                                    }
                                }

                                FButton {
                                    id: pavu

                                    visible: root.page === "sound" && mixer.hasPavucontrol
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: mixer.launch(["sh", "-c", "pavucontrol-qt || pavucontrol"])

                                    FIcon {
                                        anchors.centerIn: parent
                                        name: "settings"
                                    }

                                    Tooltip {
                                        target: pavu
                                        hovered: pavu.hovered
                                        text: "pavucontrol: profiles, ports, moving an app to another output"
                                    }
                                }

                                FButton {
                                    id: netMenu

                                    visible: root.page === "wifi"
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: {
                                        Bus.card = "";
                                        Run.app([Paths.script("network/net-menu.sh")]);
                                    }

                                    FIcon {
                                        anchors.centerIn: parent
                                        name: "options"
                                    }

                                    Tooltip {
                                        target: netMenu
                                        hovered: netMenu.hovered
                                        text: "Connection details, VPN and DNS (the network menu)"
                                    }
                                }

                                FSwitch {
                                    visible: root.page === "wifi" || root.page === "bluetooth"
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: root.page === "wifi" ? wifi.enabled : bluetooth.enabled
                                    onToggled: Toggles.flip(root.page)
                                }
                            }
                        }

                        // The page's body, 16 px in. It scrolls when taller
                        // than bodyRoom (520 px at most); only the page
                        // showing scans, discovers or tracks its streams.
                        Item {
                            x: 16
                            width: parent.width - 32
                            height: scroller.height

                            Flickable {
                                id: scroller

                                width: parent.width
                                height: Math.min(contentHeight, root.bodyRoom)
                                contentWidth: width
                                contentHeight: root.page === "wifi" ? wifi.implicitHeight
                                    : root.page === "bluetooth" ? bluetooth.implicitHeight
                                    : root.page === "sound" ? mixer.implicitHeight
                                    : 0
                                flickableDirection: Flickable.VerticalFlick
                                boundsBehavior: Flickable.StopAtBounds
                                interactive: contentHeight > height
                                clip: true

                                WifiCard {
                                    id: wifi

                                    header: false

                                    width: scroller.width
                                    visible: root.page === "wifi"
                                    shown: root.open && root.page === "wifi"
                                }

                                BluetoothCard {
                                    id: bluetooth

                                    header: false

                                    width: scroller.width
                                    visible: root.page === "bluetooth"
                                    shown: root.open && root.page === "bluetooth"
                                }

                                Mixer {
                                    id: mixer

                                    header: false

                                    width: scroller.width
                                    visible: root.page === "sound"
                                    open: root.open && root.page === "sound"
                                }
                            }

                            // Where in the body you are, while it scrolls: a
                            // thin bar by the card's right edge.
                            Rectangle {
                                visible: scroller.interactive
                                x: parent.width + 7
                                y: scroller.visibleArea.yPosition * scroller.height
                                width: 2
                                height: scroller.visibleArea.heightRatio * scroller.height
                                radius: 1
                                color: Theme.withAlpha(Theme.text, 0.45)
                            }
                        }
                    }
                }
            }
        }
    }

    // A Windows slider: 4 px accent track, 20 px thumb whose dot grows on hover.
    // `value` 0 to `to`; moved(v) reports, set `value` from the source.
    component FSlider: Item {
        id: root

        property real value: 0
        property real to: 1
        readonly property real fraction: to > 0 ? Math.max(0, Math.min(1, value / to)) : 0

        signal moved(real v)

        implicitWidth: 200
        implicitHeight: 24

        function at(x) {
            return Math.max(0, Math.min(1, (x - 10) / Math.max(1, width - 20))) * to;
        }

        Rectangle {
            id: track

            x: 10
            width: parent.width - 20
            height: 4
            radius: 2
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.withAlpha(Theme.text, 0.35)

            Rectangle {
                width: track.width * root.fraction
                height: parent.height
                radius: 2
                color: Theme.primary
            }
        }

        Rectangle {
            id: thumb

            x: 10 + track.width * root.fraction - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            radius: 10
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

            Rectangle {
                anchors.centerIn: parent
                width: mouse.pressed ? 10 : mouse.containsMouse ? 14 : 12
                height: width
                radius: width / 2
                color: Theme.primary
                Behavior on width {
                    NumberAnimation { duration: 120 }
                }
            }
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onPressed: m => root.moved(root.at(m.x))
            onPositionChanged: m => {
                if (pressed)
                    root.moved(root.at(m.x));
            }
            onWheel: e => root.moved(Math.max(0, Math.min(root.to, root.value + (e.angleDelta.y > 0 ? 0.05 : -0.05) * root.to)))
        }
    }

    // A Windows toggle switch, 40 × 20: an outlined pill with a small knob on
    // the left when off, accent-filled with the knob on the right when on. A
    // click calls toggled(); set `checked` from what it controls.
    component FSwitch: Item {
        id: root

        property bool checked: false

        signal toggled

        implicitWidth: 40
        implicitHeight: 20

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.checked ? (mouse.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary)
                : mouse.containsMouse ? Theme.withAlpha(Theme.text, F.fill.hover) : "transparent"
            border.width: root.checked ? 0 : 1
            border.color: Theme.withAlpha(Theme.text, 0.6)

            Rectangle {
                readonly property int size: mouse.pressed ? 14 : mouse.containsMouse ? 14 : 12

                anchors.verticalCenter: parent.verticalCenter
                x: root.checked ? parent.width - width - 4 : 4
                width: mouse.pressed ? 17 : size
                height: size
                radius: height / 2
                color: root.checked ? Theme.primaryContent : Theme.withAlpha(Theme.text, 0.8)
                Behavior on x {
                    NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                }
            }
        }

        MouseArea {
            id: mouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggled()
        }
    }

    // A quick setting tile (96 x 48) with its name under it; one with a page is
    // split: left toggles, the chevron opens the page. Accent when on.
    component ToggleTile: Item {
        id: root

        property string icon
        property string label
        property bool checked: false
        // Shows the chevron; a click on it calls opened().
        property bool hasPage: false

        signal toggled
        signal opened

        implicitWidth: 96
        implicitHeight: 48 + 6 + name.implicitHeight

        readonly property color fill: checked ? Theme.primary : Theme.withAlpha(Theme.text, F.fill.rest)
        readonly property color ink: checked ? Theme.primaryContent : Theme.text

        Rectangle {
            id: tile

            width: parent.width
            height: 48
            radius: F.controlRadius
            color: root.fill
            border.width: root.checked ? 0 : 1
            border.color: Theme.withAlpha(Theme.text, F.fill.stroke)

            // Toggle part (all of it when there's no page).
            Rectangle {
                width: root.hasPage ? parent.width - 34 : parent.width
                height: parent.height
                radius: F.controlRadius
                color: toggleMouse.pressed ? Theme.withAlpha(root.ink, 0.12) : toggleMouse.containsMouse ? Theme.withAlpha(root.ink, 0.08) : "transparent"

                FIcon {
                    anchors.centerIn: parent
                    name: root.icon
                    filled: root.checked
                    size: 18
                    color: root.ink
                }

                MouseArea {
                    id: toggleMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.toggled()
                }
            }

            // Chevron part.
            Rectangle {
                visible: root.hasPage
                x: parent.width - 34
                width: 34
                height: parent.height
                radius: F.controlRadius
                color: pageMouse.pressed ? Theme.withAlpha(root.ink, 0.12) : pageMouse.containsMouse ? Theme.withAlpha(root.ink, 0.08) : "transparent"

                Rectangle {
                    width: 1
                    height: 24
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.withAlpha(root.ink, 0.25)
                }

                FIcon {
                    anchors.centerIn: parent
                    name: "chevron_right"
                    size: 14
                    color: root.ink
                }

                MouseArea {
                    id: pageMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.opened()
                }
            }
        }

        Label {
            id: name

            y: 48 + 6
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.label
            elide: Text.ElideRight
            font.pixelSize: 12
            color: Theme.text
        }
    }
}
