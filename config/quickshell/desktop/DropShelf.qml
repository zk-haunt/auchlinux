import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// Drop shelf (after Dropover): drag files to the right edge's middle to
// shelve them, drag them out later. Keeps paths (Prefs.shelfItems).
// Super+Alt+Z or the edge tab shows it; Esc or a click outside hides.
// Always: a thin drop-listening strip, plus a count tab while holding.
Scope {
    id: root

    required property ShellScreen modelData

    readonly property var items: (Prefs.shelfItems ?? []).filter(p => typeof p === "string")
    readonly property bool shown: Bus.card === "shelf" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name) || dragOver

    property bool dragOver: false

    // a drag that touched the edge and went away again (not to the shelf)
    Timer {
        id: dragGone
        interval: 700
        onTriggered: root.dragOver = false
    }

    function add(urls) {
        const paths = urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, ""))).filter(p => p.startsWith("/"));
        Prefs.shelfItems = root.items.filter(p => !paths.includes(p)).concat(paths).slice(-40);
    }

    function remove(path) {
        Prefs.shelfItems = root.items.filter(p => p !== path);
    }

    function iconFor(path) {
        const ext = (path.split(".").pop() ?? "").toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg"].includes(ext))
            return "";
        if (["mp4", "mkv", "webm", "mov"].includes(ext))
            return "video-x-generic";
        if (["mp3", "flac", "ogg", "wav", "m4a", "opus"].includes(ext))
            return "audio-x-generic";
        if (ext === "pdf")
            return "application-pdf";
        if (["zip", "tar", "gz", "xz", "7z", "zst", "rar"].includes(ext))
            return "package-x-generic";
        return path.endsWith("/") || !path.split("/").pop().includes(".") ? "folder" : "text-x-generic";
    }

    // ── The edge: listens for a drag, and shows the count ─────────────────
    PanelWindow {
        screen: root.modelData
        visible: Prefs.dropShelf ?? true
        anchors.right: true
        implicitWidth: 18
        implicitHeight: 260
        exclusiveZone: 0
        color: "transparent"
        mask: Region {
            item: edge
        }
        WlrLayershell.namespace: "drop-shelf-edge"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Item {
            id: edge
            anchors.right: parent.right
            width: root.items.length ? 18 : 4
            height: parent.height

            // the tab: how many it holds
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.items.length > 0
                width: 16
                height: 46
                topLeftRadius: 8
                bottomLeftRadius: 8
                color: Theme.withAlpha(Theme.primaryContainer, 0.92)

                Label {
                    anchors.centerIn: parent
                    text: root.items.length
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: Theme.primaryContainerContent
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Bus.card = Bus.card === "shelf" ? "" : "shelf"
                }
            }

            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list"]
                onEntered: drag => {
                    drag.accepted = drag.hasUrls;
                    if (drag.hasUrls) {
                        root.dragOver = true;
                        dragGone.stop();
                    }
                }
                onExited: dragGone.restart()
            }
        }
    }

    // ── The shelf ─────────────────────────────────────────────────────────
    PanelWindow {
        id: shelfWindow

        screen: root.modelData
        visible: root.shown || shelf.opacity > 0.01
        anchors.right: true
        margins.right: 10
        implicitWidth: 300
        implicitHeight: Math.min(560, Math.max(220, list.contentHeight + 104))
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.namespace: "auch-drop-shelf"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: Bus.card === "shelf" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        HyprlandFocusGrab {
            active: Bus.card === "shelf" && !root.dragOver
            windows: [shelfWindow]
            onCleared: if (Bus.card === "shelf") Bus.card = ""
        }

        Rectangle {
            id: shelf

            anchors.fill: parent
            radius: 24
            color: Theme.withAlpha(Theme.surfaceContainer, 0.97)
            border.width: root.dragOver ? 2 : 1
            border.color: root.dragOver ? Theme.primary : Theme.islandBorder
            opacity: root.shown ? 1 : 0
            transform: Translate {
                x: root.shown ? 0 : 40
                Behavior on x {
                    NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
                }
            }
            Behavior on opacity {
                NumberAnimation { duration: Theme.normal }
            }

            focus: Bus.card === "shelf"
            Keys.onEscapePressed: Bus.card = ""

            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list"]
                onEntered: drag => {
                    drag.accepted = drag.hasUrls;
                    root.dragOver = drag.hasUrls;
                    dragGone.stop();
                }
                onExited: dragGone.restart()
                onDropped: drop => {
                    root.dragOver = false;
                    if (drop.hasUrls) {
                        root.add(drop.urls);
                        drop.acceptProposedAction();
                        Bus.card = "shelf";
                    }
                }
            }

            Item {
                x: 16
                y: 14
                width: parent.width - 32
                height: 30

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.dragOver ? "Drop to keep it here" : "Shelf"
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                BarButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.items.length > 0 && !root.dragOver
                    icon: "\u{F0A7A}"
                    text: "Clear"
                    onClicked: Prefs.shelfItems = []
                }
            }

            ListView {
                id: list

                x: 10
                y: 52
                width: parent.width - 20
                height: parent.height - 64
                clip: true
                spacing: 4
                model: root.items.slice().reverse()
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: item

                    required property string modelData
                    readonly property string icon: root.iconFor(modelData)

                    width: ListView.view.width
                    height: 52
                    radius: 14
                    color: itemMouse.containsMouse ? Theme.hoverLayer : "transparent"

                    Item {
                        id: thumb
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        height: 38

                        Image {
                            anchors.fill: parent
                            visible: item.icon === ""
                            source: item.icon === "" ? "file://" + item.modelData : ""
                            sourceSize.width: 80
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        IconImage {
                            anchors.fill: parent
                            visible: item.icon !== ""
                            source: item.icon !== "" ? Quickshell.iconPath(item.icon, "text-x-generic") : ""
                        }
                    }

                    // a file's name and folder: plain text (Label)
                    Column {
                        anchors.left: thumb.right
                        anchors.leftMargin: 10
                        anchors.right: removeButton.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter

                        Label {
                            width: parent.width
                            text: item.modelData.split("/").filter(x => x).pop() ?? item.modelData
                            elide: Text.ElideMiddle
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Label {
                            width: parent.width
                            text: item.modelData.replace(Paths.home, "~").replace(/\/[^/]*\/?$/, "")
                            elide: Text.ElideMiddle
                            font.pixelSize: 10
                            color: Theme.textMuted
                        }
                    }

                    BarButton {
                        id: removeButton
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        visible: itemMouse.containsMouse || hovered
                        icon: "\u{F0156}"
                        onClicked: root.remove(item.modelData)
                    }

                    // drag it out to drop it anywhere; a click opens it
                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        anchors.rightMargin: removeButton.width + 6
                        hoverEnabled: true
                        cursorShape: Qt.OpenHandCursor
                        drag.target: dragProxy
                        onClicked: Quickshell.execDetached(["xdg-open", item.modelData])
                        onReleased: if (dragProxy.Drag.active) dragProxy.Drag.drop()
                    }

                    Item {
                        id: dragProxy
                        width: 1
                        height: 1
                        Drag.active: itemMouse.drag.active
                        Drag.dragType: Drag.Automatic
                        Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
                        Drag.mimeData: ({ "text/uri-list": "file://" + encodeURI(item.modelData) + "\r\n" })
                    }
                }

                Label {
                    anchors.centerIn: parent
                    width: parent.width - 30
                    visible: root.items.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: "Drag files to the right edge of the screen to keep them here for a moment, then drag them on to where they go."
                    font.pixelSize: 12
                    color: Theme.textMuted
                }
            }
        }
    }
}
