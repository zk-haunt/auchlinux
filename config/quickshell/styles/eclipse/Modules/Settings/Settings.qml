import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services
import Quickshell.Io

AppWindow {
    id: root

    property var pageComponents: [personalizationComp, barSettingsComp, effectsComp, windowComp, integrationsComp, mouseComp, inputAndClipboardComp, systemInfoComp, wallpaperComp]
    property int activeTab: 0
    readonly property var navOrder: [0, 8, 1, 2, 3, 5, 6, 4, 7]
    readonly property var tabMetadata: ({
        "0": {
            "title": "Appearance",
            "subtitle": "Themes, dynamic colors, and system typography",
            "category": "DESKTOP"
        },
        "1": {
            "title": "Desktop Bar",
            "subtitle": "Configure widgets, layout, style, and bar visibility",
            "category": "DESKTOP"
        },
        "2": {
            "title": "Visual Effects",
            "subtitle": "Blur, opacity, window animations, and shadow effects",
            "category": "DESKTOP"
        },
        "3": {
            "title": "Windows & Display",
            "subtitle": "Window rules, borders, gaps, and monitor arrangements",
            "category": "DESKTOP"
        },
        "4": {
            "title": "Integrations & Apps",
            "subtitle": "Default applications, quotes, and GitHub status",
            "category": "MANAGEMENT"
        },
        "5": {
            "title": "Mouse & Touchpad",
            "subtitle": "Cursor speed, acceleration, scrolling, and touchpad gestures",
            "category": "INPUT & HARDWARE"
        },
        "6": {
            "title": "Keyboard & Clipboard",
            "subtitle": "Keyboard layouts, repeat delay, and clipboard history",
            "category": "INPUT & HARDWARE"
        },
        "7": {
            "title": "About System",
            "subtitle": "Hardware specifications, kernel, and software environment",
            "category": "ABOUT"
        },
        "8": {
            "title": "Wallpaper",
            "subtitle": "Screen crop preview, scaling modes, transitions, and shuffle",
            "category": "DESKTOP"
        }
    })
    readonly property var currentTabMeta: tabMetadata[activeTab] || tabMetadata[0]

    widgetId: "eclipse_settings"
    windowTitle: "Eclipse Settings"
    contentPadding: 0
    onIsOpenChanged: {
        if (isOpen) {
            if (AppState.pendingSettingsTab !== -1) {
                activeTab = AppState.pendingSettingsTab;
                AppState.pendingSettingsTab = -1;
            } else {
                activeTab = 0;
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 0

        SettingsSidebar {
            id: sidebar

            Layout.fillHeight: true
            activeTab: root.activeTab
            onTabClicked: (id) => {
                root.activeTab = id;
            }
        }

        ColumnLayout {
            id: contentContainer

            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            AppHeader {
                title: root.currentTabMeta.title
                category: root.currentTabMeta.category
                subtitle: root.currentTabMeta.subtitle
                showDivider: true
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                PageTransitionView {
                    anchors.fill: parent
                    activeIndex: root.activeTab
                    order: root.navOrder
                    onContentNeedsUpdate: (index) => {
                        pageLoader.sourceComponent = root.pageComponents[index];
                    }

                    Loader {
                        id: pageLoader

                        anchors.fill: parent
                        sourceComponent: personalizationComp
                    }

                }

            }

        }

    }

    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: root.isOpen && root.pageComponents && root.pageComponents.length > 1
        onActivated: {
            let currentIdx = root.navOrder.indexOf(root.activeTab);
            if (currentIdx === -1)
                currentIdx = 0;

            let nextIdx = (currentIdx + 1) % root.navOrder.length;
            root.activeTab = root.navOrder[nextIdx];
        }
    }

    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: root.isOpen && root.pageComponents && root.pageComponents.length > 1
        onActivated: {
            let currentIdx = root.navOrder.indexOf(root.activeTab);
            if (currentIdx === -1)
                currentIdx = 0;

            let prevIdx = (currentIdx - 1 + root.navOrder.length) % root.navOrder.length;
            root.activeTab = root.navOrder[prevIdx];
        }
    }

    Component {
        id: personalizationComp

        LookPages.PersonalizationSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: barSettingsComp

        LookPages.BarSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: effectsComp

        SystemPages.EffectsSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: windowComp

        SystemPages.WindowSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: integrationsComp

        LookPages.IntegrationsSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: mouseComp

        SystemPages.MouseSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: inputAndClipboardComp

        SystemPages.InputAndClipboardSettings {
            anchors.fill: parent
        }

    }

    Component {
        id: systemInfoComp

        SystemPages.SystemInfo {
            anchors.fill: parent
        }

    }

    Component {
        id: wallpaperComp

        WallpaperSettings {
            anchors.fill: parent
        }

    }


    component AppHeader: ColumnLayout {
        id: root

        property string title: ""
        property string category: ""
        property string subtitle: ""
        property bool showDivider: false
        default property alias actions: rightSlot.data

        Layout.fillWidth: true
        spacing: 0

        Item {
            Layout.fillWidth: true
            implicitHeight: headerRow.implicitHeight + Constants.sizeLg * 2

            RowLayout {
                id: headerRow

                anchors.fill: parent
                anchors.margins: Constants.sizeLg
                spacing: Constants.sizeMd

                ColumnLayout {
                    spacing: Constants.size2Xs
                    Layout.alignment: Qt.AlignVCenter
                    Layout.maximumWidth: parent.width - (rightSlot.width > 0 ? rightSlot.width + Constants.sizeMd : 0)

                    RowLayout {
                        spacing: Constants.sizeXs

                        Ui.ThemedText {
                            text: root.title
                            customSize: Constants.sizeXl
                            font.weight: Font.Bold
                            color: Theme.fg
                        }

                        Ui.ThemedText {
                            visible: root.category !== ""
                            text: "•"
                            customSize: Constants.sizeXl
                            color: Theme.accent
                        }

                        Ui.ThemedText {
                            visible: root.category !== ""
                            text: root.category
                            customSize: Constants.sizeSm
                            font.weight: Font.Bold
                            font.letterSpacing: 0.9
                            color: Theme.muted
                        }

                    }

                    Ui.ThemedText {
                        visible: root.subtitle !== ""
                        text: root.subtitle
                        customSize: Constants.sizeXs + 2
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                }

                Item {
                    Layout.fillWidth: true
                }

                RowLayout {
                    id: rightSlot

                    Layout.alignment: Qt.AlignVCenter
                    spacing: Constants.sizeSm
                }

            }

        }

        Ui.Divider {
            visible: root.showDivider
        }
    }

    component PageTransitionView: Rectangle {
        id: root

        property int activeIndex: 0
        property int lastIndex: activeIndex
        property var order: []
        property int animOff: 0
        property var updateCallback: null
        default property alias content: contentContainer.data

        signal contentNeedsUpdate(int newIndex)

        function triggerTransition(direction, callback) {
            if (switchAnim.running) {
                switchAnim.stop();
                contentContainer.opacity = 0;
            }
            root.animOff = 20 * direction;
            root.updateCallback = callback;
            switchAnim.start();
        }

        color: "transparent"
        onActiveIndexChanged: {
            if (activeIndex === lastIndex)
                return ;

            if (!HyprlandService.enableAnimations || (root.Window.window && !root.Window.window.visible)) {
                root.lastIndex = root.activeIndex;
                root.contentNeedsUpdate(root.activeIndex);
                return ;
            }
            let dir = 1;
            if (order && order.length > 0) {
                let prevPos = order.indexOf(lastIndex);
                let nextPos = order.indexOf(activeIndex);
                if (prevPos !== -1 && nextPos !== -1)
                    dir = nextPos > prevPos ? 1 : -1;
                else
                    dir = activeIndex > lastIndex ? 1 : -1;
            } else {
                dir = activeIndex > lastIndex ? 1 : -1;
            }
            if (switchAnim.running) {
                switchAnim.stop();
                contentContainer.opacity = 0;
            }
            root.animOff = 20 * dir;
            root.lastIndex = root.activeIndex;
            switchAnim.start();
        }

        SequentialAnimation {
            id: switchAnim

            NumberAnimation {
                target: contentContainer
                property: "opacity"
                to: 0
                duration: Constants.animFast
                easing.type: Easing.OutQuad
            }

            ScriptAction {
                script: {
                    if (root.updateCallback) {
                        root.updateCallback();
                        root.updateCallback = null;
                    } else {
                        root.contentNeedsUpdate(root.activeIndex);
                    }
                }
            }

            PropertyAction {
                target: contentTranslate
                property: "y"
                value: root.animOff
            }

            ParallelAnimation {
                NumberAnimation {
                    target: contentContainer
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuad
                }

                NumberAnimation {
                    target: contentTranslate
                    property: "y"
                    to: 0
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuint
                }

            }

        }

        Item {
            id: contentContainer

            anchors.fill: parent
            clip: true

            transform: Translate {
                id: contentTranslate

                y: 0
            }

        }
    }

    component AppWindow: FloatingWindow {
        id: root

        property string widgetId: ""
        property string windowTitle: ""
        property string windowIcon: ""
        default property alias content: innerLayout.data
        property color backgroundColor: Theme.opaqueBg
        property int contentPadding: Constants.sizeLg
        property bool isOpen: false
        property bool _windowVisible: false

        signal windowClosed()
        signal fullyClosed()
        signal windowReadyForFocus()

        function triggerDelayedFocus() {
            focusDelayTimer.start();
        }

        title: windowTitle
        color: backgroundColor
        visible: _windowVisible
        onClosed: {
            isOpen = false;
        }
        onIsOpenChanged: {
            if (isOpen) {
                root._windowVisible = true;
                focusDelayTimer.start();
            } else {
                root._windowVisible = false;
                root.windowClosed();
                root.fullyClosed();
            }
        }

        Timer {
            id: focusDelayTimer

            interval: 50
            repeat: false
            onTriggered: root.windowReadyForFocus()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.contentPadding
            spacing: root.contentPadding > 0 ? Constants.sizeLg : 0
            opacity: root.isOpen ? 1 : 0

            ColumnLayout {
                id: innerLayout

                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: root.contentPadding > 0 ? Constants.sizeLg : 0
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: HyprlandService.enableAnimations ? Constants.animFast : 0
                    easing.type: Easing.OutQuad
                }

            }

        }
    }

    component SettingsSidebar: AppSidebar {
        id: sidebarRoot

        property int activeTab: 0

        signal tabClicked(int index)

        title: "SETTINGS"
        subtitle: "PREFERENCES & CUSTOMIZATION"

        // Section 1: DESKTOP
        Ui.ThemedText {
            text: "DESKTOP"
            customSize: Constants.sizeXs + 2
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            color: Theme.muted
            Layout.leftMargin: Constants.sizeLg
            Layout.topMargin: Constants.size2Xs
            Layout.bottomMargin: Constants.size2Xs
        }

        // Appearance (Tab 0)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "color-palette"
                labelText: "Appearance"
                isActive: sidebarRoot.activeTab === 0
                onRowClicked: sidebarRoot.tabClicked(0)
            }

        }

        // Wallpaper (Tab 8)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "picture"
                labelText: "Wallpaper"
                isActive: sidebarRoot.activeTab === 8
                onRowClicked: sidebarRoot.tabClicked(8)
            }

        }

        // Desktop Bar (Tab 1)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "bar"
                labelText: "Desktop Bar"
                isActive: sidebarRoot.activeTab === 1
                onRowClicked: sidebarRoot.tabClicked(1)
            }

        }

        // Visual Effects (Tab 2)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "sparkles"
                labelText: "Visual Effects"
                isActive: sidebarRoot.activeTab === 2
                onRowClicked: sidebarRoot.tabClicked(2)
            }

        }

        // Windows & Display (Tab 3)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "monitor"
                labelText: "Windows & Display"
                isActive: sidebarRoot.activeTab === 3
                onRowClicked: sidebarRoot.tabClicked(3)
            }

        }

        // Section 2: INPUT & HARDWARE
        Ui.ThemedText {
            text: "INPUT & HARDWARE"
            customSize: Constants.sizeXs + 2
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            color: Theme.muted
            Layout.leftMargin: Constants.sizeLg
            Layout.topMargin: Constants.sizeSm
            Layout.bottomMargin: Constants.size2Xs
        }

        // Mouse & Touchpad (Tab 5)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "cursor"
                labelText: "Mouse & Touchpad"
                isActive: sidebarRoot.activeTab === 5
                onRowClicked: sidebarRoot.tabClicked(5)
            }

        }

        // Keyboard & Clipboard (Tab 6)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "keyboard"
                labelText: "Keyboard & Clipboard"
                isActive: sidebarRoot.activeTab === 6
                onRowClicked: sidebarRoot.tabClicked(6)
            }

        }

        // Section 3: MANAGEMENT
        Ui.ThemedText {
            text: "MANAGEMENT"
            customSize: Constants.sizeXs + 2
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            color: Theme.muted
            Layout.leftMargin: Constants.sizeLg
            Layout.topMargin: Constants.sizeSm
            Layout.bottomMargin: Constants.size2Xs
        }

        // Integrations & Apps (Tab 4)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "apps"
                labelText: "Integrations & Apps"
                isActive: sidebarRoot.activeTab === 4
                onRowClicked: sidebarRoot.tabClicked(4)
            }

        }

        // Section 4: ABOUT
        Ui.ThemedText {
            text: "ABOUT"
            customSize: Constants.sizeXs + 2
            font.weight: Font.Bold
            font.letterSpacing: 0.8
            color: Theme.muted
            Layout.leftMargin: Constants.sizeLg
            Layout.topMargin: Constants.sizeSm
            Layout.bottomMargin: Constants.size2Xs
        }

        // About System (Tab 7 - System Info)
        Item {
            Layout.fillWidth: true
            Layout.leftMargin: Constants.sizeSm
            Layout.rightMargin: Constants.sizeSm
            Layout.preferredHeight: 34

            SidebarNavRow {
                anchors.fill: parent
                iconName: "info"
                labelText: "About System"
                isActive: sidebarRoot.activeTab === 7
                onRowClicked: sidebarRoot.tabClicked(7)
            }

        }

        Item {
            Layout.preferredHeight: Constants.sizeMd
        }
    }

    component AppSidebar: Rectangle {
        id: root

        property string title: ""
        property string subtitle: ""
        property int sidebarWidth: 250
        property alias contentSpacing: contentCol.spacing
        default property alias content: contentCol.data

        Layout.preferredWidth: root.sidebarWidth
        Layout.minimumWidth: root.sidebarWidth
        Layout.maximumWidth: root.sidebarWidth
        Layout.fillHeight: true
        color: Theme.bg

        // Separator line on the right edge
        Ui.Divider {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            vertical: true
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Top Header
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: Constants.sizeLg
                spacing: Constants.size2Xs
                visible: root.title !== "" || root.subtitle !== ""

                Ui.ThemedText {
                    visible: root.title !== ""
                    text: root.title
                    customSize: Constants.sizeLg
                    font.weight: Font.Bold
                    font.letterSpacing: 1.5
                    color: Theme.fg
                }

                Ui.ThemedText {
                    visible: root.subtitle !== ""
                    text: root.subtitle
                    customSize: Constants.sizeXs + 2
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                    color: Theme.muted
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

            }

            // Scrollable Navigation Area
            Flickable {
                id: navFlickable

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: contentCol.implicitHeight + Constants.sizeLg

                ColumnLayout {
                    id: contentCol

                    width: navFlickable.width
                    spacing: Constants.size3Xs

                    Item {
                        Layout.preferredHeight: Constants.size3Xs
                    }

                }

                ScrollBar.vertical: ScrollBar {
                    parent: navFlickable
                    anchors.right: navFlickable.right
                    anchors.top: navFlickable.top
                    anchors.bottom: navFlickable.bottom
                    policy: ScrollBar.AsNeeded
                    width: Constants.size2Xs
                }

            }

        }
    }

    component SidebarNavRow: Rectangle {
        id: rowRoot

        property string iconName: ""
        property string labelText: ""
        property string statusText: ""
        property bool isActive: false

        signal rowClicked()

        Layout.fillWidth: true
        Layout.preferredHeight: Constants.size3Xl
        radius: Constants.sizeXs
        scale: tapHandler.pressed ? 0.98 : 1
        color: (isActive || hoverHandler.hovered) ? Theme.bgSecondary : "transparent"
        border.color: isActive ? Theme.border : "transparent"
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Constants.sizeSm
            anchors.rightMargin: Constants.sizeSm
            spacing: Constants.sizeXs

            Ui.SvgIcon {
                icon: rowRoot.iconName
                iconSize: 15
                flat: true
                iconColor: rowRoot.isActive ? Theme.fg : (hoverHandler.hovered ? Theme.fg : Theme.muted)

                Behavior on iconColor {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            Ui.ThemedText {
                text: rowRoot.labelText
                font.weight: rowRoot.isActive ? Font.DemiBold : Font.Normal
                color: rowRoot.isActive ? Theme.fg : (hoverHandler.hovered ? Theme.fg : Theme.muted)
                elide: Text.ElideRight
                Layout.fillWidth: true

                Behavior on color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            Rectangle {
                visible: rowRoot.statusText !== ""
                implicitHeight: Constants.sizeLg + 2
                implicitWidth: Math.max(statusLabel.implicitWidth + 10, 18)
                radius: height / 2
                color: rowRoot.isActive ? Theme.bgAccent : Theme.bgSecondary
                Layout.alignment: Qt.AlignVCenter

                Ui.ThemedText {
                    id: statusLabel

                    anchors.centerIn: parent
                    text: rowRoot.statusText
                    customSize: Constants.sizeXs + 2
                    font.weight: rowRoot.isActive ? Font.Bold : Font.Normal
                    color: rowRoot.isActive ? Theme.accent : Theme.muted
                }

            }

        }

        HoverHandler {
            id: hoverHandler

            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            id: tapHandler

            onTapped: rowRoot.rowClicked()
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutQuart
            }

        }
    }
}
