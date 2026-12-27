import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.UPower
import Quickshell.Widgets
import qs.common
import qs.mixer
import qs.network
import qs.services
import qs.widgets
import "mac.js" as M

// tahoe's Control Centre (Super+Shift+Z; Bus.card "maccc"), under the menu
// bar's toggle icon:
//   top left     Wi-Fi, Bluetooth, Airplane (circle switches, rest opens page)
//   top right    Do Not Disturb; Dark Mode, Stay Awake
//   sliders      Display; Sound (chevron: the Sound page)
//   Now Playing  with controls     bottom row  Night Shift, mic, Low Power, screenshot
// Pages (Bus.cardPage): "wifi", "bluetooth", "sound" under a back arrow; the
// next open is the main page.
MPanel {
    id: root

    property var menuBar: null
    property string page: ""
    property bool holdingBrightness: false

    readonly property var wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: (wifiDevice?.networks.values ?? []).find(n => n.connected) ?? null
    readonly property var btConnected: (Bluetooth.defaultAdapter?.devices.values ?? []).filter(d => d.connected)
    readonly property real bodyRoom: Math.min(520, modelData.height - 200)
    readonly property real inner: panelWidth - 24
    readonly property real half: (inner - 10) / 2

    function setPage(p) {
        root.page = ["wifi", "bluetooth", "sound"].includes(p) ? p : "";
    }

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

    name: Style.route("controls").card
    bars: menuBar ? [menuBar] : []
    align: "right"
    keyboardOnDemand: true
    panelWidth: 330
    panelHeight: column.implicitHeight

    onOpenChanged: {
        if (root.open) {
            root.setPage(Bus.cardPage);
            Toggles.refresh();
        }
        root.syncBrightness();
    }
    onPageChanged: root.syncBrightness()
    Component.onDestruction: if (root.holdingBrightness) Brightness.release()

    Connections {
        target: Bus
        function onCardPageChanged() {
            Qt.callLater(() => {
                if (Bus.card === root.name)
                    root.setPage(Bus.cardPage);
            });
        }
    }

    Column {
        id: column

        width: root.panelWidth

        // ── Main page ─────────────────────────────────────────────────────
        Column {
            visible: root.page === ""
            x: 12
            width: root.inner
            topPadding: 12
            bottomPadding: 12
            spacing: 10

            Row {
                spacing: 10

                // Connectivity.
                Module {
                    width: root.half
                    height: 150

                    Column {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 6

                        Connect {
                            icon: Toggles.wifi ? "wifi_high" : "wifi_slash"
                            title: "Wi-Fi"
                            subtitle: !Toggles.wifi ? "Off" : root.wifiNet ? root.wifiNet.name : "Not Connected"
                            on: Toggles.wifi
                            onToggled: Toggles.flip("wifi")
                            onOpened: Bus.cardPage = "wifi"
                        }

                        Connect {
                            icon: "bluetooth"
                            title: "Bluetooth"
                            subtitle: !Toggles.bluetooth ? "Off" : root.btConnected.length === 1 ? root.btConnected[0].name
                                : root.btConnected.length > 1 ? root.btConnected.length + " Devices" : "On"
                            on: Toggles.bluetooth
                            onToggled: Toggles.flip("bluetooth")
                            onOpened: Bus.cardPage = "bluetooth"
                        }

                        Connect {
                            icon: "airplane_tilt"
                            title: "Airplane Mode"
                            subtitle: Toggles.airplane ? "On" : "Off"
                            on: Toggles.airplane
                            onToggled: Toggles.flip("airplane")
                            onOpened: Toggles.flip("airplane")
                        }
                    }
                }

                Column {
                    spacing: 10

                    // Do Not Disturb, wide.
                    Module {
                        width: root.half
                        height: 70
                        clickable: true
                        onClicked: Notifs.dnd = !Notifs.dnd

                        Row {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Circle {
                                on: Notifs.dnd
                                icon: "moon"
                                onToggled: Notifs.dnd = !Notifs.dnd
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter

                                Label {
                                    text: "Do Not Disturb"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                Label {
                                    text: Notifs.dnd ? "On" : "Off"
                                    font.pixelSize: 11
                                    color: Theme.textMuted
                                }
                            }
                        }
                    }

                    Row {
                        spacing: 10

                        Square {
                            width: (root.half - 10) / 2
                            icon: "circle_half"
                            label: "Dark Mode"
                            on: Toggles.dark
                            onToggled: Toggles.flip("dark")
                        }

                        Square {
                            width: (root.half - 10) / 2
                            icon: "coffee"
                            label: "Stay Awake"
                            on: Toggles.caffeine
                            onToggled: Toggles.flip("caffeine")
                        }
                    }
                }
            }

            // Display.
            Module {
                visible: Brightness.present
                width: root.inner
                height: 64

                Label {
                    x: 12
                    y: 8
                    text: "Display"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                PillSlider {
                    x: 12
                    y: 30
                    width: parent.width - 24
                    value: Brightness.value
                    to: 1
                    onMoved: v => Brightness.set(v)
                    implicitHeight: 26
                    trackColor: Theme.withAlpha(Theme.text, 0.12)
                    fillColor: Theme.text
                    disabledOpacity: 0.45
                    pointer: false

                    PhosphorIcon {
                        x: (parent.height - width) / 2 + 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        name: "sun"
                        size: 14
                        fill: true
                        color: Theme.surface
                    }
                }
            }

            // Sound.
            Module {
                width: root.inner
                height: 64

                Label {
                    x: 12
                    y: 8
                    text: "Sound"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                PillSlider {
                    x: 12
                    y: 30
                    width: parent.width - 24 - 30
                    enabled: Audio.hasOutput
                    value: Audio.volume / Audio.span
                    to: 1
                    onMoved: v => Audio.setVolume(v * Audio.span)
                    implicitHeight: 26
                    trackColor: Theme.withAlpha(Theme.text, 0.12)
                    fillColor: Theme.text
                    disabledOpacity: 0.45
                    pointer: false

                    PhosphorIcon {
                        x: (parent.height - width) / 2 + 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        name: Audio.muted || Audio.volume === 0 ? "speaker_x" : Audio.volume < 0.5 ? "speaker_low" : "speaker_high"
                        size: 14
                        fill: true
                        color: Theme.surface
                    }
                }

                Item {
                    x: parent.width - 34
                    y: 30
                    width: 26
                    height: 26

                    PhosphorIcon {
                        anchors.centerIn: parent
                        name: "caret_right"
                        size: 14
                        color: Theme.textMuted
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Bus.cardPage = "sound"
                    }
                }
            }

            // Now Playing.
            Module {
                visible: Media.present
                width: root.inner
                height: 64

                Row {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    ClippingRectangle {
                        width: 44
                        height: 44
                        radius: 10
                        color: Theme.withAlpha(Theme.text, 0.1)

                        Image {
                            anchors.fill: parent
                            source: Media.art
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 88
                        }

                        PhosphorIcon {
                            anchors.centerIn: parent
                            visible: Media.art === ""
                            name: "music_note"
                            size: 18
                            color: Theme.textMuted
                        }
                    }

                    // The player's title and artist: plain text.
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.inner - 44 - 10 - 10 - controls.width - 14

                        Label {
                            width: parent.width
                            text: Media.player?.trackTitle || Media.player?.identity || ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Label {
                            width: parent.width
                            text: Media.player?.trackArtist || ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            color: Theme.textMuted
                        }
                    }
                }

                Row {
                    id: controls

                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Repeater {
                        model: [
                            { icon: "skip_back", run: () => Media.player?.previous() },
                            { icon: Media.playing ? "pause" : "play", run: () => Media.player?.togglePlaying() },
                            { icon: "skip_forward", run: () => Media.player?.next() }
                        ]

                        Item {
                            required property var modelData
                            width: 28
                            height: 28

                            PhosphorIcon {
                                anchors.centerIn: parent
                                name: modelData.icon
                                size: 16
                                fill: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: modelData.run()
                            }
                        }
                    }
                }
            }

            // The small ones.
            Row {
                spacing: 10

                Square {
                    width: (root.inner - 30) / 4
                    icon: "moon_stars"
                    label: "Night Shift"
                    on: Toggles.nightlight
                    onToggled: Toggles.flip("nightlight")
                }

                Square {
                    width: (root.inner - 30) / 4
                    icon: Audio.micMuted ? "microphone_slash" : "microphone"
                    label: "Microphone"
                    on: Audio.hasMic && !Audio.micMuted
                    onToggled: Audio.toggleMic()
                }

                Square {
                    width: (root.inner - 30) / 4
                    icon: "leaf"
                    label: "Low Power"
                    on: PowerProfiles.profile === PowerProfile.PowerSaver
                    onToggled: PowerProfiles.profile = on ? PowerProfile.Balanced : PowerProfile.PowerSaver
                }

                // Closes the panel first, so it isn't in the picture.
                Square {
                    width: (root.inner - 30) / 4
                    icon: "selection"
                    label: "Screenshot"
                    on: false
                    onToggled: {
                        Bus.card = "";
                        Toggles.run(["screenshot"]);
                    }
                }
            }
        }

        // ── A page: Wi-Fi, Bluetooth or Sound ─────────────────────────────
        Column {
            visible: root.page !== ""
            width: parent.width
            topPadding: 12
            bottomPadding: 12
            spacing: 8

            Item {
                x: 8
                width: parent.width - 16
                height: 34

                Item {
                    id: back

                    width: 30
                    height: 30
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: Theme.withAlpha(Theme.text, backMouse.containsMouse ? 0.12 : 0)
                    }

                    PhosphorIcon {
                        anchors.centerIn: parent
                        name: "caret_left"
                        size: 16
                    }

                    MouseArea {
                        id: backMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: Bus.cardPage = ""
                    }
                }

                Label {
                    x: back.width + 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: ({ wifi: "Wi-Fi", bluetooth: "Bluetooth", sound: "Sound" })[root.page] ?? ""
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                // A macOS switch.
                Rectangle {
                    visible: root.page === "wifi" || root.page === "bluetooth"
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool on: root.page === "wifi" ? Toggles.wifi : Toggles.bluetooth
                    width: 38
                    height: 22
                    radius: 11
                    color: on ? Theme.primary : Theme.withAlpha(Theme.text, 0.2)

                    Rectangle {
                        width: 18
                        height: 18
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        x: parent.on ? parent.width - width - 2 : 2
                        color: "white"
                        Behavior on x {
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Toggles.flip(root.page)
                    }
                }

                Row {
                    visible: root.page === "sound"
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Pill {
                        text: "150%"
                        on: mixer.overdrive
                        onClicked: mixer.setOverdrive(!mixer.overdrive)
                    }

                    Pill {
                        visible: mixer.hasPavucontrol
                        text: "Settings…"
                        onClicked: mixer.launch(["sh", "-c", "pavucontrol-qt || pavucontrol"])
                    }
                }
            }

            Item {
                x: 12
                width: parent.width - 24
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
            }
        }
    }

    // A module: a lighter rounded tile on the glass.
    component Module: Rectangle {
        id: module

        property bool clickable: false

        signal clicked

        radius: M.tileRadius
        color: Theme.withAlpha(Theme.text, moduleMouse.containsMouse && clickable ? 0.12 : 0.08)

        MouseArea {
            id: moduleMouse

            anchors.fill: parent
            enabled: module.clickable
            hoverEnabled: true
            onClicked: module.clicked()
        }
    }

    // A round toggle: the accent while on.
    component Circle: Rectangle {
        id: circle

        property bool on
        property string icon

        signal toggled

        width: 30
        height: 30
        radius: 15
        color: on ? Theme.primary : Theme.withAlpha(Theme.text, circleMouse.containsMouse ? 0.22 : 0.14)

        PhosphorIcon {
            anchors.centerIn: parent
            name: circle.icon
            size: 15
            fill: circle.on
            color: circle.on ? Theme.primaryContent : Theme.text
        }

        MouseArea {
            id: circleMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: circle.toggled()
        }
    }

    // A connectivity row: the circle switches it; the rest opens its page.
    component Connect: Item {
        id: connect

        property bool on
        property string icon
        property string title
        property string subtitle

        signal toggled
        signal opened

        width: parent.width
        height: 40

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: connect.opened()
        }

        Circle {
            id: connectCircle

            anchors.verticalCenter: parent.verticalCenter
            on: connect.on
            icon: connect.icon
            onToggled: connect.toggled()
        }

        Column {
            anchors.left: connectCircle.right
            anchors.leftMargin: 8
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            Label {
                width: parent.width
                text: connect.title
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            // The network's or device's name: plain text.
            Label {
                width: parent.width
                text: connect.subtitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }

    // A square module with a circle and its name under it.
    component Square: Module {
        id: square

        property bool on
        property string icon
        property string label

        signal toggled

        height: 70
        clickable: true
        onClicked: square.toggled()

        Circle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            on: square.on
            icon: square.icon
            onToggled: square.toggled()
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 46
            width: parent.width - 8
            horizontalAlignment: Text.AlignHCenter
            text: square.label
            elide: Text.ElideRight
            font.pixelSize: 10
        }
    }

    // A small capsule button (the Sound page's).
    component Pill: Rectangle {
        id: pill

        property string text
        property bool on: false

        signal clicked

        width: pillLabel.implicitWidth + 18
        height: 24
        radius: 12
        color: on ? Theme.primary : Theme.withAlpha(Theme.text, pillMouse.containsMouse ? 0.18 : 0.1)

        Label {
            id: pillLabel

            anchors.centerIn: parent
            text: pill.text
            font.pixelSize: 11
            color: pill.on ? Theme.primaryContent : Theme.text
        }

        MouseArea {
            id: pillMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: pill.clicked()
        }
    }
}
