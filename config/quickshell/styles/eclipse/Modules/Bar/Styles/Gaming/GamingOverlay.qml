import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray as QSSysTray
import Quickshell.Wayland
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Components
import qs.styles.eclipse.Core.Services
import qs.styles.eclipse.Modules.Calendar
import qs.styles.eclipse.Modules.Dashboard
import qs.styles.eclipse.Modules.NotificationCenter
import qs.styles.eclipse.Modules.WallpaperSelector
import qs.styles.eclipse.Modules.Bar.Components

PanelWindow {
    id: root

    required property var notificationService
    readonly property int barHeight: Constants.gamingBarHeight
    readonly property int widgetOffset: barHeight + 8
    readonly property int edgeSpacing: 8
    // The window stays mapped and only activates its content in Game Mode, so
    // entering/leaving the profile never destroys the layer surface.
    readonly property bool isActive: DisplayProfileService.gameModeActive
    readonly property bool isNotificationsCenter: root.isActive && AppState.isWidgetOpen("notificationsCenter")
    readonly property bool isDashboard: root.isActive && AppState.isWidgetOpen("dashboard")
    readonly property bool isCalendar: root.isActive && AppState.isWidgetOpen("calendar")
    readonly property bool isWallpaper: root.isActive && AppState.isWidgetOpen("wallpaper")
    readonly property bool isTray: root.isActive && (AppState.activeWidget || "").startsWith("systemTray_")
    readonly property bool hasAnyOpen: isNotificationsCenter || isDashboard || isCalendar || isWallpaper || isTray
    readonly property bool needsFocus: isWallpaper
    readonly property int activeTrayIndex: {
        let targetId = AppState.activeWidget && AppState.activeWidget.startsWith("systemTray_") ? AppState.activeWidget : "";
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
    property var _pendingFocusItem: null
    property int _focusAttempts: 0

    function getTrayItem(index) {
        if (index < 0)
            return null;

        let items = QSSysTray.SystemTray.items;
        if (!items)
            return null;

        if (items.values && index < items.values.length)
            return items.values[index];

        return null;
    }

    function resolveFocusTarget(item) {
        if (!item)
            return null;

        if (item.textField)
            return item.textField;

        return item;
    }

    function scheduleContentFocus(item) {
        let target = resolveFocusTarget(item);
        if (!target)
            return ;

        _pendingFocusItem = target;
        _focusAttempts = 0;
        focusTimer.restart();
    }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: needsFocus ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    focusable: needsFocus
    color: "transparent"
    visible: SettingsService.settingsLoaded
    onIsWallpaperChanged: {
        if (isWallpaper) {
            if (wallpaperContent && typeof wallpaperContent.resetWallpaperSelector === "function")
                wallpaperContent.resetWallpaperSelector();

            scheduleContentFocus(wallpaperContent ? wallpaperContent.initialFocusItem : null);
        }
    }
    onVisibleChanged: {
        if (visible && needsFocus && _pendingFocusItem) {
            _focusAttempts = 0;
            focusTimer.restart();
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    QtObject {
        id: widgetProxy

        property bool isOpen: root.hasAnyOpen
        property int cornerRadius: 0
        property real openProgress: 1
        property real bounceProgress: 1

        function close() {
            AppState.closeAllWidgets();
        }

        onIsOpenChanged: {
            if (!isOpen && root.hasAnyOpen)
                AppState.closeAllWidgets();

        }
    }

    MouseArea {
        anchors.fill: parent
        anchors.topMargin: root.barHeight
        enabled: root.hasAnyOpen
        focus: root.needsFocus
        Keys.onEscapePressed: {
            AppState.closeAllWidgets();
        }
        onClicked: {
            AppState.closeAllWidgets();
        }
    }

    // The layer-shell surface only gets keyboard focus once it is mapped and
    // focusable, so focus must be re-applied after the window becomes active
    // (same approach used by OverlayWindow's initialFocusTimer).
    Timer {
        id: focusTimer

        interval: 30
        repeat: true
        onTriggered: {
            if (!root.needsFocus || !root.visible || !root._pendingFocusItem) {
                stop();
                return ;
            }
            if (root._pendingFocusItem.activeFocus) {
                stop();
                return ;
            }
            root._pendingFocusItem.forceActiveFocus();
            root._focusAttempts++;
            if (root._focusAttempts >= 10)
                stop();

        }
    }

    Rectangle {
        id: ncContainer

        visible: root.isNotificationsCenter
        enabled: visible
        anchors.top: parent.top
        anchors.topMargin: root.widgetOffset
        anchors.right: parent.right
        anchors.rightMargin: root.edgeSpacing
        width: Math.min(ncContent.implicitWidth + 24, root.width - 24)
        height: Math.min(ncContent.implicitHeight + 24, root.height - 48)
        color: Theme.bg
        radius: 0
        border.width: 1
        border.color: Theme.border

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        NotificationCenter {
            id: ncContent

            anchors.fill: parent
            anchors.margins: Constants.sizeSm
            notificationService: root.notificationService
            controlCenterOpen: true
        }

    }

    Rectangle {
        id: dashboardContainer

        visible: root.isDashboard
        enabled: visible
        anchors.top: parent.top
        anchors.topMargin: root.widgetOffset
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(dashboardContent.implicitWidth + 24, root.width - 24)
        height: Math.min(dashboardContent.implicitHeight + 24, root.height - 48)
        color: Theme.bg
        radius: 0
        border.width: 1
        border.color: Theme.border

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Dashboard.DashboardContent {
            id: dashboardContent

            anchors.fill: parent
            anchors.margins: Constants.sizeSm
            widget: widgetProxy
        }

    }

    Rectangle {
        id: calendarContainer

        visible: root.isCalendar
        enabled: visible
        anchors.top: parent.top
        anchors.topMargin: root.widgetOffset
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(calendarContent.implicitWidth + 24, root.width - 24)
        height: Math.min(calendarContent.implicitHeight + 24, root.height - 48)
        color: Theme.bg
        radius: 0
        border.width: 1
        border.color: Theme.border

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        CalendarWidget {
            id: calendarContent

            anchors.fill: parent
            anchors.margins: Constants.sizeSm
            widget: widgetProxy
        }

    }

    Rectangle {
        id: trayContainer

        visible: root.isTray
        enabled: visible
        anchors.top: parent.top
        anchors.topMargin: root.widgetOffset
        anchors.right: parent.right
        anchors.rightMargin: root.edgeSpacing
        width: Math.min(300, root.width - 24)
        height: Math.min(340, root.height - 48)
        color: Theme.bg
        radius: 0
        border.width: 1
        border.color: Theme.border

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Tray.TrayMenu {
            id: trayContent

            anchors.fill: parent
            anchors.margins: Constants.sizeXs
            menuHandle: (root.isTray && root.activeTrayItem) ? root.activeTrayItem.menu : null
            title: root.activeTrayTitle
            onBackRequested: {
                if (AppState.activeWidget !== "")
                    AppState.closeWidget(AppState.activeWidget);

            }
            onCloseRequested: {
                if (AppState.activeWidget !== "")
                    AppState.closeWidget(AppState.activeWidget);

            }
        }

    }

    Rectangle {
        id: wallpaperContainer

        visible: root.isWallpaper
        enabled: visible
        anchors.centerIn: parent
        width: Math.min(wallpaperContent.implicitWidth + 32, root.width - 40)
        height: Math.min(wallpaperContent.implicitHeight + 32, root.height - 40)
        color: Theme.bg
        radius: 0
        border.width: 1
        border.color: Theme.border

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        WallpaperSelector.WallpaperSelectorContent {
            id: wallpaperContent

            anchors.fill: parent
            anchors.margins: Constants.sizeLg
            widget: widgetProxy
        }

    }

    mask: Region {
        Region {
            x: 0
            y: root.barHeight
            width: root.hasAnyOpen ? root.width : 0
            height: root.hasAnyOpen ? Math.max(0, root.height - root.barHeight) : 0
        }

    }


    component GamingBar: Item {
        id: root

        property var notificationService: null

        Rectangle {
            anchors.fill: parent
            color: Theme.bg
            radius: 0

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Theme.border
            }

        }

        Row {
            id: leftSection

            anchors.left: parent.left
            anchors.leftMargin: Constants.sizeXs
            anchors.verticalCenter: parent.verticalCenter
            height: Constants.size2Xl + 4
            spacing: Constants.sizeXs

            // Badge Gaming Mode
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: Constants.size2Xl
                width: badgeContent.implicitWidth + Constants.sizeLg
                color: Theme.accent
                radius: 0

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        DisplayProfileService.autoActivatedByDaemon = false;
                        DisplayProfileService.gameModeActive = false;
                    }
                }

                Row {
                    id: badgeContent

                    anchors.centerIn: parent
                    spacing: Constants.sizeXs

                    Ui.SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "gamepad-filled"
                        iconSize: Constants.sizeMd
                        iconColor: Theme.bg
                        flat: true
                    }

                    Ui.ThemedText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "GAMING"
                        font.bold: true
                        customSize: Constants.sizeXs + 3
                        color: Theme.bg
                    }

                }

            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: Constants.sizeLg + 2
                color: Theme.border
            }

            Buttons.Workspaces {
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                bgColor: "transparent"
            }

        }

        Rectangle {
            id: centerSection

            anchors.centerIn: parent
            height: Constants.size2Xl + 4
            width: Math.max(70, clockContent.implicitWidth + 24)
            color: AppState.isWidgetOpen("dashboard") ? Theme.bgAccent : (clockMouse.containsMouse ? Theme.bgSecondary : Theme.bgTertiary)
            radius: 0
            border.width: 1
            border.color: Theme.border

            MouseArea {
                id: clockMouse

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: {
                    AppState.toggleWidget("dashboard");
                }
            }

            Buttons.ClockButton {
                id: clockContent

                anchors.centerIn: parent
            }

        }

        Row {
            id: rightSection

            anchors.right: parent.right
            anchors.rightMargin: Constants.sizeXs
            anchors.verticalCenter: parent.verticalCenter
            height: Constants.size2Xl + 4
            spacing: Constants.sizeXs

            Buttons.MediaButton {
                anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: Constants.size2Xl + 4
                width: Math.max(64, statusControlsRow.implicitWidth + 12)
                color: Theme.bgTertiary
                radius: 0
                border.width: 1
                border.color: Theme.border

                Row {
                    id: statusControlsRow

                    anchors.centerIn: parent
                    spacing: Constants.size2Xs

                    Buttons.ControlCenterButton {
                        anchors.verticalCenter: parent.verticalCenter
                        notificationService: root.notificationService
                    }

                    Buttons.NotificationsButton {
                        anchors.verticalCenter: parent.verticalCenter
                        notificationService: root.notificationService
                    }

                    Tray.SystemTrayGroup {
                        anchors.verticalCenter: parent.verticalCenter
                        hasBackground: false
                        compact: true
                    }

                }

            }

            Buttons.PowerButton {
                anchors.verticalCenter: parent.verticalCenter
                widgetId: "powerMenu"
            }

        }
    }
}
