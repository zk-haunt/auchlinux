import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.cards
import qs.common
import qs.widgets
import qs.services

// The bottom hub (Super+B; Bus.card "bottom"; idea from yamd3s's hub, our own
// code): a panel rising from the bottom edge, joined to it by two concave
// corners, with tabs Wallpaper (below), System, Music, Notifications (the bar's
// cards). It springs to each tab's size; only the panel takes clicks.
//   1-4, Tab / Shift+Tab   switch tab        Esc, a click outside   close
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool open: Bus.card === "bottom" && (Quickshell.screens.length === 1 || Hyprland.focusedMonitor?.name === modelData.name)
    // width: the panel's for that tab, padding included.
    readonly property var tabs: [
        { name: "wallpaper", label: "Wallpaper", icon: "\u{F0E09}", width: 900 },
        { name: "system", label: "System", icon: "\u{F035B}", width: 520 },
        { name: "media", label: "Music", icon: "\u{F075A}", width: 480 },
        { name: "notifications", label: "Notifications", icon: "\u{F009A}", width: 460 },
    ]
    readonly property int tabIndex: Math.max(0, tabs.findIndex(t => t.name === Bus.bottomTab))
    readonly property var pages: [wallpaperTab, systemTab, mediaTab, notificationsTab]
    readonly property int padding: 18
    readonly property int corner: 26      // the concave corners at the edge
    readonly property int radius: 28      // the panel's own top corners

    // What the panel springs to. Taller than the screen allows: scrolled
    // off at the top (clipped), never past the bar.
    readonly property real targetWidth: tabs[tabIndex].width
    readonly property real targetHeight: Math.min(height, padding * 2 + tabRow.height + 16 + pages[tabIndex].implicitHeight)

    // 0 shut, 1 open: how much of the panel has risen out of the edge.
    property real progress: open ? 1 : 0
    property real panelWidth: targetWidth
    property real panelHeight: targetHeight

    function selectTab(i) {
        Bus.bottomTab = tabs[(i + tabs.length) % tabs.length].name;
    }

    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 350 : 220
            easing.type: root.open ? Easing.OutQuint : Easing.InQuad
        }
    }
    // Springs only while it shows: it opens at the size of its tab.
    Behavior on panelWidth {
        enabled: root.progress > 0
        SpringAnimation { spring: 3.2; damping: 0.3; epsilon: 0.3 }
    }
    Behavior on panelHeight {
        enabled: root.progress > 0
        SpringAnimation { spring: 3.2; damping: 0.3; epsilon: 0.3 }
    }

    screen: modelData
    visible: open || progress > 0
    anchors {
        bottom: true
        left: true
        right: true
    }
    // Up to just under the bar.
    implicitHeight: modelData.height - Theme.barMarginTop - Theme.barHeight - 2 * Theme.gap
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {
        item: silhouette
    }
    WlrLayershell.namespace: "auch-bottomhub"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: if (open) keys.forceActiveFocus()

    HyprlandFocusGrab {
        active: root.open
        windows: [root]
        onCleared: if (Bus.card === "bottom") Bus.card = ""
    }

    // panel and corners as one outline; its bottom runs below the screen edge
    Item {
        id: silhouette

        width: root.panelWidth + 2 * root.corner
        height: root.panelHeight
        x: (root.width - width) / 2
        y: root.height - height * root.progress

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                id: outline

                readonly property real w: silhouette.width
                readonly property real h: silhouette.height
                readonly property real c: root.corner
                readonly property real r: root.radius

                fillColor: Theme.cardFill
                strokeColor: Theme.islandBorder
                strokeWidth: 1
                startX: 0
                startY: outline.h + 2

                PathLine { x: 0; y: outline.h }
                // Left corner: concave, off the edge and up into the side.
                PathArc {
                    x: outline.c
                    y: outline.h - outline.c
                    radiusX: outline.c
                    radiusY: outline.c
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: outline.c; y: outline.r }
                PathArc { x: outline.c + outline.r; y: 0; radiusX: outline.r; radiusY: outline.r }
                PathLine { x: outline.w - outline.c - outline.r; y: 0 }
                PathArc { x: outline.w - outline.c; y: outline.r; radiusX: outline.r; radiusY: outline.r }
                PathLine { x: outline.w - outline.c; y: outline.h - outline.c }
                // Right corner: down the side and out onto the edge.
                PathArc {
                    x: outline.w
                    y: outline.h
                    radiusX: outline.c
                    radiusY: outline.c
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: outline.w; y: outline.h + 2 }
            }
        }

        // Clicks on the panel stay here (the mask lets the rest through).
        MouseArea {
            anchors.fill: parent
        }

        Item {
            id: keys

            x: root.corner + root.padding
            y: root.padding
            width: root.panelWidth - 2 * root.padding
            height: parent.height - root.padding
            clip: true
            focus: root.open

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    Bus.card = "";
                } else if (event.key >= Qt.Key_1 && event.key < Qt.Key_1 + root.tabs.length) {
                    root.selectTab(event.key - Qt.Key_1);
                } else if (event.key === Qt.Key_Tab) {
                    root.selectTab(root.tabIndex + 1);
                } else if (event.key === Qt.Key_Backtab) {
                    root.selectTab(root.tabIndex - 1);
                } else if (!(root.tabIndex === 0 && wallpaperTab.key(event))) {
                    return;
                }
                event.accepted = true;
            }

            // ── The tabs ───────────────────────────────────────────────────
            Row {
                id: tabRow

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                Repeater {
                    model: root.tabs

                    delegate: BarButton {
                        required property var modelData
                        required property int index

                        implicitHeight: 32
                        icon: modelData.icon
                        text: modelData.label
                        active: root.tabIndex === index
                        activeFill: Theme.primary
                        activeContent: Theme.primaryContent
                        onClicked: root.selectTab(index)
                    }
                }
            }

            // ── The pages ──────────────────────────────────────────────────
            // all four stay made, each at its own width, so nothing reflows
            Item {
                id: pageArea

                anchors.top: tabRow.bottom
                anchors.topMargin: 16
                width: parent.width
                height: parent.height - y

                component Page: Item {
                    required property int index
                    readonly property bool current: root.tabIndex === index

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: root.tabs[index].width - 2 * root.padding
                    height: childrenRect.height
                    visible: opacity > 0
                    opacity: current ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: Theme.fast }
                    }
                }

                Page {
                    index: 0
                    implicitHeight: wallpaperTab.implicitHeight

                    WallpaperTab {
                        id: wallpaperTab
                        width: parent.width
                        shown: root.open && root.tabIndex === 0
                    }
                }

                Page {
                    index: 1
                    implicitHeight: systemTab.implicitHeight

                    SystemStats {
                        id: systemTab
                        width: parent.width
                    }
                }

                Page {
                    index: 2
                    implicitHeight: mediaTab.implicitHeight

                    Music {
                        id: mediaTab
                        width: parent.width
                    }
                }

                Page {
                    index: 3
                    implicitHeight: notificationsTab.implicitHeight

                    NotificationList {
                        id: notificationsTab
                        width: parent.width
                    }
                }
            }
        }
    }

    // Wallpaper tab: thumbnails (a click sets one, the hub stays open) and the
    // colours matugen can build the theme from (a click recolours everything);
    // the button top right opens Super+Shift+W's picker.
    //   Left / Right, the wheel   move          Enter   set the selected one
    component WallpaperTab: Column {
        id: root

        property bool shown: false
        property int selected: 0
        readonly property real thumbW: 192
        readonly property real thumbH: 108

        function follow() {
            selected = Math.max(0, Wallpapers.files.indexOf(Wallpapers.current));
            strip.positionViewAtIndex(selected, ListView.Center);
        }

        function move(by) {
            if (Wallpapers.files.length)
                selected = Math.max(0, Math.min(Wallpapers.files.length - 1, selected + by));
        }

        // Keys the hub passes on while this tab shows; true when used.
        function key(event) {
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Down)
                move(1);
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up)
                move(-1);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                Wallpapers.apply(Wallpapers.files[selected] ?? "");
            else
                return false;
            return true;
        }

        onShownChanged: if (shown) {
            Wallpapers.refresh();
            Wallpapers.loadColours(Wallpapers.current);
            Qt.callLater(follow);
        }

        Connections {
            target: Wallpapers
            function onCurrentChanged() {
                if (root.shown)
                    Wallpapers.loadColours(Wallpapers.current);
            }
            function onFilesChanged() {
                if (root.shown)
                    Qt.callLater(root.follow);
            }
        }

        spacing: 14

        // ── Header: what's on screen, and the buttons ─────────────────────────
        Item {
            width: parent.width
            height: 30

            Column {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 4

                Label {
                    text: Wallpapers.current ? Wallpapers.name(Wallpapers.current) : "No wallpaper set"
                    font.pixelSize: 14
                    font.weight: Font.Bold
                }

                Label {
                    text: Wallpapers.files.length + " in " + Wallpapers.dir.replace(Paths.home, "~")
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                BarButton {
                    icon: "\u{F049D}"
                    text: "Random"
                    tooltip: "Set a random wallpaper"
                    onClicked: Quickshell.execDetached([Paths.script("wallpaper/wall-menu.sh"), "random"])
                }

                BarButton {
                    icon: "\u{F024B}"
                    tooltip: "Open the wallpaper folder"
                    onClicked: {
                        Quickshell.execDetached(["dolphin", Wallpapers.dir]);
                        Bus.card = "";
                    }
                }

                BarButton {
                    icon: "\u{F0E09}"
                    tooltip: "The big picker (Super+Shift+W)"
                    onClicked: Bus.show("wallpaper")
                }
            }
        }

        // ── The thumbnails ────────────────────────────────────────────────────
        ListView {
            id: strip

            width: parent.width
            height: root.thumbH
            orientation: ListView.Horizontal
            spacing: 10
            clip: true
            // cells only while the tab shows
            model: root.shown ? Wallpapers.files : []
            currentIndex: root.selected
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: width / 2 - root.thumbW / 2 - root.thumbW
            preferredHighlightEnd: width / 2 + root.thumbW / 2 + root.thumbW
            highlightMoveDuration: 220
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: Math.round(root.thumbW * 4)

            delegate: Item {
                id: cell

                required property string modelData
                required property int index
                readonly property bool isSelected: index === root.selected
                readonly property bool isCurrent: modelData === Wallpapers.current
                readonly property bool isApplying: modelData === Wallpapers.applying

                width: root.thumbW
                height: root.thumbH

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: cell.isSelected || hover.containsMouse ? 4 : 0
                    radius: 14
                    color: Theme.surfaceContainer
                    clip: true

                    Behavior on anchors.margins {
                        NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                    }

                    Image {
                        anchors.fill: parent
                        source: Wallpapers.thumb(cell.modelData)
                        sourceSize.width: 320
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity {
                            NumberAnimation { duration: Theme.normal }
                        }
                    }
                }

                // The frame: the accent round the one on screen, the text colour
                // round the selected one.
                Rectangle {
                    anchors.fill: parent
                    radius: 17
                    color: "transparent"
                    border.width: 2
                    border.color: cell.isCurrent ? Theme.primary : Theme.withAlpha(Theme.text, 0.85)
                    opacity: cell.isSelected || cell.isCurrent ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: Theme.fast }
                    }
                }

                Rectangle {
                    x: 10
                    y: 10
                    visible: cell.isCurrent || cell.isApplying
                    width: badge.implicitWidth + 14
                    height: 20
                    radius: 10
                    color: Theme.withAlpha(Theme.surfaceContainerLowest, 0.8)

                    Label {
                        id: badge
                        anchors.centerIn: parent
                        text: cell.isApplying ? "Setting…" : "Now"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }
                }

                MouseArea {
                    id: hover

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selected = cell.index;
                        Wallpapers.apply(cell.modelData);
                    }
                }
            }

            // The wheel scrolls the row sideways, a notch a thumbnail.
            WheelHandler {
                property real sum: 0
                onWheel: event => {
                    sum += Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? -event.angleDelta.x : event.angleDelta.y;
                    if (Math.abs(sum) >= 120) {
                        root.move(sum > 0 ? -1 : 1);
                        sum = 0;
                    }
                }
            }
        }

        // ── Colours ───────────────────────────────────────────────────────────
        Row {
            id: colours

            readonly property bool ready: Wallpapers.coloursOf === Wallpapers.current && Wallpapers.colours.length > 0

            leftPadding: 4
            spacing: 8
            visible: Wallpapers.current !== ""

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: "Colours"
                font.weight: Font.DemiBold
                rightPadding: 4
            }

            Repeater {
                model: colours.ready ? Wallpapers.colours : []

                delegate: Rectangle {
                    id: swatch

                    required property string modelData
                    required property int index
                    readonly property bool chosen: index === Wallpapers.colourIndex(Wallpapers.current)

                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 13
                    color: "transparent"
                    border.width: 2
                    border.color: chosen ? Theme.text : swatchMouse.containsMouse ? Theme.withAlpha(Theme.text, 0.4) : "transparent"

                    Rectangle {
                        anchors.centerIn: parent
                        width: swatch.chosen ? 16 : 20
                        height: width
                        radius: width / 2
                        color: swatch.modelData
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.text, 0.3)
                        Behavior on width {
                            NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                        }
                    }

                    MouseArea {
                        id: swatchMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Wallpapers.setColour(Wallpapers.current, swatch.index)
                    }
                }
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: !colours.ready
                text: "…"
                color: Theme.textMuted
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: colours.ready
                leftPadding: 6
                text: "the theme is built from the ringed one"
                font.pixelSize: Theme.smallSize
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }
    }
}
