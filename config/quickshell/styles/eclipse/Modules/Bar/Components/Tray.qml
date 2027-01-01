import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services

// auchlinux: the tray icons and their menus, one file
QtObject {
    component SystemTrayGroup: Rectangle {
        id: root

        property bool forceHide: false
        property bool compact: false
        property bool hasBackground: true
        property int maxWidth: 240
        property int itemSize: compact ? 22 : SettingsService.barWidgetHeight
        property int iconSize: compact ? (Constants.sizeSm - 1) : Constants.sizeSm
        property int hitPadding: 0
        property real sideMargin: compact ? 6 : (hasBackground ? Constants.sizeXs : 0)
        property real itemSpacing: compact ? 4 : (hasBackground ? Constants.sizeSm : Constants.size3Xs)
        property int customHeight: compact ? 22 : SettingsService.barWidgetHeight
        readonly property bool shouldShow: !forceHide && trayRow.implicitWidth > 0
        readonly property real targetWidth: Math.min(trayRow.implicitWidth + sideMargin * 2, Layout.maximumWidth)

        implicitHeight: customHeight
        implicitWidth: shouldShow ? targetWidth : 0
        width: implicitWidth
        height: implicitHeight
        Layout.preferredHeight: customHeight
        Layout.alignment: Qt.AlignVCenter
        Layout.maximumWidth: maxWidth + sideMargin * 2
        Layout.preferredWidth: implicitWidth
        opacity: shouldShow ? 1 : 0
        visible: opacity > 0.001 && implicitWidth > 0.5
        clip: true
        color: hasBackground ? Theme.bgSecondary : "transparent"
        radius: DisplayProfileService.gameModeActive ? 0 : height / 2

        Flickable {
            id: trayFlick

            anchors.fill: parent
            anchors.leftMargin: root.sideMargin
            anchors.rightMargin: root.sideMargin
            contentWidth: trayRow.implicitWidth
            contentHeight: height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            interactive: false
            clip: true

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (wheel) => {
                    trayFlick.contentX = Math.max(0, Math.min(trayFlick.contentX - (wheel.angleDelta.y / 2), trayFlick.contentWidth - trayFlick.width));
                }
            }

            RowLayout {
                id: trayRow

                height: parent.height
                spacing: root.itemSpacing

                Repeater {
                    model: SystemTray.items

                    delegate: TrayItem {
                        trayItem: modelData
                        itemIndex: index
                        customHeight: root.itemSize
                        iconSize: root.iconSize
                        hitPadding: root.hitPadding
                        onClicked: (mouse) => {
                            let isRight = (mouse.button === Qt.RightButton);
                            let isMenuClick = isRight || (mouse.button === Qt.LeftButton && modelData.onlyMenu);
                            if (isMenuClick) {
                                AppState.activeTrayItem = modelData;
                                AppState.toggleWidget("systemTray_" + index);
                            } else {
                                if (AppState.activeWidget.startsWith("systemTray_"))
                                    AppState.closeWidget(AppState.activeWidget);

                                for (let i = 0; i < AppState.activeWidgetsList.length; i++) {
                                    let w = AppState.activeWidgetsList[i];
                                    if (w && w.startsWith("systemTray_"))
                                        AppState.closeWidget(w);

                                }
                            }
                        }
                    }

                }

            }

        }

        Behavior on Layout.preferredWidth {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }
    }

    component TrayItem: Rectangle {
        id: itemRoot

        property var trayItem: null
        property int itemIndex: -1
        property int customHeight: SettingsService.barWidgetHeight
        property int iconSize: Constants.sizeSm
        property int hitPadding: 0
        readonly property string widgetId: itemIndex >= 0 ? ("systemTray_" + itemIndex) : ""
        readonly property bool isActive: (widgetId !== "" && AppState.isWidgetOpen(widgetId)) || (AppState.activeTrayItem === trayItem && AppState.activeWidget.startsWith("systemTray_"))
        property bool isHovered: mouseArea.containsMouse
        property bool isPressed: mouseArea.pressed

        signal clicked(var mouse)

        implicitHeight: customHeight
        implicitWidth: customHeight
        width: implicitWidth
        height: implicitHeight
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: implicitHeight
        Layout.alignment: Qt.AlignVCenter
        color: isActive ? Theme.bgAccent : (isHovered ? Theme.bgSecondary : "transparent")
        radius: height / 2
        scale: isPressed ? 0.92 : (isHovered ? 1.05 : 1)

        Ui.SvgIcon {
            id: iconImage

            anchors.centerIn: parent
            iconSize: itemRoot.iconSize
            width: itemRoot.iconSize
            height: itemRoot.iconSize
            useOriginalColors: {
                if (!itemRoot.trayItem)
                    return true;

                let identifiers = [];
                if (itemRoot.trayItem.iconName !== undefined && itemRoot.trayItem.iconName !== null)
                    identifiers.push(itemRoot.trayItem.iconName.toString().toLowerCase());

                if (itemRoot.trayItem.id !== undefined && itemRoot.trayItem.id !== null)
                    identifiers.push(itemRoot.trayItem.id.toString().toLowerCase());

                if (itemRoot.trayItem.title !== undefined && itemRoot.trayItem.title !== null)
                    identifiers.push(itemRoot.trayItem.title.toString().toLowerCase());

                let identString = identifiers.join(" ");
                let colorIcons = ["youtube", "discord", "spotify", "slack", "telegram", "whatsapp", "skype", "steam", "obs", "vlc", "chrome", "firefox", "brave", "edge", "vesktop", "webcord"];
                for (let i = 0; i < colorIcons.length; i++) {
                    if (identString.includes(colorIcons[i]))
                        return true;

                }
                for (let i = 0; i < identifiers.length; i++) {
                    let n = identifiers[i];
                    if (n.endsWith("-symbolic") || n.endsWith("-tray") || n.endsWith("-panel") || n.endsWith("-indicator"))
                        return false;

                }
                let monoIcons = ["blueman", "nm-device", "network-wireless", "network-wired", "audio-volume", "microphone-sensitivity", "battery", "kdeconnect", "cbatticon", "indicator-sound", "indicator-bluetooth", "network-manager", "nm-applet", "volume", "mic", "network", "bluetooth", "wifi", "sound"];
                for (let i = 0; i < monoIcons.length; i++) {
                    if (identString.includes(monoIcons[i]))
                        return false;

                }
                if (itemRoot.trayItem.category === "SystemServices" || itemRoot.trayItem.category === "Hardware")
                    return false;

                return false;
            }
            iconColor: itemRoot.isActive ? Theme.accent : Theme.fg
            flat: true
            icon: {
                if (!itemRoot.trayItem)
                    return "";

                try {
                    if (itemRoot.trayItem.iconName !== undefined && itemRoot.trayItem.iconName !== "")
                        return "image://icon/" + itemRoot.trayItem.iconName + "?fallback=false";

                    let icon = itemRoot.trayItem.icon;
                    if (!icon)
                        return "";

                    let iconStr = icon.toString();
                    if (iconStr.indexOf("://") !== -1 || iconStr.startsWith("/"))
                        return iconStr;

                    return "image://icon/" + iconStr + "?fallback=false";
                } catch (e) {
                    return "";
                }
            }

            Behavior on iconColor {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        MouseArea {
            id: mouseArea

            z: 10
            anchors.fill: parent
            anchors.margins: -itemRoot.hitPadding
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => {
                if (!itemRoot.trayItem)
                    return ;

                if (mouse.button === Qt.LeftButton && !itemRoot.trayItem.onlyMenu)
                    itemRoot.trayItem.activate();

                itemRoot.clicked(mouse);
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutBack
            }

        }
    }

    component TrayMenu: ColumnLayout {
        id: menuRoot

        property var menuHandle: null
        property var menuStack: []
        property string title: "Menu"
        property var activeChildren: menuRoot.menuStack.length > 1 ? subOpener.children : rootOpener.children
        property int prevStackLength: 1
        property real contentSlideX: 0
        property real contentOpacity: 1

        signal backRequested()
        signal closeRequested()

        function resetToRoot() {
            if (menuHandle)
                menuRoot.menuStack = [menuHandle];
            else
                menuRoot.menuStack = [];
        }

        function isRedundantSeparator(idx) {
            let children = menuRoot.activeChildren;
            if (!children)
                return false;

            let list = (children && children.values) ? children.values : children;
            if (!list || !list.length)
                return false;

            let prevIsSeparator = true;
            for (let i = idx - 1; i >= 0; i--) {
                let prev = list[i];
                if (prev && (prev.text !== "" || prev.isSeparator)) {
                    if (!prev.isSeparator)
                        prevIsSeparator = false;

                    break;
                }
            }
            if (prevIsSeparator)
                return true;

            let nextIsSeparator = true;
            for (let i = idx + 1; i < list.length; i++) {
                let next = list[i];
                if (next && (next.text !== "" || next.isSeparator)) {
                    if (!next.isSeparator)
                        nextIsSeparator = false;

                    break;
                }
            }
            if (nextIsSeparator)
                return true;

            return false;
        }

        Component.onCompleted: {
            resetToRoot();
        }
        spacing: Constants.sizeXs
        onMenuHandleChanged: {
            if (menuHandle)
                menuRoot.menuStack = [menuHandle];
            else
                menuRoot.menuStack = [];
        }
        onMenuStackChanged: {
            let newLen = menuStack.length;
            if (newLen <= 1) {
                contentSlideX = 0;
                contentOpacity = 1;
                prevStackLength = 1;
                if (scrollView && scrollView.contentItem)
                    scrollView.contentItem.contentY = 0;

                return ;
            }
            let goingDeeper = newLen > prevStackLength;
            prevStackLength = newLen;
            if (scrollView && scrollView.contentItem)
                scrollView.contentItem.contentY = 0;

            contentSlideX = goingDeeper ? 14 : -14;
            contentOpacity = 0.2;
            slideInAnim.restart();
        }

        ParallelAnimation {
            id: slideInAnim

            NumberAnimation {
                target: menuRoot
                property: "contentSlideX"
                to: 0
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: menuRoot
                property: "contentOpacity"
                to: 1
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

        QsMenuOpener {
            id: rootOpener

            menu: menuRoot.menuHandle
        }

        QsMenuOpener {
            id: subOpener

            menu: menuRoot.menuStack.length > 1 ? menuRoot.menuStack[menuRoot.menuStack.length - 1] : null
        }

        RowLayout {
            id: headerRow

            Layout.fillWidth: true
            spacing: Constants.sizeSm

            Ui.SvgIcon {
                id: backIcon

                icon: "chevron-left"
                iconColor: backHover.hovered ? Theme.accent : Theme.muted
                iconSize: Constants.sizeLg
                flat: true
                visible: menuRoot.menuStack.length > 1
                scale: backHover.hovered ? 1.15 : 1

                HoverHandler {
                    id: backHover
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        let s = menuRoot.menuStack.slice();
                        s.pop();
                        menuRoot.menuStack = s;
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutQuad
                    }

                }

                Behavior on iconColor {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            Ui.ThemedText {
                text: menuRoot.menuStack.length > 1 ? (menuRoot.menuStack[menuRoot.menuStack.length - 1].text || "Back") : menuRoot.title
                customSize: Constants.sizeLg
                font.bold: true
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

        }

        Ui.Divider {
        }

        ScrollView {
            id: scrollView

            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: itemsColumn.implicitWidth
            implicitHeight: itemsColumn.implicitHeight
            clip: true
            contentWidth: availableWidth
            contentHeight: itemsColumn.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            ColumnLayout {
                id: itemsColumn

                width: parent.width
                spacing: Constants.sizeXs
                opacity: menuRoot.contentOpacity

                Repeater {
                    model: menuRoot.activeChildren

                    delegate: TrayMenuItemDelegate {
                        trayMenu: menuRoot
                    }

                }

                transform: Translate {
                    x: menuRoot.contentSlideX
                }

            }

            ScrollBar.vertical: ScrollBar {
                id: vbar

                active: true
                policy: ScrollBar.AsNeeded
                width: Constants.size2Xs

                contentItem: Rectangle {
                    implicitWidth: Constants.size2Xs
                    radius: width / 2
                    color: Theme.accent
                    opacity: vbar.active ? 0.6 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

            }

        }
    }

    component TrayMenuItemDelegate: Rectangle {
        id: itemRoot

        required property var trayMenu
        required property var modelData
        required property int index
        property bool isHovered: itemMouseArea.containsMouse
        property bool isPressed: itemMouseArea.pressed

        Layout.fillWidth: true
        Layout.preferredHeight: (modelData && modelData.isSeparator) ? 1 : Constants.size3Xl
        implicitWidth: (modelData && modelData.isSeparator) ? 0 : (itemRow.implicitWidth + (Constants.sizeSm * 2))
        implicitHeight: (modelData && modelData.isSeparator) ? 1 : Constants.size3Xl
        color: isPressed ? Theme.bgAccent : (isHovered ? Theme.bgSecondary : "transparent")
        radius: Constants.sizeMd
        scale: isPressed ? 0.98 : (isHovered ? 1.01 : 1)
        transformOrigin: Item.Center
        visible: {
            if (!modelData)
                return false;

            if (modelData.isSeparator)
                return trayMenu ? !trayMenu.isRedundantSeparator(index) : false;

            return Boolean(modelData.text && modelData.text !== "");
        }

        RowLayout {
            id: itemRow

            anchors.fill: parent
            anchors.leftMargin: Constants.sizeSm
            anchors.rightMargin: Constants.sizeSm
            spacing: Constants.sizeSm
            visible: Boolean(modelData && !modelData.isSeparator)

            Item {
                Layout.preferredWidth: trayIcon.status === Image.Ready ? Constants.sizeLg : 0
                Layout.preferredHeight: Constants.sizeLg
                Layout.alignment: Qt.AlignVCenter
                visible: trayIcon.status === Image.Ready

                Ui.SvgIcon {
                    id: trayIcon

                    anchors.centerIn: parent
                    iconSize: Constants.sizeLg
                    flat: true
                    iconColor: itemRoot.isHovered ? Theme.accent : Theme.fg
                    icon: {
                        if (!modelData || !modelData.icon)
                            return "";

                        try {
                            let ic = modelData.icon;
                            let icStr = ic.toString().trim();
                            if (icStr === "")
                                return "";

                            if (icStr.indexOf("://") !== -1 || icStr.startsWith("/"))
                                return icStr;

                            return "image://icon/" + icStr + "?fallback=false";
                        } catch (e) {
                            return "";
                        }
                    }

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

            }

            Ui.ThemedText {
                Layout.fillWidth: true
                text: (modelData && modelData.text) ? modelData.text : ""
                color: (modelData && modelData.enabled) ? Theme.fg : Theme.muted
                elide: Text.ElideRight
            }

            Ui.SvgIcon {
                icon: "check"
                visible: Boolean(modelData && modelData.checkState === Qt.Checked)
                iconColor: Theme.accent
                iconSize: Constants.sizeXs
                flat: true
            }

            Ui.SvgIcon {
                id: subChevron

                icon: "chevron-right"
                visible: Boolean(modelData && modelData.hasChildren)
                iconColor: itemRoot.isHovered ? Theme.fg : Theme.muted
                iconSize: Constants.sizeXs
                flat: true

                transform: Translate {
                    x: itemRoot.isHovered ? 2.5 : 0

                    Behavior on x {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutQuad
                        }

                    }

                }

                Behavior on iconColor {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

        }

        Rectangle {
            anchors.fill: parent
            color: Theme.border
            visible: Boolean(modelData && modelData.isSeparator)
        }

        MouseArea {
            id: itemMouseArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            visible: Boolean(modelData && !modelData.isSeparator && modelData.enabled)
            onClicked: {
                if (!modelData)
                    return ;

                if (modelData.hasChildren) {
                    let s = trayMenu.menuStack.slice();
                    s.push(modelData);
                    trayMenu.menuStack = s;
                } else {
                    if (typeof modelData.triggered === "function")
                        modelData.triggered();

                    trayMenu.closeRequested();
                }
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutQuad
            }

        }
    }
}
