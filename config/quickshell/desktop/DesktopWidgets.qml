import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import qs.drawers

// Widgets on one screen: one full-screen window on the Bottom layer, each
// widget a WidgetBox keyed by id. With Prefs.desktopMenu it takes all clicks
// (right-click on empty desktop opens the menu); else only widget areas
// (mask). A drag takes every click. The window never moves or resizes, which
// keeps drags smooth. Hidden while the editor is open here.
// Self-placing widgets ("quiet"/"busy") go to QuietSpot's spots on every
// picture, screen or widget change, in store order, so layouts repeat.
Scope {
    id: root

    required property ShellScreen modelData

    readonly property var watched: [WidgetStore.list(modelData.name), Wallpapers.current, QuietSpot.revision, modelData.width, modelData.height, QuietSpot.keepClear]

    function placeAll() {
        const name = modelData.name, sw = modelData.width, sh = modelData.height;
        // made ahead of time, so a new widget can start in a quiet spot
        if (!QuietSpot.map(Wallpapers.current, sw, sh) || win.dragging)
            return;
        const list = WidgetStore.list(name);
        const auto = w => (w.place ?? "free") !== "free";
        const avoid = list.filter(w => !auto(w)).map(w => Qt.rect(w.x * sw, w.y * sh, w.w, w.h));
        for (const w of list.filter(auto)) {
            const p = QuietSpot.find(Wallpapers.current, sw, sh, w.w, w.h, avoid, QuietSpot.keepClear, w.place);
            if (!p)
                return;
            avoid.push(Qt.rect(p.x, p.y, w.w, w.h));
            if (Math.abs(p.x - w.x * sw) > 1 || Math.abs(p.y - w.y * sh) > 1)
                WidgetStore.update(name, w.id, { x: p.x / sw, y: p.y / sh });
        }
    }

    onWatchedChanged: placing.restart()

    Timer {
        id: placing

        interval: 300
        onTriggered: root.placeAll()
    }

    PanelWindow {
        id: win

        // a widget is being dragged: take every click until it lands
        property bool dragging: false
        // the widgets' own areas, for the mask
        property var areas: []

        function collect() {
            const list = [];
            for (let i = 0; i < boxes.count; i++) {
                const box = boxes.itemAt(i);
                if (box && box.visible)
                    list.push(box.area);
            }
            win.areas = list;
        }

        screen: root.modelData
        visible: WidgetStore.editing !== root.modelData.name
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {
            item: win.dragging || (Prefs.desktopMenu ?? true) ? everything : null
            regions: win.areas.concat([leftEdge.area, rightEdge.area].filter((r, i) => [leftEdge, rightEdge][i].visible))
        }
        WlrLayershell.namespace: "auch-widget"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Item {
            id: everything

            anchors.fill: parent
        }

        // the pointer over the desktop, for the 3D wallpaper (DepthWallpaper.qml)
        HoverHandler {
            enabled: Wallpapers.depthOn
            onPointChanged: if (hovered) Bus.deskPointer = { screen: root.modelData.name, x: point.position.x / Math.max(1, win.width), y: point.position.y / Math.max(1, win.height), at: Date.now() }
        }

        // empty desktop: right-click menu, left-click ripple (Little touches, after
        // Persona-Quickshell)
        MouseArea {
            z: -1
            anchors.fill: parent
            enabled: Prefs.desktopMenu ?? true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: m => {
                if (m.button === Qt.LeftButton && Prefs.clickRipple)
                    ripple.createObject(everything, { cx: m.x, cy: m.y });
            }
            onClicked: m => {
                if (m.button !== Qt.RightButton)
                    return;
                if (Wallpapers.allFiles.length === 0)
                    Wallpapers.refresh();
                Bus.desktopMenuAt = { screen: root.modelData.name, x: m.x, y: m.y, at: Date.now() };
            }
        }

        // one ripple: a ring that grows and fades, then goes
        Component {
            id: ripple

            Rectangle {
                id: ring

                property real cx
                property real cy
                property real r: 4

                x: cx - r
                y: cy - r
                width: 2 * r
                height: 2 * r
                radius: r
                color: "transparent"
                border.width: 2
                border.color: Theme.primary
                opacity: 0.8

                ParallelAnimation {
                    running: true
                    NumberAnimation { target: ring; property: "r"; to: 56; duration: 520; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ring; property: "opacity"; to: 0; duration: 520; easing.type: Easing.InQuad }
                    onFinished: ring.destroy()
                }
            }
        }

        // edge drawer strips, above the widgets
        EdgeZone {
            id: leftEdge
            z: 3
            side: "left"
            screenName: root.modelData.name
        }

        EdgeZone {
            id: rightEdge
            z: 3
            side: "right"
            screenName: root.modelData.name
        }

        // subject layer over "behind" widgets (z 0); others above (z 2)
        SubjectLayer {
            z: 1
            shellScreen: root.modelData
            wanted: WidgetStore.list(root.modelData.name).some(w => w.depth && (w.show ?? "desktop") !== "lock")
        }

        Repeater {
            id: boxes

            model: WidgetStore.ids(root.modelData.name)

            WidgetBox {
                required property string modelData

                z: config?.depth ? 0 : 2
                // OLED care: a pixel's shift now and then (services/Wellbeing.qml)
                transform: Translate {
                    x: Wellbeing.shift.x
                    y: Wellbeing.shift.y
                }
                shellScreen: root.modelData
                widgetId: modelData
                onDragStarted: win.dragging = true
                onDragEnded: win.dragging = false
                onVisibleChanged: Qt.callLater(win.collect)
            }

            onItemAdded: Qt.callLater(win.collect)
            onItemRemoved: Qt.callLater(win.collect)
        }
    }
}
