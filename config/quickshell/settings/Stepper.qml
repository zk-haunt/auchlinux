import QtQuick
import qs.common
import qs.widgets

// − value + (after end-4): `value` from `from` to `to` by `step`; `stepped`
// gives the new one; `text` overrides value + `suffix`.
Rectangle {
    id: root

    property int value
    property int from: 0
    property int to: 100
    property int step: 1
    property string suffix: ""
    property string text: value + suffix

    signal stepped(int value)

    width: row.implicitWidth + 8
    height: 36
    radius: 18
    color: Theme.tileFill
    opacity: enabled ? 1 : 0.4

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: [-1, 0, 1]

            Item {
                id: part

                required property int modelData

                width: modelData === 0 ? Math.max(44, valueLabel.implicitWidth + 8) : 28
                height: 28

                Rectangle {
                    anchors.fill: parent
                    visible: part.modelData !== 0
                    radius: 14
                    color: stepArea.containsMouse ? Theme.tileFillHigh : "transparent"
                }

                Label {
                    id: valueLabel
                    anchors.centerIn: parent
                    text: part.modelData === 0 ? root.text : part.modelData < 0 ? "−" : "+"
                    font.pixelSize: part.modelData === 0 ? 13 : 16
                }

                MouseArea {
                    id: stepArea
                    anchors.fill: parent
                    enabled: part.modelData !== 0 && root.enabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stepped(Math.max(root.from, Math.min(root.to, root.value + part.modelData * root.step)))
                }
            }
        }
    }
}
