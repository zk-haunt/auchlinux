import QtQuick
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Services
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Modules.NotificationCenter
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

OverlayWindow {
    id: root

    widgetId: "wallpaper"
    enableShadow: true
    positionAtBottom: true
    preferredWidth: content.implicitWidth + (contentPadding * 2)
    preferredHeight: content.implicitHeight + (contentPadding * 2)
    initialFocusItem: content.initialFocusItem
    onWidgetOpened: {
        content.resetWallpaperSelector();
    }

    WallpaperSelectorContent {
        id: content

        widget: root
    }


    component OverlayWindow: PanelWindow {
        // Handover is handled internally by the style, it will signal when done

        id: root

        property var notificationService: null
        property string widgetId: ""
        property bool isOpen: false
        property Item initialFocusItem: null
        property bool exclusive: true
        // We bind the external content to our inner content holder
        default property alias content: innerContentHolder.data
        property int animationDuration: HyprlandService.enableAnimations ? Constants.animSlow : 0
        readonly property int closeDuration: HyprlandService.enableAnimations ? Constants.animNormal : 0
        property int fadeDuration: HyprlandService.enableAnimations ? Constants.animNormal : 0
        property color backgroundColor: Theme.bg
        property int preferredWidth: (innerContentHolder.children.length > 0 && innerContentHolder.children[0].implicitWidth > 0) ? (innerContentHolder.children[0].implicitWidth + contentPadding * 2) : 600
        property int preferredHeight: (innerContentHolder.children.length > 0 && innerContentHolder.children[0].implicitHeight > 0) ? (innerContentHolder.children[0].implicitHeight + contentPadding * 2) : 500
        property real smoothPreferredWidth: preferredWidth
        property real smoothPreferredHeight: preferredHeight
        property bool positionAtBottom: false
        property bool _windowVisible: false
        property bool forceVisible: false
        property int contentPadding: Constants.sizeLg
        property int windowRadius: Constants.size3Xl
        property bool enableShadow: false
        property real smoothWindowRadius: windowRadius
        property real smoothContentPadding: contentPadding
        property real openProgress: root.isOpen ? 1 : 0
        property real bounceProgress: root.isOpen ? 1 : 0
        property bool windowFocusable: true
        // Determine the active style mode cleanly
        readonly property string activeStyle: {
            if (SettingsService.barIslandMode && !positionAtBottom)
                return "island";

            return "floating";
        }
        readonly property bool isIsland: activeStyle === "island"
        readonly property bool isFloating: activeStyle === "floating"

        signal widgetOpened()
        signal widgetClosed()
        signal fullyClosed()

        function finishClosing() {
            closeDelayTimer.stop();
            if (styleLoader.item && styleLoader.item.isHandover !== undefined && styleLoader.item.isHandover) {
            } else {
                root._windowVisible = false;
                root.fullyClosed();
            }
        }

        function close() {
            isOpen = false;
        }

        surfaceFormat.opaque: false
        color: "transparent"
        focusable: root.isOpen && root.windowFocusable
        exclusionMode: ExclusionMode.Ignore
        visible: _windowVisible || forceVisible || (styleLoader.item && styleLoader.item.isHandover)
        onIsOpenChanged: {
            if (widgetId === "")
                return ;

            if (isOpen) {
                closeDelayTimer.stop();
                if (exclusive && !AppState.isWidgetOpen(widgetId))
                    AppState.openWidget(widgetId);

                _windowVisible = true;
                root.widgetOpened();
                if (root.initialFocusItem)
                    initialFocusTimer.start();

            } else {
                let anotherFocusOpen = AppState.isFocusWidgetOpen && !AppState.isWidgetOpen(widgetId);
                if (exclusive && anotherFocusOpen) {
                    closeDelayTimer.stop();
                    _windowVisible = false;
                    root.widgetClosed();
                    root.fullyClosed();
                } else {
                    closeDelayTimer.start();
                    root.widgetClosed();
                }
            }
        }
        onInitialFocusItemChanged: {
            if (isOpen && windowFocusable && initialFocusItem)
                initialFocusTimer.restart();

        }
        onWindowFocusableChanged: {
            if (isOpen && windowFocusable && initialFocusItem)
                initialFocusTimer.restart();

        }

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            enabled: root.isOpen
            onClicked: root.isOpen = false
        }

        Timer {
            id: closeDelayTimer

            interval: Constants.durationFactor > 0 ? (root.isIsland ? Constants.animSlow : Constants.animExpressive) : 10
            repeat: false
            onTriggered: {
                if (exclusive && AppState.isWidgetOpen(widgetId))
                    AppState.closeWidget(widgetId);

                root.finishClosing();
            }
        }

        Timer {
            id: initialFocusTimer

            interval: 30
            repeat: false
            onTriggered: {
                if (root.windowFocusable && root.initialFocusItem) {
                    if (root.initialFocusItem.textField)
                        root.initialFocusItem.textField.forceActiveFocus();
                    else
                        root.initialFocusItem.forceActiveFocus();
                }
            }
        }

        Loader {
            id: styleLoader

            anchors.fill: parent
            sourceComponent: {
                switch (root.activeStyle) {
                case "island":
                    return islandComponent;
                case "floating":
                default:
                    return floatingComponent;
                }
            }
            onStatusChanged: {
                if (status === Loader.Ready && root.isOpen)
                    initialFocusTimer.restart();

            }
        }

        // The inner holder automatically anchors inside the active style's content slot
        Item {
            id: innerContentHolder

            parent: styleLoader.item ? styleLoader.item.contentSlot : root
            anchors.fill: parent
            visible: styleLoader.item !== null
            // Forward keys to the focused item
            Keys.forwardTo: (root.windowFocusable && root.initialFocusItem) ? [root.initialFocusItem] : []
            Keys.enabled: root.isOpen && root.windowFocusable
            Keys.onEscapePressed: {
                if (root.windowFocusable)
                    root.isOpen = false;

            }
        }

        Component {
            id: islandComponent

            IslandOverlayStyle {
                widget: root
            }

        }

        mask: Region {
            Region {
                x: (root.isOpen && root.windowFocusable) ? 0 : ((root._windowVisible || (styleLoader.item && styleLoader.item.isHandover)) ? (styleLoader.item ? styleLoader.item.container.x : 0) : 0)
                y: (root.isOpen && root.windowFocusable) ? 0 : ((root._windowVisible || (styleLoader.item && styleLoader.item.isHandover)) ? (styleLoader.item ? styleLoader.item.container.y : 0) : 0)
                width: (root.isOpen && root.windowFocusable) ? root.width : ((root._windowVisible || (styleLoader.item && styleLoader.item.isHandover)) ? (styleLoader.item ? styleLoader.item.container.width : 0) : 0)
                height: (root.isOpen && root.windowFocusable) ? root.height : ((root._windowVisible || (styleLoader.item && styleLoader.item.isHandover)) ? (styleLoader.item ? styleLoader.item.container.height : 0) : 0)
            }

        }

        Behavior on smoothPreferredWidth {
            enabled: HyprlandService.enableAnimations && (root.isIsland || (root.isOpen && root.bounceProgress >= 0.95))

            NumberAnimation {
                duration: Constants.animNormal
                easing.type: root.isOpen ? Easing.OutQuint : Easing.OutCubic
                onRunningChanged: {
                    if (!running && !root.isOpen && root.isIsland)
                        root.finishClosing();

                }
            }

        }

        Behavior on smoothPreferredHeight {
            enabled: HyprlandService.enableAnimations && (root.isIsland || (root.isOpen && root.bounceProgress >= 0.95))

            NumberAnimation {
                duration: Constants.animNormal
                easing.type: root.isOpen ? Easing.OutQuint : Easing.OutCubic
            }

        }

        Behavior on smoothWindowRadius {
            enabled: HyprlandService.enableAnimations && (root.isIsland || (root.isOpen && root.bounceProgress >= 0.95))

            NumberAnimation {
                duration: Constants.animNormal
                easing.type: root.isOpen ? Easing.OutQuint : Easing.OutCubic
            }

        }

        Behavior on smoothContentPadding {
            enabled: HyprlandService.enableAnimations && (root.isIsland || (root.isOpen && root.bounceProgress >= 0.95))

            NumberAnimation {
                duration: Constants.animNormal
                easing.type: root.isOpen ? Easing.OutQuint : Easing.OutCubic
            }

        }

        Behavior on openProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: root.isOpen ? root.fadeDuration : root.closeDuration
                easing.type: root.isOpen ? Easing.OutCubic : Easing.InCubic
            }

        }

        Behavior on bounceProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: root.isOpen ? ((root.isIsland && AppState.hasActiveNotification) ? Constants.animSlow : (root.isIsland ? Constants.animExpressive : Constants.animNormal)) : Constants.animNormal
                easing.type: root.isIsland ? (root.isOpen ? Easing.OutQuint : Easing.OutCubic) : (root.isOpen ? Easing.OutCubic : Easing.InCubic)
            }

        }
    }

    component IslandOverlayStyle: Item {
        id: root

        property var widget
        readonly property bool isOpen: widget ? widget.isOpen : false
        readonly property real preferredWidth: widget ? widget.smoothPreferredWidth : 0
        readonly property real preferredHeight: widget ? widget.smoothPreferredHeight : 0
        readonly property real windowRadius: widget ? widget.smoothWindowRadius : 0
        readonly property real contentPadding: widget ? widget.smoothContentPadding : 0
        readonly property var notificationService: widget ? widget.notificationService : null
        readonly property bool _windowVisible: widget ? widget._windowVisible : false
        readonly property bool forceVisible: widget ? widget.forceVisible : false
        property alias contentSlot: contentLayoutContainer
        property alias container: mainContainer
        property bool isHandover: false
        property bool isClosing: false
        readonly property real bounceProgress: widget ? widget.bounceProgress : 0

        anchors.fill: parent
        onIsOpenChanged: {
            if (isOpen) {
                handoverTimer.stop();
                isHandover = false;
                AppState.isIslandOpen = true;
                let nw = (AppState.hasActiveNotification && AppState.activeNotificationWidth > 0) ? AppState.activeNotificationWidth : 0;
                let nh = (AppState.hasActiveNotification && AppState.activeNotificationHeight > 0) ? AppState.activeNotificationHeight : 0;
                mainContainer.fromWidth = nw > 0 ? nw : ((AppState.barIslandWidth > 0) ? AppState.barIslandWidth : ((AppState.islandWidth > 0) ? AppState.islandWidth : mainContainer.fromWidth));
                mainContainer.fromHeight = nh > 0 ? nh : ((AppState.barIslandHeight > 0) ? AppState.barIslandHeight : ((AppState.islandHeight > 0) ? AppState.islandHeight : mainContainer.fromHeight));
                mainContainer.fromRadius = nh > 0 ? Constants.sizeSm : mainContainer.fromHeight / 2;
            } else {
                let nw = (AppState.hasActiveNotification && AppState.activeNotificationWidth > 0) ? AppState.activeNotificationWidth : 0;
                let nh = (AppState.hasActiveNotification && AppState.activeNotificationHeight > 0) ? AppState.activeNotificationHeight : 0;
                mainContainer.fromWidth = nw > 0 ? nw : ((AppState.barIslandWidth > 0) ? AppState.barIslandWidth : ((AppState.islandWidth > 0) ? AppState.islandWidth : mainContainer.fromWidth));
                mainContainer.fromHeight = nh > 0 ? nh : ((AppState.barIslandHeight > 0) ? AppState.barIslandHeight : ((AppState.islandHeight > 0) ? AppState.islandHeight : mainContainer.fromHeight));
                mainContainer.fromRadius = nh > 0 ? Constants.sizeSm : mainContainer.fromHeight / 2;
            }
        }

        Connections {
            function onFullyClosed() {
                if (SettingsService.barIslandMode && !widget.positionAtBottom) {
                    isHandover = true;
                    AppState.isIslandOpen = false;
                    if (AppState.activeWidget !== "")
                        AppState.activeWidget = "";

                    handoverTimer.restart();
                }
            }

            target: widget
        }

        Timer {
            id: handoverTimer

            interval: 60
            repeat: false
            onTriggered: {
                isHandover = false;
            }
        }

        Item {
            id: mainContainer

            readonly property real notifW: (AppState.hasActiveNotification && AppState.activeNotificationWidth > 0) ? AppState.activeNotificationWidth : 0
            readonly property real notifH: (AppState.hasActiveNotification && AppState.activeNotificationHeight > 0) ? AppState.activeNotificationHeight : 0
            property real fromWidth: notifW > 0 ? notifW : ((AppState.barIslandWidth > 0) ? AppState.barIslandWidth : ((AppState.islandWidth > 0) ? AppState.islandWidth : 180))
            property real fromHeight: notifH > 0 ? notifH : ((AppState.barIslandHeight > 0) ? AppState.barIslandHeight : ((AppState.islandHeight > 0) ? AppState.islandHeight : Constants.islandBarHeight))
            property real fromRadius: notifH > 0 ? Constants.sizeXl : fromHeight / 2
            readonly property real openY: 8
            readonly property real currentWidth: Math.round(fromWidth + (preferredWidth - fromWidth) * bounceProgress)
            readonly property real currentHeight: Math.round(fromHeight + (preferredHeight - fromHeight) * bounceProgress)
            readonly property real currentRadius: Math.round(fromRadius + (windowRadius - fromRadius) * bounceProgress)

            width: currentWidth
            height: currentHeight
            anchors.horizontalCenter: parent.horizontalCenter
            transformOrigin: Item.Top
            y: openY
            opacity: (_windowVisible || isHandover || forceVisible) ? 1 : 0

            Ui.IslandBackground {
                anchors.fill: parent
                radius: mainContainer.currentRadius
                enableShadow: SettingsService.barIslandMode && !isHandover
            }

            Item {
                id: notifSlotHolder

                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: (AppState.hasActiveNotification && AppState.activeNotificationWidth > 0) ? AppState.activeNotificationWidth : parent.width
                height: (AppState.hasActiveNotification && AppState.activeNotificationHeight > 0) ? AppState.activeNotificationHeight : 76
                clip: true
                visible: AppState.hasActiveNotification && opacity > 0.001
                opacity: (AppState.hasActiveNotification && !isOpen) ? (isHandover ? 1 : Math.min(1, Math.max(0, (1 - bounceProgress) / 0.7))) : 0
                transformOrigin: Item.Top

                NotificationCenter.NotificationDelegateContent {
                    anchors.fill: parent
                    notifData: (notificationService && notificationService.activeList && notificationService.activeList.count > 0) ? notificationService.activeList.get(0).notifData : null
                }

            }

            Item {
                id: barSlotHolder

                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: mainContainer.fromWidth
                height: mainContainer.fromHeight
                clip: true
                visible: !AppState.hasActiveNotification && opacity > 0.001
                opacity: AppState.hasActiveNotification ? 0 : (isHandover ? 1 : (!isOpen ? Math.min(1, Math.max(0, (1 - bounceProgress) / 0.7)) : 0))
                transformOrigin: Item.Top

                QtObject {
                    id: dummyIslandBar

                    property string activeBarStyle: "island"
                    property bool isExpanded: false
                }

            }

            // Prevent clicks on the container from reaching the dismiss area
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Item {
                id: contentLayoutContainer

                anchors.fill: parent
                anchors.margins: contentPadding
                clip: true
                transformOrigin: Item.Top
                opacity: !isOpen ? Math.min(1, Math.max(0, (bounceProgress - 0.4) / 0.6)) : Math.min(1, Math.max(0, (bounceProgress - 0.2) / 0.8))
                scale: !isOpen ? (0.94 + 0.06 * Math.min(1, Math.max(0, (bounceProgress - 0.3) / 0.7))) : (0.94 + 0.06 * Math.min(1, Math.max(0, (bounceProgress - 0.15) / 0.85)))
            }

        }
    }

    component WallpaperSelectorContent: Item {
        id: root

        property var widget: null
        property string searchText: ""
        property alias initialFocusItem: searchField
        property int visibleCards: 4
        readonly property int cardItemWidth: 240
        readonly property int cardItemHeight: 162
        readonly property int searchBarHeight: 38
        readonly property int cardSpacing: Constants.sizeLg
        readonly property int layoutSpacing: Constants.sizeLg

        function ensureVisible(index) {
            if (index < 0 || index >= filteredModel.count)
                return ;

            let spacing = root.cardSpacing;
            let step = root.cardItemWidth + spacing;
            let cardsPerView = root.visibleCards;
            let maxScroll = Math.max(0, (filteredModel.count - cardsPerView) * step);
            let currentX = wallView.contentX;
            let firstVisibleIndex = Math.floor((currentX + 5) / step);
            let lastVisibleIndex = firstVisibleIndex + cardsPerView - 1;
            let targetX = currentX;
            if (index < firstVisibleIndex)
                targetX = index * step;
            else if (index > lastVisibleIndex)
                targetX = (index - cardsPerView + 1) * step;
            targetX = Math.max(0, Math.min(targetX, maxScroll));
            if (Math.abs(targetX - currentX) > 1) {
                scrollAnim.stop();
                scrollAnim.from = currentX;
                scrollAnim.to = targetX;
                scrollAnim.start();
            }
        }

        function selectIndex(idx) {
            if (filteredModel.count === 0)
                return ;

            let newIdx = Math.max(0, Math.min(idx, filteredModel.count - 1));
            wallView.currentIndex = newIdx;
            root.ensureVisible(newIdx);
        }

        function handleKey(event) {
            if (event.key === Qt.Key_Right) {
                root.selectIndex(wallView.currentIndex + 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Left) {
                root.selectIndex(wallView.currentIndex - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_PageDown) {
                root.selectIndex(wallView.currentIndex + 4);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp) {
                root.selectIndex(wallView.currentIndex - 4);
                event.accepted = true;
            } else if (event.key === Qt.Key_Home) {
                root.selectIndex(0);
                event.accepted = true;
            } else if (event.key === Qt.Key_End) {
                root.selectIndex(filteredModel.count - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                let idx = wallView.currentIndex >= 0 ? wallView.currentIndex : 0;
                if (filteredModel.count > idx) {
                    let wall = filteredModel.get(idx);
                    setWallpaper(wall.rawPath);
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Escape) {
                if (root.widget && root.widget.close !== undefined)
                    root.widget.close();
                else if (root.widget && root.widget.isOpen !== undefined)
                    root.widget.isOpen = false;
                else
                    AppState.activeWidget = "";
                event.accepted = true;
            }
        }

        function filterWallpapers(query) {
            scrollAnim.stop();
            wallView.contentX = 0;
            filteredModel.clear();
            query = query.toLowerCase();
            for (let i = 0; i < wallModel.count; i++) {
                let wall = wallModel.get(i);
                if (wall.name.toLowerCase().includes(query))
                    filteredModel.append(wall);

            }
            if (WallpaperManager.currentWallpaper) {
                for (let j = 0; j < filteredModel.count; j++) {
                    if (filteredModel.get(j).name === WallpaperManager.currentWallpaper) {
                        wallView.currentIndex = j;
                        let spacing = Constants.sizeLg;
                        let step = root.cardItemWidth + spacing;
                        let cardsPerView = 4;
                        let maxScroll = Math.max(0, (filteredModel.count - cardsPerView) * step);
                        let initialX = (j >= cardsPerView) ? ((j - cardsPerView + 1) * step) : 0;
                        wallView.contentX = Math.max(0, Math.min(initialX, maxScroll));
                        return ;
                    }
                }
            }
            if (filteredModel.count > 0)
                wallView.currentIndex = 0;
            else
                wallView.currentIndex = -1;
        }

        function setWallpaper(targetPath) {
            if (!targetPath)
                return ;

            let parts = targetPath.split('/');
            let wallName = parts[parts.length - 1];
            WallpaperManager.applyWallpaperWithSync(wallName, targetPath);
            if (root.widget && root.widget.close !== undefined)
                root.widget.close();
            else if (root.widget && root.widget.isOpen !== undefined)
                root.widget.isOpen = false;
            else
                AppState.activeWidget = "";
        }

        function resetWallpaperSelector() {
            scrollAnim.stop();
            wallView.contentX = 0;
            searchField.text = "";
            if (wallModel.count > 0)
                filterWallpapers("");

            loadWallpapersProc.lines = [];
            loadWallpapersProc.running = true;
            searchField.forceActiveFocus();
        }

        implicitWidth: (visibleCards * cardItemWidth) + Math.max(0, (visibleCards - 1) * cardSpacing)
        implicitHeight: searchBarHeight + layoutSpacing + cardItemHeight
        width: implicitWidth
        height: implicitHeight
        focus: true
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: (event) => {
            return root.handleKey(event);
        }
        Component.onCompleted: {
            resetWallpaperSelector();
        }

        NumberAnimation {
            id: scrollAnim

            target: wallView
            property: "contentX"
            duration: Constants.animSlow
            easing.type: Easing.OutQuint
        }

        ListModel {
            id: wallModel
        }

        ListModel {
            id: filteredModel
        }

        Process {
            id: loadWallpapersProc

            property var lines: []

            command: ["bash", "-c", "find ~/Pictures/wallpapers -maxdepth 2 -type f -not -path '*/booru/*' 2>/dev/null | grep -iE '\\.(jpg|jpeg|png|webp|gif)$'"]
            onExited: function(exitCode) {
                let sortedLines = lines.sort(function(a, b) {
                    return a.name.localeCompare(b.name);
                });
                let changed = (sortedLines.length !== wallModel.count);
                if (!changed) {
                    for (let k = 0; k < sortedLines.length; k++) {
                        if (sortedLines[k].rawPath !== wallModel.get(k).rawPath) {
                            changed = true;
                            break;
                        }
                    }
                }
                if (changed || wallModel.count === 0) {
                    wallModel.clear();
                    for (let i = 0; i < sortedLines.length; i++) {
                        wallModel.append(sortedLines[i]);
                    }
                    filterWallpapers(searchField.text);
                }
                lines = [];
            }

            stdout: SplitParser {
                onRead: function(data) {
                    let linesArr = data.split('\n');
                    for (let i = 0; i < linesArr.length; i++) {
                        let rawPath = linesArr[i].trim();
                        if (rawPath !== "") {
                            let parts = rawPath.split('/');
                            let fileName = parts[parts.length - 1];
                            loadWallpapersProc.lines.push({
                                "filePath": "file://" + rawPath,
                                "rawPath": rawPath,
                                "name": fileName
                            });
                        }
                    }
                }
            }

        }

        ColumnLayout {
            anchors.fill: parent
            spacing: root.layoutSpacing

            Item {
                id: topSearchContainer

                Layout.fillWidth: true
                Layout.preferredHeight: 38
                visible: !SettingsService.barConvexMode
            }

            Item {
                id: wallContainer

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: root.cardItemHeight

                GhostEmptyState {
                    anchors.centerIn: parent
                    visible: filteredModel.count === 0 && !loadWallpapersProc.running
                    text: searchField.text === "" ? "No wallpapers in ~/Pictures/wallpapers" : "No wallpapers found"
                    isAnimating: visible
                }

                ListView {
                    id: wallView

                    anchors.fill: parent
                    orientation: ListView.Horizontal
                    spacing: Constants.sizeLg
                    clip: true
                    model: filteredModel
                    currentIndex: -1
                    highlightFollowsCurrentItem: false
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    visible: filteredModel.count > 0

                    add: Transition {
                        NumberAnimation {
                            properties: "opacity"
                            from: 0
                            to: 1
                            duration: Constants.animNormal
                            easing.type: Easing.OutQuint
                        }

                    }

                    populate: Transition {
                        NumberAnimation {
                            properties: "opacity"
                            from: 0
                            to: 1
                            duration: Constants.animNormal
                            easing.type: Easing.OutQuint
                        }

                    }

                    delegate: WallpaperCardDelegate {
                        selectorRoot: root
                        targetView: wallView
                    }

                    ScrollBar.horizontal: ScrollBar {
                        policy: ScrollBar.AlwaysOff
                    }

                }

            }

            Item {
                id: bottomSearchContainer

                Layout.fillWidth: true
                Layout.preferredHeight: 38
                visible: SettingsService.barConvexMode
            }

        }

        ThemedSearchBar {
            id: searchField

            parent: SettingsService.barConvexMode ? bottomSearchContainer : topSearchContainer
            anchors.fill: parent
            preferredHeight: 38
            placeholderText: "Search wallpapers..."
            customSize: Constants.sizeMd
            onSearchRequested: (text) => {
                return root.filterWallpapers(text);
            }
            textField.Keys.onPressed: (event) => {
                return root.handleKey(event);
            }
        }
    }

    component GhostEmptyState: ColumnLayout {
        id: root

        property string text: "Nothing here..."
        property bool isAnimating: visible
        property string icon: "ghost"
        property string iconColor: Theme.muted

        spacing: Constants.sizeMd

        Ui.SvgIcon {
            id: ghostIcon

            icon: root.icon
            iconColor: root.iconColor
            iconSize: 72
            flat: true
            Layout.alignment: Qt.AlignHCenter

            SequentialAnimation {
                running: root.isAnimating && Constants.durationFactor > 0
                loops: Animation.Infinite

                NumberAnimation {
                    target: ghostTranslate
                    property: "y"
                    from: 0
                    to: -10
                    duration: Constants.animExpressive * 3
                    easing.type: Easing.InOutSine
                }

                NumberAnimation {
                    target: ghostTranslate
                    property: "y"
                    from: -10
                    to: 0
                    duration: Constants.animExpressive * 3
                    easing.type: Easing.InOutSine
                }

            }

            transform: Translate {
                id: ghostTranslate

                y: 0
            }

        }

        Ui.ThemedText {
            id: msgText

            text: root.text
            color: Theme.muted
            customSize: Constants.sizeMd
            Layout.alignment: Qt.AlignHCenter

            SequentialAnimation {
                running: root.isAnimating && Constants.durationFactor > 0
                loops: Animation.Infinite

                PauseAnimation {
                    duration: Constants.animFast
                }

                NumberAnimation {
                    target: textTranslate
                    property: "y"
                    from: 0
                    to: -8
                    duration: Constants.animExpressive * 3
                    easing.type: Easing.InOutSine
                }

                NumberAnimation {
                    target: textTranslate
                    property: "y"
                    from: -8
                    to: 0
                    duration: Constants.animExpressive * 3
                    easing.type: Easing.InOutSine
                }

            }

            transform: Translate {
                id: textTranslate

                y: 0
            }

        }
    }

    component ThemedSearchBar: FocusScope {
        id: root

        property int customSize: Constants.sizeSm
        property alias text: searchInput.text
        property string placeholderText: "Search..."
        property int preferredHeight: Constants.size4Xl
        property bool showClearButton: true
        property bool autoFocus: true
        property alias textField: searchInput
        property color backgroundColor: Theme.bgSecondary
        property int backgroundRadius: Constants.sizeMd

        signal searchRequested(string text)
        signal accepted()

        Keys.forwardTo: [searchInput]
        Layout.fillWidth: true
        Layout.preferredHeight: preferredHeight

        Rectangle {
            id: bgRect

            anchors.fill: parent
            color: root.backgroundColor
            radius: root.backgroundRadius

            Behavior on color {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Constants.sizeLg
            anchors.rightMargin: Constants.sizeLg

            Ui.SvgIcon {
                icon: "search"
                iconColor: Theme.muted
                iconSize: Constants.sizeLg
                flat: true
            }

            TextField {
                id: searchInput

                focus: root.autoFocus
                Layout.fillWidth: true
                placeholderText: root.placeholderText
                placeholderTextColor: Theme.muted
                font.family: Constants.fontFamily
                font.pixelSize: Math.round(root.customSize * SettingsService.fontScale)
                color: Theme.fg
                selectByMouse: true
                background: null
                onTextChanged: root.searchRequested(text)
                onAccepted: root.accepted()
            }

            Ui.SvgIconButton {
                id: clearButton

                visible: root.showClearButton && searchInput.text !== ""
                icon: "x"
                iconColor: Theme.muted
                iconSize: Constants.sizeMd
                flat: true
                onClicked: {
                    searchInput.text = "";
                    searchInput.forceActiveFocus();
                }
            }

        }
    }

    component WallpaperCardDelegate: Item {
        id: delegateRoot

        property var selectorRoot: null
        property var targetView: null
        required property int index
        required property string name
        required property string filePath
        required property string rawPath
        readonly property bool isCurrent: ListView.isCurrentItem || (targetView && targetView.currentIndex === index)
        readonly property bool isApplied: {
            let cur = WallpaperManager.currentWallpaper ? WallpaperManager.currentWallpaper.trim() : "";
            let curPath = WallpaperManager.currentWallpaperPath ? WallpaperManager.currentWallpaperPath.trim() : "";
            return (cur !== "" && name === cur) || (curPath !== "" && rawPath === curPath);
        }

        width: selectorRoot ? selectorRoot.cardItemWidth : 0
        height: selectorRoot ? selectorRoot.cardItemHeight : 0
        z: isCurrent ? 5 : (hoverHandler.hovered ? 3 : 1)

        Rectangle {
            id: cardBg

            anchors.fill: parent
            radius: Constants.sizeLg
            color: Theme.bgSecondary

            Item {
                id: imageMaskContainer

                anchors.fill: parent
                anchors.margins: cardBorder.border.width
                layer.enabled: true

                Image {
                    id: thumbImg

                    anchors.fill: parent
                    source: delegateRoot.filePath
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    sourceSize: Qt.size(450, 270)
                    mipmap: true
                    opacity: status === Image.Ready ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animNormal
                            easing.type: Easing.OutCubic
                        }

                    }

                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height * 0.55

                    gradient: Gradient {
                        GradientStop {
                            position: 0
                            color: "transparent"
                        }

                        GradientStop {
                            position: 0.35
                            color: Qt.rgba(Theme.black.r, Theme.black.g, Theme.black.b, 0.35)
                        }

                        GradientStop {
                            position: 1
                            color: Qt.rgba(Theme.black.r, Theme.black.g, Theme.black.b, 0.85)
                        }

                    }

                }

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
                            width: imageMaskContainer.width
                            height: imageMaskContainer.height
                            radius: Math.max(0, Constants.sizeLg - cardBorder.border.width)
                            antialiasing: true
                            color: Theme.white
                        }

                    }

                }

            }

            Ui.ThemedText {
                id: nameText

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Constants.sizeSm
                text: delegateRoot.name
                customSize: Constants.sizeSm
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: isCurrent ? Theme.accent : Theme.white
                font.bold: isCurrent
                z: 11

                Behavior on color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            Rectangle {
                id: cardBorder

                anchors.fill: parent
                radius: Constants.sizeLg
                color: "transparent"
                border.color: isCurrent ? Theme.accent : (hoverHandler.hovered ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.35) : Theme.border)
                border.width: isCurrent ? 2 : 1
                z: 10

                Behavior on border.color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

                Behavior on border.width {
                    NumberAnimation {
                        duration: Constants.animFast
                    }

                }

            }

        }

        HoverHandler {
            id: hoverHandler

            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            onTapped: {
                if (delegateRoot.targetView)
                    delegateRoot.targetView.currentIndex = delegateRoot.index;

                if (delegateRoot.selectorRoot) {
                    delegateRoot.selectorRoot.ensureVisible(delegateRoot.index);
                    delegateRoot.selectorRoot.setWallpaper(delegateRoot.rawPath);
                }
            }
        }
    }
}
