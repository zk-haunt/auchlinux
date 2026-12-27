import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.power
import qs.services
import qs.widgets
import "cy.js" as C

// The cypher launcher, the deck (Super+D, the level badge, APPS LAUNCHER): a
// numbered list on a curve over a darkened screen: home (Apps, Power, Network,
// Bluetooth, Media, Wallpaper, Style, Tools, Settings), apps or power actions.
//   typing      search apps         arrows, wheel   move (Page Up/Down: nine)
//   1 to 9      pick that row       Enter           open (power asks twice)
//   Esc         clear, home, close  Backspace       empty search: home
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "deck" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    property string page: "home"
    property string query: ""
    property int sel: 0
    // the power action waiting for its second Enter, or ""
    property string armed: ""

    readonly property var wifiNetwork: {
        const dev = Networking.devices.values.find(d => d.type === DeviceType.Wifi && d.connected);
        return dev ? (dev.networks.values.find(n => n.connected) ?? null) : null;
    }

    readonly property var homeItems: [
        { kind: "page", key: "apps", title: "Apps", sub: "Installed applications", glyph: "\u{F003B}", more: true },
        { kind: "page", key: "power", title: "Power", sub: "Lock, suspend, log out, restart, shut down", glyph: "\u{F0425}", more: true },
        { kind: "card", key: "wifi", title: "Network", sub: root.wifiNetwork ? "Wi-Fi · " + root.wifiNetwork.name : "Wi-Fi and connections", glyph: "\u{F05A9}" },
        { kind: "card", key: "bluetooth", title: "Bluetooth", sub: "Adapter and devices", glyph: "\u{F00AF}" },
        { kind: "card", key: "media", title: "Media", sub: Media.present ? (Media.player?.trackTitle || "The player") : "The player", glyph: "\u{F075A}" },
        { kind: "card", key: "wallpaper", title: "Wallpaper", sub: "Pick a picture", glyph: "\u{F0E09}" },
        { kind: "style", key: "style", title: "Style", sub: "Another desktop style (Ctrl+Alt+W)", glyph: "\u{F03D8}" },
        { kind: "card", key: "hub", title: "Tools", sub: "The tools card", glyph: "\u{F1064}" },
        { kind: "settings", key: "settings", title: "Settings", sub: "Everything else", glyph: "\u{F0493}" }
    ]
    readonly property var powerItems: [
        { kind: "power", key: "lock", title: "Lock", sub: "The lock screen", glyph: "\u{F033E}" },
        { kind: "power", key: "suspend", title: "Suspend", sub: "Sleep until a key is pressed", glyph: "\u{F0904}" },
        { kind: "power", key: "hibernate", title: "Hibernate", sub: "Save to disk and power off", glyph: "\u{F0717}", hidden: !Session.canHibernate },
        { kind: "power", key: "logout", title: "Log out", sub: "Enter twice: ends the session", glyph: "\u{F0343}", confirm: true },
        { kind: "power", key: "restart", title: "Restart", sub: "Enter twice", glyph: "\u{F0709}", confirm: true },
        { kind: "power", key: "shutdown", title: "Shut down", sub: "Enter twice", glyph: "\u{F0425}", confirm: true }
    ].filter(i => !i.hidden)
    readonly property var appItems: page === "apps" ? Apps.query(query).slice(0, 200).map(e => ({ kind: "app", entry: e, title: e.name, sub: e.comment || e.genericName || "", icon: e.icon })) : []
    readonly property var items: page === "home" ? homeItems : page === "power" ? powerItems : appItems

    // nine rows on screen, the one picked kept inside them
    readonly property int shown: 9
    readonly property int first: Math.max(0, Math.min(sel - 4, items.length - shown))
    readonly property var rows: items.slice(first, first + shown)

    function home() {
        page = "home";
        sel = 0;
        armed = "";
    }

    function close() {
        if (Bus.card === "deck")
            Bus.card = "";
    }

    function move(by) {
        if (items.length === 0)
            return;
        sel = (sel + by + items.length) % items.length;
        armed = "";
    }

    function pick(i) {
        const it = items[i];
        if (!it)
            return;
        sel = i;
        if (it.kind === "page") {
            page = it.key;
            sel = 0;
            armed = "";
        } else if (it.kind === "card") {
            Bus.show(it.key);
            Bus.cardScreen = modelData.name;
        } else if (it.kind === "settings") {
            close();
            Bus.settingsOpen = true;
        } else if (it.kind === "style") {
            close();
            Quickshell.execDetached([Paths.script("look/change-style.sh")]);
        } else if (it.kind === "app") {
            close();
            Apps.launch(it.entry);
        } else if (it.kind === "power") {
            if (it.confirm && armed !== it.key) {
                armed = it.key;
                return;
            }
            close();
            Session.run(it.key, false);
        }
    }

    screen: modelData
    visible: open || reveal.busy
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "auch-deck"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: {
        if (open) {
            search.text = "";
            home();
            // the power menu (Super+Backspace, the PWR slot): this deck on its
            // Power page, in its own frames (Style.qml, cypher's route)
            if (Bus.cardPage === "power")
                page = "power";
            search.forceActiveFocus();
        }
    }

    component Mono: Text {
        font.family: C.mono
        font.pixelSize: 10
        font.letterSpacing: 1
        color: C.dim
    }

    // the screen behind, darkened, with scanlines; a click on it closes
    Rectangle {
        anchors.fill: parent
        color: C.a(C.bg, 0.72)
        opacity: root.open ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: 120 }
        }

        Canvas {
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.fillStyle = "rgba(0, 0, 0, 0.25)";
                for (let y = 0; y < height; y += 3)
                    ctx.fillRect(0, y, width, 1);
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    DecodeReveal {
        id: reveal

        x: 64
        y: Math.max(40, (root.height - height) / 2 - 20)
        width: 560
        height: deck.implicitHeight
        shown: root.open

        Column {
            id: deck

            width: parent.width
            spacing: 10

            CipherText {
                plain: "// CYPHER.OS  ·  " + (root.page === "home" ? "RUNNING" : root.page.toUpperCase())
                font.pixelSize: 10
                font.letterSpacing: 2
                color: C.red
            }

            // the title and the search
            Item {
                width: 420
                height: 40

                CipherText {
                    id: title
                    anchors.verticalCenter: parent.verticalCenter
                    plain: root.page === "home" ? "MENU" : root.page.toUpperCase()
                    font.family: C.font
                    font.pixelSize: 30
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                    color: C.cyan
                }

                Mono {
                    anchors.left: title.right
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    visible: search.text === ""
                    text: "› SEARCH…"
                    font.pixelSize: 12
                    color: C.a(C.cyan, 0.6)
                }

                TextInput {
                    id: search

                    anchors.left: title.right
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: C.mono
                    font.pixelSize: 13
                    color: C.cyan
                    selectionColor: C.cyan
                    selectedTextColor: C.bg
                    clip: true
                    focus: root.open

                    onTextChanged: {
                        root.query = text;
                        root.armed = "";
                        if (text !== "" && root.page !== "apps")
                            root.page = "apps";
                        root.sel = 0;
                    }

                    Keys.onPressed: event => {
                        const k = event.key;
                        if (k === Qt.Key_Escape) {
                            if (text !== "")
                                text = "";
                            else if (root.page !== "home")
                                root.home();
                            else
                                root.close();
                        } else if (k === Qt.Key_Down || k === Qt.Key_Tab) {
                            root.move(1);
                        } else if (k === Qt.Key_Up || k === Qt.Key_Backtab) {
                            root.move(-1);
                        } else if (k === Qt.Key_PageDown) {
                            root.move(Math.min(root.shown, root.items.length - 1 - root.sel));
                        } else if (k === Qt.Key_PageUp) {
                            root.move(-Math.min(root.shown, root.sel));
                        } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                            root.pick(root.sel);
                        } else if (k === Qt.Key_Backspace && text === "" && root.page !== "home") {
                            root.home();
                        } else if (text === "" && k >= Qt.Key_1 && k <= Qt.Key_9 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
                            root.pick(root.first + (k - Qt.Key_1));
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: C.a(C.cyan, 0.5)
                }
            }

            // the rows, along a curve: the middle ones nearest the edge
            Item {
                width: parent.width
                height: root.shown * 50

                WheelHandler {
                    onWheel: event => root.move(event.angleDelta.y < 0 ? 1 : -1)
                }

                Repeater {
                    model: root.rows

                    Item {
                        id: row

                        required property var modelData
                        required property int index
                        readonly property int at: root.first + index
                        readonly property bool here: at === root.sel
                        readonly property real t: (index - (root.shown - 1) / 2) / ((root.shown - 1) / 2)
                        readonly property bool hot: root.armed !== "" && root.armed === modelData.key

                        x: 46 * t * t
                        y: index * 50
                        width: 440
                        height: 44
                        opacity: here ? 1 : 1 - 0.45 * Math.abs(t)

                        Behavior on x {
                            NumberAnimation { duration: 90 }
                        }

                        // the number
                        Item {
                            width: 26
                            height: 26
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                anchors.fill: parent
                                color: row.here ? C.a(C.cyan, 0.2) : "transparent"
                                border.width: 1
                                border.color: row.here ? C.cyan : C.a(C.cyan, 0.5)
                            }
                            Text {
                                anchors.centerIn: parent
                                text: String(row.index + 1)
                                font.family: C.font
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: C.cyan
                            }
                        }

                        Item {
                            id: plate

                            x: 36
                            width: parent.width - 36
                            height: parent.height

                            CypherShape {
                                anchors.fill: parent
                                cut: 8
                                fill: row.hot ? C.a(C.red, 0.25) : row.here ? C.a(C.cyan, 0.16) : rowMouse.containsMouse ? C.a(C.cyan, 0.08) : C.a(C.bg, 0.6)
                                stroke: row.hot ? C.red : row.here ? C.cyan : C.a(C.cyan, 0.45)
                                strokeWidth: row.here ? 1.5 : 1
                            }

                            // an app's icon, or the entry's glyph
                            IconImage {
                                id: appIcon
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.modelData.kind === "app"
                                implicitSize: 24
                                source: visible ? Quickshell.iconPath(row.modelData.icon ?? "", "application-x-executable") : ""
                                asynchronous: true
                            }
                            Icon {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.modelData.kind !== "app"
                                text: row.modelData.glyph ?? ""
                                font.pixelSize: 17
                                color: row.hot ? C.red : row.here ? C.cyan : C.text
                            }

                            Column {
                                x: 48
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 48 - 70
                                spacing: 0

                                Text {
                                    width: parent.width
                                    text: row.modelData.title
                                    elide: Text.ElideRight
                                    font.family: C.font
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    color: row.here ? "#ffffff" : C.text
                                }
                                Mono {
                                    width: parent.width
                                    visible: text !== ""
                                    text: row.hot ? "PRESS ENTER AGAIN" : row.modelData.sub
                                    elide: Text.ElideRight
                                    font.pixelSize: 9
                                    color: row.hot ? C.red : C.a(C.cyan, 0.7)
                                }
                            }

                            // the tag on the right: READY for an app, a chevron
                            // for a list
                            Item {
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: tag.implicitWidth + 10
                                height: 16
                                visible: row.modelData.kind === "app"

                                Rectangle {
                                    anchors.fill: parent
                                    color: "transparent"
                                    border.width: 1
                                    border.color: C.a(C.cyan, 0.6)
                                }
                                Mono {
                                    id: tag
                                    anchors.centerIn: parent
                                    text: "READY"
                                    font.pixelSize: 8
                                    color: C.cyan
                                }
                            }
                            Icon {
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.modelData.more === true
                                text: "\u{F0142}"
                                font.pixelSize: 16
                                color: C.cyan
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pick(row.at)
                            }
                        }
                    }
                }

                Mono {
                    visible: root.items.length === 0
                    x: 36
                    y: 12
                    text: "NO MATCH FOR “" + root.query + "”"
                    font.pixelSize: 11
                    color: C.red
                }
            }

            // where we are in a long list, and the keys
            Mono {
                visible: root.items.length > root.shown
                x: 36
                text: (root.sel + 1) + " / " + root.items.length
                font.pixelSize: 9
                color: C.a(C.cyan, 0.7)
            }

            Mono {
                text: "[ TYPE ] SEARCH    [ ↑↓ ] NAVIGATE    [ 1-9 ] PICK    [ ENTER ] SELECT    [ ESC ] " + (root.page === "home" ? "CLOSE" : "BACK")
                font.pixelSize: 9
                color: C.a(C.red, 0.85)
            }
        }
    }
}
