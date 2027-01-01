import QtQuick
import Quickshell
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Services
import QtQuick.Layouts
import qs.styles.eclipse.Modules.Calendar as CalendarModule
import qs.styles.eclipse.Modules.Dashboard as DashboardModule
import qs.styles.eclipse.Modules.NotificationCenter as NotificationCenterModule
import qs.styles.eclipse.Modules.WallpaperSelector as WallpaperModule
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Modules.Bar.Components
import QtQuick.Effects

Item {
    id: islandBar

    required property var notificationService
    property var mainPanelWidget: null
    readonly property string currentPanel: AppState.activeWidget
    readonly property bool isHostPanel: SettingsService.barIslandMode && (currentPanel === "dashboard" || currentPanel === "controlCenter" || currentPanel === "notificationsCenter" || currentPanel === "music" || currentPanel === "calendar" || currentPanel === "systemUsage" || currentPanel === "launcher" || currentPanel === "clipboard" || currentPanel === "wallpaper" || currentPanel === "screenshot" || currentPanel === "powerMenu" || currentPanel.startsWith("systemTray_"))
    property string activePanelName: ""
    readonly property string effectivePanel: (AppState.activeWidget !== "" && islandBar.isHostPanel) ? AppState.activeWidget : activePanelName
    property bool isOpen: false
    property bool isRemoving: false
    readonly property bool hasPlayingMedia: MprisService.activePlayer !== null && (((MprisService.activePlayer.trackTitle || "").trim() !== "") || ((MprisService.activePlayer.trackArtist || "").trim() !== ""))
    readonly property bool showMediaOnRight: (SettingsService.islandRightMode === "music") || (SettingsService.islandRightMode === "auto" && hasPlayingMedia)
    property string currentIslandTarget: ""
    readonly property string activeIslandTarget: (isOpen || isRemoving) && currentIslandTarget !== "" ? currentIslandTarget : getTargetPill(effectivePanel)
    readonly property bool isOverlayActive: isOpen || (leftPill.openProgress > 0.001) || (centerPill.openProgress > 0.001) || (rightPill.openProgress > 0.001) || isRemoving
    readonly property bool needsFocus: (effectivePanel === "wallpaper")
    readonly property bool hasActiveNotifications: centerPill.hasActiveNotifications
    readonly property real notifProgress: centerPill.notifProgress
    readonly property bool isOccupied: isOverlayActive || hasActiveNotifications
    readonly property var activeItem: {
        if (activeIslandTarget === "left")
            return leftPill.activeItem;

        if (activeIslandTarget === "right")
            return rightPill.activeItem;

        return centerPill.activeItem;
    }
    // Bar Style Interface
    readonly property real leftWidth: 0
    readonly property real rightWidth: 0
    readonly property bool singlePill: SettingsService.islandSinglePill
    readonly property real centerX: singlePill ? centerPill.x : (leftPill ? leftPill.x : 0)
    readonly property real centerWidth: singlePill ? centerPill.width : ((leftPill && rightPill) ? Math.max(0, (rightPill.x + rightPill.width) - leftPill.x) : width)
    readonly property bool isExpanded: false
    readonly property string activeBarStyle: "island"
    // Geometry exposed for popupSurface mask
    readonly property real blockX: {
        if (activeIslandTarget === "left")
            return islandBar.x + leftPill.x + (leftPill.isTranslated ? -4 : 0);

        if (activeIslandTarget === "right")
            return islandBar.x + rightPill.x + (rightPill.isTranslated ? 4 : 0);

        return islandBar.x + centerPill.x;
    }
    readonly property real blockY: {
        if (activeIslandTarget === "left")
            return leftPill.y + (leftPill.isTranslated ? 4 : 0);

        if (activeIslandTarget === "right")
            return rightPill.y + (rightPill.isTranslated ? 4 : 0);

        return centerPill.y + (centerPill.isTranslated ? 4 : 0);
    }
    readonly property real blockWidth: {
        if (activeIslandTarget === "left")
            return leftPill.width;

        if (activeIslandTarget === "right")
            return rightPill.width;

        return centerPill.width;
    }
    readonly property real blockHeight: {
        if (activeIslandTarget === "left")
            return leftPill.height;

        if (activeIslandTarget === "right")
            return rightPill.height;

        return centerPill.height;
    }
    readonly property real currentHeight: Math.max(leftPill.height + (leftPill.isTranslated ? 4 : 0), Math.max(centerPill.height + (centerPill.isTranslated ? 4 : 0), rightPill.height + (rightPill.isTranslated ? 4 : 0)))
    readonly property real totalIdleWidth: singlePill ? centerPill.width : ((leftPill && rightPill) ? Math.max(0, (rightPill.x + rightPill.width) - leftPill.x) : 260)
    readonly property int idleSpacing: 5
    readonly property int pillGap: 10
    readonly property int edgeMargin: 16
    // Shared idle geometry so every pill keeps the same height, radius and glyph scale.
    // 36px keeps the pills compact without shrinking the artwork.
    readonly property real idleHeight: Constants.islandBarHeight
    readonly property real idleRadius: idleHeight / 2
    readonly property real idleGlyph: Constants.sizeXl

    function getTargetPill(panel) {
        if (singlePill)
            return panel === "" ? "" : "center";

        if (panel.startsWith("systemTray_"))
            return "center";

        if (panel === "dashboard")
            return "left";

        if (islandBar.showMediaOnRight) {
            if (panel === "music")
                return "right";

            if (panel === "controlCenter")
                return "center";

        } else {
            if (panel === "controlCenter")
                return "right";

            if (panel === "music")
                return "center";

        }
        if (panel === "calendar" || panel === "systemUsage" || panel === "wallpaper" || panel === "notificationsCenter")
            return "center";

        return "";
    }

    function syncDimensions() {
        if (!isOccupied && totalIdleWidth > 0) {
            AppState.barIslandWidth = totalIdleWidth;
            AppState.islandWidth = totalIdleWidth;
            AppState.barIslandHeight = idleHeight;
            AppState.islandHeight = idleHeight;
        }
    }

    function requestFocus() {
        if (!needsFocus)
            return ;

        let it = activeItem;
        if (it) {
            if (it.resetWallpaperSelector)
                it.resetWallpaperSelector();
            if (it.initialFocusItem) {
                if (it.initialFocusItem.textField)
                    it.initialFocusItem.textField.forceActiveFocus();
                else
                    it.initialFocusItem.forceActiveFocus();
            } else {
                it.forceActiveFocus();
            }
        }
    }

    function triggerFocus() {
        focusTimer.restart();
    }

    function updateContent(newPanel) {
        if (!SettingsService.barIslandMode) {
            closeImmediately();
            return ;
        }
        let target = getTargetPill(newPanel);
        if (target === "") {
            if (isOpen || isRemoving)
                close();

            return ;
        }
        let comp = islandComponents.getComponent(newPanel);
        if (!comp)
            return ;

        currentIslandTarget = target;
        activePanelName = newPanel;
        isRemoving = false;
        AppState.islandClosing = false;
        isOpen = true;
        AppState.isIslandOpen = true;
        leftPill.openProgress = (target === "left") ? 1 : 0;
        centerPill.openProgress = (target === "center") ? 1 : 0;
        rightPill.openProgress = (target === "right") ? 1 : 0;
    }

    function close() {
        if (!isOpen && !isRemoving)
            return ;

        isRemoving = true;
        AppState.islandClosing = true;
        isOpen = false;
        leftPill.openProgress = 0;
        centerPill.openProgress = 0;
        rightPill.openProgress = 0;
        if (!HyprlandService.enableAnimations)
            finishClosing();

    }

    function checkFinishClosing() {
        if (isRemoving && leftPill.openProgress === 0 && centerPill.openProgress === 0 && rightPill.openProgress === 0)
            finishClosing();

    }

    function finishClosing() {
        if (isRemoving) {
            isRemoving = false;
            AppState.islandClosing = false;
            currentIslandTarget = "";
            activePanelName = "";
            AppState.isIslandOpen = false;
            if (AppState.activeWidget === effectivePanel || isHostPanel)
                AppState.activeWidget = "";

            if (hasActiveNotifications && !centerPill.isRemovingNotif)
                centerPill.restartDisplayTimer();

        }
    }

    function closeImmediately() {
        isRemoving = false;
        AppState.islandClosing = false;
        isOpen = false;
        currentIslandTarget = "";
        leftPill.openProgress = 0;
        centerPill.openProgress = 0;
        rightPill.openProgress = 0;
        activePanelName = "";
        AppState.isIslandOpen = false;
        if (SettingsService.barIslandMode && isHostPanel)
            AppState.activeWidget = "";

    }

    Keys.forwardTo: {
        if (!needsFocus || !activeItem || !activeItem.initialFocusItem)
            return [];

        let it = activeItem.initialFocusItem;
        return it.textField ? [it.textField, it] : [it];
    }
    Keys.enabled: isOpen && needsFocus
    Keys.onEscapePressed: close()
    anchors.left: parent ? parent.left : undefined
    anchors.right: parent ? parent.right : undefined
    anchors.top: parent ? parent.top : undefined
    implicitHeight: currentHeight
    height: currentHeight
    onTotalIdleWidthChanged: syncDimensions()
    onCurrentHeightChanged: syncDimensions()
    Component.onCompleted: syncDimensions()
    onHasActiveNotificationsChanged: {
        if (SettingsService.barIslandMode) {
            let active = hasActiveNotifications && !centerPill.isRemovingNotif;
            AppState.hasActiveNotification = active;
            AppState.activeNotificationWidth = active ? centerPill.notifW : 0;
            AppState.activeNotificationHeight = active ? centerPill.notifH : 0;
        }
    }

    Timer {
        id: focusTimer

        interval: 30
        repeat: false
        onTriggered: {
            islandBar.requestFocus();
            focusRetryTimer.restart();
        }
    }

    Timer {
        id: focusRetryTimer

        interval: 90
        repeat: false
        onTriggered: islandBar.requestFocus()
    }

    IslandComponents {
        id: islandComponents

        islandBar: islandBar
        notificationService: islandBar.notificationService
    }

    Connections {
        function onActiveWidgetChanged() {
            if (SettingsService.barIslandMode)
                updateContent(AppState.activeWidget);

        }

        target: AppState
    }

    Connections {
        function onBarIslandModeChanged() {
            if (!SettingsService.barIslandMode)
                closeImmediately();
            else
                updateContent(AppState.activeWidget);
        }

        function onIslandShowTrayChanged() {
            if (!SettingsService.islandShowTray && AppState.activeWidget.startsWith("systemTray_"))
                AppState.closeWidget(AppState.activeWidget);

        }

        function onIslandSinglePillChanged() {
            if (islandBar.isOpen || islandBar.isRemoving)
                islandBar.closeImmediately();

            islandBar.syncDimensions();
        }

        target: SettingsService
    }

    // MAIN THREE-ISLAND CONTAINER
    Item {
        id: islandContainer

        anchors.left: parent ? parent.left : undefined
        anchors.right: parent ? parent.right : undefined
        anchors.top: parent ? parent.top : undefined
        height: islandBar.currentHeight

        IslandLeftPill {
            id: leftPill

            islandBar: islandBar
            islandComponents: islandComponents
            centerPill: centerPill
            visible: !islandBar.singlePill
        }

        IslandCenterPill {
            id: centerPill

            islandBar: islandBar
            islandComponents: islandComponents
            islandContainer: islandContainer
            notificationService: islandBar.notificationService
        }

        IslandRightPill {
            id: rightPill

            islandBar: islandBar
            islandComponents: islandComponents
            islandContainer: islandContainer
            centerPill: centerPill
            visible: !islandBar.singlePill
        }

    }


    component IslandComponents: Item {
        id: root

        required property var islandBar
        required property var notificationService

        function getTargetPadding(panel) {
            if (panel === "")
                return 0;

            return Constants.sizeLg;
        }

        function getTargetWidth(panel, item, idleContentW) {
            let pad = getTargetPadding(panel);
            if (item && item.implicitWidth > 0)
                return item.implicitWidth + (pad * 2);

            let w = Math.round(idleContentW) + 24;
            return (w % 2 === 0) ? w : (w + 1);
        }

        function getTargetHeight(panel, item) {
            let pad = getTargetPadding(panel);
            if (item && item.implicitHeight > 0)
                return item.implicitHeight + (pad * 2);

            return 36;
        }

        function getContentWidth(panel, item) {
            let pad = getTargetPadding(panel);
            return Math.max(0, getTargetWidth(panel, item, 0) - (pad * 2));
        }

        function getContentHeight(panel, item) {
            let pad = getTargetPadding(panel);
            return Math.max(0, getTargetHeight(panel, item) - (pad * 2));
        }

        function getTargetRadius(panel) {
            if (panel === "")
                return getTargetHeight("", null) / 2;

            return Constants.size3Xl;
        }

        function getComponent(panelName) {
            if (panelName.startsWith("systemTray_"))
                return trayComp;

            switch (panelName) {
            case "dashboard":
                return dashboardComp;
            case "notificationsCenter":
                return notificationsCenterComp;
            case "calendar":
                return calendarComp;
            case "wallpaper":
                return wallpaperComp;
            default:
                return null;
            }
        }

        Component {
            id: dashboardComp

            DashboardModule.Dashboard.DashboardContent {
                widget: root.islandBar
            }

        }

        Component {
            id: notificationsCenterComp

            NotificationCenterModule.NotificationCenter {
                notificationService: root.notificationService
                controlCenterOpen: true
            }

        }

        Component {
            id: calendarComp

            CalendarModule.CalendarWidget {
                widget: root.islandBar
            }

        }

        Component {
            id: wallpaperComp

            WallpaperModule.WallpaperSelector.WallpaperSelectorContent {
                widget: root.islandBar
            }

        }

        Component {
            id: trayComp

            Item {
                id: trayWrap

                readonly property int maxW: 340
                readonly property int maxH: 380
                property real menuImplicitW: 0
                property real menuImplicitH: 0

                implicitWidth: Math.max(220, Math.min(maxW, menuImplicitW))
                implicitHeight: Math.max(120, Math.min(maxH, menuImplicitH))

                Tray.TrayMenu {
                    id: trayMenu

                    anchors.fill: parent
                    menuHandle: AppState.resolvedTrayItem ? AppState.resolvedTrayItem.menu : null
                    title: AppState.trayTitle(AppState.resolvedTrayItem)
                    onBackRequested: AppState.closeWidget(AppState.activeWidget)
                    onCloseRequested: AppState.closeWidget(AppState.activeWidget)
                    onImplicitWidthChanged: trayWrap.menuImplicitW = implicitWidth
                    onImplicitHeightChanged: trayWrap.menuImplicitH = implicitHeight
                    Component.onCompleted: {
                        trayWrap.menuImplicitW = implicitWidth;
                        trayWrap.menuImplicitH = implicitHeight;
                    }
                }

            }

        }
    }

    component IslandLeftPill: Ui.IslandBackground {
        id: root

        required property QtObject islandBar
        required property QtObject islandComponents
        required property Item centerPill
        property real openProgress: 0
        readonly property bool isTarget: islandBar.activeIslandTarget === "left" && (islandBar.isOpen || islandBar.isRemoving)
        readonly property bool isHovered: leftHover.hovered && !islandBar.isOpen && openProgress === 0
        readonly property bool isTranslated: isHovered || isTarget || openProgress > 0
        readonly property bool showWorkspaces: SettingsService.islandShowWorkspaces
        readonly property real logoGlyphW: islandBar.idleGlyph
        readonly property real sidePadding: Constants.sizeXs
        property real workspacesWidth: 0
        readonly property real targetIdleW: showWorkspaces ? (sidePadding * 2 + logoGlyphW + islandBar.idleSpacing + workspacesWidth) : islandBar.idleHeight
        property real smoothIdleW: targetIdleW
        readonly property real idleW: smoothIdleW
        readonly property real idleH: islandBar.idleHeight
        readonly property real idleR: islandBar.idleRadius
        readonly property real panelW: isTarget ? islandComponents.getTargetWidth("dashboard", leftLoader.item, 0) : idleW
        readonly property real panelH: isTarget ? islandComponents.getTargetHeight("dashboard", leftLoader.item) : idleH
        readonly property real panelR: isTarget ? islandComponents.getTargetRadius("dashboard") : idleR
        readonly property alias activeItem: leftLoader.item

        z: isTarget ? 10 : 1
        x: Math.max(islandBar.edgeMargin, Math.round(centerPill.x - islandBar.pillGap - width))
        y: 0
        width: idleW + (panelW - idleW) * openProgress
        height: idleH + (panelH - idleH) * openProgress
        radius: idleR + (panelR - idleR) * openProgress

        HoverHandler {
            id: leftHover

            enabled: !islandBar.isOpen && root.openProgress === 0
            margin: root.isHovered ? 8 : 0
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            enabled: root.openProgress > 0.05
        }

        Item {
            anchors.fill: parent
            opacity: Math.min(1, Math.max(0, 1 - root.openProgress / 0.15))
            visible: opacity > 0.001
            clip: true

            RowLayout {
                id: leftIdleRow

                anchors.centerIn: parent
                spacing: islandBar.idleSpacing

                Item {
                    Layout.preferredWidth: root.logoGlyphW
                    Layout.preferredHeight: root.logoGlyphW

                    Ui.AnimatedEclipse {
                        anchors.centerIn: parent
                        iconSize: root.logoGlyphW
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        enabled: !islandBar.isOpen
                        onClicked: AppState.toggleWidget("dashboard")
                    }

                }

                Buttons.Workspaces {
                    id: workspacesWidget

                    Layout.alignment: Qt.AlignVCenter
                    compact: true
                    bgColor: "transparent"
                    containerPadding: 0
                    dotSpacing: islandBar.idleSpacing
                    visible: root.showWorkspaces
                    onImplicitWidthChanged: root.workspacesWidth = implicitWidth
                    Component.onCompleted: root.workspacesWidth = implicitWidth
                }

            }

        }

        Item {
            anchors.fill: parent
            anchors.margins: Constants.sizeLg
            opacity: islandBar.isRemoving ? Math.min(1, Math.max(0, (root.openProgress - 0.4) / 0.6)) : Math.min(1, Math.max(0, (root.openProgress - 0.2) / 0.8))
            scale: islandBar.isRemoving ? (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.3) / 0.7))) : (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.15) / 0.85)))
            visible: opacity > 0.001
            clip: true

            Loader {
                id: leftLoader

                property real targetW: islandComponents.getContentWidth("dashboard", item)
                property real targetH: islandComponents.getContentHeight("dashboard", item)

                width: targetW > 0 ? targetW : parent.width
                height: targetH > 0 ? targetH : parent.height
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                active: root.isTarget
                sourceComponent: islandComponents.getComponent("dashboard")
                onStatusChanged: {
                    if (status === Loader.Ready && item) {
                        if (item.widget !== undefined)
                            item.widget = islandBar;

                    }
                }
            }

        }

        transform: Translate {
            x: root.isTranslated ? -4 : 0
            y: root.isTranslated ? 4 : 0

            Behavior on x {
                enabled: HyprlandService.enableAnimations

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuint
                }

            }

            Behavior on y {
                enabled: HyprlandService.enableAnimations

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuint
                }

            }

        }

        Behavior on smoothIdleW {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutQuint
            }

        }

        Behavior on openProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: islandBar.isRemoving ? Constants.animNormal : Constants.animExpressive
                easing.type: islandBar.isRemoving ? Easing.OutCubic : Easing.OutQuint
                onRunningChanged: {
                    if (!running && islandBar.isRemoving)
                        islandBar.checkFinishClosing();

                }
            }

        }
    }

    component IslandRightPill: Ui.IslandBackground {
        id: root

        required property QtObject islandBar
        required property QtObject islandComponents
        required property Item islandContainer
        required property Item centerPill
        property real openProgress: 0
        readonly property bool isTarget: islandBar.activeIslandTarget === "right" && (islandBar.isOpen || islandBar.isRemoving)
        readonly property bool isHovered: rightHover.hovered && !islandBar.isOpen && openProgress === 0
        readonly property bool isTranslated: isHovered || isTarget || openProgress > 0
        readonly property bool hasPlayingMedia: MprisService.activePlayer !== null && (((MprisService.activePlayer.trackTitle || "").trim() !== "") || ((MprisService.activePlayer.trackArtist || "").trim() !== ""))
        readonly property bool showMedia: islandBar ? islandBar.showMediaOnRight : ((SettingsService.islandRightMode === "music") || (SettingsService.islandRightMode === "auto" && hasPlayingMedia))
        readonly property bool isMusicActive: showMedia && MprisService.isPlaying
        property real trayWidth: 0
        property bool trayAvailable: false
        readonly property bool showTray: SettingsService.islandShowTray && trayAvailable
        // Media block: artwork 20 + gap 8 + visualizer 14 (4 bars + 3 gaps).
        readonly property real artSize: Constants.sizeXl
        readonly property real artGap: Constants.sizeXs
        readonly property real cavaWidth: Constants.sizeSm + Constants.size3Xs
        readonly property real playingMediaW: artSize + artGap + cavaWidth
        readonly property real pausedMediaW: artSize
        readonly property real tuneMediaW: artSize
        readonly property real mediaW: isMusicActive ? playingMediaW : (showMedia ? pausedMediaW : tuneMediaW)
        readonly property real sidePadding: Constants.sizeXs
        readonly property real targetIdleW: sidePadding * 2 + mediaW + (showTray ? (islandBar.idleSpacing + trayWidth) : 0)
        property real smoothIdleW: targetIdleW
        readonly property real idleW: smoothIdleW
        readonly property real idleH: islandBar.idleHeight
        readonly property real idleR: islandBar.idleRadius
        readonly property real panelW: isTarget ? islandComponents.getTargetWidth(islandBar.effectivePanel, rightLoader.item, 0) : idleW
        readonly property real panelH: isTarget ? islandComponents.getTargetHeight(islandBar.effectivePanel, rightLoader.item) : idleH
        readonly property real panelR: isTarget ? islandComponents.getTargetRadius(islandBar.effectivePanel) : idleR
        readonly property alias activeItem: rightLoader.item

        z: isTarget ? 10 : 1
        x: Math.min(islandContainer.width - width - islandBar.edgeMargin, Math.round(centerPill.x + centerPill.width + islandBar.pillGap))
        y: 0
        width: idleW + (panelW - idleW) * openProgress
        height: idleH + (panelH - idleH) * openProgress
        radius: idleR + (panelR - idleR) * openProgress

        HoverHandler {
            id: rightHover

            enabled: !islandBar.isOpen && root.openProgress === 0
            margin: root.isHovered ? 8 : 0
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            enabled: root.openProgress > 0.05
        }

        Item {
            anchors.fill: parent
            opacity: Math.min(1, Math.max(0, 1 - root.openProgress / 0.15))
            visible: opacity > 0.001
            clip: true

            RowLayout {
                id: rightIdleRow

                anchors.centerIn: parent
                spacing: islandBar.idleSpacing

                IslandMediaArt {
                    id: mediaArt

                    Layout.alignment: Qt.AlignVCenter
                    artSize: root.artSize
                    implicitWidth: root.mediaW
                    implicitHeight: root.idleH
                    clickable: !islandBar.isOpen
                }

                Tray.SystemTrayGroup {
                    id: trayGroup

                    Layout.alignment: Qt.AlignVCenter
                    compact: true
                    hasBackground: false
                    maxWidth: 88
                    itemSize: Constants.sizeSm
                    iconSize: Constants.sizeSm
                    hitPadding: Constants.size3Xs
                    itemSpacing: islandBar.idleSpacing
                    sideMargin: 0
                    visible: SettingsService.islandShowTray
                    onImplicitWidthChanged: {
                        root.trayWidth = implicitWidth;
                        root.trayAvailable = shouldShow;
                    }
                    onShouldShowChanged: root.trayAvailable = shouldShow
                    Component.onCompleted: {
                        root.trayWidth = implicitWidth;
                        root.trayAvailable = shouldShow;
                    }
                }

            }

        }

        Item {
            anchors.fill: parent
            anchors.margins: Constants.sizeLg
            opacity: islandBar.isRemoving ? Math.min(1, Math.max(0, (root.openProgress - 0.4) / 0.6)) : Math.min(1, Math.max(0, (root.openProgress - 0.2) / 0.8))
            scale: islandBar.isRemoving ? (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.3) / 0.7))) : (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.15) / 0.85)))
            visible: opacity > 0.001
            clip: true

            Loader {
                id: rightLoader

                property real targetW: islandComponents.getContentWidth(islandBar.effectivePanel, item)
                property real targetH: islandComponents.getContentHeight(islandBar.effectivePanel, item)

                width: targetW > 0 ? targetW : parent.width
                height: targetH > 0 ? targetH : parent.height
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                active: root.isTarget
                sourceComponent: islandComponents.getComponent(islandBar.effectivePanel)
                opacity: status === Loader.Ready ? 1 : 0
                onStatusChanged: {
                    if (status === Loader.Ready && item) {
                        if (item.widget !== undefined)
                            item.widget = islandBar;

                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutCubic
                    }

                }

            }

        }

        Behavior on smoothIdleW {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutQuint
            }

        }

        transform: Translate {
            x: root.isTranslated ? 4 : 0
            y: root.isTranslated ? 4 : 0

            Behavior on x {
                enabled: HyprlandService.enableAnimations

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuint
                }

            }

            Behavior on y {
                enabled: HyprlandService.enableAnimations

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuint
                }

            }

        }

        Behavior on openProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: islandBar.isRemoving ? Constants.animNormal : Constants.animExpressive
                easing.type: islandBar.isRemoving ? Easing.OutCubic : Easing.OutQuint
                onRunningChanged: {
                    if (!running && islandBar.isRemoving)
                        islandBar.checkFinishClosing();

                }
            }

        }
    }

    component IslandMediaArt: Item {
        id: root

        property bool clickable: true
        property real artSize: Constants.sizeXl
        readonly property bool hasPlayingMedia: MprisService.activePlayer !== null && (((MprisService.activePlayer.trackTitle || "").trim() !== "") || ((MprisService.activePlayer.trackArtist || "").trim() !== ""))
        readonly property bool showMedia: (SettingsService.islandRightMode === "music") || (SettingsService.islandRightMode === "auto" && hasPlayingMedia)

        clip: true

        // Media Album Art
        Item {
            id: mediaArtBox

            width: root.artSize
            height: root.artSize
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showMedia

            Image {
                id: artImage

                anchors.fill: parent
                source: MprisService.activePlayer ? (MprisService.activePlayer.trackArtUrl || "") : ""
                fillMode: Image.PreserveAspectCrop
                mipmap: true
                asynchronous: true
                visible: false
            }

            // Rendered at 4x so the circular mask is not limited to 20 device pixels.
            Rectangle {
                id: artMask

                width: mediaArtBox.width * 4
                height: mediaArtBox.height * 4
                radius: width / 2
                antialiasing: true
                visible: false
            }

            MultiEffect {
                anchors.fill: parent
                source: artImage
                maskEnabled: true
                // MultiEffect thresholds the mask alpha with smoothstep. With the
                // default 0/0 the antialiased edge becomes fully opaque, so keep a
                // real 0..1 ramp to preserve the circle's smooth border.
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
                visible: artImage.status === Image.Ready && (artImage.source + "").trim() !== ""

                maskSource: ShaderEffectSource {
                    visible: false
                    hideSource: true
                    smooth: true
                    sourceItem: artMask
                }

            }

            Ui.SvgIcon {
                anchors.centerIn: parent
                icon: "music"
                iconSize: Constants.sizeLg
                iconColor: Theme.fg
                visible: artImage.status !== Image.Ready || (artImage.source + "").trim() === ""
                flat: true
            }

        }

        // Mini Equalizer Bars (Dynamic Island style)
        Buttons.MiniCavaBars {
            id: visualizerRow

            anchors.left: mediaArtBox.right
            anchors.leftMargin: Constants.sizeXs
            anchors.verticalCenter: parent.verticalCenter
            maxBarHeight: Constants.sizeXl
            opacity: (root.showMedia && MprisService.isPlaying && root.width > 36) ? 1 : 0
            visible: opacity > 0.001

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animFast
                    easing.type: Easing.OutCubic
                }

            }

        }

        // Tune SVG Icon (Control Center)
        Ui.SvgIcon {
            anchors.centerIn: parent
            icon: "tune"
            iconSize: Constants.sizeLg
            iconColor: Theme.fg
            visible: !root.showMedia
            flat: true
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: root.clickable
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton && root.showMedia && MprisService.activePlayer) {
                    MprisService.activePlayer.togglePlaying();
                } else {
                    if (root.showMedia)
                        AppState.toggleWidget("music");
                    else
                        AppState.toggleWidget("controlCenter");
                }
            }
        }
    }
}
