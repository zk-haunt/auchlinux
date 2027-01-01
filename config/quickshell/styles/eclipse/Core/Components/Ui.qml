import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Services

// auchlinux: Eclipse's small widgets, one file (Ui.Card, Ui.SvgIcon...)
QtObject {
    component ThemedText: Text {
        property int customSize: Constants.sizeSm

        font.family: Constants.fontFamily
        font.pixelSize: Math.round(customSize * SettingsService.fontScale)
        color: Theme.fg
    }

    component SvgIcon: Rectangle {
        id: root

        property string icon: ""
        property bool isActive: false
        property color iconColor: isActive ? Theme.fg : Theme.fg
        property bool flat: false
        property color bgColor: isActive ? Theme.accent : (flat ? "transparent" : Theme.bg)
        property int iconSize: Constants.sizeLg
        property bool isCircle: false
        property bool useOriginalColors: false
        readonly property int scaledIconSize: Math.round(iconSize * SettingsService.fontScale)
        readonly property int status: iconImage.status

        signal clicked(var mouse)

        color: root.bgColor
        implicitWidth: flat ? scaledIconSize : scaledIconSize + Constants.sizeLg
        implicitHeight: flat ? scaledIconSize : scaledIconSize + Constants.sizeLg
        radius: isCircle ? implicitWidth / 2 : Constants.sizeXs

        Image {
            id: iconImage

            anchors.centerIn: parent
            source: {
                if (!root.icon)
                    return "";

                if (root.icon.startsWith("image://") || root.icon.startsWith("file://") || root.icon.startsWith("/"))
                    return root.icon;

                return `${Quickshell.shellDir}/styles/eclipse/assets/${root.icon}.svg`;
            }
            width: root.scaledIconSize
            height: root.scaledIconSize
            sourceSize.width: root.scaledIconSize
            sourceSize.height: root.scaledIconSize
            visible: root.useOriginalColors
        }

        // Replaces Qt5Compat's ColorOverlay: MultiEffect colorization multiplies the
        // tint by the source luminance, so the source is first flattened to its own
        // alpha (contrast -1 + brightness 0.5) to get a uniform, premultiplied tint
        // that is independent of the SVG's own colors.
        MultiEffect {
            anchors.fill: iconImage
            source: iconImage
            contrast: -1
            brightness: 0.5
            colorization: 1
            colorizationColor: Qt.rgba(root.iconColor.r, root.iconColor.g, root.iconColor.b, 1)
            opacity: root.iconColor.a
            visible: !root.useOriginalColors
        }
    }

    component SvgIconButton: Rectangle {
        id: root

        property string icon: ""
        property int iconSize: Constants.sizeLg
        property bool flat: false
        property bool isActive: false
        property color bgColor: isActive ? Theme.accent : (flat ? "transparent" : Theme.bgSecondary)
        property color iconColor: isActive ? Theme.fg : Theme.fg
        property color hoverColor: "transparent"
        property alias hovered: mouseArea.containsMouse
        property string textIcon: ""
        property int textIconSize: 0
        property bool disabled: false
        property bool useCustomWidth: false
        property bool useOriginalColors: false
        readonly property int scaledIconSize: Math.round(iconSize * SettingsService.fontScale)
        readonly property int scaledTextIconSize: Math.round(textIconSize * SettingsService.fontScale)
        property int padding: Constants.sizeSm
        property int contentAlignment: Qt.AlignHCenter

        signal clicked(var mouse)

        color: {
            if (disabled)
                return flat ? "transparent" : Theme.bgSecondary;

            if (mouseArea.pressed || mouseArea.containsMouse)
                return isActive ? Theme.accent : Theme.bgSecondary;

            return bgColor;
        }
        scale: disabled ? 1 : mouseArea.pressed ? 0.95 : 1
        radius: height / 2
        implicitWidth: useCustomWidth ? container.width + Constants.sizeLg * 2 : scaledIconSize + padding * 2
        implicitHeight: (scaledIconSize) + padding * 2

        RowLayout {
            id: container

            anchors.verticalCenter: parent.verticalCenter
            anchors.left: root.contentAlignment === Qt.AlignLeft ? parent.left : undefined
            anchors.leftMargin: root.contentAlignment === Qt.AlignLeft ? Constants.sizeLg : 0
            anchors.horizontalCenter: root.contentAlignment === Qt.AlignHCenter ? parent.horizontalCenter : undefined
            spacing: Constants.size2Xs

            Item {
                implicitWidth: root.scaledIconSize
                implicitHeight: root.scaledIconSize
                Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter

                Image {
                    id: iconImage

                    anchors.fill: parent
                    source: root.icon ? `${Quickshell.shellDir}/styles/eclipse/assets/${root.icon}.svg` : ""
                    sourceSize.width: root.scaledIconSize
                    sourceSize.height: root.scaledIconSize
                    visible: root.useOriginalColors
                }

                MultiEffect {
                    id: colorOverlay

                    property color targetColor: {
                        if (disabled)
                            return Theme.muted;

                        if (mouseArea.containsMouse && root.hoverColor.a !== 0)
                            return root.hoverColor;

                        return root.iconColor;
                    }

                    anchors.fill: parent
                    source: iconImage
                    contrast: -1
                    brightness: 0.5
                    colorization: 1
                    colorizationColor: Qt.rgba(targetColor.r, targetColor.g, targetColor.b, 1)
                    opacity: targetColor.a
                    visible: !root.useOriginalColors
                    scale: disabled ? 1 : mouseArea.containsMouse ? 1.15 : 1

                    Behavior on scale {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutQuint
                        }

                    }

                    Behavior on colorizationColor {
                        ColorAnimation {
                            duration: Constants.animNormal
                        }

                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animNormal
                        }

                    }

                }

            }

            ThemedText {
                id: textLabel

                visible: root.textIcon !== ""
                text: root.textIcon
                customSize: root.textIconSize
                color: {
                    if (disabled)
                        return Theme.muted;

                    return Theme.fg;
                }
            }

        }

        MouseArea {
            id: mouseArea

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (!root.disabled)
                    root.clicked(mouse);

            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animNormal
            }

        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutBack
            }

        }
    }

    component Divider: Rectangle {
        id: root

        property bool vertical: false

        color: Theme.border
        implicitWidth: vertical ? 1 : 0
        implicitHeight: vertical ? 0 : 1
        Layout.fillWidth: !vertical
        Layout.fillHeight: vertical
        Layout.preferredHeight: visible ? implicitHeight : 0
        Layout.preferredWidth: visible ? implicitWidth : 0
        Layout.topMargin: visible ? undefined : 0
        Layout.bottomMargin: visible ? undefined : 0
        Layout.leftMargin: visible ? undefined : 0
        Layout.rightMargin: visible ? undefined : 0
    }

    component Card: Rectangle {
        id: root

        property color backgroundColor: Theme.bgTertiary
        property int contentPadding: Constants.sizeLg
        property int cardRadius: Constants.sizeSm
        property bool useBorder: true
        property color borderColor: Theme.border
        default property alias content: innerContainer.data

        signal clicked(var mouse)

        border.width: root.useBorder ? 1 : 0
        border.color: root.useBorder ? root.borderColor : "transparent"
        implicitWidth: {
            let maxW = 0;
            for (let i = 0; i < innerContainer.children.length; i++) {
                let child = innerContainer.children[i];
                if (child.visible && child.implicitWidth > maxW)
                    maxW = child.implicitWidth;

            }
            return maxW + contentPadding * 2;
        }
        implicitHeight: {
            let maxH = 0;
            for (let i = 0; i < innerContainer.children.length; i++) {
                let child = innerContainer.children[i];
                if (child.visible && child.implicitHeight > maxH)
                    maxH = child.implicitHeight;

            }
            return maxH + contentPadding * 2;
        }
        color: root.backgroundColor
        radius: root.cardRadius

        Item {
            id: innerContainer

            anchors.fill: parent
            anchors.margins: root.contentPadding
        }

        Behavior on color {
            ColorAnimation {
                duration: Constants.animFast
            }

        }
    }

    component InfoRow: Item {
        id: root

        property string icon: ""
        property string label: ""
        property string value: ""
        property color labelColor: Theme.fg

        implicitHeight: Constants.size2Xl + 4
        Layout.fillWidth: true

        HoverHandler {
            id: rowHover
        }

        RowLayout {
            anchors.fill: parent
            spacing: Constants.sizeSm

            SvgIcon {
                icon: root.icon
                flat: true
                iconColor: Theme.accent
                iconSize: Constants.sizeMd
                visible: root.icon !== ""
            }

            ThemedText {
                text: root.label
                color: root.labelColor
                Layout.fillWidth: true
            }

            ThemedText {
                text: root.value
                font.bold: true
                color: Theme.fg
            }

        }
    }

    component AppContainer: Item {
        id: root

        default property alias content: contentLayout.data
        property int contentPadding: Constants.sizeLg

        Layout.fillWidth: true
        Layout.fillHeight: true

        Flickable {
            id: flickable

            anchors.fill: parent
            anchors.margins: root.contentPadding
            clip: true
            interactive: true
            contentWidth: width
            contentHeight: mainCard.implicitHeight

            ColumnLayout {
                id: mainCard

                width: flickable.width

                ColumnLayout {
                    id: contentLayout

                    Layout.fillWidth: true
                    spacing: Constants.sizeLg
                }

            }

            ScrollIndicator.vertical: ScrollIndicator {
                parent: flickable.parent
                anchors.top: flickable.top
                anchors.bottom: flickable.bottom
                anchors.right: flickable.right
            }

        }
    }

    component AppGroup: Card {
        id: root

        property string title: ""
        property string icon: ""
        property string badge: ""
        property bool showDividers: true
        // Vertical rhythm between the group's children. Groups that draw their own
        // dividers can tighten it without changing the default spacing.
        property int contentSpacing: Constants.size2Xl
        default property alias groupContent: contentLayout.data

        Layout.fillWidth: true
        contentPadding: Constants.sizeLg
        cardRadius: Constants.sizeSm
        useBorder: true

        ColumnLayout {
            id: mainLayout

            width: parent.width
            spacing: Constants.sizeLg

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeXs
                visible: root.title !== ""

                SvgIcon {
                    visible: root.icon !== "" && root.icon !== "ghost"
                    icon: root.icon
                    iconSize: Constants.sizeMd
                    iconColor: Theme.muted
                    flat: true
                }

                ThemedText {
                    text: root.title.toUpperCase()
                    customSize: Constants.sizeXs + 2
                    font.weight: Font.Bold
                    font.letterSpacing: 0.9
                    color: Theme.muted
                    Layout.fillWidth: true
                }

                ThemedText {
                    visible: root.badge !== ""
                    text: root.badge
                    customSize: Constants.sizeXs + 2
                    color: Theme.muted
                }

            }

            Item {
                Layout.fillWidth: true
                implicitHeight: contentLayout.implicitHeight
                clip: true

                ColumnLayout {
                    id: contentLayout

                    anchors.fill: parent
                    spacing: root.contentSpacing
                }

                Repeater {
                    model: contentLayout.children.length

                    Divider {
                        property var targetChild: contentLayout.children[index]

                        width: parent.width
                        y: targetChild ? targetChild.y + targetChild.height + ((Constants.size2Xl - 1) / 2) : 0
                        visible: {
                            if (!root.showDividers || contentLayout.implicitHeight <= 0)
                                return false;

                            if (!targetChild || !targetChild.visible || ('delegate' in targetChild && 'model' in targetChild))
                                return false;

                            for (let i = index + 1; i < contentLayout.children.length; i++) {
                                let c = contentLayout.children[i];
                                if (c.visible && !('delegate' in c && 'model' in c))
                                    return true;

                            }
                            return false;
                        }
                    }

                }

            }

        }
    }

    component AnimatedEclipse: Item {
        id: root

        property int iconSize: Constants.size3Xl
        property color iconColor: Theme.accent
        property string plusStarPath: "M 11.6 2.5 Q 12 1.2 12.4 2.5 L 14 10 L 21.5 11.6 Q 22.8 12 21.5 12.4 L 14 14 L 12.4 21.5 Q 12 22.8 11.6 21.5 L 10 14 L 2.5 12.4 Q 1.2 12 2.5 11.6 L 10 10 Z"
        readonly property int scaledIconSize: Math.round(iconSize * SettingsService.fontScale)
        property bool enableIntroAnim: true
        property bool enableIntervalAnim: true

        width: scaledIconSize
        height: scaledIconSize
        implicitWidth: scaledIconSize
        implicitHeight: scaledIconSize
        layer.enabled: HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver")

        Item {
            id: starContainer

            width: Constants.size2Xl
            height: Constants.size2Xl
            scale: root.scaledIconSize / Constants.size2Xl
            rotation: 45
            anchors.centerIn: parent
            enabled: false

            Item {
                id: mainStarShape

                width: Constants.size2Xl
                height: Constants.size2Xl
                transformOrigin: Item.Center
                rotation: 0

                Shape {
                    width: Constants.size2Xl
                    height: Constants.size2Xl
                    preferredRendererType: Shape.CurveRenderer
                    opacity: 0.4

                    ShapePath {
                        fillColor: root.iconColor
                        strokeColor: "transparent"
                        strokeWidth: 0

                        PathSvg {
                            path: root.plusStarPath
                        }

                    }

                }

            }

            Item {
                id: xStarShape

                width: Constants.size2Xl
                height: Constants.size2Xl
                transformOrigin: Item.Center
                rotation: 45
                scale: 1

                Shape {
                    width: Constants.size2Xl
                    height: Constants.size2Xl
                    preferredRendererType: Shape.CurveRenderer
                    opacity: 1

                    ShapePath {
                        fillColor: root.iconColor
                        strokeColor: "transparent"
                        strokeWidth: 0

                        PathSvg {
                            path: root.plusStarPath
                        }

                    }

                }

            }

            SequentialAnimation {
                id: introAnim

                running: HyprlandService.enableAnimations && root.enableIntroAnim

                PropertyAction {
                    target: mainStarShape
                    property: "scale"
                    value: 0
                }

                PropertyAction {
                    target: xStarShape
                    property: "scale"
                    value: 0
                }

                PropertyAction {
                    target: mainStarShape
                    property: "rotation"
                    value: -360
                }

                PropertyAction {
                    target: xStarShape
                    property: "rotation"
                    value: -315
                }

                PauseAnimation {
                    duration: Math.round(200 * Constants.durationFactor)
                }

                ParallelAnimation {
                    ParallelAnimation {
                        NumberAnimation {
                            target: mainStarShape
                            property: "scale"
                            to: 1
                            duration: Math.round(900 * Constants.durationFactor)
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.2
                        }

                        NumberAnimation {
                            target: mainStarShape
                            property: "rotation"
                            to: 0
                            duration: Math.round(900 * Constants.durationFactor)
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.2
                        }

                    }

                    SequentialAnimation {
                        PauseAnimation {
                            duration: Constants.animFast
                        }

                        ParallelAnimation {
                            NumberAnimation {
                                target: xStarShape
                                property: "scale"
                                to: 1
                                duration: Math.round(900 * Constants.durationFactor)
                                easing.type: Easing.OutBack
                                easing.overshoot: 1.2
                            }

                            NumberAnimation {
                                target: xStarShape
                                property: "rotation"
                                to: 45
                                duration: Math.round(900 * Constants.durationFactor)
                                easing.type: Easing.OutBack
                                easing.overshoot: 1.2
                            }

                        }

                    }

                }

            }

            SequentialAnimation {
                id: intervalAnim

                running: HyprlandService.enableAnimations && Constants.durationFactor > 0 && root.enableIntervalAnim && !introAnim.running
                loops: Animation.Infinite

                PauseAnimation {
                    duration: Constants.animExpressive * 10
                }

                ParallelAnimation {
                    NumberAnimation {
                        target: mainStarShape
                        property: "rotation"
                        from: 0
                        to: 90
                        duration: Constants.animUltraSlow * 3
                        easing.type: Easing.InOutBack
                        easing.overshoot: 1.2
                    }

                    NumberAnimation {
                        target: xStarShape
                        property: "rotation"
                        from: 45
                        to: -45
                        duration: Constants.animUltraSlow * 3
                        easing.type: Easing.InOutBack
                        easing.overshoot: 1.2
                    }

                }

                PropertyAction {
                    target: mainStarShape
                    property: "rotation"
                    value: 0
                }

                PropertyAction {
                    target: xStarShape
                    property: "rotation"
                    value: 45
                }

            }

        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.iconColor
            blurMax: Constants.sizeXs * 2
            shadowBlur: 1
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
        }
    }

    component ThemedButton: Rectangle {
        id: root

        property string text: ""
        property color textColor: Theme.accent
        property bool disabled: false
        property alias mouseArea: buttonMouse

        signal clicked()

        implicitWidth: buttonLayout.implicitWidth + Constants.sizeLg * 2
        implicitHeight: buttonLayout.implicitHeight + Constants.sizeLg
        radius: Constants.sizeLg
        color: root.disabled ? Theme.bgSecondary : (buttonMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary)
        scale: (buttonMouse.pressed && !root.disabled) ? 0.95 : 1
        border.width: root.disabled ? 0 : 1
        border.color: root.disabled ? Theme.muted : Theme.accent

        Row {
            id: buttonLayout

            anchors.centerIn: parent
            spacing: Constants.sizeXs

            ThemedText {
                text: root.text
                font.bold: true
                color: root.disabled ? Theme.muted : root.textColor
                visible: root.text !== ""
                anchors.verticalCenter: parent.verticalCenter
            }

        }

        MouseArea {
            id: buttonMouse

            anchors.fill: parent
            hoverEnabled: !root.disabled
            cursorShape: root.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: {
                if (!root.disabled)
                    root.clicked();

            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Constants.animUltraFast
            }

        }

        Behavior on color {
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

    component SidebarWindow: Item {
        id: root

        property string widgetId: ""
        property bool isOpen: false
        property bool positionAtLeft: false
        property int cornerRadius: Constants.sizeLg * 2
        property int contentPadding: Constants.sizeLg
        property int flareHeight: Constants.size2Xl + 4
        property int flareWidth: Constants.size2Xl + 4
        property bool alignTop: false
        property int topOffset: (SettingsService.barStyle === "convex" ? 48 : 24)
        readonly property int verticalPadding: flareHeight + contentPadding
        default property alias content: innerLayout.data
        property int _screenHeight: 1080
        property int _screenWidth: 1920
        property int preferredHeight: 0
        property int preferredWidth: 0
        property int contentWidth: -1
        property int contentHeight: -1
        readonly property int widgetWidth: (contentWidth > 0 ? contentWidth : innerLayout.implicitWidth) + contentPadding * 2
        readonly property int widgetHeight: (contentHeight > 0 ? contentHeight : innerLayout.implicitHeight) + (root.verticalPadding * 2)
        property int targetHeight: preferredHeight > 0 ? preferredHeight : (_screenHeight > 0 ? Math.min(widgetHeight, _screenHeight - 120) : widgetHeight)
        property real smoothHeight: targetHeight
        property int targetWidth: preferredWidth > 0 ? preferredWidth : widgetWidth
        property real smoothWidth: targetWidth
        property int animationDuration: HyprlandService.enableAnimations ? Constants.animExpressive : 0
        readonly property int closeDuration: HyprlandService.enableAnimations ? Constants.animNormal : 0
        property color backgroundColor: Theme.bg
        property bool animateHeight: false
        property bool _visible: false
        property real bounceProgress: root.isOpen ? 1 : 0

        signal widgetOpened()
        signal widgetClosed()
        signal fullyClosed()

        function close() {
            if (widgetId !== "")
                AppState.closeWidget(widgetId);
            else
                root.isOpen = false;
        }

        onWidthChanged: {
            if (width > 0)
                _screenWidth = width;

        }
        onHeightChanged: {
            if (height > 0)
                _screenHeight = height;

        }
        visible: _visible
        onIsOpenChanged: {
            if (isOpen) {
                closeDelayTimer.stop();
                _visible = true;
                root.widgetOpened();
            } else {
                root.widgetClosed();
                if (!HyprlandService.enableAnimations) {
                    root._visible = false;
                    root.fullyClosed();
                } else {
                    closeDelayTimer.start();
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            enabled: root.isOpen
            onClicked: root.close()
        }

        Timer {
            id: closeDelayTimer

            interval: root.closeDuration + 50
            repeat: false
            onTriggered: {
                if (!root.isOpen) {
                    root._visible = false;
                    root.fullyClosed();
                }
            }
        }

        Item {
            anchors.fill: parent
            clip: true

            Item {
                id: animContainer

                readonly property real openX: root.positionAtLeft ? 0 : (_screenWidth - smoothWidth)
                readonly property real currentWidth: Math.max(smoothWidth * bounceProgress, 0.01)

                width: Math.round(currentWidth)
                height: Math.round(smoothHeight)
                clip: true
                x: Math.round(root.positionAtLeft ? openX : (openX + smoothWidth - currentWidth))
                y: root.alignTop ? Math.round(root.topOffset) : Math.round((_screenHeight - targetHeight) / 2)

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                }

                Shape {
                    id: bg

                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    layer.enabled: true
                    layer.smooth: true
                    layer.samples: 4

                    ShapePath {
                        strokeWidth: 0
                        strokeColor: "transparent"
                        fillColor: root.backgroundColor

                        PathSvg {
                            path: {
                                let w = bg.width;
                                let h = bg.height;
                                let tb = (SettingsService.barStyle === "convex") ? 8 : 0;
                                if (w <= tb || h <= 0)
                                    return "";

                                let maxFw = Math.min(root.flareWidth, Math.max(0, (w - tb) * 0.35));
                                let maxFh = Math.min(root.flareHeight, Math.max(0, h * 0.25));
                                let maxR = Math.min(root.cornerRadius, Math.max(0, (w - tb - maxFw) * 0.5));
                                let k = maxR * 0.552285;
                                let kf = maxFw * 0.552285;
                                let kh = maxFh * 0.552285;
                                if (root.positionAtLeft) {
                                    let p = `M ${tb} 0 `;
                                    p += `C ${tb} ${kh}, ${tb + kf} ${maxFh}, ${tb + maxFw} ${maxFh} `;
                                    p += `L ${w - maxR} ${maxFh} `;
                                    p += `C ${w - maxR + k} ${maxFh}, ${w} ${maxFh + maxR - k}, ${w} ${maxFh + maxR} `;
                                    p += `L ${w} ${h - maxFh - maxR} `;
                                    p += `C ${w} ${h - maxFh - maxR + k}, ${w - maxR + k} ${h - maxFh}, ${w - maxR} ${h - maxFh} `;
                                    p += `L ${tb + maxFw} ${h - maxFh} `;
                                    p += `C ${tb + kf} ${h - maxFh}, ${tb} ${h - kh}, ${tb} ${h} `;
                                    p += `Z`;
                                    return p;
                                } else {
                                    let p = `M ${w - tb} 0 `;
                                    p += `C ${w - tb} ${kh}, ${w - tb - kf} ${maxFh}, ${w - tb - maxFw} ${maxFh} `;
                                    p += `L ${maxR} ${maxFh} `;
                                    p += `C ${maxR - k} ${maxFh}, 0 ${maxFh + maxR - k}, 0 ${maxFh + maxR} `;
                                    p += `L 0 ${h - maxFh - maxR} `;
                                    p += `C 0 ${h - maxFh - maxR + k}, ${maxR - k} ${h - maxFh}, ${maxR} ${h - maxFh} `;
                                    p += `L ${w - tb - maxFw} ${h - maxFh} `;
                                    p += `C ${w - tb - kf} ${h - maxFh}, ${w - tb} ${h - kh}, ${w - tb} ${h} `;
                                    p += `Z`;
                                    return p;
                                }
                            }
                        }

                    }

                }

                ColumnLayout {
                    id: innerLayout

                    x: root.positionAtLeft ? root.contentPadding : (animContainer.width - smoothWidth + root.contentPadding)
                    y: root.verticalPadding
                    width: smoothWidth - root.contentPadding * 2
                    height: smoothHeight - (root.verticalPadding * 2)
                }

                Behavior on y {
                    enabled: HyprlandService.enableAnimations && root.isOpen && root.bounceProgress >= 0.99

                    NumberAnimation {
                        duration: Constants.animSlow
                        easing.type: Easing.OutQuint
                    }

                }

            }

        }

        Behavior on bounceProgress {
            enabled: HyprlandService.enableAnimations

            NumberAnimation {
                duration: root.isOpen ? root.animationDuration : root.closeDuration
                easing.type: root.isOpen ? Easing.OutQuint : Easing.OutCubic
                easing.overshoot: 0
                onRunningChanged: {
                    if (!running && !root.isOpen) {
                        closeDelayTimer.stop();
                        root._visible = false;
                        root.fullyClosed();
                    }
                }
            }

        }

        Behavior on smoothHeight {
            enabled: HyprlandService.enableAnimations && root.isOpen && root.bounceProgress >= 0.99

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }

        Behavior on smoothWidth {
            enabled: HyprlandService.enableAnimations && root.isOpen && root.bounceProgress >= 0.99

            NumberAnimation {
                duration: Constants.animSlow
                easing.type: Easing.OutQuint
            }

        }
    }

    component IslandBackground: Item {
        id: root

        property bool enableShadow: true
        property real radius: height / 2
        default property alias content: contentSlot.data

        ThemedShadow {
            anchors.fill: shape
            radius: shape.radius
            active: root.enableShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver")
            visible: active && HyprlandService.hyprShadow && opacity > 0.001
        }

        Rectangle {
            id: shape

            anchors.fill: parent
            radius: root.radius
            color: Theme.bg
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Constants.animNormal
                }

            }

        }

        Item {
            id: contentSlot

            anchors.fill: parent
        }
    }

    component ThemedShadow: RectangularShadow {
        id: root

        property bool active: true

        visible: active && HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver")
        blur: HyprlandService.hyprShadowRange
        spread: HyprlandService.hyprShadowRenderPower
        color: Theme.shadow
    }
}
