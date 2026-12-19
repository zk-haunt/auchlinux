import QtQuick 2.12
import QtQuick.Controls 2.12
import qs

Column {
    spacing: 0
    
    Text {
        id: dateLabel

        anchors.right: parent.right
        opacity: ThemeBridge.config.DateOpacity

        renderType: Text.NativeRendering
        font.family: ThemeBridge.config.Font
        font.pointSize: ThemeBridge.config.DateSize
        font.bold: ThemeBridge.config.DateIsBold == "true" ? true : false
        color: ThemeBridge.config.DateColor
                
        function updateDate() {
            text = new Date().toLocaleDateString(Qt.locale(), ThemeBridge.config.DateFormat)
        }
    }

    Text {
        id: timeLabel

        anchors.right: parent.right
        opacity: ThemeBridge.config.TimeOpacity

        renderType: Text.NativeRendering
        font.family: ThemeBridge.config.Font
        font.pointSize: ThemeBridge.config.TimeSize
        font.bold: ThemeBridge.config.TimeIsBold == "true" ? true : false
        color: ThemeBridge.config.TimeColor

        function updateTime() {
            text = new Date().toLocaleTimeString(Qt.locale(), ThemeBridge.config.TimeFormat)
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: {
            timeLabel.updateTime()
            dateLabel.updateDate()
        }
    }

    Component.onCompleted: {
        timeLabel.updateTime()
        dateLabel.updateDate()
    }
}
