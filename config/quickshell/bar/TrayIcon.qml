import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.common
import qs.widgets

// One system-tray icon. Left click activates the app (or opens its menu if
// that is all it has), middle click is the app's secondary action, right
// click opens its menu under the bar. Ctrl+click moves it between the bar
// and the tray's overflow (onmeds' bar, `pinToggled`).
MouseArea {
    id: root

    required property SystemTrayItem modelData

    // A bar that draws its tray in one ink (nothing's) sets this: each icon
    // becomes a silhouette in that colour. Unset, the icons keep theirs.
    property color tint: "transparent"
    // false: it lives in the overflow, not here
    property bool shown: true

    signal pinToggled

    // Apps that ship their own icon folder report "name?path=dir".
    readonly property string iconSource: {
        const icon = modelData.icon;
        if (!icon.includes("?path="))
            return icon;
        const [name, dir] = icon.split("?path=");
        return `file://${dir}/${name.slice(name.lastIndexOf("/") + 1)}`;
    }

    implicitWidth: Theme.itemHeight
    implicitHeight: Theme.itemHeight
    // Passive items stay hidden, as in Waybar ("show-passive-items" off).
    visible: modelData.status !== Status.Passive && shown
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.PointingHandCursor

    onClicked: m => {
        if (m.modifiers & Qt.ControlModifier)
            root.pinToggled();
        else if (m.button === Qt.LeftButton && !modelData.onlyMenu)
            modelData.activate();
        else if (m.button === Qt.MiddleButton)
            modelData.secondaryActivate();
        else if (modelData.hasMenu)
            menu.open();
    }
    onWheel: w => modelData.scroll(w.angleDelta.y / 120, false)

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.modelData.status === Status.NeedsAttention ? Theme.errorContainer
            : root.pressed ? Theme.pressLayer : Theme.hoverLayer
        opacity: root.containsMouse || root.modelData.status === Status.NeedsAttention ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.fast }
        }
    }

    IconImage {
        anchors.centerIn: parent
        implicitSize: 16
        source: root.iconSource
        layer.enabled: root.tint.a > 0
        layer.effect: MultiEffect {
            brightness: 1
            colorization: 1
            colorizationColor: root.tint
        }
    }

    // Opens away from the bar: down from a top bar, up from a taskbar,
    // sideways from a bar at the left or right.
    QsMenuAnchor {
        id: menu

        readonly property string from: Theme.flyoutEdge
        readonly property int edge: from === "bottom" ? Edges.Top : from === "left" ? Edges.Right : from === "right" ? Edges.Left : Edges.Bottom

        menu: root.modelData.menu
        anchor.item: root
        anchor.rect.x: from === "right" ? -12 : 0
        anchor.rect.y: from === "bottom" ? -12 : 0
        anchor.rect.width: root.width + (from === "left" || from === "right" ? 12 : 0)
        anchor.rect.height: root.height + (from === "top" || from === "bottom" ? 12 : 0)
        anchor.edges: edge
        anchor.gravity: edge
    }

    Tooltip {
        target: root
        hovered: root.containsMouse
        text: {
            const title = Markup.esc(root.modelData.tooltipTitle || root.modelData.title || root.modelData.id);
            // The app writes this; Bluetooth's applet puts device names in it.
            const body = Markup.allow(root.modelData.tooltipDescription ?? "");
            return body ? `<b>${title}</b><br>${body}` : title;
        }
    }
}
