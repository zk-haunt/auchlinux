import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common
import qs.widgets

// After a snip to the clipboard (Super+Shift+S): the picture in the corner
// for a few seconds (longer under the pointer) with Copy, Save, Edit (satty),
// Text (OCR) and Lens. After SekaiPop's capture card; our own code. The
// picture is screenshot.sh's, in $XDG_RUNTIME_DIR/auch-snips (Bus.snip, `bar
// snip PATH`), gone after half an hour; the window exists only while needed.
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property string path: Bus.snip
    readonly property bool here: Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name
    property bool shown: false
    property string said: ""
    readonly property string saveDir: Prefs.screenshotDir || (Paths.home + "/Pictures/Screenshots")

    function show() {
        said = "";
        shown = true;
        leave.restart();
    }

    function hide() {
        shown = false;
        leave.stop();
    }

    // the picture again, in the screen picker's folder: it reads it (text,
    // Lens) and deletes that copy after
    function again(mode) {
        Quickshell.execDetached(["sh", "-c", 'd="${XDG_RUNTIME_DIR:-/tmp}/auch-region"; mkdir -p -m 700 "$d" && c="$d/again-$(date +%s%N).png" && cp -- "$1" "$c" && exec "$2" from "$c" "$3"',
            "sh", path, Paths.script("capture/screenshot.sh"), mode]);
    }

    function name() {
        return Qt.formatDateTime(new Date(), "yyMMdd_HH'h'mm'm'ss's'") + "_screenshot.png";
    }

    Connections {
        target: Bus
        function onSnipChanged() {
            if (Bus.snip !== "" && root.here)
                root.show();
        }
    }
    // made for a snip just taken
    Component.onCompleted: if (Bus.snip !== "" && root.here) root.show()

    // gone (and faded): the snip is let go, unless a new one came meanwhile
    property string leftWith: ""
    onShownChanged: if (!shown) {
        leftWith = Bus.snip;
        letGo.restart();
    }
    Timer {
        id: letGo
        interval: 600
        onTriggered: if (!root.shown && Bus.snip === root.leftWith) Bus.snip = ""
    }

    Timer {
        id: leave
        interval: 9000
        onTriggered: if (!hover.hovered) root.hide(); else restart()
    }

    screen: modelData
    visible: shown || card.opacity > 0.01
    anchors {
        bottom: true
        right: true
    }
    margins {
        bottom: Theme.gap * 2
        right: Theme.edgeMargin + Theme.gap
    }
    implicitWidth: 340
    implicitHeight: card.height
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "auch-snip"
    WlrLayershell.layer: WlrLayer.Overlay

    Rectangle {
        id: card

        width: parent.width
        height: column.implicitHeight + 24
        radius: 22
        color: Theme.cardFill
        border.width: 1
        border.color: Theme.islandBorder
        opacity: root.shown ? 1 : 0
        transform: Translate {
            y: root.shown ? 0 : 24
            Behavior on y {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
        }

        HoverHandler {
            id: hover
        }

        Column {
            id: column

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 10

            Rectangle {
                width: parent.width
                height: Math.min(200, Math.max(90, picture.implicitHeight > 0 ? parent.width * picture.implicitHeight / picture.implicitWidth : 120))
                radius: 14
                color: Theme.tileFill
                clip: true

                Image {
                    id: picture
                    anchors.fill: parent
                    anchors.margins: 1
                    source: root.path !== "" ? "file://" + root.path : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                    sourceSize.width: 640
                }
            }

            Row {
                width: parent.width
                spacing: 8

                Label {
                    width: parent.width - close.width - 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.said !== "" ? root.said : "Copied to the clipboard"
                    elide: Text.ElideRight
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }

                BarButton {
                    id: close
                    implicitHeight: 28
                    icon: "\u{F0156}"
                    tooltip: "Close"
                    onClicked: root.hide()
                }
            }

            Flow {
                width: parent.width
                spacing: 6

                BarButton {
                    implicitHeight: 30
                    icon: "\u{F018F}"
                    text: "Copy"
                    onClicked: {
                        Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "sh", root.path]);
                        root.said = "Copied again";
                    }
                }
                BarButton {
                    implicitHeight: 30
                    icon: "\u{F0193}"
                    text: "Save"
                    onClicked: {
                        const n = root.name();
                        Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$2" && cp -- "$1" "$2/$3"', "sh", root.path, root.saveDir, n]);
                        root.said = "Saved in " + root.saveDir.replace(Paths.home, "~");
                    }
                }
                BarButton {
                    implicitHeight: 30
                    icon: "\u{F03EB}"
                    text: "Edit"
                    onClicked: {
                        Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$2" && exec satty -f "$1" -o "$2/$3" --copy-command wl-copy', "sh",
                            root.path, root.saveDir, root.name()]);
                        root.hide();
                    }
                }
                BarButton {
                    implicitHeight: 30
                    icon: "\u{F113D}"
                    text: "Text"
                    onClicked: {
                        root.again("sc");
                        root.said = "Reading the text…";
                    }
                }
                BarButton {
                    implicitHeight: 30
                    icon: "\u{F0977}"
                    text: "Lens"
                    onClicked: {
                        root.again("lens");
                        root.hide();
                    }
                }
            }
        }
    }
}
