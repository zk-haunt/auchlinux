import QtQuick
import Quickshell
import qs.common

// One desktop widget in its screen's window (DesktopWidgets.qml), at its
// saved place, plus its click area.
Item {
    id: root

    required property ShellScreen shellScreen
    required property string widgetId
    readonly property var config: WidgetStore.get(shellScreen.name, widgetId)
    // click area (the window's mask)
    readonly property Region area: Region {
        item: root
    }

    signal dragStarted
    signal dragEnded

    // kept clear of taskbars/docks (Theme.widgetSafe) when drawn; the saved
    // position is unchanged
    readonly property var safe: Theme.widgetSafe
    readonly property bool clamped: safe.top > 0 || safe.bottom > 0 || safe.left > 0 || safe.right > 0
    function place(v, size, lo, hi) {
        return clamped ? Math.max(lo, Math.min(v, hi - size)) : v;
    }

    // drag on the desktop (Settings > Display > Widgets, unless locked); saved
    // on release. Self-placing widgets (`place`) glide instead.
    readonly property bool auto: (config?.place ?? "free") !== "free"
    readonly property bool draggable: Prefs.widgetsDraggable && (config?.drag ?? true) && !auto
    property real dx: 0
    property real dy: 0

    Behavior on x {
        enabled: root.auto
        NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
    }

    Behavior on y {
        enabled: root.auto
        NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic }
    }

    // lock-only widgets draw in lock/LockSurface.qml
    visible: config !== null && (config.show ?? "desktop") !== "lock"
    x: Math.round(place((config?.x ?? 0) * shellScreen.width, width, safe.left, shellScreen.width - safe.right)) + dx
    y: Math.round(place((config?.y ?? 0) * shellScreen.height, height, safe.top, shellScreen.height - safe.bottom)) + dy
    width: config?.w ?? 100
    height: config?.h ?? 100

    // under the widget so its buttons keep clicks; a press past a few px drags
    MouseArea {
        property point from
        property point base
        property bool moving: false

        anchors.fill: parent
        enabled: root.draggable
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.ArrowCursor
        onPressed: m => {
            from = mapToItem(null, m.x, m.y);
            // place without drag offset
            base = Qt.point(root.x - root.dx, root.y - root.dy);
            moving = false;
        }
        onPositionChanged: m => {
            const p = mapToItem(null, m.x, m.y);
            if (!moving) {
                if (Math.hypot(p.x - from.x, p.y - from.y) < 4)
                    return;
                moving = true;
                root.dragStarted();
            }
            const w = root.shellScreen.width, h = root.shellScreen.height;
            root.dx = Math.max(0, Math.min(w - root.width, base.x + p.x - from.x)) - base.x;
            root.dy = Math.max(0, Math.min(h - root.height, base.y + p.y - from.y)) - base.y;
        }
        onReleased: {
            if (!moving)
                return;
            moving = false;
            const w = root.shellScreen.width, h = root.shellScreen.height;
            WidgetStore.update(root.shellScreen.name, root.widgetId, { x: root.x / w, y: root.y / h });
            root.dx = 0;
            root.dy = 0;
            root.dragEnded();
        }
        onCanceled: {
            moving = false;
            root.dx = 0;
            root.dy = 0;
            root.dragEnded();
        }
    }

    WidgetFace {
        anchors.fill: parent
        config: root.config
        liveOn: root.visible ? root.shellScreen.name : ""
    }
}
