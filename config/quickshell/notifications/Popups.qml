import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import Quickshell.Wayland
import qs.common
import qs.services

// New notifications stacked by the bar (Theme.toastCorner): slide in, stay a
// few seconds (longer on hover, critical until dismissed), then stay in the
// list unless transient. Drawn as the style draws one (NotificationCard or
// styles/<style>/Toast.qml); over fullscreen, a slim line (SlimToast).
PanelWindow {
    id: root

    required property ShellScreen modelData

    readonly property bool slim: Notifs.slim
    readonly property url cardUrl: slim ? Qt.resolvedUrl("SlimToast.qml")
        // cypher: the shared card in its colours
        : Style.onmeds || Style.current === "cypher" ? Qt.resolvedUrl("NotificationCard.qml")
        : Qt.resolvedUrl("../styles/" + Style.current + "/Toast.qml")
    readonly property bool fromLeft: Theme.toastCorner.endsWith("Left")

    screen: modelData
    // focused monitor, or Settings' pick
    visible: Notifs.popups.length > 0 && Notifs.popupsOn(modelData.name)
    anchors {
        top: root.slim || Theme.toastCorner.startsWith("top")
        bottom: !root.slim && Theme.toastCorner.startsWith("bottom")
        right: !root.slim && Theme.toastCorner.endsWith("Right")
        left: !root.slim && Theme.toastCorner.endsWith("Left")
    }
    margins {
        top: root.slim ? 10 : Theme.gap
        bottom: Theme.gap
        right: Theme.edgeMargin
        left: Theme.edgeMargin
    }
    implicitWidth: root.slim ? 560 : Theme.toastWidth
    implicitHeight: stack.implicitHeight
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "auch-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    // keyboard only while replying
    WlrLayershell.keyboardFocus: Notifs.replying ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Column {
        id: stack

        width: parent.width
        spacing: Theme.gap

        Repeater {
            model: Notifs.popups.filter(n => n)

            Item {
                id: card

                required property var modelData
                readonly property var notification: modelData
                readonly property bool hovered: face.item?.hovered ?? false
                // came during fullscreen: slim
                property bool slim: false

                width: stack.width
                implicitHeight: face.item?.implicitHeight ?? 0
                height: implicitHeight
                opacity: 0
                transform: Translate {
                    id: slide
                    x: card.slim ? 0 : root.fromLeft ? -40 : 40
                    y: card.slim ? -16 : 0
                }

                Loader {
                    id: face
                    width: parent.width
                }

                Component.onCompleted: {
                    card.slim = root.slim;
                    face.setSource(root.cardUrl, { notification: card.notification });
                    if (face.item)
                        face.item.width = Qt.binding(() => face.width);
                    enter.start();
                }

                function leave() {
                    exit.start();
                }

                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: card; property: "opacity"; to: 1; duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
                    NumberAnimation { target: slide; property: "x"; to: 0; duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
                    NumberAnimation { target: slide; property: "y"; to: 0; duration: Theme.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emphasized }
                }

                SequentialAnimation {
                    id: exit
                    ParallelAnimation {
                        NumberAnimation { target: card; property: "opacity"; to: 0; duration: Theme.fast }
                        NumberAnimation { target: slide; property: "x"; to: card.slim ? 0 : root.fromLeft ? -40 : 40; duration: Theme.fast }
                        NumberAnimation { target: slide; property: "y"; to: card.slim ? -16 : 0; duration: Theme.fast }
                    }
                    ScriptAction {
                        script: {
                            const n = card.notification;
                            Notifs.removePopup(n);
                            if (n?.transient)
                                n.expire();
                        }
                    }
                }

                // app timeout (min 2 s), else Settings' (5 s low, 8 s normal); critical stays
                Timer {
                    readonly property real asked: card.notification?.expireTimeout ?? -1
                    // seconds if small, else ms
                    readonly property real askedMs: asked > 0 && asked < 100 ? asked * 1000 : asked
                    readonly property real usual: askedMs > 0 ? Math.max(2000, askedMs) : card.notification?.urgency === NotificationUrgency.Low ? Prefs.popupLowSeconds * 1000 : Prefs.popupSeconds * 1000
                    // slim: 4 s max
                    interval: card.slim ? Math.min(4000, usual) : usual
                    running: !card.hovered && !Notifs.replying && (card.slim || card.notification?.urgency !== NotificationUrgency.Critical)
                    onTriggered: card.leave()
                }

                Connections {
                    target: card.notification
                    function onClosed() {
                        Notifs.removePopup(card.notification);
                    }
                }
            }
        }
    }
}
