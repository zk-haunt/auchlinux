import QtQuick
import qs.common

// One group of the bar: a rounded, slightly see-through surface holding a
// row of controls (a column on a side bar). Controls are 8 px smaller across,
// so their shapes sit concentric; the grid centres them.
Item {
    id: root

    default property alias content: grid.data
    property alias spacing: grid.spacing
    property int padding: 4
    readonly property bool vertical: Theme.barVertical

    implicitWidth: vertical ? Theme.barHeight : grid.implicitWidth + padding * 2
    implicitHeight: vertical ? grid.implicitHeight + padding * 2 : Theme.barHeight

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
    }
    Behavior on implicitHeight {
        NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic }
    }

    // the chunky workflow: a solid edge under the island
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: -4
        visible: !Theme.barLines && !Theme.barTabs && Style.workflow === "chunky"
        radius: Math.min(width, height) / 2
        color: Qt.rgba(0.06, 0.06, 0.06, 0.88)
    }

    // none in the lines or tabs look: the bar's one surface is behind it
    Rectangle {
        anchors.fill: parent
        visible: !Theme.barLines && !Theme.barTabs
        radius: Math.min(width, height) / 2
        color: Theme.islandFill
        border.color: Theme.islandBorder
        border.width: 1
    }

    Grid {
        id: grid

        x: root.vertical ? (root.width - width) / 2 : root.padding
        y: root.vertical ? root.padding : (root.height - height) / 2
        // a column at the side, else a row (only this changes, so it never passes
        // through a 1 × 1 grid)
        columns: Theme.rowColumns(grid, root.vertical)
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        spacing: 2
    }
}
