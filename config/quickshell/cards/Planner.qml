import QtQuick
import Quickshell
import qs.common
import qs.timer
import qs.widgets
import Quickshell.Io

// Clock card (after end-4's sidebar): tabs Timeworld, Timer, Calendar,
// Updates, To Do. The clock opens Calendar, the bar's To Do button To Do,
// the timer pill Timer (routes in Style.qml). Bus.cardPage tracks the tab,
// so clicking the lit button again closes.
Column {
    id: root

    property string page: "calendar"
    readonly property var pages: [
        { id: "timeworld", icon: "\u{F01E7}", label: "Timeworld" },
        { id: "timer", icon: "\u{F0954}", label: "Timer" },
        { id: "calendar", icon: "\u{F0E17}", label: "Calendar" },
        { id: "updates", icon: "\u{F06B0}", label: "Updates" },
        { id: "todo", icon: "\u{F0E1E}", label: "To Do" }
    ]

    spacing: 14

    // open on a tab; "todo-add" = To Do with the new-item line open; no tab:
    // stay on the last
    function follow() {
        if (Bus.card !== "calendar")
            return;
        if (Bus.cardPage === "todo-add") {
            Bus.cardPage = "todo";
            Qt.callLater(() => page.item?.startAdding?.());
        } else if (root.pages.some(p => p.id === Bus.cardPage)) {
            root.page = Bus.cardPage;
        } else {
            Bus.cardPage = root.page;
        }
    }

    // created already open (on demand): run the opening work
    Component.onCompleted: follow()

    Connections {
        target: Bus
        function onCardChanged() { root.follow(); }
        function onCardPageChanged() { root.follow(); }
    }

    // ── The tabs, across the top ──────────────────────────────────────────
    Rectangle {
        id: tabs

        readonly property real tabWidth: width / root.pages.length

        width: pageArea.width
        height: 40
        radius: Theme.cr(height / 2)
        color: Theme.tileFill
        border.width: Theme.tileEdge
        border.color: Theme.tileEdgeColor

        // the pill behind the tab showing, sliding to the one picked
        Rectangle {
            x: root.pages.findIndex(p => p.id === root.page) * tabs.tabWidth + 3
            y: 3
            width: tabs.tabWidth - 6
            height: parent.height - 6
            radius: Theme.cr(height / 2)
            color: Theme.secondaryContainer
            Behavior on x {
                NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
            }
        }

        Row {
            anchors.fill: parent

            Repeater {
                model: root.pages

                Item {
                    id: tab

                    required property var modelData
                    readonly property bool current: root.page === modelData.id

                    width: tabs.tabWidth
                    height: tabs.height

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: Theme.cr(height / 2)
                        color: Theme.hoverLayer
                        visible: tabArea.containsMouse && !tab.current
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 8

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tab.modelData.icon
                            font.pixelSize: 16
                            color: tab.current ? Theme.secondaryContainerContent : Theme.textMuted
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tab.modelData.label
                            color: tab.current ? Theme.secondaryContainerContent : Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: tabArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Bus.cardPage = tab.modelData.id
                    }
                }
            }
        }
    }

    // ── The page ──────────────────────────────────────────────────────────
    Item {
        id: pageArea

        // as wide as the calendar page (571), so tabs don't resize the card
        width: Prefs.weatherDetails ? 571 : 520
        height: page.item ? page.item.implicitHeight : 0

        Loader {
            id: page

            width: parent.width
            sourceComponent: ({ todo: todo, timer: timer, timeworld: timeworld, updates: updates })[root.page] ?? calendar
        }
    }

    Component {
        id: timeworld
        TimeworldPage {}
    }

    Component {
        id: calendar
        WeatherCalendar {}
    }

    Component {
        id: updates
        UpdatesPage {}
    }

    Component {
        id: todo
        TodoList {}
    }

    Component {
        id: timer
        TimerRing {}
    }

    // Planner's Updates tab: updates.sh's cache (~/.cache/auch/updates), so it
    // never waits on a mirror: counts, last upgrade, and tabbed lists. Update now
    // runs the upgrade in a terminal; Check again queries now.
    component UpdatesPage: Item {
        id: root

        readonly property string cache: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/auch/updates/"
        property string tab: "pacman"
        property string summary: ""
        property bool checking: false

        readonly property var pacman: lines(pacmanFile.text())
        readonly property var aur: lines(aurFile.text())
        readonly property var flatpak: lines(flatpakFile.text())
        readonly property var advisories: lines(advisoriesFile.text())
        readonly property int total: pacman.length + aur.length + flatpak.length
        readonly property var shown: tab === "pacman" ? pacman : tab === "aur" ? aur : tab === "flatpak" ? flatpak : advisories
        // pacman and AUR rows are both "name old -> new"
        readonly property bool packageTab: tab === "pacman" || tab === "aur"

        implicitHeight: 380

        Component.onCompleted: status.running = true

        function lines(text) {
            return String(text ?? "").split("\n").filter(l => l.trim() !== "");
        }

        function reload() {
            pacmanFile.reload();
            aurFile.reload();
            flatpakFile.reload();
            advisoriesFile.reload();
            status.running = true;
        }

        // summary; re-checks in the background when stale or after installs
        Process {
            id: status
            command: [Paths.script("system/updates.sh"), "--status"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        root.summary = JSON.parse(text.trim().split("\n").pop()).summary ?? "";
                    } catch (e) {
                        root.summary = "";
                    }
                }
            }
        }

        Process {
            id: check
            command: [Paths.script("system/updates.sh"), "refresh", "force"]
            onExited: {
                root.checking = false;
                root.reload();
            }
        }

        FileView {
            id: pacmanFile
            path: root.cache + "pacman"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
        }

        FileView {
            id: aurFile
            path: root.cache + "aur"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
        }

        FileView {
            id: flatpakFile
            path: root.cache + "flatpak"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
        }

        FileView {
            id: advisoriesFile
            path: root.cache + "advisories"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
        }

        // ── How many, and since when ──────────────────────────────────────────
        Column {
            id: head

            width: parent.width
            spacing: 2

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.checking ? "Checking…" : root.total === 0 ? "Up to date" : root.total === 1 ? "1 update" : root.total + " updates"
                font.pixelSize: 30
                font.weight: Font.Normal
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.summary.split(" · ").filter(s => !/updates?$/.test(s)).join(" · ")
                font.pixelSize: 14
                color: Theme.textMuted
            }
        }

        // ── Packages | AUR | Flatpak | Security ───────────────────────────────
        Row {
            id: tabs

            anchors.top: head.bottom
            anchors.topMargin: 10
            width: parent.width

            Repeater {
                model: [["pacman", "\u{F03D7}", "Packages", root.pacman.length], ["aur", "\u{F08C7}", "AUR", root.aur.length], ["flatpak", "\u{F003B}", "Flatpak", root.flatpak.length], ["security", "\u{F0483}", "Security", root.advisories.length]]

                Item {
                    id: tabItem

                    required property var modelData
                    readonly property bool current: root.tab === modelData[0]

                    width: parent.width / 4
                    height: 40

                    Row {
                        anchors.centerIn: parent
                        spacing: 8

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tabItem.modelData[1]
                            font.pixelSize: 16
                            color: tabItem.current ? Theme.primary : Theme.textMuted
                        }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tabItem.modelData[2] + (tabItem.modelData[3] ? "  " + tabItem.modelData[3] : "")
                            color: tabItem.current ? Theme.primary : Theme.textMuted
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: tabItem.current ? parent.width * 0.7 : 0
                        height: 3
                        radius: Theme.cr(1.5)
                        color: Theme.primary
                        Behavior on width {
                            NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.tab = tabItem.modelData[0]
                    }
                }
            }
        }

        // ── The list ──────────────────────────────────────────────────────────
        ListView {
            id: list

            anchors.top: tabs.bottom
            anchors.topMargin: 10
            anchors.bottom: buttons.top
            anchors.bottomMargin: 10
            width: parent.width
            clip: true
            spacing: 4
            model: root.shown

            // "name old -> new"; Flatpak: app id; Security: arch-audit's line
            delegate: Rectangle {
                id: row

                required property string modelData
                readonly property var parts: root.packageTab ? modelData.split(/\s+/) : []

                width: list.width
                height: 44
                radius: Theme.r(12)
                color: Theme.tileFill

                Label {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.packageTab ? parent.width * 0.45 : parent.width - 28
                    text: root.packageTab ? row.parts[0] : row.modelData
                    elide: Text.ElideRight
                }

                Label {
                    visible: root.packageTab
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.5 - 14
                    horizontalAlignment: Text.AlignRight
                    text: row.parts.length >= 4 ? row.parts[1] + "  →  " + row.parts[3] : ""
                    elide: Text.ElideLeft
                    font.pixelSize: Theme.smallSize
                    color: Theme.textMuted
                }
            }

            Label {
                anchors.centerIn: parent
                visible: list.count === 0
                text: root.tab === "pacman" ? "No package updates" : root.tab === "aur" ? "No AUR updates" : root.tab === "flatpak" ? "No Flatpak updates" : "No security fixes waiting"
                color: Theme.textMuted
            }

            SmoothWheel {
                flickable: list
            }
        }

        // ── Update now, Check again ───────────────────────────────────────────
        Row {
            id: buttons

            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10

            Rectangle {
                width: updateLabel.implicitWidth + 44
                height: 42
                radius: Theme.pill(height)
                color: Theme.primaryContainer
                opacity: root.total > 0 ? 1 : 0.5

                Label {
                    id: updateLabel
                    anchors.centerIn: parent
                    text: "Update now"
                    color: Theme.primaryContainerContent
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.total > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Bus.card = "";
                        Run.app([Paths.script("system/updates.sh"), "upgrade"]);
                    }
                }
            }

            Rectangle {
                width: checkLabel.implicitWidth + 36
                height: 42
                radius: Theme.pill(height)
                color: checkArea.containsMouse ? Theme.tileFillHigh : "transparent"

                Label {
                    id: checkLabel
                    anchors.centerIn: parent
                    text: root.checking ? "Checking…" : "Check again"
                    color: Theme.textMuted
                }

                MouseArea {
                    id: checkArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !root.checking
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.checking = true;
                        check.running = true;
                    }
                }
            }
        }
    }
}
