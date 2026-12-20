import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.widgets

// The app in front, after the workspaces: its icon, its name as its desktop
// entry calls it ("Zen Browser", "Code - OSS") and what its window shows:
// the video, the page, the file: dimmer, cut short to the room the bar has
// left (`maxWidth`). Hidden while nothing has focus (an empty workspace) and
// on the bars of the other monitors. Hovering it a moment shows the window
// live under the bar (after Caelestia's); a click opens the window info card
// (Super+Ctrl+I).
Island {
    id: root

    required property string monitorName
    // The widest the island may get; BarContent keeps it clear of the clock.
    property real maxWidth: 520

    readonly property var window: ToplevelManager.activeToplevel
    readonly property bool here: window !== null && (Quickshell.screens.length === 1 || Array.from(window.screens).some(s => s.name === monitorName))
    readonly property string appId: window?.appId ?? ""
    readonly property string name: {
        AppInfo.generation;   // again once the app list has loaded
        return AppInfo.name(appId);
    }
    readonly property string title: AppInfo.title(window?.title, name)

    visible: here && name !== ""
    spacing: 4

    HoverHandler {
        onHoveredChanged: hovered ? peekDelay.restart() : (peekDelay.stop(), peek.active = false)
    }

    TapHandler {
        onTapped: {
            peek.active = false;
            Bus.toggleCard("windowinfo");
        }
    }

    Timer {
        id: peekDelay
        interval: 450
        onTriggered: peek.active = root.window !== null
    }

    // the window, live, under the bar (above a taskbar)
    LazyLoader {
        id: peek

        PopupWindow {
            readonly property bool up: Theme.flyoutEdge === "bottom"

            anchor.item: root
            anchor.rect.y: up ? -10 : 0
            anchor.rect.width: root.width
            anchor.rect.height: root.height + (up ? 0 : 10)
            anchor.edges: up ? Edges.Top : Edges.Bottom
            anchor.gravity: up ? Edges.Top : Edges.Bottom
            implicitWidth: frame.width
            implicitHeight: frame.height
            color: "transparent"
            visible: true

            Rectangle {
                id: frame

                // the window's own shape, 320 px wide at most
                readonly property real ratio: shot.hasContent && shot.sourceSize.height > 0 ? shot.sourceSize.width / shot.sourceSize.height : 16 / 9
                width: 320 + 12
                height: Math.round(320 / Math.max(0.5, Math.min(3, ratio))) + 12
                radius: 16
                color: Theme.popupFill
                border.color: Theme.islandBorder
                border.width: 1

                ScreencopyView {
                    id: shot
                    anchors.fill: parent
                    anchors.margins: 6
                    captureSource: root.window
                    live: true
                }
            }
        }
    }

    Item {
        width: Theme.itemHeight
        height: Theme.itemHeight

        IconImage {
            anchors.centerIn: parent
            implicitSize: 16
            source: {
                AppInfo.generation;
                return AppInfo.icon(root.appId);
            }
            asynchronous: true
        }
    }

    // on a bar at the side, just the icon
    Label {
        id: appName
        visible: !root.vertical
        width: Math.min(implicitWidth, 180)
        rightPadding: root.title ? 4 : 8
        text: root.name
        elide: Text.ElideRight
    }

    Rectangle {
        visible: root.title !== "" && !root.vertical
        width: 1
        height: 12
        color: Theme.withAlpha(Theme.text, 0.18)
    }

    Label {
        visible: root.title !== "" && !root.vertical
        width: Math.min(implicitWidth, Math.max(60, root.maxWidth - Theme.itemHeight - appName.width - 24))
        leftPadding: 4
        rightPadding: 10
        text: root.title
        elide: Text.ElideRight
        font.weight: Font.Normal
        color: Theme.textMuted
    }
}
