import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services
import QtQuick.Effects

Item {
    id: root

    property var notificationService
    property var currentTime: SystemInfoService.currentTime
    property bool controlCenterOpen: false
    property bool isClearingAll: false
    property var expandedGroups: ({
    })
    readonly property int historyCount: notificationService && notificationService.historyList ? notificationService.historyList.count : 0
    readonly property var groupedModel: buildGroups()

    function buildGroups() {
        if (!notificationService || !notificationService.historyList)
            return [];

        let groups = [];
        let groupsByKey = ({
        });
        let total = notificationService.historyList.count;
        for (let i = 0; i < total; i++) {
            let row = notificationService.historyList.get(i);
            let nd = row ? row.notifData : null;
            if (!nd)
                continue;

            let appName = (nd.appName || "").trim();
            if (appName === "")
                appName = "Other";

            let key = appName.toLowerCase();
            let group = groupsByKey[key];
            if (!group) {
                group = {
                    "key": key,
                    "appName": appName,
                    "iconData": nd,
                    "latest": nd,
                    "items": []
                };
                groupsByKey[key] = group;
                groups.push(group);
            }
            group.items.push(nd);
            if (!group.iconData.appIcon) {
                if (nd.appIcon)
                    group.iconData = nd;
                else if (!group.iconData.image && nd.image)
                    group.iconData = nd;
            }
            if ((nd.timestamp || 0) > (group.latest.timestamp || 0))
                group.latest = nd;

        }
        return groups;
    }

    function toggleGroup(key) {
        if (!key)
            return ;

        let next = Object.assign({
        }, expandedGroups);
        if (next[key])
            delete next[key];
        else
            next[key] = true;
        expandedGroups = next;
    }

    function clearGroup(group) {
        if (!group || !group.items || !notificationService)
            return ;

        let ids = [];
        for (let i = 0; i < group.items.length; i++) {
            if (group.items[i].notificationId)
                ids.push(group.items[i].notificationId);

        }
        if (ids.length > 0)
            notificationService.removeNotifications(ids);

    }

    function startClearAllAnimation() {
        if (isClearingAll || !notificationService || root.historyCount === 0)
            return ;

        isClearingAll = true;
    }

    onVisibleChanged: {
        if (!visible)
            isClearingAll = false;

    }
    implicitWidth: 400
    implicitHeight: 450

    ColumnLayout {
        anchors.fill: parent
        spacing: Constants.sizeLg

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeXs

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.size3Xs

                Ui.ThemedText {
                    text: "Notifications"
                    customSize: Constants.sizeLg
                    font.bold: true
                    color: Theme.fg
                }

                Ui.ThemedText {
                    text: (root.historyCount > 0 && !root.isClearingAll) ? (root.historyCount + (root.historyCount === 1 ? " active notification" : " active notifications")) : "All caught up"
                    customSize: Constants.sizeXs + 2
                    color: Theme.muted
                }

            }

            Item {
                Layout.fillWidth: true
            }

            RowLayout {
                spacing: Constants.sizeXs
                Layout.alignment: Qt.AlignVCenter

                Ui.SvgIconButton {
                    isActive: root.notificationService && root.notificationService.dndEnabled
                    icon: isActive ? "bell-off" : "bell"
                    iconColor: isActive ? Theme.fg : Theme.accent
                    iconSize: Constants.sizeSm
                    textIcon: isActive ? "Unmute" : "Mute"
                    textIconSize: Constants.sizeSm
                    useCustomWidth: true
                    onClicked: {
                        if (root.notificationService)
                            root.notificationService.dndEnabled = !root.notificationService.dndEnabled;

                    }
                }

                Ui.SvgIconButton {
                    icon: "trash"
                    iconSize: Constants.sizeSm
                    iconColor: Theme.accent
                    textIcon: "Clear All"
                    textIconSize: Constants.sizeSm
                    onClicked: {
                        if (notificationService && root.historyCount > 0)
                            root.startClearAllAnimation();

                    }
                    useCustomWidth: true
                    disabled: root.historyCount === 0 || root.isClearingAll
                }

            }

        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Constants.sizeXs

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    id: emptyState

                    anchors.centerIn: parent
                    spacing: Constants.sizeSm
                    visible: opacity > 0
                    opacity: (root.historyCount === 0 && !root.isClearingAll) ? 1 : 0

                    Ui.SvgIcon {
                        icon: "bell"
                        iconSize: Constants.size5Xl
                        iconColor: Theme.muted
                        Layout.alignment: Qt.AlignHCenter
                        flat: true
                    }

                    Ui.ThemedText {
                        text: "All caught up!"
                        font.bold: true
                        color: Theme.fg
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Ui.ThemedText {
                        text: "No new notifications at the moment."
                        customSize: Constants.sizeXs + 2
                        color: Theme.muted
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animNormal
                            easing.type: Easing.OutCubic
                        }

                    }

                }

                Item {
                    id: listContainer

                    anchors.fill: parent
                    visible: root.groupedModel.length > 0 || root.isClearingAll
                    opacity: root.isClearingAll ? 0 : 1
                    x: root.isClearingAll ? 40 : 0
                    scale: root.isClearingAll ? 0.94 : 1
                    transformOrigin: Item.Center

                    ListView {
                        id: historyView

                        anchors.fill: parent
                        interactive: true
                        model: root.groupedModel
                        spacing: Constants.sizeXs

                        displaced: Transition {
                            NumberAnimation {
                                properties: "y"
                                duration: Constants.animNormal
                                easing.type: Easing.OutQuint
                            }

                        }

                        delegate: NotificationGroupDelegate {
                            expanded: root.expandedGroups[modelData.key] === true
                            currentTime: root.currentTime
                            groupData: modelData
                            notificationService: root.notificationService
                            onClearGroupRequested: root.clearGroup(modelData)
                            onToggleRequested: root.toggleGroup(modelData.key)
                        }

                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutQuad
                        }

                    }

                    Behavior on x {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutCubic
                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutCubic
                            onRunningChanged: {
                                if (!running && root.isClearingAll) {
                                    if (root.notificationService)
                                        root.notificationService.clearHistory();

                                    root.isClearingAll = false;
                                }
                            }
                        }

                    }

                }

            }

        }

    }


    component NotificationGroupDelegate: Item {
        id: root

        property var groupData
        property var notificationService
        property var currentTime
        property bool expanded: false
        readonly property int notificationCount: groupData && groupData.items ? groupData.items.length : 0
        readonly property bool isGroup: notificationCount > 1
        readonly property var latest: groupData ? groupData.latest : null
        readonly property var latestParsed: Utils.parseNotification(latest)
        readonly property var restItems: isGroup ? groupData.items.filter(function(n) {
            return n !== latest;
        }) : []

        signal toggleRequested()
        signal clearGroupRequested()

        width: ListView.view ? ListView.view.width : 400
        implicitHeight: root.isGroup ? card.implicitHeight : singleDelegate.height
        height: implicitHeight

        NotificationItemDelegate {
            id: singleDelegate

            width: root.width
            visible: !root.isGroup
            currentTime: root.currentTime
            itemIndex: -1
            notifData: root.isGroup ? null : (root.groupData ? root.groupData.items[0] : null)
            notificationService: root.notificationService
        }

        Rectangle {
            id: card

            width: root.width
            visible: root.isGroup
            implicitHeight: cardColumn.implicitHeight
            height: implicitHeight
            color: Theme.bgTertiary
            radius: Constants.sizeXl
            clip: true

            Column {
                id: cardColumn

                width: parent.width

                Item {
                    id: cover

                    width: cardColumn.width
                    implicitHeight: coverLayout.implicitHeight + Constants.sizeLg * 2
                    height: implicitHeight

                    Rectangle {
                        anchors.fill: parent
                        color: coverHover.hovered ? Theme.bgSecondary : "transparent"
                        radius: Constants.sizeXl

                        Behavior on color {
                            ColorAnimation {
                                duration: Constants.animFast
                            }

                        }

                    }

                    HoverHandler {
                        id: coverHover

                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleRequested()
                    }

                    ColumnLayout {
                        id: coverLayout

                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: Constants.sizeLg
                        spacing: Constants.size2Xs

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Constants.sizeXs

                            NotificationIcon {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredHeight: Constants.size2Xl
                                Layout.preferredWidth: Constants.size2Xl
                                bgColor: "transparent"
                                notifData: root.groupData ? root.groupData.iconData : null
                            }

                            Ui.ThemedText {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                color: Theme.accent
                                customSize: Constants.sizeXs + 2
                                elide: Text.ElideRight
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: 0.5
                                font.weight: Font.DemiBold
                                text: root.groupData ? root.groupData.appName : ""
                            }

                            Ui.ThemedText {
                                Layout.alignment: Qt.AlignVCenter
                                color: Theme.muted
                                customSize: Constants.sizeXs + 2
                                text: root.latest ? (Utils.timeAgo(root.latest.timestamp, root.currentTime) || "") : ""
                            }

                            Rectangle {
                                id: clearButton

                                Layout.alignment: Qt.AlignVCenter
                                color: "transparent"
                                implicitHeight: Constants.size2Xl
                                implicitWidth: Constants.size2Xl
                                opacity: coverHover.hovered ? 1 : 0
                                radius: Constants.sizeXs

                                Ui.SvgIcon {
                                    anchors.centerIn: parent
                                    flat: true
                                    icon: "trash"
                                    iconColor: clearMouse.containsMouse ? Theme.accentComplementary : Theme.muted
                                    iconSize: Constants.sizeSm
                                }

                                MouseArea {
                                    id: clearMouse

                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    enabled: coverHover.hovered
                                    hoverEnabled: true
                                    onClicked: root.clearGroupRequested()
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Constants.animFast
                                    }

                                }

                            }

                        }

                        Ui.ThemedText {
                            Layout.fillWidth: true
                            color: Theme.fg
                            elide: Text.ElideRight
                            font.weight: Font.Medium
                            maximumLineCount: 2
                            text: root.latestParsed?.title ?? ""
                            visible: text !== ""
                            wrapMode: Text.Wrap
                        }

                        Ui.ThemedText {
                            Layout.fillWidth: true
                            color: Theme.muted
                            customSize: Constants.sizeXs + 2
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            text: root.latestParsed?.message ?? ""
                            visible: text !== ""
                            wrapMode: Text.Wrap
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: Constants.size2Xs
                            spacing: Constants.size2Xs

                            Ui.ThemedText {
                                Layout.alignment: Qt.AlignVCenter
                                color: Theme.accent
                                customSize: Constants.sizeXs + 2
                                font.weight: Font.Medium
                                text: root.expanded ? "Show less" : (root.restItems.length + (root.restItems.length === 1 ? " more notification" : " more notifications"))
                            }

                            Ui.SvgIcon {
                                Layout.alignment: Qt.AlignVCenter
                                flat: true
                                icon: "chevron-down"
                                iconColor: Theme.accent
                                iconSize: Constants.sizeXs + 2
                                rotation: root.expanded ? 180 : 0

                                Behavior on rotation {
                                    NumberAnimation {
                                        duration: Constants.animNormal
                                        easing.type: Easing.OutQuint
                                    }

                                }

                            }

                            Item {
                                Layout.fillWidth: true
                            }

                        }

                    }

                }

                Item {
                    id: restWrapper

                    width: cardColumn.width
                    clip: true
                    height: root.expanded ? restColumn.implicitHeight : 0

                    Column {
                        id: restColumn

                        width: parent.width

                        Repeater {
                            model: root.restItems

                            delegate: Column {
                                width: restColumn.width

                                Rectangle {
                                    x: Constants.sizeLg
                                    width: parent.width - Constants.sizeLg * 2
                                    height: 1
                                    color: Theme.border
                                }

                                NotificationItemDelegate {
                                    width: parent.width
                                    flat: true
                                    currentTime: root.currentTime
                                    itemIndex: -1
                                    notifData: modelData
                                    notificationService: root.notificationService
                                }

                            }

                        }

                    }

                    Behavior on height {
                        NumberAnimation {
                            duration: Constants.animNormal
                            easing.type: Easing.OutQuint
                        }

                    }

                }

            }

        }
    }

    component NotificationItemDelegate: Rectangle {
        id: delegateRoot

        property var notifData
        property var notificationService
        property int itemIndex: -1
        property var currentTime
        property bool expanded: false
        property bool isDeletingAnim: false
        property bool flat: false
        readonly property real targetHeight: isDeletingAnim ? 0 : (delegateLayout.implicitHeight + Constants.sizeLg * 2)
        // auchlinux: `?.` and `?? ""` where it's read: briefly missing while a
        // notification goes, which only filled the log with warnings
        readonly property var parsedNotif: Utils.parseNotification(notifData)

        function startDeleteAnimation() {
            if (isDeletingAnim)
                return ;

            isDeletingAnim = true;
        }

        width: ListView.view ? ListView.view.width : 400
        height: targetHeight
        color: delegateRoot.flat ? "transparent" : (delegateMouseArea.containsMouse && !delegateRoot.isDeletingAnim ? Theme.bgSecondary : Theme.bgTertiary)
        radius: delegateRoot.flat ? 0 : Constants.sizeXl
        z: isDeletingAnim ? 1 : 2
        clip: true
        opacity: isDeletingAnim ? 0 : 1

        Rectangle {
            id: flatHoverBackground

            visible: delegateRoot.flat
            anchors.fill: parent
            anchors.margins: Constants.size2Xs
            radius: Constants.sizeLg
            color: delegateMouseArea.containsMouse && !delegateRoot.isDeletingAnim ? Theme.bgSecondary : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        Item {
            id: delegateContent

            anchors.fill: parent
            x: delegateRoot.isDeletingAnim ? 36 : 0
            scale: delegateRoot.isDeletingAnim ? 0.94 : 1
            transformOrigin: Item.Center

            MouseArea {
                id: delegateMouseArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: !delegateRoot.isDeletingAnim
                onClicked: delegateRoot.startDeleteAnimation()
            }

            RowLayout {
                id: delegateLayout

                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Constants.sizeLg
                spacing: Constants.sizeSm

                NotificationIcon {
                    id: iconContainer

                    Layout.alignment: Qt.AlignTop | Qt.AlignLeft
                    Layout.topMargin: Constants.size3Xs
                    Layout.preferredWidth: iconContainer.isUrgencyIcon ? Constants.sizeLg : Constants.size3Xl
                    Layout.preferredHeight: iconContainer.isUrgencyIcon ? Constants.sizeLg : Constants.size3Xl
                    notifData: delegateRoot.notifData
                    bgColor: "transparent"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: Constants.size3Xs

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Constants.sizeXs

                        Ui.ThemedText {
                            id: summaryText

                            text: delegateRoot.parsedNotif?.title ?? ""
                            color: Theme.fg
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            maximumLineCount: delegateRoot.expanded ? 100 : 1
                            wrapMode: Text.Wrap
                        }

                        Ui.ThemedText {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: Constants.size2Xs
                            text: {
                                if (!delegateRoot.notifData)
                                    return "";

                                let ts = delegateRoot.notifData.timestamp;
                                if (!ts)
                                    return "Just now";

                                return Utils.timeAgo(ts, delegateRoot.currentTime) || "";
                            }
                            color: Theme.muted
                            customSize: Constants.sizeXs + 2
                        }

                        Ui.SvgIconButton {
                            id: expandButton

                            Layout.alignment: Qt.AlignVCenter
                            padding: Constants.size2Xs
                            iconSize: Constants.sizeXs + 2
                            icon: "chevron-down"
                            iconColor: Theme.muted
                            rotation: delegateRoot.expanded ? 180 : 0
                            visible: bodyText.truncated || summaryText.truncated || delegateRoot.expanded
                            enabled: !delegateRoot.isDeletingAnim
                            flat: true
                            onClicked: {
                                delegateRoot.expanded = !delegateRoot.expanded;
                            }

                            Behavior on rotation {
                                NumberAnimation {
                                    duration: Constants.animNormal
                                    easing.type: Easing.OutQuint
                                }

                            }

                        }

                    }

                    Ui.ThemedText {
                        id: bodyText

                        text: delegateRoot.parsedNotif?.message ?? ""
                        color: Theme.muted
                        customSize: Constants.sizeXs + 2
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                        maximumLineCount: delegateRoot.expanded ? 100 : 2
                        elide: Text.ElideRight
                        visible: text !== ""
                    }

                }

            }

            Behavior on x {
                NumberAnimation {
                    duration: Constants.animFast
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on scale {
                NumberAnimation {
                    duration: Constants.animFast
                    easing.type: Easing.OutCubic
                }

            }

        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }

        Behavior on height {
            NumberAnimation {
                duration: delegateRoot.isDeletingAnim ? Math.round(180 * Constants.durationFactor) : Constants.animNormal
                easing.type: delegateRoot.isDeletingAnim ? Easing.InOutCubic : Easing.OutQuint
                onRunningChanged: {
                    if (!running && delegateRoot.isDeletingAnim) {
                        if (delegateRoot.notificationService) {
                            if (delegateRoot.notifData && delegateRoot.notifData.notificationId)
                                delegateRoot.notificationService.removeNotification(delegateRoot.notifData.notificationId);
                            else if (delegateRoot.itemIndex >= 0)
                                delegateRoot.notificationService.removeHistoryItem(delegateRoot.itemIndex);
                        }
                    }
                }
            }

        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutQuad
            }

        }
    }

    component NotificationIcon: Item {
        id: root

        property var notifData
        property int iconSize: Constants.size3Xl
        property color iconColor: Theme.accent
        property color bgColor: Theme.bgSecondary
        // auchlinux: always a bool and the picture always a string (`!!`, `|| ""`):
        // while a notification comes and goes its data is briefly missing, and
        // undefined here only filled the log with "Unable to assign [undefined]"
        property bool hasAppIcon: !!((notifData && notifData.appIcon && notifData.appIcon !== "") || (notifData && notifData.image))

        function imageUrl() {
            if (!root.notifData)
                return "";

            if (root.notifData.image)
                return String(root.notifData.image);

            const icon = root.notifData.appIcon ? String(root.notifData.appIcon) : "";
            if (icon === "")
                return "";

            if (icon.startsWith("file://"))
                return icon;

            if (icon.startsWith("/"))
                return "file://" + icon;

            return "image://icon/" + icon;
        }
        property bool isUrgencyIcon: !hasAppIcon

        function getUrgencyIcon() {
            if (!notifData)
                return "info-filled";

            if (notifData.urgency === 2)
                return "warning";

            if (notifData.urgency === 0)
                return "info";

            return "info-filled";
        }

        Ui.SvgIcon {
            anchors.fill: parent
            visible: !root.hasAppIcon
            icon: root.hasAppIcon ? "" : getUrgencyIcon()
            iconSize: root.isUrgencyIcon ? Constants.sizeLg : Constants.size2Xl
            iconColor: root.iconColor
            flat: root.isUrgencyIcon
            bgColor: root.isUrgencyIcon ? "transparent" : root.bgColor
            isCircle: false
        }

        Rectangle {
            id: imageBg

            anchors.fill: parent
            visible: root.hasAppIcon
            color: "transparent"
            radius: Constants.sizeXs

            Image {
                id: appImage

                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                horizontalAlignment: Image.AlignLeft
                source: root.imageUrl()
                sourceSize: Qt.size(root.width > 0 ? root.width : root.iconSize, root.height > 0 ? root.height : root.iconSize)
                layer.enabled: true

                layer.effect: MultiEffect {
                    maskEnabled: true
                    // Keep a real 0..1 alpha ramp so the antialiased rounded
                    // corners are not promoted to fully opaque.
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1

                    maskSource: ShaderEffectSource {
                        visible: false
                        hideSource: true
                        smooth: true

                        sourceItem: Rectangle {
                            width: root.width > 0 ? root.width : root.iconSize
                            height: root.height > 0 ? root.height : root.iconSize
                            radius: Constants.sizeXs
                            antialiasing: true
                            color: Theme.white
                        }

                    }

                }

            }

        }
    }

    component NotificationDelegateContent: Item {
        id: root

        property var notifData
        property bool isConvex: false
        readonly property var parsedNotif: {
            if (!notifData)
                return {
                "app": "",
                "title": "",
                "message": ""
            };

            let app = (notifData.appName || "").trim();
            let sum = (notifData.summary || "").trim();
            let body = (notifData.body || "").trim();
            // Case 1: summary is generic (e.g. "WhatsApp Web", "WhatsApp") and body contains sender + message separated by newline
            if ((sum.toLowerCase().includes("whatsapp") || (app !== "" && sum.toLowerCase() === app.toLowerCase())) && body.includes("\n")) {
                let lines = body.split("\n").filter(function(l) {
                    return l.trim().length > 0;
                });
                if (lines.length >= 2)
                    return {
                    "app": sum !== "" ? sum : app,
                    "title": lines[0].trim(),
                    "message": lines.slice(1).join("\n").trim()
                };

            }
            // Case 2: summary is generic and body has "Sender: Message"
            if ((sum.toLowerCase().includes("whatsapp") || (app !== "" && sum.toLowerCase() === app.toLowerCase())) && body.includes(": ")) {
                let colonIdx = body.indexOf(": ");
                let sender = body.substring(0, colonIdx).trim();
                let msg = body.substring(colonIdx + 2).trim();
                if (sender.length > 0 && msg.length > 0)
                    return {
                    "app": sum !== "" ? sum : app,
                    "title": sender,
                    "message": msg
                };

            }
            // Case 3: We have a valid appName distinct from summary and System
            let hasDistinctApp = app !== "" && app !== "System" && app.toLowerCase() !== sum.toLowerCase();
            return {
                "app": hasDistinctApp ? app : (sum.toLowerCase().includes("whatsapp") ? sum : ""),
                "title": sum,
                "message": body
            };
        }
        readonly property real textContentHeight: {
            let h = 0;
            if (summaryText.visible && summaryText.text !== "")
                h += summaryText.implicitHeight;

            if (bodyText.visible && bodyText.text !== "")
                h += (h > 0 ? textColumn.spacing : 0) + bodyText.implicitHeight;

            return h > 0 ? h : Constants.size2Xl;
        }
        readonly property int calculatedIconSize: Math.max(Constants.sizeLg, Math.round(textContentHeight))

        implicitHeight: layout.implicitHeight

        RowLayout {
            id: layout

            anchors.fill: parent
            anchors.margins: Constants.sizeSm
            spacing: Constants.sizeSm

            NotificationIcon {
                id: iconContainer

                Layout.alignment: iconContainer.isUrgencyIcon ? (Qt.AlignTop | Qt.AlignLeft) : Qt.AlignVCenter
                Layout.topMargin: iconContainer.isUrgencyIcon ? Constants.size3Xs : 0
                Layout.preferredWidth: iconContainer.isUrgencyIcon ? Constants.sizeLg : root.calculatedIconSize
                Layout.preferredHeight: iconContainer.isUrgencyIcon ? Constants.sizeLg : root.calculatedIconSize
                notifData: root.notifData
                bgColor: root.isConvex ? "transparent" : Theme.bgSecondary
            }

            ColumnLayout {
                id: textColumn

                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                Ui.ThemedText {
                    id: summaryText

                    Layout.fillWidth: true
                    text: root.parsedNotif?.title ?? ""
                    color: Theme.fg
                    customSize: Constants.sizeSm
                    font.weight: Font.DemiBold
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    wrapMode: Text.Wrap
                    visible: root.parsedNotif.title !== ""
                }

                Ui.ThemedText {
                    id: bodyText

                    Layout.fillWidth: true
                    text: root.parsedNotif?.message ?? ""
                    wrapMode: Text.Wrap
                    color: Theme.muted
                    customSize: Constants.sizeXs + 2
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    visible: root.parsedNotif.message !== ""
                }

            }

        }

        NotificationProgressBar {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottomMargin: 0
            anchors.leftMargin: Constants.sizeSm
            anchors.rightMargin: Constants.sizeSm
            notifData: root.notifData
        }
    }

    component NotificationProgressBar: Rectangle {
        id: progressTrack

        property var notifData

        height: Constants.size3Xs
        radius: height / 2
        color: Theme.bgSecondary
        visible: notifData && notifData.summary !== "Volume" && notifData.summary !== "Brightness" && notifData.summary !== "Microphone"

        Rectangle {
            id: progressBar

            height: parent.height
            radius: height / 2
            color: Theme.accent
            width: notifData ? parent.width * Math.max(0, Math.min(1, notifData.progress)) : 0
        }
    }
}
