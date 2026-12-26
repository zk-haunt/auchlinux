import QtQuick
import qs.common
import qs.widgets

// In the bar while the screen is being recorded: a red pill with a pulsing
// dot and the time. A click stops the recording (saved to ~/Videos/Recordings).
Rectangle {
    id: root

    visible: Recorder.recording
    // on a bar at the side just the dot
    implicitWidth: Theme.barVertical ? Theme.barHeight : row.implicitWidth + 24
    implicitHeight: Theme.barHeight
    radius: height / 2
    color: mouse.containsMouse ? Qt.darker(Theme.error, 1.1) : Theme.error

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 8

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 9
            height: 9
            radius: 4.5
            color: Theme.errorContent

            SequentialAnimation on opacity {
                running: root.visible
                loops: Animation.Infinite
                NumberAnimation { to: 0.25; duration: 700 }
                NumberAnimation { to: 1; duration: 700 }
            }
        }

        Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Theme.barVertical
            text: mouse.containsMouse ? "Stop" : Recorder.clock(Recorder.seconds)
            font.family: Theme.monoFont
            font.pixelSize: 12
            font.weight: Font.Bold
            color: Theme.errorContent
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Recorder.stop()
    }
}
