import QtQuick
import Quickshell
import qs.common

// A hover tooltip: a small card by the control after a short delay, away
// from the bar (`up` for a bottom bar). `text` is StyledText (Markup.pango).
Item {
    id: root

    required property Item target
    property string text
    property bool hovered
    property bool up: Theme.flyoutEdge === "bottom"

    // opens on hover, or only on a click with Prefs.tooltipClick
    onHoveredChanged: {
        if (hovered && !Prefs.tooltipClick) {
            delay.restart();
        } else if (!hovered) {
            delay.stop();
            loader.active = false;
        }
    }

    // a tap on the control, watched without taking the click
    TapHandler {
        parent: root.target
        enabled: Prefs.tooltipClick
        gesturePolicy: TapHandler.DragThreshold
        onTapped: loader.active = !loader.active && root.text !== ""
    }

    Timer {
        id: delay
        interval: 500
        onTriggered: loader.active = root.text !== ""
    }

    LazyLoader {
        id: loader

        PopupWindow {
            // away from the bar: under it, above a taskbar (`up`), or beside a side bar
            readonly property string side: root.up ? "up" : Theme.flyoutEdge === "left" ? "right" : Theme.flyoutEdge === "right" ? "left" : "down"
            readonly property int edge: side === "up" ? Edges.Top : side === "right" ? Edges.Right : side === "left" ? Edges.Left : Edges.Bottom

            // controls sit 4 px inside a 32 px island; 8 px more clears the bar
            anchor.item: root.target
            anchor.rect.x: side === "left" ? -12 : 0
            anchor.rect.y: side === "up" ? -12 : 0
            anchor.rect.width: root.target.width + (side === "left" || side === "right" ? 12 : 0)
            anchor.rect.height: root.target.height + (side === "up" || side === "down" ? 12 : 0)
            anchor.edges: edge
            anchor.gravity: edge
            implicitWidth: card.width
            implicitHeight: card.height
            color: "transparent"
            visible: root.text !== ""

            Rectangle {
                id: card
                width: label.implicitWidth + 20
                height: label.implicitHeight + 14
                radius: Theme.cr(12)
                color: Theme.popupFill
                border.color: Theme.islandBorder
                border.width: 1

                Label {
                    id: label
                    anchors.centerIn: parent
                    text: root.text
                    textFormat: Text.StyledText
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    lineHeight: 1.15
                    verticalAlignment: Text.AlignTop
                }
            }
        }
    }
}
