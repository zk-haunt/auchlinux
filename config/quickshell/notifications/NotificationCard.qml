import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets
import qs.common
import qs.services
import qs.widgets

// One notification card (popups and the centre's list): icon or picture,
// app and age, summary, body, actions. Click runs the default action; x or a
// swipe dismisses (after dux-shell). Right-click: mute, no popups, or block
// the app. Critical ones get an error outline.
Rectangle {
    id: root

    required property Notification notification
    // popups clip long bodies
    property int maxBodyLines: 4
    readonly property bool hovered: hover.hovered
    readonly property date arrived: new Date()

    // our scripts' leading Nerd Font glyph drawn as the icon
    readonly property string glyph: Markup.iconOf(notification?.summary ?? "")
    readonly property string summary: glyph ? Markup.valueOf(notification?.summary ?? "") : (notification?.summary ?? "")
    readonly property string imageSource: {
        const n = notification;
        if (!n)
            return "";
        const pick = n.image || n.appIcon;
        if (!pick)
            return "";
        if (pick.startsWith("/"))
            return "file://" + pick;
        // image:// or file:// only; web URLs never load (no tracking)
        if (pick.startsWith("file://") || pick.startsWith("image://"))
            return pick;
        if (pick.includes("://"))
            return "";
        return Quickshell.iconPath(pick, true);
    }
    readonly property var defaultAction: notification?.actions.find(a => a.identifier === "default") ?? null
    readonly property var buttons: notification?.actions.filter(a => a.identifier !== "default") ?? []
    // inline reply (popups only, they take the keyboard)
    property bool replyHere: true
    readonly property bool canReply: replyHere && (notification?.hasInlineReply ?? false)
    property bool replyOpen: false
    // app rules row (right-click)
    property bool rulesOpen: false
    readonly property string app: notification?.appName ?? ""

    function openReply() {
        replyOpen = true;
        Notifs.replying = true;
        Qt.callLater(() => replyField.forceActiveFocus());
    }

    function closeReply() {
        if (replyOpen)
            Notifs.replying = false;
        replyOpen = false;
        replyField.text = "";
    }

    function sendReply() {
        const t = replyField.text.trim();
        if (!t || !notification)
            return;
        notification.sendInlineReply(t);
        closeReply();
    }

    Component.onDestruction: if (replyOpen) Notifs.replying = false

    function age() {
        const s = Math.floor((ticker.now - arrived) / 1000);
        return s < 60 ? "now" : s < 3600 ? Math.floor(s / 60) + " min" : Math.floor(s / 3600) + " h";
    }

    function invoke(action) {
        const n = notification;
        action.invoke();
        if (n && !n.resident)
            n.dismiss();
    }

    implicitHeight: content.implicitHeight + 24
    radius: Theme.box(20)
    color: Theme.popupFill
    border.width: notification?.urgency === NotificationUrgency.Critical ? 1.5 : 1
    border.color: notification?.urgency === NotificationUrgency.Critical ? Theme.error : Theme.islandBorder

    QtObject {
        id: ticker
        property date now: new Date()
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: ticker.now = new Date()
    }

    HoverHandler {
        id: hover
    }

    TapHandler {
        enabled: root.defaultAction !== null
        onTapped: root.invoke(root.defaultAction)
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        enabled: root.app !== ""
        onTapped: root.rulesOpen = !root.rulesOpen
    }

    // swiped past a third: gone; else springs back
    transform: Translate {
        id: swipe
    }
    DragHandler {
        id: drag
        target: null
        xAxis.enabled: true
        yAxis.enabled: false
        onTranslationChanged: swipe.x = translation.x
        onActiveChanged: if (!active) {
            if (Math.abs(swipe.x) > root.width / 3) {
                away.to = swipe.x > 0 ? root.width * 1.3 : -root.width * 1.3;
                away.start();
            } else {
                back.start();
            }
        }
    }
    NumberAnimation {
        id: back
        target: swipe
        property: "x"
        to: 0
        duration: 220
        easing.type: Easing.OutBack
    }
    NumberAnimation {
        id: away
        target: swipe
        property: "x"
        duration: 180
        easing.type: Easing.InQuad
        onFinished: root.notification?.dismiss()
    }
    opacity: 1 - Math.min(0.8, Math.abs(swipe.x) / Math.max(1, width))

    Row {
        id: content

        x: 12
        y: 12
        width: parent.width - 24
        spacing: 12

        // picture or app icon, else glyph, else bell
        Rectangle {
            width: 40
            height: 40
            radius: Theme.box(14)
            color: Theme.secondaryContainer
            clip: true

            IconImage {
                id: picture
                anchors.fill: parent
                anchors.margins: root.notification?.image ? 0 : 6
                visible: root.imageSource !== "" && status === Image.Ready
                source: root.imageSource
            }

            Icon {
                anchors.centerIn: parent
                visible: !picture.visible
                text: root.glyph || "\u{F009A}"
                font.pixelSize: 19
                color: Theme.secondaryContainerContent
            }
        }

        Column {
            width: parent.width - 52
            spacing: 3

            Item {
                width: parent.width
                height: 16

                Label {
                    anchors.left: parent.left
                    anchors.right: close.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: (root.notification?.appName || "Notification") + "  ·  " + root.age()
                    elide: Text.ElideRight
                    font.pixelSize: Theme.smallSize
                    font.weight: Font.Normal
                    color: Theme.textMuted
                }

                BarButton {
                    id: close
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 20
                    implicitHeight: 20
                    icon: "\u{F0156}"
                    iconColor: Theme.textMuted
                    opacity: root.hovered ? 1 : 0.5
                    onClicked: root.notification?.dismiss()
                }
            }

            Label {
                width: parent.width
                visible: text !== ""
                text: root.summary
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            // body via Markup.body(): basic formatting only, nothing loads; https links
            // open in the browser and show where they go on hover
            Label {
                id: bodyText

                width: parent.width
                visible: text !== ""
                text: Markup.body(root.notification?.body ?? "")
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: root.maxBodyLines
                elide: Text.ElideRight
                font.weight: Font.Normal
                color: Theme.textMuted
                linkColor: Theme.primary
                onLinkActivated: link => {
                    if (/^https:\/\/[^\s"'<>]+$/i.test(link))
                        Qt.openUrlExternally(link);
                }
            }

            Label {
                width: parent.width
                visible: bodyText.hoveredLink !== ""
                text: "Opens " + Markup.host(bodyText.hoveredLink) + " in your browser"
                elide: Text.ElideRight
                font.pixelSize: Theme.smallSize
                font.weight: Font.Normal
                color: Theme.primary
            }

            Flow {
                width: parent.width
                visible: (root.buttons.length > 0 || root.canReply) && !root.replyOpen
                topPadding: 6
                spacing: 6

                BarButton {
                    visible: root.canReply
                    icon: "\u{F045A}"
                    text: root.notification?.inlineReplyPlaceholder || "Reply"
                    active: true
                    activeFill: Theme.primaryContainer
                    activeContent: Theme.primaryContainerContent
                    onClicked: root.openReply()
                }

                Repeater {
                    model: root.buttons

                    BarButton {
                        required property var modelData
                        text: modelData.text
                        active: true
                        activeFill: Theme.secondaryContainer
                        activeContent: Theme.secondaryContainerContent
                        onClicked: root.invoke(modelData)
                    }
                }
            }

            // app rules: mute a while, no popups, block
            Flow {
                visible: root.rulesOpen
                width: parent.width
                topPadding: 6
                spacing: 6

                Repeater {
                    model: [
                        ["\u{F075F}", "Mute 1 hour", "quiet", 60],
                        ["\u{F075F}", "Mute 4 hours", "quiet", 240],
                        ["\u{F009B}", "No popups from it", "quiet", 0],
                        ["\u{F0156}", "Block it", "off", 0]
                    ]

                    BarButton {
                        required property var modelData
                        implicitHeight: 28
                        icon: modelData[0]
                        text: modelData[1]
                        tooltip: modelData[2] === "off" ? "Its notifications are dropped, not even kept in the list (Settings → General → Notifications undoes it)" : "Still kept in the list; Settings → General → Notifications undoes it"
                        onClicked: {
                            Notifs.setRule(root.app, modelData[2], modelData[3]);
                            root.rulesOpen = false;
                            root.notification?.dismiss();
                        }
                    }
                }
            }

            // reply: Enter sends, Esc hides
            Row {
                visible: root.replyOpen
                width: parent.width
                topPadding: 6
                spacing: 6

                Rectangle {
                    width: parent.width - sendButton.width - 6
                    height: 36
                    radius: Theme.box(18)
                    color: Theme.tileFill
                    border.width: replyField.activeFocus ? 2 : 1
                    border.color: replyField.activeFocus ? Theme.primary : Theme.islandBorder

                    TextInput {
                        id: replyField
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.font
                        font.pixelSize: Theme.textSize + 1
                        color: Theme.text
                        clip: true
                        selectByMouse: true
                        maximumLength: 2000
                        Keys.onReturnPressed: root.sendReply()
                        Keys.onEnterPressed: root.sendReply()
                        Keys.onEscapePressed: root.closeReply()

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: replyField.text === ""
                            text: root.notification?.inlineReplyPlaceholder || "Reply…"
                            color: Theme.textMuted
                        }
                    }
                }

                BarButton {
                    id: sendButton
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "\u{F048A}"
                    tooltip: "Send (Enter)"
                    active: replyField.text.trim() !== ""
                    onClicked: root.sendReply()
                }
            }
        }
    }
}
