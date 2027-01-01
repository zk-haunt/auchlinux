import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services

Ui.AppContainer {
    id: wallpaperRoot

    Ui.AppGroup {
        title: "Screen Framing & Cropping"
        icon: "picture-spark"
        showDividers: false

        WallpaperCropPreview {
            Layout.fillWidth: true
        }

        Form.SettingSegmented {
            label: "Scaling Mode"
            description: "How wallpapers adapt across different aspect ratios"
            model: [{
                "text": "Crop (Fill)",
                "value": "crop"
            }, {
                "text": "Fit",
                "value": "fit"
            }, {
                "text": "Stretch",
                "value": "stretch"
            }]
            currentValue: HyprlandService.wpResizeMode
            onActivated: (val) => {
                HyprlandService.wpResizeMode = val;
            }
        }

    }

    Ui.AppGroup {
        title: "Automation & Transitions"
        icon: "sparkles"

        Form.SettingToggle {
            id: autoShuffleToggle

            label: "Auto-shuffle Wallpapers"
            onCheckedChanged: {
                if (checked !== HyprlandService.wpAutoShuffle)
                    HyprlandService.wpAutoShuffle = checked;

            }

            Binding {
                target: autoShuffleToggle
                property: "checked"
                value: HyprlandService.wpAutoShuffle
            }

        }

        Form.SettingSpinBox {
            enabled: HyprlandService.wpAutoShuffle
            opacity: enabled ? 1 : 0.5
            label: "Shuffle Interval"
            from: 1
            to: 60
            stepSize: 1
            value: HyprlandService.wpShuffleInterval
            suffix: " min"
            decimals: 0
            onMoved: (val) => {
                HyprlandService.wpShuffleInterval = Math.round(val);
            }
        }

        Form.ThemedSelect {
            label: "Transition Type"
            model: ["none", "grow", "fade", "wipe", "wave", "random"]
            currentIndex: {
                if (!HyprlandService.wpEnableTransitions)
                    return 0;

                let idx = model.indexOf(HyprlandService.wpTransitionType);
                return idx !== -1 ? idx : 1;
            }
            onActivated: (index) => {
                let val = model[index];
                if (val === "none") {
                    HyprlandService.wpEnableTransitions = false;
                } else {
                    HyprlandService.wpEnableTransitions = true;
                    HyprlandService.wpTransitionType = val;
                }
            }
        }

        Form.ThemedSelect {
            label: "Transition Position"
            model: ["top-left", "top", "top-right", "left", "center", "right", "bottom-left", "bottom", "bottom-right"]
            currentIndex: {
                let idx = model.indexOf(HyprlandService.wpTransitionPos);
                return idx !== -1 ? idx : 4;
            }
            onActivated: (index) => {
                HyprlandService.wpTransitionPos = model[index];
            }
            enabled: HyprlandService.wpEnableTransitions && HyprlandService.wpTransitionType !== "random"
            opacity: enabled ? 1 : 0.4

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animFast
                }

            }

        }

        ColumnLayout {
            spacing: Constants.sizeLg
            Layout.fillWidth: true
            enabled: HyprlandService.wpEnableTransitions
            opacity: enabled ? 1 : 0.4

            Form.SettingSegmented {
                label: "Transition Speed"
                model: [{
                    "text": "Slow",
                    "value": 60
                }, {
                    "text": "Normal",
                    "value": 120
                }, {
                    "text": "Fast",
                    "value": 180
                }, {
                    "text": "Ultra",
                    "value": 240
                }]
                currentValue: HyprlandService.wpTransitionStep
                onActivated: (val) => {
                    HyprlandService.wpTransitionStep = val;
                }
            }

            Ui.Divider {
            }

            Form.SettingSegmented {
                label: "Transition Frame Rate"
                model: [{
                    "text": "30",
                    "value": 30
                }, {
                    "text": "60",
                    "value": 60
                }, {
                    "text": "120",
                    "value": 120
                }, {
                    "text": "144",
                    "value": 144
                }]
                currentValue: HyprlandService.wpTransitionFps
                onActivated: (val) => {
                    HyprlandService.wpTransitionFps = val;
                }
            }

            Ui.Divider {
                visible: HyprlandService.wpTransitionType === "wipe" || HyprlandService.wpTransitionType === "wave"
            }

            ThemedSlider {
                label: "Transition Angle"
                from: 0
                to: 360
                stepSize: 10
                value: HyprlandService.wpTransitionAngle
                suffix: "°"
                decimals: 0
                visible: HyprlandService.wpTransitionType === "wipe" || HyprlandService.wpTransitionType === "wave"
                onMoved: (val) => {
                    HyprlandService.wpTransitionAngle = Math.round(val);
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animFast
                }

            }

        }

    }


    component ThemedSlider: Item {
        id: root

        property string label: ""
        property string icon: ""
        property string suffix: "%"
        property int decimals: 0
        property color accentColor: Theme.accent
        property real from: 0
        property real to: 100
        property real stepSize: 1
        property real value: 0
        property bool enabled: true
        property bool isMuted: false
        property bool showValue: true
        readonly property bool pressed: internalSlider.pressed

        signal moved(real val)
        signal iconClicked()

        Layout.fillWidth: true
        implicitHeight: root.label !== "" ? (labelRow.implicitHeight + mainRow.implicitHeight + 4) : Constants.size2Xl + 2

        ColumnLayout {
            anchors.fill: parent
            spacing: Constants.size2Xs

            RowLayout {
                id: labelRow

                Layout.fillWidth: true
                visible: root.label !== ""

                Ui.ThemedText {
                    text: root.label
                    font.bold: true
                    color: Theme.fg
                    Layout.fillWidth: true
                }

                Ui.ThemedText {
                    text: {
                        let v = root.decimals > 0 ? root.value.toFixed(root.decimals) : Math.round(root.value);
                        return v + (root.suffix !== "" ? root.suffix : "");
                    }
                    font.bold: true
                    color: Theme.muted
                    visible: root.showValue && root.icon === ""
                }

            }

            RowLayout {
                id: mainRow

                Layout.fillWidth: true
                Layout.preferredHeight: Constants.size2Xl + 2
                spacing: Constants.sizeSm

                // Left Icon
                Ui.SvgIcon {
                    id: sliderIcon

                    icon: root.icon
                    iconSize: 18
                    flat: true
                    iconColor: (root.enabled && !root.isMuted) ? Theme.fg : Theme.muted
                    bgColor: "transparent"
                    visible: root.icon !== ""
                    Layout.alignment: Qt.AlignVCenter

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: parent.visible ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.iconClicked()
                    }

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

                // Center Slider
                Slider {
                    id: internalSlider

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    implicitHeight: Constants.size2Xl + 2
                    from: root.from
                    to: root.to
                    stepSize: root.stepSize
                    value: root.value
                    enabled: root.enabled && !root.isMuted
                    leftPadding: 0
                    rightPadding: 0
                    topPadding: 0
                    bottomPadding: 0
                    onMoved: {
                        root.moved(internalSlider.value);
                    }

                    HoverHandler {
                        id: sliderHover

                        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: (event) => {
                            let step = (root.to - root.from) / 20;
                            if (root.stepSize > 0 && root.stepSize > step)
                                step = root.stepSize;

                            let delta = event.angleDelta.y > 0 ? step : -step;
                            let newVal = Math.max(root.from, Math.min(root.to, root.value + delta));
                            if (newVal !== root.value)
                                root.moved(newVal);

                        }
                    }

                    background: Rectangle {
                        id: trackRect

                        x: internalSlider.leftPadding
                        y: Math.round(internalSlider.topPadding + (internalSlider.availableHeight - height) / 2)
                        width: internalSlider.availableWidth
                        height: Constants.size2Xs + 2
                        radius: height / 2
                        color: Theme.bgSecondary

                        Rectangle {
                            id: progressRect

                            width: {
                                if (internalSlider.value <= internalSlider.from)
                                    return 0;

                                if (internalSlider.value >= internalSlider.to)
                                    return parent.width;

                                return Math.max(0, Math.min(parent.width, sliderHandle.x + sliderHandle.width / 2));
                            }
                            height: parent.height
                            radius: height / 2
                            color: (root.enabled && !root.isMuted) ? root.accentColor : Theme.muted

                            Behavior on color {
                                ColorAnimation {
                                    duration: Constants.animFast
                                }

                            }

                            Behavior on width {
                                enabled: HyprlandService.enableAnimations && !internalSlider.pressed && !sliderHover.hovered

                                NumberAnimation {
                                    duration: Constants.animFast
                                    easing.type: Easing.OutQuad
                                }

                            }

                        }

                    }

                    handle: Rectangle {
                        id: sliderHandle

                        readonly property real trackWidth: internalSlider.availableWidth - width

                        x: Math.round(internalSlider.leftPadding + internalSlider.visualPosition * trackWidth)
                        y: Math.round(internalSlider.topPadding + (internalSlider.availableHeight - height) / 2)
                        width: 5
                        height: Constants.size2Xl
                        radius: height / 2
                        color: (root.enabled && !root.isMuted) ? root.accentColor : Theme.muted
                        scale: internalSlider.pressed ? 1.15 : (sliderHover.hovered ? 1.08 : 1)
                        transformOrigin: Item.Center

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

                        Behavior on x {
                            enabled: HyprlandService.enableAnimations && !internalSlider.pressed && !sliderHover.hovered

                            NumberAnimation {
                                duration: Constants.animFast
                                easing.type: Easing.OutQuad
                            }

                        }

                    }

                }

                // Right Value
                Ui.ThemedText {
                    id: valueLabel

                    text: {
                        let v = root.decimals > 0 ? root.value.toFixed(root.decimals) : Math.round(root.value);
                        return v + (root.suffix !== "" ? root.suffix : "");
                    }
                    font.bold: true
                    color: (root.enabled && !root.isMuted) ? Theme.fg : Theme.muted
                    visible: root.showValue
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 38
                    horizontalAlignment: Text.AlignRight
                }

            }

        }
    }

    component WallpaperCropPreview: Ui.Card {
        id: root

        readonly property string wallPath: {
            let p = WallpaperManager.currentWallpaperPath;
            if (p && !p.startsWith("/"))
                p = Quickshell.env("HOME") + "/Pictures/wallpapers/" + p;
            else if (!p && WallpaperManager.currentWallpaper)
                p = WallpaperManager.currentWallpaper.startsWith("/") ? WallpaperManager.currentWallpaper : (Quickshell.env("HOME") + "/Pictures/wallpapers/" + WallpaperManager.currentWallpaper);
            return p || "";
        }
        readonly property real screenWidth: (root.Screen && root.Screen.width > 0) ? root.Screen.width : ((Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].width : (Screen.width > 0 ? Screen.width : 1920))
        readonly property real screenHeight: (root.Screen && root.Screen.height > 0) ? root.Screen.height : ((Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].height : (Screen.height > 0 ? Screen.height : 1080))
        readonly property real screenRatio: screenWidth / Math.max(1, screenHeight)
        readonly property real wallRatio: (wallImage.implicitWidth > 0 && wallImage.implicitHeight > 0) ? (wallImage.implicitWidth / wallImage.implicitHeight) : screenRatio
        readonly property bool isWider: root.wallRatio > (root.screenRatio + 0.005)
        readonly property bool isTaller: root.wallRatio < (root.screenRatio - 0.005)
        readonly property bool isCropMode: HyprlandService.wpResizeMode === "crop"

        function getScreenRatioString() {
            let r = root.screenRatio;
            if (Math.abs(r - 16 / 9) < 0.04)
                return "16:9";

            if (Math.abs(r - 16 / 10) < 0.04)
                return "16:10";

            if (Math.abs(r - 21 / 9) < 0.06)
                return "21:9";

            if (Math.abs(r - 32 / 9) < 0.08)
                return "32:9";

            if (Math.abs(r - 4 / 3) < 0.04)
                return "4:3";

            if (Math.abs(r - 9 / 16) < 0.04)
                return "9:16";

            return r.toFixed(2) + ":1";
        }

        function getWallpaperRatioString() {
            let r = root.wallRatio;
            if (Math.abs(r - 16 / 9) < 0.04)
                return "16:9";

            if (Math.abs(r - 16 / 10) < 0.04)
                return "16:10";

            if (Math.abs(r - 21 / 9) < 0.08)
                return "21:9 Ultrawide";

            if (Math.abs(r - 32 / 9) < 0.1)
                return "32:9 Super Ultrawide";

            if (r > 2)
                return r.toFixed(2) + ":1 Ultrawide";

            if (r < 0.8)
                return r.toFixed(2) + ":1 Vertical";

            return r.toFixed(2) + ":1";
        }

        function selectPosition(pos) {
            if (!root.isCropMode)
                return ;

            let cur = HyprlandService.wpCropGravity;
            if (root.isWider) {
                if (pos === "left")
                    HyprlandService.wpCropGravity = cur.includes("top") ? "top-left" : (cur.includes("bottom") ? "bottom-left" : "left");
                else if (pos === "right")
                    HyprlandService.wpCropGravity = cur.includes("top") ? "top-right" : (cur.includes("bottom") ? "bottom-right" : "right");
                else
                    HyprlandService.wpCropGravity = cur.includes("top") ? "top" : (cur.includes("bottom") ? "bottom" : "center");
            } else if (root.isTaller) {
                if (pos === "top")
                    HyprlandService.wpCropGravity = cur.includes("left") ? "top-left" : (cur.includes("right") ? "top-right" : "top");
                else if (pos === "bottom")
                    HyprlandService.wpCropGravity = cur.includes("left") ? "bottom-left" : (cur.includes("right") ? "bottom-right" : "bottom");
                else
                    HyprlandService.wpCropGravity = cur.includes("left") ? "left" : (cur.includes("right") ? "right" : "center");
            }
        }

        Layout.fillWidth: true
        contentPadding: Constants.sizeLg
        backgroundColor: Theme.bg
        opacity: 0.7
        cardRadius: Constants.sizeSm
        useBorder: true
        borderColor: Theme.border

        ColumnLayout {
            anchors.fill: parent
            spacing: Constants.sizeMd

            // Header info
            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                Ui.SvgIcon {
                    icon: "monitor"
                    iconSize: 18
                    iconColor: Theme.accent
                    flat: true
                }

                ColumnLayout {
                    spacing: Constants.size3Xs
                    Layout.fillWidth: true

                    Ui.ThemedText {
                        text: "Display Wallpaper Preview"
                        font.bold: true
                        customSize: Constants.sizeSm
                        color: Theme.fg
                    }

                    Ui.ThemedText {
                        text: {
                            if (!root.isCropMode)
                                return "Full wallpaper fitting (" + HyprlandService.wpResizeMode + " mode)";

                            if (root.isWider)
                                return "Ultrawide image on " + root.getScreenRatioString() + " display. Drag or click to change visible section.";

                            if (root.isTaller)
                                return "Portrait image on " + root.getScreenRatioString() + " display. Drag or click to change visible section.";

                            return "Wallpaper matches your display resolution perfectly (" + root.getScreenRatioString() + ").";
                        }
                        customSize: Constants.sizeXs + 2
                        color: Theme.muted
                        elide: Text.ElideRight
                    }

                }

                // Monitor Resolution Badge
                Rectangle {
                    implicitHeight: Constants.size2Xl
                    implicitWidth: badgeText.implicitWidth + Constants.sizeMd
                    radius: Constants.sizeSm
                    color: Theme.bgAccent
                    border.width: 1
                    border.color: Theme.accent

                    Ui.ThemedText {
                        id: badgeText

                        anchors.centerIn: parent
                        text: Math.round(root.screenWidth) + " × " + Math.round(root.screenHeight) + " (" + root.getScreenRatioString() + ")"
                        customSize: Constants.sizeXs
                        font.bold: true
                        color: Theme.accent
                    }

                }

            }

            // Wallpaper Full Canvas Container with Crop Selection Framing Box
            Item {
                id: previewContainer

                Layout.fillWidth: true
                Layout.preferredHeight: wallCanvas.height + 16

                Rectangle {
                    id: wallCanvas

                    // Size canvas to show the complete wallpaper uncropped
                    readonly property real maxW: Math.min(previewContainer.width - 24, 480)
                    readonly property real maxH: 240

                    anchors.centerIn: parent
                    width: {
                        let w = maxW;
                        let h = w / Math.max(0.1, root.wallRatio);
                        if (h > maxH)
                            return Math.round(maxH * root.wallRatio);

                        return Math.round(w);
                    }
                    height: Math.round(width / Math.max(0.1, root.wallRatio))
                    radius: Constants.sizeXs
                    color: Theme.black
                    clip: true
                    border.width: 1
                    border.color: Theme.border

                    // Full Wallpaper Image (uncropped)
                    Image {
                        id: wallImage

                        anchors.fill: parent
                        source: root.wallPath ? ("file://" + root.wallPath) : ""
                        asynchronous: true
                        smooth: true
                        mipmap: true
                        fillMode: Image.Stretch
                    }

                    WallpaperCropFrame {
                        id: cropFrameItem

                        previewRoot: root
                        canvas: wallCanvas
                    }

                    // Interactive Click & Drag Area over the full canvas
                    MouseArea {
                        id: clickArea

                        property real startMouseX: 0
                        property real startMouseY: 0

                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.isCropMode && (root.isWider || root.isTaller)
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => {
                            startMouseX = mouse.x;
                            startMouseY = mouse.y;
                        }
                        onReleased: (mouse) => {
                            if (root.isWider) {
                                let diffX = mouse.x - startMouseX;
                                if (Math.abs(diffX) > 25) {
                                    if (diffX < 0)
                                        root.selectPosition("left");
                                    else
                                        root.selectPosition("right");
                                } else {
                                    if (mouse.x < wallCanvas.width * 0.35)
                                        root.selectPosition("left");
                                    else if (mouse.x > wallCanvas.width * 0.65)
                                        root.selectPosition("right");
                                    else
                                        root.selectPosition("center");
                                }
                            } else if (root.isTaller) {
                                let diffY = mouse.y - startMouseY;
                                if (Math.abs(diffY) > 25) {
                                    if (diffY < 0)
                                        root.selectPosition("top");
                                    else
                                        root.selectPosition("bottom");
                                } else {
                                    if (mouse.y < wallCanvas.height * 0.35)
                                        root.selectPosition("top");
                                    else if (mouse.y > wallCanvas.height * 0.65)
                                        root.selectPosition("bottom");
                                    else
                                        root.selectPosition("center");
                                }
                            }
                        }
                    }

                }

            }

            WallpaperCropPositionBar {
                id: cropPositionBar

                previewRoot: root
            }

        }
    }

    component WallpaperCropFrame: Item {
        id: cropFrameRoot

        required property var previewRoot
        required property var canvas
        readonly property alias cropFrame: cropFrame

        anchors.fill: parent

        // 4 Darkening Overlays outside the framing box (visible in Crop mode when aspect ratios differ)
        // Left overlay
        Rectangle {
            visible: previewRoot.isCropMode && (previewRoot.isWider || previewRoot.isTaller)
            x: 0
            y: 0
            width: cropFrame.x
            height: parent.height
            color: Theme.bg
            opacity: 0.7
        }

        // Right overlay
        Rectangle {
            visible: previewRoot.isCropMode && (previewRoot.isWider || previewRoot.isTaller)
            x: cropFrame.x + cropFrame.width
            y: 0
            width: Math.max(0, parent.width - (cropFrame.x + cropFrame.width))
            height: parent.height
            color: Theme.bg
            opacity: 0.7
        }

        // Top overlay
        Rectangle {
            visible: previewRoot.isCropMode && (previewRoot.isWider || previewRoot.isTaller)
            x: cropFrame.x
            y: 0
            width: cropFrame.width
            height: cropFrame.y
            color: Theme.bg
            opacity: 0.7
        }

        // Bottom overlay
        Rectangle {
            visible: previewRoot.isCropMode && (previewRoot.isWider || previewRoot.isTaller)
            x: cropFrame.x
            y: cropFrame.y + cropFrame.height
            width: cropFrame.width
            height: Math.max(0, parent.height - (cropFrame.y + cropFrame.height))
            color: Theme.bg
            opacity: 0.7
        }

        // The Selection Framing Box (representing the display screen area)
        Rectangle {
            id: cropFrame

            readonly property real frameTargetW: {
                if (!previewRoot.isCropMode)
                    return canvas.width;

                if (previewRoot.isWider)
                    return Math.round(canvas.height * previewRoot.screenRatio);

                return canvas.width;
            }
            readonly property real frameTargetH: {
                if (!previewRoot.isCropMode)
                    return canvas.height;

                if (previewRoot.isTaller)
                    return Math.round(canvas.width / previewRoot.screenRatio);

                return canvas.height;
            }
            readonly property real overflowX: Math.max(0, canvas.width - frameTargetW)
            readonly property real overflowY: Math.max(0, canvas.height - frameTargetH)
            readonly property real targetX: {
                if (!previewRoot.isCropMode || overflowX <= 0)
                    return 0;

                let g = HyprlandService.wpCropGravity;
                if (g.includes("left"))
                    return 0;

                if (g.includes("right"))
                    return overflowX;

                return Math.round(overflowX / 2);
            }
            readonly property real targetY: {
                if (!previewRoot.isCropMode || overflowY <= 0)
                    return 0;

                let g = HyprlandService.wpCropGravity;
                if (g.includes("top"))
                    return 0;

                if (g.includes("bottom"))
                    return overflowY;

                return Math.round(overflowY / 2);
            }

            x: targetX
            y: targetY
            width: frameTargetW
            height: frameTargetH
            radius: 6
            color: "transparent"
            border.width: Constants.size3Xs
            border.color: Theme.accent
            visible: previewRoot.isCropMode && (previewRoot.isWider || previewRoot.isTaller)

            // Screen label badge in top-left of the selection frame
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: Constants.sizeXs
                implicitHeight: 18
                implicitWidth: frameTagText.implicitWidth + 12
                radius: Constants.size2Xs
                color: Theme.accent

                Ui.ThemedText {
                    id: frameTagText

                    anchors.centerIn: parent
                    text: "Display (" + previewRoot.getScreenRatioString() + ")"
                    customSize: Constants.sizeXs
                    font.bold: true
                    color: Theme.bg
                }

            }

            Behavior on x {
                enabled: HyprlandService.enableAnimations

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on y {
                enabled: HyprlandService.enableAnimations

                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }
    }

    component WallpaperCropPositionBar: Form.SettingSegmented {
        id: positionBarRoot

        required property var previewRoot
        readonly property string currentPos: {
            let cur = HyprlandService.wpCropGravity;
            if (previewRoot.isWider) {
                if (cur.includes("left"))
                    return "left";

                if (cur.includes("right"))
                    return "right";

                return "center";
            } else {
                if (cur.includes("top"))
                    return "top";

                if (cur.includes("bottom"))
                    return "bottom";

                return "center";
            }
        }
        readonly property var optionsModel: {
            if (previewRoot.isWider)
                return [{
                "text": "Left Side",
                "value": "left"
            }, {
                "text": "Center",
                "value": "center"
            }, {
                "text": "Right Side",
                "value": "right"
            }];
            else
                return [{
                "text": "Top Side",
                "value": "top"
            }, {
                "text": "Center",
                "value": "center"
            }, {
                "text": "Bottom Side",
                "value": "bottom"
            }];
        }

        label: "Focus Position"
        model: optionsModel
        currentValue: currentPos
        visible: previewRoot.isCropMode && (previewRoot.isWider || previewRoot.isTaller)
        onActivated: (val) => {
            previewRoot.selectPosition(val);
        }
    }
}
