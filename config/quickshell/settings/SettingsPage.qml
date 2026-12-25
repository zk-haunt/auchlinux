import QtQuick
import qs.common
import qs.widgets

// A Settings page: title, a jump button per section (when more than one; the
// one in view lit), then the sections, scrolling.
Flickable {
    id: root

    property string title
    // a line about the page; not shown (the section buttons say it)
    property string subtitle
    default property alias sections: body.data

    // the content column: capped width on a panel, centred (as end-4's)
    readonly property real columnWidth: Look.panel ? Math.min(width - 64, 760) : width - 64
    readonly property real columnX: Math.round((width - columnWidth) / 2)

    // its sections with a heading, in order (Section.qml), for the buttons
    readonly property var jumps: {
        const out = [];
        const list = body.children;
        for (let i = 0; i < list.length; i++)
            if (list[i].settingsSection === true && list[i].title !== "")
                out.push(list[i]);
        return out;
    }
    // the section at the top of the view now (under the pinned buttons)
    readonly property Item here: {
        const line = contentY + (jumpBar.pinned ? jumpBar.height + 24 : 60);
        let at = null;
        for (const s of jumps)
            if (s.visible && body.y + s.y <= line)
                at = s;
        return at ?? jumps.find(s => s.visible) ?? null;
    }

    // height the pinned buttons cover (search keeps a found row below it)
    readonly property real pinnedHeight: jumpBar.visible ? jumpBar.height : 0

    // glide so the section's heading sits just under the pinned buttons
    function goTo(section) {
        const under = jumpBar.visible ? jumpBar.height + 16 : 16;
        wheel.scrollTo(body.y + section.y - under, wheel.jumpHalfLife);
    }

    contentWidth: width
    // to the sections' end and 32 more: the page's bottom margin, as at its sides
    contentHeight: body.y + body.implicitHeight + 32
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: header

        x: root.columnX
        y: Look.panel ? 22 : 28
        width: root.columnWidth
        spacing: 4

        // pacman: dot-matrix capitals; on a panel the title sits above it
        // (SettingsApp.qml); mac: after the toolbar's back/forward
        Label {
            visible: !Look.panel
            leftPadding: Look.mac ? 56 : 0
            text: Look.pacman ? root.title.toUpperCase() : root.title
            font.family: Look.pacman ? "Doto" : Theme.font
            font.pixelSize: Theme.settings.title.size
            font.weight: Theme.settings.title.weight
            font.variableAxes: Look.pacman ? ({ "ROND": 100, "wght": 900 }) : ({})
            color: Look.text
        }

        // room for the buttons (jumpBar, below), where they rest
        Item {
            id: jumpSpace
            width: parent.width
            height: jumpBar.visible ? jumpFlow.implicitHeight + 8 : 0
        }
    }

    // the section buttons, pinned at the top while scrolling
    Rectangle {
        id: jumpBar

        readonly property real rest: header.y + jumpSpace.y - 2
        readonly property bool pinned: root.contentY > rest

        x: root.columnX - 12
        y: Math.max(rest, root.contentY)
        z: 5
        width: root.columnWidth + 24
        height: jumpFlow.implicitHeight + 16
        visible: root.jumps.filter(s => s.visible).length > 1
        radius: Look.mac ? 10 : Theme.r(18)
        color: pinned ? (Look.panel ? Look.panelFill : Look.windowFill) : "transparent"
        border.width: pinned ? 1 : 0
        border.color: Look.cardBorder

        Flow {
            id: jumpFlow

            x: 12
            y: 8
            width: parent.width - 24
            spacing: 6

            Repeater {
                model: root.jumps

                Rectangle {
                    id: jump

                    required property Item modelData
                    readonly property bool lit: root.here === modelData

                    visible: modelData.visible
                    width: jumpLabel.implicitWidth + 24
                    height: 28
                    radius: Look.mac ? 7 : Theme.pill(height)
                    color: lit ? Theme.withAlpha(Look.accent, 0.18) : jumpMouse.containsMouse ? Theme.tileFillHigh : Theme.tileFill
                    border.width: Look.pacman || lit ? 1 : 0
                    border.color: lit ? Theme.withAlpha(Look.accent, 0.6) : Look.cardBorder

                    Behavior on color {
                        ColorAnimation { duration: Theme.fast }
                    }

                    Label {
                        id: jumpLabel
                        anchors.centerIn: parent
                        text: jump.modelData.title
                        font.pixelSize: 12
                        font.weight: jump.lit ? Font.DemiBold : Font.Medium
                        color: jump.lit ? Look.accent : Look.text
                    }

                    MouseArea {
                        id: jumpMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.goTo(jump.modelData)
                    }
                }
            }
        }
    }

    Column {
        id: body

        x: root.columnX
        y: header.y + header.height + (header.height > 0 ? 24 : 0)
        width: root.columnWidth
        spacing: 22
    }

    // thin scroll bar, clear of a panel's corners
    Rectangle {
        readonly property real inset: Look.panel ? 20 : 4

        x: root.width - 7
        y: root.contentY + inset + root.visibleArea.yPosition * root.height
        width: 3
        height: Math.max(24, root.visibleArea.heightRatio * root.height - 2 * inset)
        radius: 2
        color: Theme.withAlpha(Theme.text, 0.25)
        visible: root.contentHeight > root.height
    }

    // wheel, touchpad and keys (Ctrl+Home/End, Page Up/Down) glide alike
    readonly property alias scroll: wheel

    SmoothWheel {
        id: wheel

        flickable: root
    }
}
