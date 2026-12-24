import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets

// Desktop right-click menu (Prefs.desktopMenu): a wallpaper strip, random
// wallpaper, picker, widget editor, style, Display settings, Settings,
// terminal, files. The click comes via DesktopWidgets; the menu is its own
// window; Esc or a click outside closes.
Scope {
    id: root

    required property ShellScreen modelData

    property bool open: false
    property point at: Qt.point(0, 0)
    // a few wallpapers for the strip, picked when it opens
    property var strip: []

    function show(x, y) {
        const all = Wallpapers.files.filter(f => f !== Wallpapers.current);
        const pick = [];
        while (pick.length < 6 && pick.length < all.length) {
            const f = all[Math.floor(Math.random() * all.length)];
            if (!pick.includes(f))
                pick.push(f);
        }
        strip = (Wallpapers.current ? [Wallpapers.current] : []).concat(pick);
        at = Qt.point(x, y);
        open = true;
    }

    function run(f) {
        open = false;
        f();
    }

    // from the widgets' window on this screen
    Connections {
        target: Bus
        function onDesktopMenuAtChanged() {
            const at = Bus.desktopMenuAt;
            if (at && at.screen === root.modelData.name)
                root.show(at.x, at.y);
        }
    }

    // made while open and 2 min after (~15 MB plus thumbnails)
    property bool keep: false
    onOpenChanged: if (!open) {
        keep = true;
        keepTimer.restart();
    }
    Timer {
        id: keepTimer
        interval: 120000
        onTriggered: root.keep = false
    }

    // ── The menu ──────────────────────────────────────────────────────────
    LazyLoader {
        active: root.open || root.keep

        PanelWindow {
            screen: root.modelData
            visible: root.open
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "desktop-menu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: root.open = false
            }

            Item {
                anchors.fill: parent
                focus: root.open
                Keys.onEscapePressed: root.open = false
            }

            Rectangle {
                id: menu

                readonly property var items: [
                    { icon: "\u{F049F}", text: "Random wallpaper", run: () => Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "random"]) },
                    { icon: "\u{F0E09}", text: "All wallpapers…", run: () => Bus.show("wallpaper") },
                    { icon: "\u{F0A55}", text: "Edit widgets", run: () => WidgetStore.editing = root.modelData.name },
                    { icon: "\u{F03D8}", text: "Desktop style…", run: () => Quickshell.execDetached([Paths.script("look/change-style.sh")]) },
                    { separator: true },
                    { icon: "\u{F018D}", text: "Open a terminal", run: () => Quickshell.execDetached(["kitty", "--directory", Paths.home]) },
                    { icon: "\u{F024B}", text: "Open your files", run: () => Quickshell.execDetached(["xdg-open", Paths.home]) },
                    { separator: true },
                    { icon: "\u{F0379}", text: "Display settings", run: () => { Bus.settingsPage = "display"; Bus.settingsOpen = true; } },
                    { icon: "\u{F0493}", text: "Settings", run: () => { Bus.settingsOpen = true; } }
                ]

                x: Math.min(root.at.x, parent.width - width - 8)
                y: Math.min(root.at.y, parent.height - height - 8)
                width: 300
                height: column.implicitHeight + 16
                radius: Theme.r(18)
                color: Theme.withAlpha(Theme.surfaceContainer, 0.98)
                border.width: 1
                border.color: Theme.islandBorder
                scale: root.open ? 1 : 0.94
                transformOrigin: Item.TopLeft

                Behavior on scale {
                    NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                }

                // clicks in the menu stay in it
                MouseArea {
                    anchors.fill: parent
                }

                Column {
                    id: column

                    x: 8
                    y: 8
                    width: parent.width - 16
                    spacing: 2

                    // the wallpapers: the one now first, then some others
                    Row {
                        x: 4
                        spacing: 6
                        visible: root.strip.length > 0
                        bottomPadding: 6

                        Repeater {
                            model: root.strip.slice(0, 5)

                            Rectangle {
                                id: wall

                                required property string modelData
                                required property int index
                                readonly property bool now: modelData === Wallpapers.current

                                width: 50
                                height: 50
                                radius: 12
                                color: Theme.tileFill
                                border.width: now ? 2 : wallMouse.containsMouse ? 1 : 0
                                border.color: now ? Theme.primary : Theme.text
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: wall.now ? 3 : 0
                                    source: Wallpapers.thumb(wall.modelData)
                                    sourceSize.width: 120
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }

                                MouseArea {
                                    id: wallMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.run(() => Wallpapers.apply(wall.modelData))
                                }
                            }
                        }
                    }

                    Repeater {
                        model: menu.items

                        Item {
                            id: entry

                            required property var modelData

                            width: column.width
                            height: modelData.separator ? 9 : 36

                            Rectangle {
                                visible: entry.modelData.separator === true
                                anchors.verticalCenter: parent.verticalCenter
                                x: 10
                                width: parent.width - 20
                                height: 1
                                color: Theme.withAlpha(Theme.text, 0.1)
                            }

                            Rectangle {
                                visible: !entry.modelData.separator
                                anchors.fill: parent
                                radius: Theme.r(10)
                                color: entryMouse.containsMouse ? Theme.hoverLayer : "transparent"

                                Icon {
                                    id: entryIcon
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: entry.modelData.icon ?? ""
                                    font.pixelSize: 17
                                    color: Theme.primary
                                }

                                Label {
                                    anchors.left: entryIcon.right
                                    anchors.leftMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: entry.modelData.text ?? ""
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    id: entryMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.run(entry.modelData.run)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
