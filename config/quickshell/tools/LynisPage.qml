import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// The Tools card's Lynis page (services/Tools.qml): hardening index ring, history over audits, warnings and suggestions of the last one.
// A row opens lynis's explanation in a pager; buttons run an audit (needs sudo, so a terminal) or read the report.
// lynis-menu.sh --json gives the lot from the cache without a password.
Column {
    id: root

    // lynis-menu.sh --json: installed, version, have, when, score, ago,
    // newReport, history [{when, score}], warnings and suggestions [{id, text}]
    property var info: ({})
    // "warnings" or "suggestions": which list shows
    property string tab: "warnings"
    property bool expanded: false
    property bool confirmAudit: false
    property string copied: ""

    readonly property bool live: visible && Bus.showing("hub")
    readonly property bool installed: info.installed ?? true
    readonly property bool have: info.have ?? false
    readonly property real score: Number(info.score) || 0
    readonly property var history: (info.history ?? []).filter(h => h.score !== null)
    readonly property var warnings: info.warnings ?? []
    readonly property var suggestions: info.suggestions ?? []
    readonly property var shown: tab === "warnings" ? warnings : suggestions
    readonly property int collapsedRows: 4
    readonly property int maxRows: 7
    // the audit before the last one, for "up 4 since"
    readonly property real before: history.length > 1 ? history[history.length - 2].score : -1

    // The ring's colour and the word for the score.
    readonly property color tone: !have ? Theme.textMuted : score >= 75 ? Theme.success : score >= 55 ? Theme.warning : Theme.error
    readonly property string verdict: !have ? "No audit read yet" : score >= 80 ? "Well hardened" : score >= 65 ? "Decent" : score >= 50 ? "Needs work" : "Weak"

    signal back

    spacing: 12

    // How long ago, in the menu's words.
    function ago(secs) {
        if (secs < 90)
            return "just now";
        if (secs < 3600)
            return Math.floor(secs / 60) + " min ago";
        if (secs < 86400)
            return Math.floor(secs / 3600) + " h ago";
        if (secs < 172800)
            return "1 day ago";
        return Math.floor(secs / 86400) + " days ago";
    }

    function copy(text) {
        Quickshell.clipboardText = text;
        root.copied = text;
        copiedTimer.restart();
    }

    // ── Reading ───────────────────────────────────────────────────────────
    Process {
        id: state
        command: [Paths.script("security/lynis-menu.sh"), "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 10000
        running: root.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!state.running) state.running = true
    }

    onLiveChanged: if (!live) {
        confirmAudit = false;
        expanded = false;
    }

    onTabChanged: expanded = false

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copied = ""
    }

    // The buttons' scripts: each opens a terminal or pager and prints one JSON line.
    Process {
        id: auditJob
        command: [Paths.script("security/lynis-menu.sh"), "audit"]
    }

    Process {
        id: readJob
        command: [Paths.script("security/lynis-menu.sh"), "read"]
    }

    Process {
        id: installJob
        command: [Paths.script("security/lynis-menu.sh"), "install"]
    }

    Process {
        id: explainJob

        property string id: ""

        command: [Paths.script("security/lynis-menu.sh"), "explain", id]
    }

    // ── Header ────────────────────────────────────────────────────────────
    Item {
        width: parent.width
        height: 30

        BarButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\u{F0141}"
            text: "Lynis"
            onClicked: root.back()
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: root.installed ? root.tone : Theme.error
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: !root.installed ? "Not installed" : root.have ? "Index " + Math.round(root.score) : "No audit yet"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.installed ? root.tone : Theme.error
            }
        }
    }

    // ── The score ─────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: 104
        radius: 20
        color: Theme.tileFill

        Item {
            id: ring

            x: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 72
            height: 72

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: Theme.withAlpha(Theme.text, 0.1)
                    strokeWidth: 8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ring.width / 2
                        centerY: ring.height / 2
                        radiusX: ring.width / 2 - 5
                        radiusY: ring.height / 2 - 5
                        startAngle: -90
                        sweepAngle: 359.9
                    }
                }

                ShapePath {
                    strokeColor: root.tone
                    strokeWidth: 8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ring.width / 2
                        centerY: ring.height / 2
                        radiusX: ring.width / 2 - 5
                        radiusY: ring.height / 2 - 5
                        startAngle: -90
                        sweepAngle: root.have ? Math.max(1, 3.6 * root.score) : 0

                        Behavior on sweepAngle {
                            NumberAnimation {
                                duration: 500
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }

            Label {
                anchors.centerIn: parent
                text: root.have ? Math.round(root.score) : "\u2013"
                font.pixelSize: 24
                font.weight: Font.Bold
            }
        }

        Column {
            anchors.left: ring.right
            anchors.leftMargin: 16
            anchors.right: delta.visible ? delta.left : parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Label {
                width: parent.width
                text: !root.installed ? "Lynis isn't installed" : root.verdict
                elide: Text.ElideRight
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Label {
                width: parent.width
                text: !root.installed ? "It audits this system's security settings"
                    : !root.have ? (root.info.newReport ? "A report exists: read it to see the score" : "Run an audit: about 3 minutes")
                    : "Hardening index out of 100 · audited " + root.ago(root.info.ago ?? 0)
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Label {
                width: parent.width
                visible: root.installed && !!root.info.version
                text: "Lynis " + (root.info.version ?? "").replace(/-\d+$/, "")
                elide: Text.ElideRight
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.textMuted
            }
        }

        Rectangle {
            id: delta

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            visible: root.have && root.before >= 0
            width: deltaRow.implicitWidth + 22
            height: 32
            radius: 16
            color: Theme.withAlpha(root.score >= root.before ? Theme.success : Theme.error, 0.16)

            Row {
                id: deltaRow

                anchors.centerIn: parent
                spacing: 5

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.score >= root.before ? "\u{F0143}" : "\u{F0140}"
                    font.pixelSize: 13
                    color: root.score >= root.before ? Theme.success : Theme.error
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.abs(Math.round(root.score - root.before))
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
            }
        }
    }

    // ── History ───────────────────────────────────────────────────────────
    // Each audit read here, left to right, scaled between the lowest and highest index; the last point is the ring's.
    Rectangle {
        width: parent.width
        height: 78
        radius: 18
        color: Theme.tileFill
        visible: root.history.length > 1 && !root.expanded

        Label {
            x: 16
            y: 11
            text: "History"
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 1
            font.capitalization: Font.AllUppercase
            color: Theme.textMuted
        }

        Label {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 10
            text: root.history.length > 1 ? Math.round(root.history[0].score) + " → " + Math.round(root.score) + " over " + root.history.length + " audits" : ""
            font.pixelSize: 11
            font.weight: Font.Bold
        }

        Item {
            id: chart

            readonly property real low: root.history.reduce((m, h) => Math.min(m, h.score), 100) - 8
            readonly property real high: root.history.reduce((m, h) => Math.max(m, h.score), 0) + 8

            function points() {
                const n = root.history.length, span = Math.max(1, high - low);
                return root.history.map((h, i) => Qt.point(4 + i * (width - 8) / Math.max(1, n - 1), height - 4 - (h.score - low) / span * (height - 8)));
            }

            x: 16
            y: 32
            width: parent.width - 32
            height: parent.height - 44

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: root.tone
                    strokeWidth: 2
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline {
                        path: chart.points()
                    }
                }
            }

            Repeater {
                model: chart.points()

                Rectangle {
                    required property var modelData
                    required property int index

                    x: modelData.x - width / 2
                    y: modelData.y - height / 2
                    width: index === root.history.length - 1 ? 9 : 6
                    height: width
                    radius: width / 2
                    color: root.tone
                }
            }
        }
    }

    // ── Warnings and suggestions ──────────────────────────────────────────
    Row {
        width: parent.width
        spacing: 8
        visible: root.have

        Repeater {
            model: [
                { key: "warnings", title: "Warnings", count: root.warnings.length, icon: "\u{F0026}", color: Theme.error },
                { key: "suggestions", title: "Suggestions", count: root.suggestions.length, icon: "\u{F02FD}", color: Theme.warning }
            ]

            Rectangle {
                id: countTile

                required property var modelData

                width: (root.width - 8) / 2
                height: 52
                radius: 16
                color: root.tab === modelData.key ? Theme.tileFillHigh : countMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                border.width: root.tab === modelData.key ? 1 : 0
                border.color: modelData.color

                Icon {
                    id: countIcon

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: countTile.modelData.icon
                    font.pixelSize: 18
                    color: countTile.modelData.count > 0 ? countTile.modelData.color : Theme.success
                }

                Column {
                    anchors.left: countIcon.right
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        text: countTile.modelData.count
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }

                    Label {
                        text: countTile.modelData.title
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        font.capitalization: Font.AllUppercase
                        color: Theme.textMuted
                    }
                }

                MouseArea {
                    id: countMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tab = countTile.modelData.key
                }
            }
        }
    }

    Column {
        width: parent.width
        spacing: 4
        visible: root.have

        Rectangle {
            width: parent.width
            height: 44
            radius: 14
            color: Theme.tileFill
            visible: root.shown.length === 0

            Label {
                anchors.centerIn: parent
                text: root.tab === "warnings" ? "No warnings in the last audit" : "No suggestions in the last audit"
                font.pixelSize: 12
                color: Theme.success
            }
        }

        Repeater {
            model: root.shown.slice(0, root.expanded ? root.maxRows : root.collapsedRows)

            Rectangle {
                id: row

                required property var modelData

                width: root.width
                height: 40
                radius: 14
                color: rowMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill

                Rectangle {
                    id: bar

                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 20
                    radius: 1.5
                    color: root.tab === "warnings" ? Theme.error : Theme.warning
                }

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: rowCopy.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Label {
                        width: parent.width
                        text: row.modelData.id
                        elide: Text.ElideRight
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        color: Theme.textMuted
                    }

                    Label {
                        width: parent.width
                        text: row.modelData.text
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        font.weight: Font.Normal
                    }
                }

                MouseArea {
                    id: rowMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        explainJob.id = row.modelData.id;
                        explainJob.running = true;
                    }
                }

                // Copies the line; a click anywhere else explains it.
                Item {
                    id: rowCopy

                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28

                    Icon {
                        anchors.centerIn: parent
                        text: root.copied === row.modelData.id + "  " + row.modelData.text ? "\u{F012C}" : "\u{F018F}"
                        font.pixelSize: 14
                        color: copyMouse.containsMouse ? Theme.text : Theme.textMuted
                    }

                    MouseArea {
                        id: copyMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copy(row.modelData.id + "  " + row.modelData.text)
                    }
                }
            }
        }

        Label {
            visible: root.shown.length > root.collapsedRows
            leftPadding: 4
            text: root.expanded
                ? (root.shown.length > root.maxRows ? "Showing " + root.maxRows + " of " + root.shown.length + " · tap to fold" : "Tap to fold")
                : "+" + (root.shown.length - root.collapsedRows) + " more"
            font.pixelSize: 11
            font.weight: Font.Bold
            color: Theme.primary

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expanded = !root.expanded
            }
        }

        Label {
            visible: root.shown.length > 0 && !root.expanded
            leftPadding: 4
            text: "Tap a line for Lynis's explanation (asks your password)"
            font.pixelSize: 10
            font.weight: Font.Normal
            color: Theme.textMuted
        }
    }

    // ── Actions ───────────────────────────────────────────────────────────
    Flow {
        width: parent.width
        spacing: 8

        BarButton {
            implicitHeight: 30
            visible: root.installed
            icon: "\u{F0483}"
            text: root.confirmAudit ? "Run it? About 3 minutes, asks your password" : root.have ? "Run an audit" : "Run the first audit"
            iconColor: root.confirmAudit ? Theme.warning : Theme.text
            textColor: root.confirmAudit ? Theme.warning : Theme.text
            onClicked: {
                if (root.confirmAudit) {
                    root.confirmAudit = false;
                    auditJob.running = true;
                } else {
                    root.confirmAudit = true;
                }
            }
        }

        BarButton {
            implicitHeight: 30
            visible: root.installed
            active: root.info.newReport ?? false
            icon: "\u{F0214}"
            text: root.info.newReport ? "Read the new report" : "Read the latest report"
            onClicked: readJob.running = true
        }

        BarButton {
            implicitHeight: 30
            visible: !root.installed
            icon: "\u{F01DA}"
            text: "Install Lynis"
            onClicked: installJob.running = true
        }
    }
}
