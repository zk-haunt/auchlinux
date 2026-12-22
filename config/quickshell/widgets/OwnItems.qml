import QtQuick
import Quickshell
import qs.common
import qs.services

// Your own bar items (services/BarItems.qml) for one bar: a pill each with
// icon, text and an optional level bar. Left click runs its click command,
// right click re-runs it, hover shows its tooltip.
Row {
    id: root

    property real size: 13
    property color fill: Theme.withAlpha(Theme.text, 0.08)
    property real pillHeight: 24
    property real pillRadius: pillHeight / 2
    property color ink: Theme.text
    property color warn: Theme.error
    property string fontFamily: Theme.font

    spacing: 6
    visible: BarItems.items.length > 0

    Repeater {
        model: BarItems.items

        Rectangle {
            id: pill

            required property var modelData
            readonly property var out: BarItems.outputs[modelData.id] ?? null
            readonly property color tint: out?.alert ? root.warn : out?.colour ? out.colour : root.ink

            anchors.verticalCenter: parent.verticalCenter
            visible: out !== null && !out.hide && (out.text !== "" || out.icon !== "")
            width: content.implicitWidth + root.size * 1.4
            height: root.pillHeight
            radius: root.pillRadius
            color: root.fill
            border.width: out?.alert ? 1 : 0
            border.color: root.warn

            Row {
                id: content

                anchors.centerIn: parent
                anchors.verticalCenterOffset: pill.out?.level >= 0 ? -1 : 0
                spacing: root.size * 0.4

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    text: pill.out?.icon ?? ""
                    font.pixelSize: root.size + 1
                    color: pill.tint
                }

                // plain text, never markup
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    text: (pill.out?.text ?? "").slice(0, 60)
                    font.family: root.fontFamily
                    font.pixelSize: root.size
                    font.weight: Font.DemiBold
                    color: pill.tint
                }
            }

            // its level (0-100), a thin bar along the bottom
            Rectangle {
                visible: (pill.out?.level ?? -1) >= 0
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                x: root.size * 0.7
                width: parent.width - root.size * 1.4
                height: 2
                radius: 1
                color: Theme.withAlpha(pill.tint, 0.2)

                Rectangle {
                    width: parent.width * (pill.out?.level ?? 0) / 100
                    height: parent.height
                    radius: 1
                    color: pill.tint
                }
            }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: (pill.modelData.click ?? "") !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: m => {
                    if (m.button === Qt.RightButton)
                        BarItems.run(pill.modelData.id);
                    else
                        BarItems.click(pill.modelData.id);
                }
            }

            Tooltip {
                target: pill
                // escaped, never markup
                text: Markup.esc(pill.out?.tooltip || pill.modelData.command)
                hovered: area.containsMouse
            }
        }
    }
}
