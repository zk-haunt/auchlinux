import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Services
import qs.styles.eclipse.Modules.Bar
import qs.styles.eclipse.Modules.Bar.Styles.Convex
import qs.styles.eclipse.Modules.Bar.Styles.Gaming
import qs.common as Desktop
import qs.styles.eclipse.Modules.Settings
import qs.styles.eclipse.Modules.WallpaperSelector
import Quickshell.Services.Notifications

// The Eclipse style: minflair's desktop (NOTICE.md) as one style of the
// desktop shell. shell.qml loads this file while Ctrl+Alt+W has Eclipse, and
// the desktop's own bars, popups, OSD and notification server stay off then
// (Style.headless). A desktop key for a panel Eclipse has opens it here
// (Style.forward, Style.qml `forward`).
Scope {
    id: root

    Connections {
        target: Desktop.Style
        function onForwarded(how: string, widget: string): void {
            if (how === "open")
                AppState.openWidget(widget);
            else
                AppState.toggleWidget(widget);
        }
    }

    // The desktop's panels that stand in for Eclipse's (Style.qml
    // `taken`) and the ones it still opens itself (the menus, the
    // calculator...) wear Eclipse's colours and font: its Theme turned into
    // the Material roles the desktop's Theme reads, and the size of its
    // island, which they grow out of.
    function mix(base, over, t) {
        return Qt.tint(base, Qt.alpha(over, t));
    }
    Binding {
        target: Desktop.Style
        property: "chromeLook"
        value: ({
            font: Constants.fontFamily,
            pillW: AppState.barIslandWidth > 0 ? AppState.barIslandWidth : 180,
            pillH: AppState.barIslandHeight > 0 ? AppState.barIslandHeight : Constants.islandBarHeight,
            palette: {
                primary: Theme.accent,
                on_primary: Theme.opaqueBg,
                primary_container: root.mix(Theme.opaqueBg, Theme.accent, 0.3),
                on_primary_container: Theme.fg,
                secondary: root.mix(Theme.fg, Theme.overlayBase, 0.5),
                secondary_container: root.mix(Theme.opaqueBg, Theme.overlayBase, 0.14),
                on_secondary_container: Theme.fg,
                tertiary: Theme.accentComplementary,
                on_tertiary: Theme.opaqueBg,
                tertiary_container: root.mix(Theme.opaqueBg, Theme.accentComplementary, 0.3),
                on_tertiary_container: Theme.fg,
                surface: Theme.opaqueBg,
                surface_container_lowest: Theme.opaqueBg,
                surface_container_low: root.mix(Theme.opaqueBg, Theme.overlayBase, 0.03),
                surface_container: root.mix(Theme.opaqueBg, Theme.overlayBase, 0.06),
                surface_container_high: root.mix(Theme.opaqueBg, Theme.overlayBase, 0.1),
                surface_container_highest: root.mix(Theme.opaqueBg, Theme.overlayBase, 0.14),
                on_surface: Theme.fg,
                on_surface_variant: root.mix(Theme.opaqueBg, Theme.fg, 0.65),
                outline: root.mix(Theme.opaqueBg, Theme.fg, 0.4),
                outline_variant: root.mix(Theme.opaqueBg, Theme.fg, 0.12)
            }
        })
    }

    readonly property bool isGaming: DisplayProfileService.gameModeActive
    readonly property bool isConvex: SettingsService.barStyle === "convex"

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSource, Pipewire.defaultAudioSink]
    }

    IpcHandler {
        function toggle(widgetId: string) {
            AppState.toggleWidget(widgetId);
        }

        function open(widgetId: string) {
            AppState.openWidget(widgetId);
        }

        function close(widgetId: string) {
            AppState.closeWidget(widgetId);
        }

        target: "widgets"
    }

    IpcHandler {
        function showVolume(volume: string, isMuted: string) {
            OsdService.displayVolume(volume, isMuted);
        }

        function showMic(volume: string, isMuted: string) {
            OsdService.displayMic(volume, isMuted);
        }

        function showBrightness(percent: string) {
            OsdService.displayBrightness(percent);
        }

        function showMessage(title: string, value: string, icon: string) {
            let isMuted = (value === "OFF" || value === "Disabled" || title.indexOf("Disconnected") !== -1);
            OsdService.displayMessage(title, value, icon, !isMuted);
        }

        target: "osd"
    }

    NotificationService {
        id: globalNotificationService
    }

    PanelWindow {
        id: barSurface

        readonly property int barHeight: BarStyleConfig.barHeight(SettingsService.barStyle)
        readonly property int barMarginTop: BarStyleConfig.barMarginTop(SettingsService.barStyle)
        readonly property int barMarginSide: BarStyleConfig.barMarginSide(SettingsService.barStyle)

        WlrLayershell.layer: WlrLayer.Top
        // Game Mode has its own bar and exclusive zone. This metrics-only
        // surface must not reserve space on top of the gaming bar.
        WlrLayershell.exclusionMode: root.isGaming ? ExclusionMode.Ignore : ExclusionMode.Auto
        color: "transparent"
        focusable: false
        implicitHeight: !SettingsService.settingsLoaded ? 0 : (barMarginTop + barHeight)
        visible: SettingsService.settingsLoaded

        anchors {
            top: true
            left: true
            right: true
        }

        mask: Region {
        }

    }

    PanelWindow {
        id: gamingBarSurface

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.exclusiveZone: root.isGaming ? Constants.gamingBarHeight : 0
        color: root.isGaming ? Theme.bg : "transparent"
        focusable: false
        implicitHeight: Constants.gamingBarHeight
        visible: SettingsService.settingsLoaded

        anchors {
            top: true
            left: true
            right: true
        }

        GamingOverlay.GamingBar {
            anchors.fill: parent
            notificationService: globalNotificationService
            visible: root.isGaming
            enabled: root.isGaming
        }

        mask: Region {
            Region {
                x: 0
                y: 0
                width: root.isGaming ? gamingBarSurface.width : 0
                height: root.isGaming ? Constants.gamingBarHeight : 0
            }

        }

    }

    // Both bar windows stay mapped while the shell runs. WlrLayershell destroys
    // its backing window when it becomes invisible, and Quickshell/Qt can crash
    // while tearing that window down, so style switches must not hide them.
    // Each window deactivates itself through its mask/content instead.
    BarOverlayWindow {
        notificationService: globalNotificationService
        barSurface: barSurface
        visible: SettingsService.settingsLoaded
    }

    ConvexDesktop {
        id: convexDesktopSurface

        notificationService: globalNotificationService
        visible: SettingsService.settingsLoaded
    }

    GamingOverlay {
        id: gamingOverlaySurface

        notificationService: globalNotificationService
    }

    ShellModules {
        id: shellModules
    }

    // auchlinux: the desktop's bar cards that stand in for Eclipse's panels
    CardHost {
    }


    component ShellModules: Item {
        id: root

        // Bar & media sockets
        WidgetLoader {
            widgetId: "dashboard"
        }

        WidgetLoader {
            widgetId: "controlCenter"
        }

        WidgetLoader {
            widgetId: "notificationsCenter"
        }

        WidgetLoader {
            widgetId: "music"
        }

        WidgetLoader {
            widgetId: "calendar"
        }

        WidgetLoader {
            widgetId: "systemUsage"
        }

        // Application & drawer widgets (the launcher and the clipboard are the
        // desktop's: AppState.takenBy)
        WidgetLoader {
            widgetId: "wallpaper"

            sourceComponent: Component {
                WallpaperSelector {
                }

            }

        }

        // Standalone application windows
        WidgetLoader {
            widgetId: "eclipse_settings"
            exclusive: false

            sourceComponent: Component {
                Settings {
                }

            }

        }
    }

    component WidgetLoader: Item {
        id: root

        property string widgetId: ""
        property Component sourceComponent
        property bool enabled: true
        property bool exclusive: true
        property bool _isInternalActive: false
        readonly property bool isBarOverlayHandled: AppState.isBarOverlayWidget(widgetId)
        readonly property bool isIslandHandled: !DisplayProfileService.gameModeActive && SettingsService.barIslandMode && isBarOverlayHandled
        readonly property bool isConvexHandled: !DisplayProfileService.gameModeActive && SettingsService.barConvexMode && isBarOverlayHandled
        readonly property bool isGamingHandled: DisplayProfileService.gameModeActive && isBarOverlayHandled
        readonly property bool shouldLoadWindow: enabled && !isIslandHandled && !isConvexHandled && !isGamingHandled
        readonly property bool _isActive: shouldLoadWindow && (exclusive ? AppState.isWidgetOpen(widgetId) : _isInternalActive)
        property bool _isClosing: false
        property bool _pendingOpen: false
        property alias item: loader.item

        on_IsActiveChanged: {
            if (widgetId === "")
                return ;

            if (_isActive) {
                _isClosing = false;
                loader.active = true;
                if (loader.status === Loader.Ready && loader.item)
                    loader.item.isOpen = true;

            } else {
                if (loader.item)
                    loader.item.isOpen = false;

                _isClosing = true;
            }
        }
        Component.onCompleted: {
            if (root.widgetId !== "")
                socketCleanupProc.running = true;

        }
        Component.onDestruction: {
            server.active = false;
        }

        Process {
            id: socketCleanupProc

            command: ["rm", "-f", (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/eclipse-widget-" + root.widgetId]
            onExited: {
                if (root.widgetId !== "")
                    server.active = true;

            }
        }

        Connections {
            function onToggleWidget(id) {
                if (root.widgetId === "" || id !== root.widgetId)
                    return ;

                if (root._pendingOpen) {
                    root._pendingOpen = false;
                    return ;
                }
                if (root._isInternalActive) {
                    root._isInternalActive = false;
                    return ;
                }
                if (AppState.islandClosing) {
                    root._pendingOpen = true;
                    return ;
                }
                root._isInternalActive = true;
            }

            function onOpenWidget(id) {
                if (root.widgetId === "" || id !== root.widgetId)
                    return ;

                if (root._isInternalActive)
                    return ;

                if (AppState.islandClosing)
                    // Loading a heavy QML window while the island collapses makes
                    // the close animation stutter. Open it once the animation ends.
                    root._pendingOpen = true;
                else
                    root._isInternalActive = true;
            }

            function onIslandClosingChanged() {
                if (AppState.islandClosing || !root._pendingOpen)
                    return ;

                root._pendingOpen = false;
                root._isInternalActive = true;
            }

            target: AppState
            enabled: root.enabled && !root.exclusive && root.shouldLoadWindow
        }

        Loader {
            id: loader

            anchors.fill: parent
            active: false
            sourceComponent: root.sourceComponent
            onStatusChanged: {
                if (status === Loader.Ready && root._isActive && item)
                    item.isOpen = true;

            }

            Connections {
                function onFullyClosed() {
                    loader.active = false;
                    root._isClosing = false;
                    if (!root.exclusive)
                        root._isInternalActive = false;

                    AppState.closeWidget(root.widgetId);
                }

                target: loader.item
                ignoreUnknownSignals: true
            }

        }

        SocketServer {
            id: server

            path: root.widgetId !== "" ? (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/eclipse-widget-" + root.widgetId : ""
            active: false

            handler: Component {
                Socket {
                    onConnectedChanged: {
                        if (connected) {
                            AppState.toggleWidget(root.widgetId);
                            Qt.callLater(() => {
                                connected = false;
                            });
                        }
                    }
                }

            }

        }
    }

    component NotificationService: Item {
        id: root

        property alias server: notificationServer
        property alias activeList: activeListModel
        property alias historyList: historyListModel
        property bool dndEnabled: false
        property int unreadCount: historyListModel.count
        property var notificationObjects: ({
        })
        property var notificationGroups: ({
        })
        property var groupRepresentationIds: ({
        })

        function pruneActiveNotifications() {
            let maxCount = 1;
            while (activeListModel.count > maxCount) {
                let oldItem = activeListModel.get(maxCount);
                if (oldItem && oldItem.notifData)
                    oldItem.notifData.popup = false;

                activeListModel.remove(maxCount);
            }
        }

        function pruneForIslandMode() {
            pruneActiveNotifications();
        }

        function notify(summary, body, icon = "", appName = "System", urgency = NotificationUrgency.Normal) {
            let timestamp = new Date().getTime();
            let nd = notificationDataComponent.createObject(root, {
                "notificationId": timestamp.toString(),
                "summary": summary,
                "body": body,
                "appName": appName,
                "appIcon": icon,
                "urgency": urgency,
                "timestamp": timestamp,
                "isDnd": root.dndEnabled
            });
            notificationObjects[timestamp] = nd;
            historyListModel.insert(0, {
                "id": timestamp,
                "notifData": nd
            });
            if (!dndEnabled) {
                activeListModel.insert(0, {
                    "id": timestamp,
                    "notifData": nd
                });
                pruneActiveNotifications();
            }
        }

        function dismissNotification(id) {
            let nd = notificationObjects[id];
            if (nd)
                nd.close();

            removeNotification(id);
        }

        function getGroupKey(notification) {
            let appsToGroup = ["whatsapp", "telegram", "discord", "slack"];
            let app = (notification.appName || "").toLowerCase();
            for (let i = 0; i < appsToGroup.length; i++) {
                if (app.includes(appsToGroup[i]))
                    return appsToGroup[i];

            }
            return "";
        }

        function copyObject(obj) {
            let copy = {
            };
            for (let k in obj) {
                copy[k] = obj[k];
            }
            return copy;
        }

        function removeNotification(id) {
            for (let groupKey in groupRepresentationIds) {
                if (groupRepresentationIds[groupKey] == id) {
                    let groups = copyObject(notificationGroups);
                    groups[groupKey] = [];
                    notificationGroups = groups;
                    let reps = copyObject(groupRepresentationIds);
                    delete reps[groupKey];
                    groupRepresentationIds = reps;
                    break;
                }
            }
            if (notificationObjects[id]) {
                notificationObjects[id].destroy(1000);
                delete notificationObjects[id];
            }
            for (var i = 0; i < activeListModel.count; i++) {
                if (activeListModel.get(i).id == id) {
                    activeListModel.remove(i);
                    break;
                }
            }
            for (var j = 0; j < historyListModel.count; j++) {
                if (historyListModel.get(j).id == id) {
                    historyListModel.remove(j);
                    break;
                }
            }
        }

        function removeNotifications(ids) {
            if (!ids)
                return ;

            for (let i = 0; i < ids.length; i++) {
                if (ids[i])
                    removeNotification(ids[i]);

            }
        }

        function clearHistory() {
            notificationGroups = {
            };
            groupRepresentationIds = {
            };
            for (let id in notificationObjects) {
                notificationObjects[id].destroy();
            }
            notificationObjects = {
            };
            historyListModel.clear();
            activeListModel.clear();
        }

        function removeHistoryItem(index) {
            if (index >= 0 && index < historyListModel.count) {
                let id = historyListModel.get(index).id;
                removeNotification(id);
            }
        }

        function handleNotificationUpdate(notification) {
            let groupKey = getGroupKey(notification);
            if (!groupKey) {
                root.updateNotificationData(notification);
                return ;
            }
            let groups = copyObject(notificationGroups);
            if (!groups[groupKey])
                groups[groupKey] = [];

            let msgIndex = -1;
            for (let i = 0; i < groups[groupKey].length; i++) {
                if (groups[groupKey][i].id == notification.id) {
                    msgIndex = i;
                    break;
                }
            }
            let msgData = {
                "id": notification.id,
                "summary": notification.summary ? notification.summary : "",
                "body": notification.body ? notification.body : "",
                "timestamp": new Date().getTime()
            };
            if (msgIndex >= 0)
                groups[groupKey][msgIndex] = msgData;
            else
                groups[groupKey].push(msgData);
            notificationGroups = groups;
            let reps = copyObject(groupRepresentationIds);
            let repId = reps[groupKey];
            if (!repId || repId == notification.id) {
                reps[groupKey] = notification.id;
                groupRepresentationIds = reps;
                root.updateNotificationData(notification);
            } else {
                if (!notification.alreadyDismissed) {
                    notification.alreadyDismissed = true;
                    notification.dismiss();
                }
                let repData = notificationObjects[repId];
                if (repData) {
                    let displayNames = {
                        "whatsapp": "WhatsApp",
                        "telegram": "Telegram",
                        "discord": "Discord",
                        "slack": "Slack"
                    };
                    let displayName = displayNames[groupKey] || repData.appName;
                    let combinedBody = groups[groupKey].map((m) => {
                        return (m.summary ? m.summary + ": " : "") + m.body;
                    }).join("\n");
                    let combinedSummary = displayName + " (" + groups[groupKey].length + ")";
                    repData.summary = combinedSummary;
                    repData.body = combinedBody;
                    repData.appName = displayName;
                    repData.timestamp = new Date().getTime();
                    let historyIndex = -1;
                    for (let i = 0; i < historyListModel.count; i++) {
                        if (historyListModel.get(i).id == repId) {
                            historyIndex = i;
                            break;
                        }
                    }
                    if (historyIndex > 0)
                        historyListModel.move(historyIndex, 0, 1);

                    if (!dndEnabled) {
                        let activeIndex = -1;
                        for (let i = 0; i < activeListModel.count; i++) {
                            if (activeListModel.get(i).id == repId) {
                                activeIndex = i;
                                break;
                            }
                        }
                        repData.popup = true;
                        repData.startProgress();
                        if (activeIndex > 0)
                            activeListModel.move(activeIndex, 0, 1);
                        else if (activeIndex === -1)
                            activeListModel.insert(0, {
                            "id": repId,
                            "notifData": repData
                        });
                        pruneActiveNotifications();
                    }
                }
            }
        }

        function updateNotificationData(notification) {
            let nd = notificationObjects[notification.id];
            if (!nd) {
                nd = notificationDataComponent.createObject(root, {
                    "notification": notification,
                    "isDnd": root.dndEnabled
                });
                notificationObjects[notification.id] = nd;
            } else {
                if (nd.notification !== notification) {
                    nd.notification = notification;
                    nd.summary = notification.summary;
                    nd.body = notification.body;
                    nd.appIcon = notification.appIcon;
                    nd.appName = notification.appName;
                    nd.image = notification.image;
                    nd.urgency = notification.urgency;
                }
                if ((!nd.isDnd || nd.urgency === 2) && !nd.closed) {
                    nd.popup = true;
                    nd.startProgress();
                }
            }
            if (!nd.isTransient) {
                let historyUpdated = false;
                for (let i = 0; i < historyListModel.count; i++) {
                    if (historyListModel.get(i).id == notification.id) {
                        if (i > 0)
                            historyListModel.move(i, 0, 1);

                        historyUpdated = true;
                        break;
                    }
                }
                if (!historyUpdated)
                    historyListModel.insert(0, {
                    "id": notification.id,
                    "notifData": nd
                });

            }
            if ((!dndEnabled || nd.urgency === 2) && nd.popup) {
                let activeUpdated = false;
                for (let i = 0; i < activeListModel.count; i++) {
                    if (activeListModel.get(i).id == notification.id) {
                        if (i > 0)
                            activeListModel.move(i, 0, 1);

                        activeUpdated = true;
                        break;
                    }
                }
                if (!activeUpdated)
                    activeListModel.insert(0, {
                    "id": notification.id,
                    "notifData": nd
                });

                pruneActiveNotifications();
            }
            while (historyListModel.count > 50)removeHistoryItem(historyListModel.count - 1)
        }

        onDndEnabledChanged: {
            for (let id in notificationObjects) {
                notificationObjects[id].isDnd = root.dndEnabled;
                if (root.dndEnabled && notificationObjects[id].urgency !== 2)
                    notificationObjects[id].popup = false;

            }
            if (root.dndEnabled) {
                for (let i = activeListModel.count - 1; i >= 0; i--) {
                    if (activeListModel.get(i).notifData.urgency !== 2)
                        activeListModel.remove(i);

                }
            }
        }

        Component {
            id: notificationDataComponent

            NotificationData {
            }

        }

        Connections {
            function onGameModeActiveChanged() {
                if (DisplayProfileService.gameModeActive)
                    root.dndEnabled = true;
                else
                    root.dndEnabled = false;
            }

            target: DisplayProfileService
        }

        Connections {
            function onBarIslandModeChanged() {
                root.pruneActiveNotifications();
            }

            target: SettingsService
        }

        Connections {
            property int _prevLevel: -1

            function onBatteryLevelChanged() {
                let status = SystemInfoService.batteryStatus;
                let level = SystemInfoService.batteryLevel;
                if (!SystemInfoService.hasBattery || level <= 0 || level === _prevLevel)
                    return ;

                if (_prevLevel !== -1 && status === "Discharging") {
                    let threshold = 0;
                    if (level <= 5 && _prevLevel > 5)
                        threshold = 5;
                    else if (level <= 10 && _prevLevel > 10)
                        threshold = 10;
                    else if (level <= 20 && _prevLevel > 20)
                        threshold = 20;
                    if (threshold > 0) {
                        OsdService.displayMessage("Low Battery", level + "%", "warning", false);
                        if (threshold <= 10)
                            root.notify("Low Battery", "Battery level: " + level + "%", "warning", "System", NotificationUrgency.Critical);

                    }
                }
                _prevLevel = level;
            }

            target: SystemInfoService
        }

        ListModel {
            id: activeListModel
        }

        ListModel {
            id: historyListModel
        }

        NotificationServer {
            id: notificationServer

            keepOnReload: false
            imageSupported: true
            actionsSupported: true
            onNotification: (notification) => {
                if (notification.tracked)
                    return ;

                // auchlinux: the desktop's scripts (hypr/scripts/audio/volume.sh,
                // brightness.sh, nightlight.sh) show a change as a notification
                // tagged for an OSD; here it goes to this shell's OSD, not to the
                // list. Volume and microphone it already shows from Pipewire.
                const osdTag = notification.hints["x-canonical-private-synchronous"] || "";
                if (osdTag === "volume" || osdTag === "microphone")
                    return ;

                if (osdTag === "brightness") {
                    OsdService.displayBrightness(notification.hints["value"]);
                    return ;
                }
                if (osdTag === "nightlight") {
                    OsdService.displayMessage("Night light", notification.body, "moon", true);
                    return ;
                }

                notification.tracked = true;
                notification.closed.connect((reason) => {
                    let nd = root.notificationObjects[notification.id];
                    if (nd && nd.notification !== notification)
                        return ;

                    if (nd)
                        nd.popup = false;

                });
                notification.summaryChanged.connect(() => {
                    root.handleNotificationUpdate(notification);
                });
                notification.bodyChanged.connect(() => {
                    root.handleNotificationUpdate(notification);
                });
                root.handleNotificationUpdate(notification);
            }
        }
    }

    component NotificationData: QtObject {
        id: root

        property Notification notification
        property string notificationId
        property string summary: ""
        property string body: ""
        property string appName: "System"
        property string appIcon: ""
        property string image: ""
        property int urgency: NotificationUrgency.Normal
        property double timestamp: new Date().getTime()
        property bool popup: true
        property bool isDnd: false
        property bool closed: false
        property bool isTransient: summary === "Volume" || summary === "Brightness" || summary === "Microphone" || summary === "Power Menu" || body.includes("Taking shot in")
        property real progress: 1
        property var locks: ({
        })
        readonly property bool isLocked: Object.keys(locks).length > 0
        readonly property bool isObscured: {
            let isIslandHostPopup = AppState.isWidgetOpen("dashboard") || AppState.isWidgetOpen("controlCenter") || AppState.isWidgetOpen("music") || AppState.isWidgetOpen("launcher") || AppState.isWidgetOpen("clipboard") || AppState.isWidgetOpen("wallpaper");
            if (SettingsService.barIslandMode)
                return isIslandHostPopup || AppState.isIslandOpen;

            if (SettingsService.barConvexMode)
                return AppState.isWidgetOpen("music") || AppState.isConvexOpen;

            return false;
        }
        property NumberAnimation progressAnim

        progressAnim: NumberAnimation {
            target: root
            property: "progress"
            from: 1
            to: 0
            duration: {
                if (root.summary === "Power Menu")
                    return 10000;

                if (root.summary === "Volume" || root.summary === "Brightness" || root.summary === "Microphone")
                    return 1500;

                return 5000;
            }
            onFinished: {
                if (!root.isLocked)
                    root.popup = false;

            }
        }

        readonly property Connections
        conn: Connections {
            function onClosed() {
                root.close();
            }

            function onSummaryChanged() {
                root.summary = root.notification.summary;
                root.startProgress();
            }

            function onBodyChanged() {
                root.body = root.notification.body;
                root.startProgress();
            }

            function onAppIconChanged() {
                root.appIcon = root.notification.appIcon;
            }

            function onAppNameChanged() {
                root.appName = root.notification.appName;
            }

            function onImageChanged() {
                root.image = root.notification.image;
            }

            function onUrgencyChanged() {
                root.urgency = root.notification.urgency;
                root.startProgress();
            }

            target: root.notification
        }

        function startProgress() {
            if (popup && (!isDnd || urgency === 2) && !closed && urgency !== 2 && !isObscured && !isLocked) {
                progress = 1;
                progressAnim.restart();
            }
        }

        function lock(item) {
            let key = typeof item === "string" ? item : "default";
            let newLocks = Object.assign({
            }, locks);
            newLocks[key] = true;
            locks = newLocks;
            if (progressAnim.running)
                progressAnim.pause();

        }

        function unlock(item) {
            let key = typeof item === "string" ? item : "default";
            let newLocks = Object.assign({
            }, locks);
            delete newLocks[key];
            locks = newLocks;
            if (Object.keys(newLocks).length === 0 && popup && !root.closed && urgency !== 2 && !isObscured) {
                if (progressAnim.paused)
                    progressAnim.resume();
                else if (!progressAnim.running && progress > 0)
                    progressAnim.restart();
            }
        }

        function close() {
            if (closed)
                return ;

            closed = true;
            popup = false;
            locks = ({
            });
            progressAnim.stop();
            if (notification)
                notification.dismiss();

        }

        onIsObscuredChanged: {
            if (!isObscured) {
                startProgress();
            } else {
                if (progressAnim.running) {
                    progressAnim.stop();
                    progress = 1;
                }
            }
        }
        Component.onCompleted: {
            if (notification) {
                notificationId = notification.id;
                summary = notification.summary;
                body = notification.body;
                appIcon = notification.appIcon;
                appName = notification.appName;
                image = notification.image;
                urgency = notification.urgency;
            }
            startProgress();
        }
    }
}
