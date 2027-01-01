import QtQuick
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services
import qs.styles.eclipse.Modules.Bar
import qs.styles.eclipse.Modules.Bar.Components
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import qs.styles.eclipse.Modules.Bar // For BarStyleConfig
import qs.cards as Cards
import qs.common as Desktop
import qs.services as Desktop
import qs.files
import qs.launcher
import qs.menu as DesktopMenu

Item {
    id: root

    property var notificationService: null
    property var mainPanelWidget: null
    property var controlCenterWidget: null
    property var notificationsCenterWidget: null
    readonly property real baseBarHeight: BarStyleConfig.barHeight("convex")
    readonly property real leftWidth: leftSection.width
    readonly property real rightWidth: rightSection.width
    readonly property real centerWidth: convexCenter.currentWidth
    readonly property real centerHeight: convexCenter.currentHeight
    readonly property real centerX: Math.round((root.width - centerWidth) / 2)
    readonly property bool isOccupied: convexCenter.isOccupied
    readonly property bool isExpanded: true
    readonly property string activeBarStyle: "convex"

    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: root.baseBarHeight

    ConvexShape {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.max(root.baseBarHeight, root.centerHeight)
        baseHeight: root.baseBarHeight
        leftW: root.leftWidth
        centerX: root.centerX
        centerW: root.centerWidth
        centerHeight: root.centerHeight
        rightW: root.rightWidth
        z: -1
        enableShadow: false
        centerBottomRadius: convexCenter.currentRadius
    }

    BarLeftSection {
        id: leftSection

        anchors.left: parent.left
        anchors.top: parent.top
        height: root.baseBarHeight
        mainPanelWidget: root.mainPanelWidget
        notificationService: root.notificationService
        sidePadding: 36
        mainBar: root
        contentMargin: Constants.sizeXs
    }

    ConvexCenter {
        id: convexCenter

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        notificationService: root.notificationService
        mainBar: root
        extraPadding: Constants.size3Xl
    }

    BarRightSection {
        id: rightSection

        anchors.right: parent.right
        anchors.top: parent.top
        height: root.baseBarHeight
        notificationService: root.notificationService
        sidePadding: 36
        mainBar: root
        contentMargin: Constants.sizeXs
        controlCenterWidget: root.controlCenterWidget
        notificationsCenterWidget: root.notificationsCenterWidget
    }


    component BarLeftSection: Rectangle {
        id: root

        property var mainPanelWidget: null
        property var notificationService: null
        property QtObject mainBar: null
        property real sidePadding: Constants.size3Xl
        property real contentMargin: Constants.sizeLg
        readonly property real targetWidth: contentRow.implicitWidth + root.sidePadding

        height: parent ? parent.height : implicitHeight
        width: targetWidth
        color: "transparent"

        RowLayout {
            id: contentRow

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: root.contentMargin
            spacing: Constants.sizeXs

            EclipseButton {
                id: eclipseBtn

                Layout.alignment: Qt.AlignVCenter
            }

            Buttons.Workspaces {
                id: workspacesWidget

                Layout.alignment: Qt.AlignVCenter
                visible: true
            }

        }
    }

    component EclipseButton: Buttons.BarButton {
        id: root

        property int iconSize: Constants.size2Xl + 4
        property bool enableIntervalAnim: true

        widgetId: "dashboard"
        implicitWidth: eclipse.implicitWidth
        implicitHeight: eclipse.implicitHeight
        height: implicitHeight

        Ui.AnimatedEclipse {
            id: eclipse

            anchors.centerIn: parent
            iconSize: root.iconSize
            enableIntervalAnim: root.enableIntervalAnim

            Behavior on scale {
                NumberAnimation {
                    duration: Constants.animFast
                    easing.type: Easing.OutQuad
                }

            }

        }
    }

    component BarRightSection: Rectangle {
        id: root

        property var mainPanelWidget: null
        property var controlCenterWidget: null
        property var notificationsCenterWidget: null
        property var notificationService: null
        property QtObject mainBar: null
        property real sidePadding: Constants.size3Xl
        property real contentMargin: Constants.sizeLg
        readonly property real targetWidth: contentRow.implicitWidth + root.sidePadding

        height: parent ? parent.height : implicitHeight
        width: targetWidth
        color: "transparent"

        RowLayout {
            id: contentRow

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: root.contentMargin
            spacing: Constants.sizeXs

            // auchlinux: a recording shows in the bar's centre now
            // (Center.CenterRecording), whoever started it
            Buttons.RecordingIndicator {
                id: recIndicator

                Layout.alignment: Qt.AlignVCenter
                visible: false
            }

            Rectangle {
                id: statusCapsule

                readonly property real sidePadding: Constants.size3Xs

                implicitHeight: SettingsService.barWidgetHeight
                implicitWidth: capsuleRow.implicitWidth + sidePadding * 2
                width: implicitWidth
                height: implicitHeight
                Layout.preferredHeight: implicitHeight
                Layout.preferredWidth: implicitWidth
                Layout.alignment: Qt.AlignVCenter
                color: Theme.bgSecondary
                radius: DisplayProfileService.gameModeActive ? 0 : height / 2

                RowLayout {
                    id: capsuleRow

                    anchors.centerIn: parent
                    spacing: Constants.size3Xs

                    Buttons.ControlCenterButton {
                        id: ccBtn

                        notificationService: root.notificationService
                        controlCenterWidget: root.controlCenterWidget
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Buttons.NotificationsButton {
                        id: notifBtn

                        notificationService: root.notificationService
                        notificationsCenterWidget: root.notificationsCenterWidget
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Tray.SystemTrayGroup {
                        id: trayGroup

                        forceHide: false
                        hasBackground: false
                        Layout.alignment: Qt.AlignVCenter
                        visible: shouldShow
                    }

                }

                Behavior on Layout.preferredWidth {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutCubic
                    }

                }

            }

            Buttons.PowerButton {
                id: powerBtn

                widgetId: "powerMenu"
                Layout.alignment: Qt.AlignVCenter
            }

        }
    }

    component ConvexShape: Item {
        id: root

        property bool enableShadow: true
        property color color: Theme.bg
        property color borderColor: "transparent"
        property real borderWidth: 0
        property real flareWidth: Constants.sizeLg + 2
        property real flareHeight: Constants.sizeLg
        property real bottomRadius: Constants.sizeLg
        property real centerBottomRadius: bottomRadius
        property real topBezel: Constants.sizeXs
        property real baseHeight: 44
        property real leftW: 0
        property real centerX: 0
        property real centerW: 0
        property real rightW: 0
        property real centerHeight: height

        function getPath(w, h, lW, cX, cW, rW, tb, fw, fh, br, cH, baseH, cbr) {
            if (w <= 0 || h <= 0)
                return "";

            let bh = baseH > 0 ? baseH : h;
            let centerR = (cbr !== undefined && cbr > 0) ? cbr : br;
            let p = `M 0 0 `;
            // 1. Left notch
            p += `L 0 ${bh} `;
            p += `L ${lW - fw - br} ${bh} `;
            p += `C ${lW - fw - br * 0.45} ${bh}, ${lW - fw} ${bh - br * 0.45}, ${lW - fw} ${bh - br} `;
            if (bh - br > fh + tb)
                p += `L ${lW - fw} ${fh + tb} `;

            p += `C ${lW - fw} ${fh * 0.45 + tb}, ${lW - fw * 0.55} ${tb}, ${lW} ${tb} `;
            // 2. Bridge 1
            p += `L ${cX} ${tb} `;
            // 3. Flare into center notch
            p += `C ${cX + fw * 0.55} ${tb}, ${cX + fw} ${fh * 0.45 + tb}, ${cX + fw} ${fh + tb} `;
            if (cH - centerR > fh + tb)
                p += `L ${cX + fw} ${cH - centerR} `;

            p += `C ${cX + fw} ${cH - centerR * 0.45}, ${cX + fw + centerR * 0.45} ${cH}, ${cX + fw + centerR} ${cH} `;
            // 4. Center notch bottom
            p += `L ${cX + cW - fw - centerR} ${cH} `;
            p += `C ${cX + cW - fw - centerR * 0.45} ${cH}, ${cX + cW - fw} ${cH - centerR * 0.45}, ${cX + cW - fw} ${cH - centerR} `;
            if (cH - centerR > fh + tb)
                p += `L ${cX + cW - fw} ${fh + tb} `;

            p += `C ${cX + cW - fw} ${fh * 0.45 + tb}, ${cX + cW - fw * 0.55} ${tb}, ${cX + cW} ${tb} `;
            // 5. Bridge 2
            let rX = w - rW;
            p += `L ${rX} ${tb} `;
            // 6. Flare into right notch
            p += `C ${rX + fw * 0.55} ${tb}, ${rX + fw} ${fh * 0.45 + tb}, ${rX + fw} ${fh + tb} `;
            if (bh - br > fh + tb)
                p += `L ${rX + fw} ${bh - br} `;

            p += `C ${rX + fw} ${bh - br * 0.45}, ${rX + fw + br * 0.45} ${bh}, ${rX + fw + br} ${bh} `;
            // 7. Right notch and close
            p += `L ${w} ${bh} `;
            p += `L ${w} 0 `;
            p += `Z`;
            return p;
        }

        Shape {
            id: visibleShape

            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            layer.enabled: root.enableShadow && HyprlandService.hyprShadow && root.opacity > 0.001
            layer.smooth: root.enableShadow
            layer.samples: root.enableShadow ? 4 : 1

            ShapePath {
                strokeWidth: root.borderWidth
                strokeColor: root.borderColor
                fillColor: root.color

                PathSvg {
                    path: root.getPath(root.width, root.height, root.leftW, root.centerX, root.centerW, root.rightW, root.topBezel, root.flareWidth, root.flareHeight, root.bottomRadius, root.centerHeight, root.baseHeight, root.centerBottomRadius)
                }

            }

            layer.effect: MultiEffect {
                shadowEnabled: root.enableShadow && HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver") && root.opacity > 0.001
                shadowColor: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, Theme.isDark ? 1 : Math.min(1, Theme.shadow.a * 1.6))
                blurMax: HyprlandService.hyprShadowRange
                shadowBlur: 1
                shadowVerticalOffset: 0
                shadowHorizontalOffset: 0
            }

        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animNormal
            }

        }
    }

    component ConvexCenter: Item {
        id: root

        property var notificationService: null
        property QtObject mainBar: null
        property real extraPadding: Constants.size3Xl
        property bool enableShadow: true
        // Flare & padding specifications matching Convex notch
        readonly property int flareW: Constants.sizeLg + 2
        readonly property int flareH: Constants.sizeLg
        readonly property int contentPadding: Constants.sizeLg
        readonly property int totalHorizPadding: (flareW + contentPadding) * 2
        readonly property int totalVertPadding: contentPadding * 2
        // State & mode flags
        readonly property bool hasActiveNotifications: notifLayer.hasActiveNotifications
        property real notifProgress: (hasActiveNotifications && !notifLayer.isRemovingNotif) ? 1 : 0
        readonly property bool hasActiveOsd: OsdService.isOpen && !hasActiveNotifications && !isOpen
        property real osdProgress: hasActiveOsd ? 1 : 0
        readonly property bool isCenterExpanded: SettingsService.barConvexMode && (AppState.centreCard !== "" || AppState.isWidgetOpen("music") || AppState.isWidgetOpen("calendar") || AppState.isWidgetOpen("systemUsage") || AppState.isWidgetOpen("launcher") || AppState.isWidgetOpen("files"))
        readonly property string activeContentType: AppState.centreCard !== "" ? AppState.centreCard : AppState.isWidgetOpen("launcher") ? "launcher" : AppState.isWidgetOpen("files") ? "files" : AppState.isWidgetOpen("music") ? "music" : (AppState.isWidgetOpen("calendar") ? "calendar" : (AppState.isWidgetOpen("systemUsage") ? "systemUsage" : ""))
        property bool isOpen: false
        property bool isClosing: false
        property real openProgress: 0
        readonly property bool isOverlayActive: isOpen || (openProgress > 0.001) || isClosing
        readonly property bool isOccupied: isOverlayActive || hasActiveNotifications || hasActiveOsd
        // Geometry calculations
        readonly property real idleW: {
            let contentW = centerSlot.implicitWidth > 0 ? centerSlot.implicitWidth : centerSlot.targetWidth;
            let w = Math.round(contentW + flareW * 2 + root.extraPadding);
            return (w % 2 === 0) ? w : (w + 1);
        }
        readonly property real idleH: BarStyleConfig.barHeight("convex")
        readonly property real notifW: notifLayer.notifW
        readonly property real notifH: notifLayer.notifH
        readonly property real dynamicOsdW: {
            if (OsdService.showProgress)
                return 280 + (flareW * 2);

            if (discreteRow && discreteRow.implicitWidth > 0) {
                let w = Math.round(discreteRow.implicitWidth + (Constants.sizeLg * 2) + (flareW * 2));
                return (w % 2 === 0) ? w : (w + 1);
            }
            return 180 + (flareW * 2);
        }
        property real osdW: dynamicOsdW
        readonly property real expandedW: (centerPanel.item && centerPanel.item.implicitWidth > 0 ? centerPanel.item.implicitWidth : 240) + totalHorizPadding
        readonly property real expandedH: (centerPanel.item && centerPanel.item.implicitHeight > 0 ? centerPanel.item.implicitHeight : 380) + totalVertPadding
        property real smoothIdleW: idleW
        property real smoothNotifW: notifW
        property real smoothNotifH: notifH
        property real smoothExpandedW: expandedW
        property real smoothExpandedH: expandedH
        readonly property real baseW: {
            if (notifProgress > 0)
                return smoothIdleW + (smoothNotifW - smoothIdleW) * notifProgress;

            return smoothIdleW + (osdW - smoothIdleW) * osdProgress;
        }
        readonly property real baseH: idleH + (smoothNotifH - idleH) * notifProgress
        readonly property real currentWidth: Math.round(baseW + (smoothExpandedW - baseW) * openProgress)
        readonly property real currentHeight: Math.round(baseH + (smoothExpandedH - baseH) * openProgress)
        readonly property real currentRadius: Math.round(Constants.sizeLg + (Constants.size3Xl - Constants.sizeLg) * openProgress)

        function syncDimensions() {
            if (width > 0)
                AppState.barConvexWidth = width;

            if (height > 0)
                AppState.barConvexHeight = height;

            if (SettingsService.barConvexMode) {
                let active = hasActiveNotifications && !notifLayer.isRemovingNotif;
                AppState.hasActiveNotification = active;
                AppState.activeNotificationWidth = active ? notifW : 0;
                AppState.activeNotificationHeight = active ? notifH : 0;
            }
        }

        // Music Open / Close handlers
        function openCenter() {
            if (isOpen)
                return ;

            isOpen = true;
            isClosing = false;
            AppState.isConvexOpen = true;
            openProgress = 1;
        }

        function close() {
            closeCenter();
        }

        function closeCenter() {
            if (isClosing)
                return ;

            isClosing = true;
            isOpen = false;
            openProgress = 0;
            if (!HyprlandService.enableAnimations)
                finishClosingCenter();

        }

        function finishClosingCenter() {
            if (isClosing) {
                isClosing = false;
                AppState.isConvexOpen = false;
                if (AppState.isWidgetOpen("music"))
                    AppState.closeWidget("music");

                if (AppState.isWidgetOpen("calendar"))
                    AppState.closeWidget("calendar");

                if (AppState.isWidgetOpen("systemUsage"))
                    AppState.closeWidget("systemUsage");

                if (AppState.isWidgetOpen("launcher"))
                    AppState.closeWidget("launcher");

                if (AppState.isWidgetOpen("files"))
                    AppState.closeWidget("files");

            }
        }

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        implicitWidth: currentWidth
        width: currentWidth
        height: currentHeight
        onCurrentWidthChanged: syncDimensions()
        onCurrentHeightChanged: syncDimensions()
        Component.onCompleted: syncDimensions()
        onIsCenterExpandedChanged: {
            if (isCenterExpanded)
                root.openCenter();
            else if (root.isOpen)
                root.closeCenter();
        }

        // Prevent clicks on the expanded center notch from reaching the global
        // click-outside handler in ConvexPanels (which would close the widget)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            enabled: root.openProgress > 0.05
        }

        // LAYER 1: BAR CONTENT (Clock / Idle Widget)
        Item {
            id: barContentContainer

            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(root.smoothIdleW)
            height: root.idleH
            opacity: {
                let p = Math.max(root.openProgress, Math.max(root.notifProgress, root.osdProgress));
                return Math.min(1, Math.max(0, 1 - p / 0.15));
            }
            scale: {
                let p = Math.max(root.openProgress, Math.max(root.notifProgress, root.osdProgress));
                return 1 - 0.04 * Math.min(1, p / 0.15);
            }
            visible: opacity > 0.001
            clip: true

            BarCenterSection {
                id: centerSlot

                anchors.centerIn: parent
                mainBar: root.mainBar ? root.mainBar : root
            }

        }

        // LAYER 2: NOTIFICATION CONTENT
        ConvexNotifLayer {
            id: notifLayer

            notificationService: root.notificationService
            flareW: root.flareW
            isExpandedOpen: root.isOpen
            openProgress: root.openProgress
            notifProgress: root.notifProgress
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(0, root.smoothNotifW - (root.flareW * 2) - 8)
            height: Math.max(0, root.smoothNotifH - 14)
        }

        // LAYER 3: THE CALENDAR (ConvexCenterPanel)
        ConvexCenterPanel {
            id: centerPanel

            centerWidget: root
            flareW: root.flareW
            contentPadding: root.contentPadding
            isClosing: root.isClosing
            openProgress: root.openProgress
            isOpen: root.isOpen
            activeContentType: root.activeContentType
        }

        // LAYER 4: OSD CONTENT
        Item {
            id: osdLayer

            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(0, root.width - (root.flareW * 2) - Constants.sizeLg * 2)
            height: root.idleH
            opacity: Math.min(1, Math.max(0, (root.osdProgress - 0.15) / 0.85))
            visible: opacity > 0.001

            // Mode 1: Slider for Volume, Mic, Brightness
            RowLayout {
                anchors.fill: parent
                spacing: Constants.sizeSm
                visible: OsdService.showProgress

                Ui.SvgIcon {
                    Layout.alignment: Qt.AlignVCenter
                    icon: OsdService.icon
                    iconColor: OsdService.isMuted ? Theme.muted : Theme.accent
                    flat: true
                    iconSize: Constants.sizeMd
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    height: Constants.size2Xs + 2
                    radius: height / 2
                    color: Theme.bgSecondary

                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        color: OsdService.isMuted ? Theme.muted : Theme.accent
                        width: Math.max(0, Math.min(1, OsdService.level)) * parent.width

                        Behavior on width {
                            NumberAnimation {
                                duration: Constants.animFast
                                easing.type: Easing.OutQuad
                            }

                        }

                    }

                }

                Ui.ThemedText {
                    Layout.alignment: Qt.AlignVCenter
                    text: OsdService.valueText
                    customSize: Constants.sizeSm
                    font.weight: Font.DemiBold
                    color: OsdService.isMuted ? Theme.muted : Theme.fg
                }

            }

            // Mode 2: Clean centered badge for Caps Lock, Touchpad, Keyboard
            RowLayout {
                id: discreteRow

                anchors.centerIn: parent
                spacing: Constants.sizeSm
                visible: !OsdService.showProgress

                Ui.SvgIcon {
                    Layout.alignment: Qt.AlignVCenter
                    icon: OsdService.icon
                    iconColor: OsdService.isMuted ? Theme.muted : Theme.accent
                    flat: true
                    iconSize: Constants.sizeMd
                }

                Ui.ThemedText {
                    Layout.alignment: Qt.AlignVCenter
                    text: OsdService.title
                    customSize: Constants.sizeSm
                    font.weight: Font.Medium
                    color: OsdService.isMuted ? Theme.muted : Theme.fg
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    height: Constants.sizeLg + 4
                    radius: height / 2
                    color: Theme.bgTertiary
                    border.width: 1
                    border.color: OsdService.isMuted ? Theme.border : Theme.accent
                    implicitWidth: badgeLabel.implicitWidth + Constants.sizeSm
                    implicitHeight: height

                    Ui.ThemedText {
                        id: badgeLabel

                        anchors.centerIn: parent
                        text: OsdService.valueText
                        customSize: Constants.sizeXs + 1
                        font.weight: Font.Bold
                        color: OsdService.isMuted ? Theme.muted : Theme.accent
                    }

                }

            }

        }

        // ANIMATIONS & BEHAVIORS
        Behavior on openProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: root.isClosing ? Constants.animNormal : Constants.animExpressive
                easing.type: root.isClosing ? Easing.OutCubic : Easing.OutQuint
                onRunningChanged: {
                    if (!running && root.isClosing)
                        root.finishClosingCenter();

                }
            }

        }

        Behavior on notifProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: notifLayer.isRemovingNotif ? Constants.animFast : Constants.animExpressive
                easing.type: notifLayer.isRemovingNotif ? Easing.OutCubic : Easing.OutQuint
                onRunningChanged: {
                    if (!running && notifLayer.isRemovingNotif) {
                        notifLayer.isRemovingNotif = false;
                        notifLayer.dismissActiveNotifications();
                    }
                }
            }

        }

        Behavior on smoothExpandedW {
            enabled: HyprlandService.enableAnimations && root.openProgress >= 0.85

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on smoothExpandedH {
            enabled: HyprlandService.enableAnimations && root.openProgress >= 0.85

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on smoothNotifW {
            enabled: HyprlandService.enableAnimations && root.notifProgress >= 0.85

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on smoothNotifH {
            enabled: HyprlandService.enableAnimations && root.notifProgress >= 0.85

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on smoothIdleW {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

        Behavior on osdProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: root.hasActiveOsd ? Constants.animFast : Constants.animNormal
                easing.type: Easing.OutCubic
            }

        }

        Behavior on osdW {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutQuint
            }

        }
    }

    component BarCenterSection: Item {
        id: root

        property QtObject mainBar: null
        property bool animateTransitions: true
        readonly property bool shouldShow: (slot1 && slot1.shouldShow) || (slot2 && slot2.shouldShow)
        // auchlinux: the whole row, now that more than the clock and the music
        // can be in it (zk haunt, the weather, a Pomodoro, a recording)
        readonly property real targetWidth: centerRow.implicitWidth

        implicitWidth: shouldShow ? targetWidth : 0
        implicitHeight: SettingsService.barWidgetHeight
        width: Layout.preferredWidth >= 0 ? Layout.preferredWidth : implicitWidth
        height: Layout.preferredHeight >= 0 ? Layout.preferredHeight : implicitHeight
        visible: (opacity > 0.001) && (Layout.preferredWidth > 0.5)
        clip: state !== "visible"
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredHeight: SettingsService.barWidgetHeight
        state: (shouldShow && targetWidth > 0.5) ? "visible" : "hidden"
        states: [
            State {
                name: "visible"

                PropertyChanges {
                    target: root
                    Layout.preferredWidth: root.targetWidth
                    opacity: 1
                }

            },
            State {
                name: "hidden"

                PropertyChanges {
                    target: root
                    Layout.preferredWidth: 0
                    opacity: 0
                }

            }
        ]
        transitions: [
            Transition {
                NumberAnimation {
                    properties: "Layout.preferredWidth,opacity"
                    duration: root.animateTransitions ? Constants.animNormal : 0
                    easing.type: Easing.OutCubic
                }

            }
        ]

        RowLayout {
            id: centerRow

            anchors.centerIn: parent
            spacing: Constants.sizeXs

            // auchlinux: zk haunt before the time (Settings → Bar → Centre)
            Center.CenterPet {
                visible: SettingsService.centerPet
                Layout.alignment: Qt.AlignVCenter
            }

            BarWidgetLoader {
                id: slot1

                widgetType: "clock"
                mainBar: root.mainBar
                isCenterSlot: true
                animateTransitions: false
            }

            // auchlinux: the weather after the date, then a Pomodoro and a
            // recording while one is on (each takes no room otherwise)
            Center.CenterWeather {
                visible: SettingsService.centerWeather && ready
                Layout.alignment: Qt.AlignVCenter
            }

            Center.CenterPomodoro {
                Layout.alignment: Qt.AlignVCenter
            }

            Center.CenterRecording {
                Layout.alignment: Qt.AlignVCenter
            }

            Ui.Divider {
                id: centerDivider

                vertical: true
                visible: (slot1 && slot1.shouldShow) && (slot2 && slot2.shouldShow)
                opacity: visible ? 1 : 0
                Layout.fillHeight: false
                Layout.preferredHeight: Constants.sizeLg
                Layout.preferredWidth: visible ? 1 : 0
                Layout.alignment: Qt.AlignVCenter
            }

            BarWidgetLoader {
                id: slot2

                widgetType: "media"
                mainBar: root.mainBar
                isCenterSlot: true
                animateTransitions: false
            }

        }
    }

    component BarWidgetLoader: Item {
        id: root

        property string widgetType: "none"
        property QtObject mainBar: null
        property bool isExpanded: mainBar && mainBar.isExpanded !== undefined ? mainBar.isExpanded : false
        property bool isCenterSlot: false
        property bool islandOnly: false
        property bool animateTransitions: true
        // visibleInSlot logic based on the mainBar contract.
        readonly property bool shouldShow: {
            if (widgetType === "none")
                return false;

            if (widgetType === "recording")
                return RecorderService.running;

            if (widgetType === "media") {
                let p = MprisService.activePlayer;
                let rawHas = p !== null && (((p.trackTitle || "").trim() !== "") || ((p.trackArtist || "").trim() !== ""));
                let hasMedia = (loader.item && loader.item.hasMedia !== undefined) ? loader.item.hasMedia : rawHas;
                if (!hasMedia && (!loader.item || loader.item.implicitWidth <= 0.5))
                    return false;

            }
            // If it's a center slot, it should show its widget unless constrained
            if (isCenterSlot)
                return true;

            if (islandOnly) {
                // "islandOnly" means it should only show if we are in an expandable style (Island)
                if (mainBar && mainBar.activeBarStyle && !BarStyleConfig.isExpandable(mainBar.activeBarStyle))
                    return false;

                return isExpanded;
            }
            // If we are in an expandable bar (Island), and not islandOnly, show when expanded
            if (mainBar && mainBar.activeBarStyle && BarStyleConfig.isExpandable(mainBar.activeBarStyle))
                return isExpanded;

            // Standard convex bar behavior
            return true;
        }
        readonly property real targetWidth: loader.item ? (loader.item.implicitWidth > 0 ? loader.item.implicitWidth : (loader.item.Layout && loader.item.Layout.preferredWidth !== undefined ? loader.item.Layout.preferredWidth : 0)) : 0

        implicitWidth: shouldShow ? targetWidth : 0
        implicitHeight: SettingsService.barWidgetHeight
        width: Layout.preferredWidth >= 0 ? Layout.preferredWidth : implicitWidth
        height: Layout.preferredHeight >= 0 ? Layout.preferredHeight : implicitHeight
        visible: (opacity > 0.001) && (Layout.preferredWidth > 0.5)
        clip: state !== "visible"
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredHeight: SettingsService.barWidgetHeight
        state: (shouldShow && targetWidth > 0.5) ? "visible" : "hidden"
        states: [
            State {
                name: "visible"

                PropertyChanges {
                    target: root
                    Layout.preferredWidth: root.targetWidth
                    opacity: 1
                }

            },
            State {
                name: "hidden"

                PropertyChanges {
                    target: root
                    Layout.preferredWidth: 0
                    opacity: 0
                }

            }
        ]
        transitions: [
            Transition {
                NumberAnimation {
                    properties: "Layout.preferredWidth,opacity"
                    duration: root.animateTransitions ? Constants.animNormal : 0
                    easing.type: Easing.OutCubic
                }

            }
        ]

        Loader {
            id: loader

            anchors.centerIn: parent
            active: widgetType !== "none"
            sourceComponent: {
                switch (widgetType) {
                case "workspaces":
                    return wsComp;
                case "media":
                    return mediaComp;
                case "clock":
                    return clockComp;
                case "tray":
                    return trayComp;
                case "control_center":
                    return ccComp;
                case "recording":
                    return recComp;
                default:
                    return undefined;
                }
            }
        }

        Component {
            id: wsComp

            Buttons.Workspaces {
            }

        }

        Component {
            id: mediaComp

            Buttons.MediaButton {
                height: root.height
            }

        }

        Component {
            id: clockComp

            Buttons.ClockButton {
            }

        }

        Component {
            id: trayComp

            Tray.SystemTrayGroup {
                forceHide: !root.shouldShow
            }

        }

        Component {
            id: ccComp

            Buttons.ControlCenterButton {
                notificationService: root.mainBar ? root.mainBar.notificationService : null
            }

        }

        Component {
            id: recComp

            Buttons.RecordingIndicator {
            }

        }
    }

    component ConvexCenterPanel: Item {
        id: root

        required property QtObject centerWidget
        required property int flareW
        required property int contentPadding
        required property bool isClosing
        required property real openProgress
        required property bool isOpen
        required property string activeContentType
        readonly property alias item: musicLoader.item

        anchors.fill: parent
        anchors.leftMargin: root.flareW + root.contentPadding
        anchors.rightMargin: root.flareW + root.contentPadding
        anchors.topMargin: root.contentPadding
        anchors.bottomMargin: root.contentPadding
        clip: true
        opacity: root.isClosing ? Math.min(1, Math.max(0, (root.openProgress - 0.4) / 0.6)) : Math.min(1, Math.max(0, (root.openProgress - 0.2) / 0.8))
        scale: root.isClosing ? (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.3) / 0.7))) : (0.94 + 0.06 * Math.min(1, Math.max(0, (root.openProgress - 0.15) / 0.85)))
        visible: opacity > 0.001

        Loader {
            id: musicLoader

            anchors.fill: parent
            active: root.isOpen || root.openProgress > 0.001
            sourceComponent: root.activeContentType === "calendar" ? calendarComp : root.activeContentType === "menu" ? menuComp : root.activeContentType === "launcher" ? launcherComp : root.activeContentType === "files" ? filesComp : null
        }

        // auchlinux: the desktop's launcher, file finder, clock card and the
        // scripts' menus (launcher/Launcher.qml, files/FileFinder.qml,
        // cards/Planner.qml, menu/MenuWindow.qml), here
        Component {
            id: launcherComp

            Launcher.LauncherView {
                hosted: true
                bare: true
                Component.onCompleted: open = true
                onCloseRequested: AppState.closeWidget("launcher")
            }

        }

        Component {
            id: filesComp

            FileFinder.FilesView {
                hosted: true
                bare: true
                Component.onCompleted: open = true
                onCloseRequested: AppState.closeWidget("files")
            }

        }

        // the Planner follows Bus.card "calendar" and its page, as in its card
        Component {
            id: calendarComp

            FocusScope {
                implicitWidth: planner.implicitWidth
                implicitHeight: planner.implicitHeight
                focus: true
                Keys.onEscapePressed: Desktop.Bus.card = ""
                Component.onCompleted: forceActiveFocus()

                Cards.Planner {
                    id: planner

                    width: parent.width
                }

            }

        }

        // kept the size it had while a menu was up, so the notch holds still
        // between a script's menus (AppState.centreCard)
        Component {
            id: menuComp

            Item {
                id: menuHost

                property real keptW: 640
                property real keptH: 0

                // the request, not Menus.open (a binding, a moment behind)
                readonly property bool asked: Desktop.Menus.request !== null

                function keep() {
                    if (Desktop.Menus.request !== null) {
                        keptW = menuView.width;
                        keptH = menuView.height;
                    }
                }

                implicitWidth: asked ? menuView.width : keptW
                implicitHeight: asked ? menuView.height : keptH

                DesktopMenu.MenuWindow.MenuView {
                    id: menuView

                    anchors.horizontalCenter: parent.horizontalCenter
                    bare: true
                    request: Desktop.Menus.request
                    enabled: menuHost.asked
                    opacity: menuHost.asked ? 1 : 0
                    onWidthChanged: menuHost.keep()
                    onHeightChanged: menuHost.keep()
                    Component.onCompleted: {
                        menuHost.keep();
                        Qt.callLater(reset);
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

            }

        }
    }

    component ConvexNotifLayer: Center.BaseNotifLayer {
        id: root

        required property int flareW

        flareW: root.flareW
        lockScope: "convex"
        isConvex: true
    }
}
