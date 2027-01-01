import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Services
import qs.styles.eclipse.Modules.Bar
import qs.styles.eclipse.Modules.Bar.Components
import QtQuick.Shapes
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Modules.Dashboard
import QtQuick.Controls
import QtQuick.Layouts
import qs.styles.eclipse.Modules.WallpaperSelector
import Quickshell.Services.SystemTray as QSSysTray
import qs.styles.eclipse.Modules.NotificationCenter
import qs.cards as Cards
import qs.common as Desktop

PanelWindow {
    id: root

    required property var notificationService
    property bool isShellReady: false
    property string activeBarStyle: "convex"
    // The cached settings are read asynchronously, so barStyle still holds its
    // "convex" default for the first frames. Require settingsLoaded so the
    // convex surface (content and mask) never flashes before the saved style
    // is known.
    readonly property bool isConvexMode: SettingsService.settingsLoaded && SettingsService.barConvexMode && !DisplayProfileService.gameModeActive
    readonly property bool isExiting: !isConvexMode
    property int barHeight: BarStyleConfig.barHeight("convex")
    property real animatedBarHeight: barHeight
    property int bezelSize: Constants.sizeXs
    property bool hasFullscreen: (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? HyprlandService.isTrueFullscreen : false
    property real fsTransitionProg: hasFullscreen ? 0 : 1
    readonly property bool needsFocus: root.isConvexMode && ((AppState.isFocusWidgetOpen && convexPanels.hasAnyDrawerOpen) || AppState.isWidgetOpen("launcher") || AppState.isWidgetOpen("files") || AppState.centreCard !== "")

    function triggerStyleSwitch() {
        root.activeBarStyle = SettingsService.barStyle;
    }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: needsFocus ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    focusable: needsFocus
    color: "transparent"
    Component.onCompleted: {
        activeBarStyle = SettingsService.barStyle;
        Qt.callLater(() => {
            isShellReady = true;
        });
    }
    onVisibleChanged: {
        if (visible && SettingsService.barStyle === "convex") {
            shellFrameContainer.enableTransitionAnim = false;
            root.activeBarStyle = "convex";
            barContainer.switchOpacity = 1;
            barContainer.scale = 1;
            convexBarTranslate.y = 0;
        }
    }

    Connections {
        function onSettingsLoadedChanged() {
            if (SettingsService.settingsLoaded)
                root.activeBarStyle = SettingsService.barStyle;

        }

        function onBarStyleChanged() {
            root.triggerStyleSwitch();
        }

        target: SettingsService
    }

    Process {
        id: slurpCheckProcess

        command: ["sh", "-c", "pidof slurp"]
        onExited: {
            if (exitCode !== 0) {
                if (AppState.activeWidget !== "")
                    AppState.activeWidget = "";

                AppState.closeCentreCard();
            }
        }
    }

    HyprlandFocusGrab {
        id: surfaceFocusGrab

        active: root.focusable
        windows: [root]
        onCleared: {
            slurpCheckProcess.running = true;
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    ConvexExclusions {
        hasFullscreen: root.hasFullscreen
        barHeight: root.barHeight
        bezelSize: root.bezelSize
        isExiting: root.isExiting
    }

    Item {
        id: unifiedShadowGroup

        anchors.fill: parent
        opacity: root.isConvexMode ? 1 : 0
        visible: root.isConvexMode || opacity > 0.001
        layer.enabled: HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver")

        ConvexPanels {
            id: convexPanels

            z: 1
            anchors.fill: parent
            barHeight: root.barHeight
            bezelSize: root.bezelSize
            notificationService: root.notificationService
        }

        ConvexFrameBezel {
            id: shellFrameContainer

            z: 10
            hasFrame: true
            isShellReady: root.isShellReady
            barHeight: Math.round(root.animatedBarHeight)
            activeBarStyle: root.activeBarStyle
            bezelSize: root.bezelSize
            fsTransitionProg: root.fsTransitionProg
        }

        Item {
            id: barContainer

            property QtObject activeItem: convexLoader.item
            property real switchOpacity: 1

            z: 20
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: (activeItem && (activeItem.centerHeight || 0) > root.barHeight) ? activeItem.centerHeight : root.barHeight
            transformOrigin: Item.Top
            opacity: root.fsTransitionProg * switchOpacity
            visible: opacity > 0.01
            transform: [
                Translate {
                    id: convexBarTranslate

                    y: 0
                }
            ]

            Loader {
                id: convexLoader

                anchors.fill: parent
                active: true
                visible: true
                source: "ConvexBar.qml"
                onLoaded: {
                    if (item) {
                        item.notificationService = root.notificationService;
                        item.mainPanelWidget = Qt.binding(() => {
                            return convexPanels.dashboardWidget;
                        });
                        item.controlCenterWidget = Qt.binding(() => {
                            return convexPanels.controlCenterWidget;
                        });
                        item.notificationsCenterWidget = Qt.binding(() => {
                            return convexPanels.notificationsCenterWidget;
                        });
                    }
                }
            }

        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, Theme.isDark ? 1 : Math.min(1, Theme.shadow.a * 1.6))
            blurMax: HyprlandService.hyprShadowRange
            shadowBlur: 1
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
        }

    }

    Behavior on fsTransitionProg {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: Easing.InOutCubic
        }

    }

    mask: Region {
        // Top border + Bar
        Region {
            x: 0
            y: 0
            width: root.isConvexMode ? root.width : 0
            height: root.isConvexMode ? (root.barHeight * root.fsTransitionProg) : 0
        }

        // Left border
        Region {
            x: 0
            y: root.barHeight * root.fsTransitionProg
            width: root.isConvexMode ? (root.bezelSize * root.fsTransitionProg) : 0
            height: root.isConvexMode ? root.height : 0
        }

        // Right border
        Region {
            x: root.width - (root.bezelSize * root.fsTransitionProg)
            y: root.barHeight * root.fsTransitionProg
            width: root.isConvexMode ? (root.bezelSize * root.fsTransitionProg) : 0
            height: root.isConvexMode ? root.height : 0
        }

        // Bottom border
        Region {
            x: root.bezelSize * root.fsTransitionProg
            y: root.height - (root.bezelSize * root.fsTransitionProg)
            width: root.isConvexMode ? (root.width - (2 * root.bezelSize * root.fsTransitionProg)) : 0
            height: root.isConvexMode ? (root.bezelSize * root.fsTransitionProg) : 0
        }

        // Active Panels Overlay (Full Screen for Clicks/Focus)
        Region {
            property bool isActive: root.isConvexMode && (convexPanels.hasAnyPanelOpen || convexPanels.isConvexCenterOpen)

            x: 0
            y: 0
            width: isActive ? root.width : 0
            height: isActive ? root.height : 0
        }

        // Convex Center Notch Expanded Region
        Region {
            readonly property bool isConvexExpanded: root.activeBarStyle === "convex" && barContainer.activeItem && (barContainer.activeItem.centerHeight > root.barHeight)
            readonly property real cX: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerX || 0) : 0
            readonly property real cW: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerWidth || 0) : 0
            readonly property real cH: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerHeight || 0) : 0

            x: isConvexExpanded ? (cX - 8) : 0
            y: 0
            width: isConvexExpanded ? (cW + 16) : 0
            height: isConvexExpanded ? (cH + 16) : 0
        }

    }


    component ConvexExclusions: Item {
        id: root

        property bool hasFullscreen: false
        property int barHeight: Constants.size4Xl
        property int bezelSize: Constants.sizeXs
        property bool isExiting: false
        readonly property bool isExclusionActive: !DisplayProfileService.gameModeActive && SettingsService.barConvexMode && !root.hasFullscreen && !root.isExiting

        PanelWindow {
            // Keep the surface mapped so style switches never destroy a layer
            // window (Quickshell can crash while tearing one down). Visibility is
            // controlled through the exclusive zone and the empty mask.

            id: bottomExclusion

            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            WlrLayershell.layer: WlrLayer.Bottom
            color: "transparent"
            focusable: false
            WlrLayershell.exclusiveZone: root.isExclusionActive ? root.bezelSize : 0
            implicitHeight: root.bezelSize

            mask: Region {
            }

        }

        PanelWindow {
            id: leftExclusion

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            WlrLayershell.layer: WlrLayer.Bottom
            color: "transparent"
            focusable: false
            WlrLayershell.exclusiveZone: root.isExclusionActive ? root.bezelSize : 0
            implicitWidth: root.bezelSize

            mask: Region {
            }

        }

        PanelWindow {
            id: rightExclusion

            anchors.top: true
            anchors.bottom: true
            anchors.right: true
            WlrLayershell.layer: WlrLayer.Bottom
            color: "transparent"
            focusable: false
            WlrLayershell.exclusiveZone: root.isExclusionActive ? root.bezelSize : 0
            implicitWidth: root.bezelSize

            mask: Region {
            }

        }
    }

    component ConvexFrameBezel: Item {
        id: root

        property bool hasFrame: true
        property bool isShellReady: false
        property int barHeight: Constants.size4Xl
        property string activeBarStyle: "convex"
        property int bezelSize: DisplayProfileService.gameModeActive ? 0 : Constants.sizeXs
        property int innerRadius: Constants.size4Xl
        property real fsTransitionProg: 1
        property bool enableTransitionAnim: false
        property real expandOffset: (hasFrame && isShellReady && fsTransitionProg > 0.01) ? 0 : 28
        property real topBezelProg: 0

        anchors.fill: parent
        anchors.topMargin: barHeight
        opacity: (hasFrame && isShellReady) ? fsTransitionProg : 0
        visible: opacity > 0.001
        layer.enabled: false

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: Theme.bg
                fillRule: ShapePath.OddEvenFill

                PathSvg {
                    path: {
                        let W = Math.round(root.width);
                        let H = Math.round(root.height);
                        let b = root.bezelSize * root.fsTransitionProg;
                        let r = root.innerRadius;
                        let off = root.expandOffset;
                        let topBezel = (root.barHeight * root.topBezelProg) * root.fsTransitionProg;
                        let inX = b - off;
                        let inY = topBezel - off;
                        let inW = W - 2 * b + 2 * off;
                        let inH = H - topBezel - b + 2 * off;
                        if (W <= 0 || H <= 0)
                            return "";

                        let k = r * 0.552285;
                        let outer = `M 0 0 L ${W} 0 L ${W} ${H} L 0 ${H} Z `;
                        let inner = `M ${inX} ${inY + r} ` + `L ${inX} ${inY + inH - r} ` + `C ${inX} ${inY + inH - r + k}, ${inX + r - k} ${inY + inH}, ${inX + r} ${inY + inH} ` + `L ${inX + inW - r} ${inY + inH} ` + `C ${inX + inW - r + k} ${inY + inH}, ${inX + inW} ${inY + inH - r + k}, ${inX + inW} ${inY + inH - r} ` + `L ${inX + inW} ${inY + r} ` + `C ${inX + inW} ${inY + r - k}, ${inX + inW - r + k} ${inY}, ${inX + inW - r} ${inY} ` + `L ${inX + r} ${inY} ` + `C ${inX + r - k} ${inY}, ${inX} ${inY + r - k}, ${inX} ${inY + r} Z`;
                        return outer + inner;
                    }
                }

            }

        }

        Behavior on expandOffset {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animNormal
                easing.type: (root.hasFrame) ? Easing.OutCubic : Easing.InCubic
            }

        }
    }

    component ConvexPanels: Item {
        id: root

        required property int barHeight
        required property int bezelSize
        required property var notificationService
        property alias dashboardWidget: sidebarDashboard
        property alias controlCenterWidget: rightHost.controlCenterWidget
        property alias notificationsCenterWidget: rightHost.notificationsCenterWidget
        property alias activeTrayMenu: rightHost.activeTrayMenu
        readonly property bool hasAnySidebarOpen: (sidebarDashboard && (sidebarDashboard.isOpen || sidebarDashboard._visible)) || (rightHost && (rightHost.isOpen || rightHost._visible))
        readonly property bool hasAnyDrawerOpen: bottomDrawer && (bottomDrawer.isOpen || bottomDrawer._visible)
        readonly property bool hasAnyPanelOpen: hasAnyDrawerOpen || hasAnySidebarOpen
        readonly property bool isConvexCenterOpen: SettingsService.barConvexMode && (AppState.centreCard !== "" || AppState.isWidgetOpen("music") || AppState.isWidgetOpen("calendar") || AppState.isWidgetOpen("systemUsage") || AppState.isWidgetOpen("launcher") || AppState.isWidgetOpen("files"))

        anchors.fill: parent

        // Click outside to close any open panels/drawers
        MouseArea {
            anchors.fill: parent
            enabled: root.hasAnyPanelOpen || root.isConvexCenterOpen
            onClicked: {
                AppState.closeAllWidgets();
                AppState.closeCentreCard();
            }
        }

        // Left Sidebar: Dashboard
        Dashboard {
            id: sidebarDashboard

            anchors.fill: parent
            isOpen: AppState.isWidgetOpen("dashboard")
        }

        // Unified Right Sidebar: Control Center, Notification Center & System Tray
        ConvexRightHost {
            id: rightHost

            anchors.fill: parent
            notificationService: root.notificationService
        }

        // Unified Bottom Drawer: Launcher, Clipboard, Wallpaper, Power Menu & Screen Capture
        ConvexBottomHost {
            id: bottomDrawer

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.bezelSize
        }
    }

    component ConvexBottomHost: Item {
        id: root

        property int edge: Qt.BottomEdge
        readonly property bool isBottom: true
        readonly property string activeWidgetId: {
            if (AppState.isWidgetOpen("wallpaper"))
                return "wallpaper";

            return "";
        }
        property string displayedWidgetId: ""
        readonly property bool isOpen: activeWidgetId !== ""
        property bool isClosing: false
        property bool _visible: false
        readonly property bool isCompactWidget: displayedWidgetId === "powerMenu" || displayedWidgetId === "screenshot"
        property int cornerRadius: isCompactWidget ? Constants.sizeMd : Constants.sizeLg * 2
        property int contentPadding: isCompactWidget ? 0 : Constants.sizeLg
        property color backgroundColor: Theme.bg
        property real contentWidth: loader.item ? (loader.item.implicitWidth > 0 ? loader.item.implicitWidth : loader.item.width) : 0
        property real contentHeight: loader.item ? (loader.item.implicitHeight > 0 ? loader.item.implicitHeight : loader.item.height) : 0
        property real safeMarginX: cornerRadius * 2 + (contentPadding * 2)
        property real safeMarginY: isCompactWidget ? 0 : (contentPadding * 2)
        property real openProgress: 0
        property real contentCrossFade: 1
        property real targetWidth: contentWidth > 0 ? contentWidth + safeMarginX : 0
        property real targetHeight: contentHeight > 0 ? contentHeight + safeMarginY : 0
        property real smoothWidth: targetWidth
        property real smoothHeight: targetHeight
        readonly property Component activeSourceComponent: {
            switch (displayedWidgetId) {
            case "wallpaper":
                return wallpaperComp;
            default:
                return null;
            }
        }

        signal fullyClosed()

        function close() {
            if (root.activeWidgetId !== "")
                AppState.closeWidget(root.activeWidgetId);
            else
                AppState.closeAllWidgets();
        }

        function activateCurrentItem() {
            if (!loader.item)
                return ;

            if ("widget" in loader.item || loader.item.hasOwnProperty("widget"))
                loader.item.widget = widgetProxy;

            if (typeof loader.item.resetWallpaperSelector === "function")
                loader.item.resetWallpaperSelector();

            Qt.callLater(() => {
                if (loader.item) {
                    if (loader.item.initialFocusItem)
                        loader.item.initialFocusItem.forceActiveFocus();
                    else if (typeof loader.item.forceActiveFocus === "function")
                        loader.item.forceActiveFocus();
                }
            });
        }

        width: Math.round(smoothWidth)
        height: Math.round(smoothHeight)
        implicitWidth: Math.round(smoothWidth)
        implicitHeight: Math.round(smoothHeight)
        visible: _visible
        onActiveWidgetIdChanged: {
            if (activeWidgetId !== "") {
                if (isOpen && displayedWidgetId !== "" && displayedWidgetId !== activeWidgetId) {
                    // Switching widgets while drawer is already open: morph container and fade content
                    contentCrossFade = 0;
                    displayedWidgetId = activeWidgetId;
                    contentFadeTimer.restart();
                } else {
                    displayedWidgetId = activeWidgetId;
                    contentCrossFade = 1;
                }
            }
        }
        onIsOpenChanged: {
            if (isOpen) {
                isClosing = false;
                closeDelayTimer.stop();
                _visible = true;
                if (activeWidgetId !== "")
                    displayedWidgetId = activeWidgetId;

                activateCurrentItem();
                openProgress = 1;
            } else {
                isClosing = true;
                openProgress = 0;
                if (!HyprlandService.enableAnimations) {
                    _visible = false;
                    displayedWidgetId = "";
                    isClosing = false;
                    root.fullyClosed();
                } else {
                    closeDelayTimer.start();
                }
            }
        }

        Timer {
            id: contentFadeTimer

            interval: 35
            repeat: false
            onTriggered: {
                contentCrossFade = 1;
                root.activateCurrentItem();
            }
        }

        Timer {
            id: closeDelayTimer

            interval: Math.round(300 * Constants.durationFactor)
            repeat: false
            onTriggered: {
                if (!root.isOpen) {
                    root._visible = false;
                    root.displayedWidgetId = "";
                    root.isClosing = false;
                    root.fullyClosed();
                }
            }
        }

        Item {
            id: contentContainer

            readonly property real currentWidth: smoothWidth
            readonly property real currentHeight: Math.max(smoothHeight * openProgress, 0.01)

            clip: true
            width: Math.round(currentWidth)
            height: Math.round(currentHeight)
            Keys.forwardTo: (loader.item && loader.item.initialFocusItem) ? [loader.item.initialFocusItem] : []
            Keys.enabled: root.isOpen
            Keys.onEscapePressed: {
                root.close();
            }
            x: Math.round((root.width - currentWidth) / 2)
            y: Math.round(smoothHeight - currentHeight)

            ConvexDrawerShape {
                id: bg

                anchors.fill: parent
                color: root.backgroundColor
                cornerRadius: root.cornerRadius
                edge: root.edge
                enableShadow: false
            }

            Loader {
                id: loader

                sourceComponent: root.activeSourceComponent
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(root.safeMarginY / 2)
                width: root.contentWidth
                height: root.contentHeight
                opacity: (root.isClosing ? Math.min(1, Math.max(0, (root.openProgress - 0.4) / 0.6)) : Math.min(1, Math.max(0, (root.openProgress - 0.2) / 0.8))) * root.contentCrossFade
                scale: root.isClosing ? (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.3) / 0.7))) : (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.15) / 0.85)))
                onLoaded: {
                    root.activateCurrentItem();
                }
            }

        }

        QtObject {
            id: widgetProxy

            property bool isOpen: root.isOpen
            property int cornerRadius: root.cornerRadius
            property real openProgress: root.openProgress
            property real bounceProgress: root.openProgress
            property int preferredWidth: root.contentWidth
            property int preferredHeight: root.contentHeight

            function close() {
                root.close();
            }

            onIsOpenChanged: {
                if (!isOpen && root.isOpen)
                    root.close();

            }
        }

        Binding {
            target: widgetProxy
            property: "isOpen"
            value: root.isOpen
        }

        Component {
            id: wallpaperComp

            WallpaperSelector.WallpaperSelectorContent {
                widget: widgetProxy
            }

        }

        // Island-matched opening/closing physics
        Behavior on openProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: root.isClosing ? Constants.animNormal : Constants.animExpressive
                easing.type: root.isClosing ? Easing.OutCubic : Easing.OutQuint
                onRunningChanged: {
                    if (!running && root.isClosing) {
                        root._visible = false;
                        root.displayedWidgetId = "";
                        root.isClosing = false;
                        root.fullyClosed();
                    }
                }
            }

        }

        // Island-matched morphing durations
        Behavior on smoothHeight {
            enabled: HyprlandService.enableAnimations && root.isOpen

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on smoothWidth {
            enabled: HyprlandService.enableAnimations && root.isOpen

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on cornerRadius {
            enabled: HyprlandService.enableAnimations && root.isOpen

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on contentCrossFade {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

        }
    }

    component ConvexDrawerShape: Item {
        id: root

        property bool enableShadow: false
        property color color: Theme.bg
        property color borderColor: "transparent"
        property int borderWidth: 0
        property real cornerRadius: Constants.size2Xl
        property int edge: Qt.BottomEdge // Qt.TopEdge, Qt.BottomEdge, Qt.RightEdge, Qt.LeftEdge
        readonly property real rx: cornerRadius
        readonly property real ry: Math.max(0.1, Math.min(cornerRadius, height / 2.1))
        readonly property real w: width
        readonly property real h: height

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            layer.enabled: root.enableShadow && HyprlandService.hyprShadow
            layer.smooth: root.enableShadow
            layer.samples: root.enableShadow ? 4 : 1

            ShapePath {
                strokeWidth: root.borderWidth
                strokeColor: root.borderColor
                fillColor: root.color

                PathSvg {
                    path: {
                        let w = root.w;
                        let h = root.h;
                        let rx = root.rx;
                        let ry = root.ry;
                        if (w <= 0 || h <= 0)
                            return "";

                        if (root.edge === Qt.RightEdge) {
                            let pRight = `M 0 0 `;
                            pRight += `A ${rx} ${ry} 0 0 1 ${rx} ${ry} `;
                            pRight += `L ${rx} ${Math.max(0, h - ry)} `;
                            pRight += `A ${rx} ${ry} 0 0 1 0 ${h} `;
                            pRight += `L ${Math.max(0, w - rx)} ${h} `;
                            pRight += `A ${rx} ${ry} 0 0 0 ${w} ${Math.max(0, h - ry)} `;
                            pRight += `L ${w} ${ry} `;
                            pRight += `A ${rx} ${ry} 0 0 0 ${Math.max(0, w - rx)} 0 `;
                            pRight += `Z`;
                            return pRight;
                        } else if (root.edge === Qt.BottomEdge) {
                            return `M 0 ${h} ` + `A ${rx} ${ry} 0 0 0 ${rx} ${Math.max(0, h - ry)} ` + `L ${rx} ${ry} ` + `A ${rx} ${ry} 0 0 1 ${2 * rx} 0 ` + `L ${Math.max(2 * rx, w - 2 * rx)} 0 ` + `A ${rx} ${ry} 0 0 1 ${Math.max(rx, w - rx)} ${ry} ` + `L ${Math.max(rx, w - rx)} ${Math.max(0, h - ry)} ` + `A ${rx} ${ry} 0 0 0 ${w} ${h} Z`;
                        } else if (root.edge === Qt.TopEdge) {
                            let pTop = `M 0 0 `;
                            pTop += `A ${rx} ${ry} 0 0 1 ${rx} ${ry} `;
                            pTop += `L ${rx} ${Math.max(0, h - ry)} `;
                            pTop += `A ${rx} ${ry} 0 0 0 ${2 * rx} ${h} `;
                            pTop += `L ${Math.max(2 * rx, w - 2 * rx)} ${h} `;
                            pTop += `A ${rx} ${ry} 0 0 0 ${Math.max(rx, w - rx)} ${Math.max(0, h - ry)} `;
                            pTop += `L ${Math.max(rx, w - rx)} ${ry} `;
                            pTop += `A ${rx} ${ry} 0 0 1 ${w} 0 Z`;
                            return pTop;
                        } else if (root.edge === Qt.LeftEdge) {
                            let pLeft = `M ${w} 0 `;
                            pLeft += `A ${rx} ${ry} 0 0 0 ${w - rx} ${ry} `;
                            pLeft += `L ${w - rx} ${Math.max(0, h - ry)} `;
                            pLeft += `A ${rx} ${ry} 0 0 0 ${w} ${h} `;
                            pLeft += `L ${rx} ${h} `;
                            pLeft += `A ${rx} ${ry} 0 0 1 0 ${Math.max(0, h - ry)} `;
                            pLeft += `L 0 ${ry} `;
                            pLeft += `A ${rx} ${ry} 0 0 1 ${rx} 0 `;
                            pLeft += `Z`;
                            return pLeft;
                        }
                    }
                }

            }

            layer.effect: MultiEffect {
                shadowEnabled: root.enableShadow && HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver")
                shadowColor: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, Theme.isDark ? 1 : Math.min(1, Theme.shadow.a * 1.6))
                blurMax: HyprlandService.hyprShadowRange
                shadowBlur: 1
                shadowVerticalOffset: 0
                shadowHorizontalOffset: 0
            }

        }
    }

    component ConvexRightHost: Item {
        id: root

        property var notificationService: null
        readonly property bool isControlCenter: AppState.isWidgetOpen("controlCenter")
        readonly property bool isNotificationsCenter: AppState.isWidgetOpen("notificationsCenter")
        readonly property bool isTray: (AppState.activeWidget || "").startsWith("systemTray_") || (activeWidgetId || "").startsWith("systemTray_")
        readonly property int activeTrayIndex: {
            let targetId = AppState.activeWidget && AppState.activeWidget.startsWith("systemTray_") ? AppState.activeWidget : activeWidgetId;
            if (targetId && targetId.startsWith("systemTray_")) {
                let parts = targetId.split("_");
                if (parts.length > 1) {
                    let idx = parseInt(parts[1]);
                    if (!isNaN(idx))
                        return idx;

                }
            }
            return -1;
        }
        readonly property var activeTrayItem: {
            if (!isTray)
                return null;

            if (AppState.activeTrayItemPinned)
                return AppState.resolvedTrayItem;

            return getTrayItem(activeTrayIndex);
        }
        readonly property string activeTrayTitle: {
            let item = activeTrayItem;
            if (!item)
                return "Menu";

            let t = item.title ? item.title.toString().trim() : "";
            if (t !== "")
                return t;

            let tt = item.tooltipTitle ? item.tooltipTitle.toString().trim() : (item.toolTipTitle ? item.toolTipTitle.toString().trim() : "");
            if (tt !== "")
                return tt;

            let id = item.id ? item.id.toString().trim() : "";
            if (id !== "" && !id.startsWith("org.kde.StatusNotifier")) {
                let clean = id.replace(/_status_icon_\d+$/i, "").replace(/[-_]/g, " ");
                return clean.charAt(0).toUpperCase() + clean.slice(1);
            }
            return "Menu";
        }
        readonly property string activeWidgetId: {
            if (AppState.activeWidget === "controlCenter")
                return "controlCenter";

            if (AppState.activeWidget === "notificationsCenter")
                return "notificationsCenter";

            if (AppState.activeWidget && AppState.activeWidget.startsWith("systemTray_"))
                return AppState.activeWidget;

            if (isControlCenter)
                return "controlCenter";

            if (isNotificationsCenter)
                return "notificationsCenter";

            for (let i = 0; i < AppState.activeWidgetsList.length; i++) {
                let item = AppState.activeWidgetsList[i];
                if (item && item.startsWith("systemTray_"))
                    return item;

            }
            return "";
        }
        readonly property bool isOpen: activeWidgetId !== ""
        property string displayedWidgetId: "controlCenter"
        readonly property bool _visible: sidebarWindow._visible
        property alias controlCenterWidget: ccFacade
        property alias notificationsCenterWidget: ncFacade
        readonly property var activeTrayMenu: isTray ? sidebarWindow : null
        property real contentCrossFade: 1

        function getTrayCount() {
            let items = QSSysTray.SystemTray.items;
            if (!items)
                return 0;

            if (items.values)
                return items.values.length;

            if (items.length !== undefined)
                return items.length;

            if (items.count !== undefined)
                return items.count;

            return 0;
        }

        function getTrayItem(idx) {
            if (idx < 0)
                return null;

            let items = QSSysTray.SystemTray.items;
            if (!items)
                return null;

            if (items.values && idx < items.values.length)
                return items.values[idx];

            if (idx < items.length)
                return items[idx];

            return null;
        }

        onActiveWidgetIdChanged: {
            if (activeWidgetId !== "") {
                if (isOpen && displayedWidgetId !== "" && displayedWidgetId !== activeWidgetId) {
                    contentCrossFade = 0;
                    displayedWidgetId = activeWidgetId;
                    contentFadeTimer.restart();
                } else {
                    displayedWidgetId = activeWidgetId;
                    contentCrossFade = 1;
                }
            }
        }
        anchors.fill: parent

        // auchlinux: a card the controls open (mixer, Wi-Fi...) takes over
        Connections {
            function onCardChanged() {
                if (Desktop.Bus.card !== "" && root.isControlCenter)
                    AppState.closeWidget("controlCenter");

            }

            target: Desktop.Bus
        }

        // Resilient facades with Connections so external JS reads to .isOpen remain reactive
        QtObject {
            id: ccFacade

            property bool isOpen: AppState.isWidgetOpen("controlCenter")
        }

        QtObject {
            id: ncFacade

            property bool isOpen: AppState.isWidgetOpen("notificationsCenter")
        }

        Connections {
            function onActiveWidgetChanged() {
                ccFacade.isOpen = AppState.isWidgetOpen("controlCenter");
                ncFacade.isOpen = AppState.isWidgetOpen("notificationsCenter");
            }

            function onActiveWidgetsListChanged() {
                ccFacade.isOpen = AppState.isWidgetOpen("controlCenter");
                ncFacade.isOpen = AppState.isWidgetOpen("notificationsCenter");
            }

            function onToggleWidget() {
                Qt.callLater(() => {
                    ccFacade.isOpen = AppState.isWidgetOpen("controlCenter");
                    ncFacade.isOpen = AppState.isWidgetOpen("notificationsCenter");
                });
            }

            function onOpenWidget() {
                Qt.callLater(() => {
                    ccFacade.isOpen = AppState.isWidgetOpen("controlCenter");
                    ncFacade.isOpen = AppState.isWidgetOpen("notificationsCenter");
                });
            }

            target: AppState
        }

        Timer {
            id: contentFadeTimer

            interval: 40
            repeat: false
            onTriggered: {
                root.contentCrossFade = 1;
            }
        }

        Binding {
            target: sidebarWindow
            property: "isOpen"
            value: root.isOpen
        }

        Ui.SidebarWindow {
            id: sidebarWindow

            anchors.fill: parent
            widgetId: root.activeWidgetId !== "" ? root.activeWidgetId : root.displayedWidgetId
            positionAtLeft: false
            backgroundColor: Theme.bg
            alignTop: root.displayedWidgetId.startsWith("systemTray_")
            topOffset: SettingsService.barConvexMode ? 80 : Constants.size4Xl
            preferredWidth: 0
            preferredHeight: 0
            // Exact original dimensions per widget
            contentWidth: {
                if (root.displayedWidgetId === "controlCenter")
                    return ccContent.implicitWidth > 0 ? ccContent.implicitWidth : 500;

                if (root.displayedWidgetId === "notificationsCenter")
                    return ncContent.implicitWidth > 0 ? ncContent.implicitWidth : 400;

                if (root.displayedWidgetId.startsWith("systemTray_"))
                    return 300;

                return 500;
            }
            contentHeight: {
                if (root.displayedWidgetId === "controlCenter")
                    return ccContent.implicitHeight > 0 ? ccContent.implicitHeight : 600;

                if (root.displayedWidgetId === "notificationsCenter")
                    return ncContent.implicitHeight > 0 ? ncContent.implicitHeight : 450;

                if (root.displayedWidgetId.startsWith("systemTray_"))
                    return 340;

                return 600;
            }
            onFullyClosed: {
                if (!root.isOpen) {
                    root.displayedWidgetId = "controlCenter";
                    if (trayContent && typeof trayContent.resetToRoot === "function")
                        trayContent.resetToRoot();

                }
            }

            StackLayout {
                id: rightStack

                Layout.fillWidth: true
                Layout.fillHeight: true
                opacity: root.contentCrossFade
                currentIndex: {
                    if (root.displayedWidgetId === "controlCenter")
                        return 0;

                    if (root.displayedWidgetId === "notificationsCenter")
                        return 1;

                    if (root.displayedWidgetId.startsWith("systemTray_"))
                        return 2;

                    return 0;
                }

                // Layer 0: the control centre's place (auchlinux: the desktop's
                // controls card, cards/Controls.qml, as wide as onmeds')
                Item {
                    id: ccContent

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitWidth: 440 + (Math.max(4, Math.min(6, Desktop.Prefs.quickCols)) - 4) * 74
                    implicitHeight: ccLoader.item ? ccLoader.item.implicitHeight : 0

                    Loader {
                        id: ccLoader

                        width: parent.width
                        active: root.isControlCenter || (root._visible && root.displayedWidgetId === "controlCenter")

                        sourceComponent: Cards.Controls {
                            hosted: true
                            open: root.isControlCenter
                            onCloseRequested: AppState.closeWidget("controlCenter")
                        }

                    }

                }

                // Layer 1: Notification Center (exact original content)
                NotificationCenter {
                    id: ncContent

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    controlCenterOpen: root.displayedWidgetId === "notificationsCenter"
                    notificationService: root.notificationService
                }

                // Layer 2: System Tray Menu (exact original content)
                Tray.TrayMenu {
                    id: trayContent

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    menuHandle: (root.isTray && root.activeTrayItem) ? root.activeTrayItem.menu : null
                    title: root.activeTrayTitle
                    onBackRequested: {
                        if (root.activeWidgetId !== "")
                            AppState.closeWidget(root.activeWidgetId);

                    }
                    onCloseRequested: {
                        if (root.activeWidgetId !== "")
                            AppState.closeWidget(root.activeWidgetId);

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
    }
}
