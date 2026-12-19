import QtQuick 2.12
import QtQuick.Window 2.12
import QtQuick.Controls 2.12
import qs.themes.corners.components
import qs

Item {
    id: root

    height: Screen.height
    width: Screen.width
    
    Image {
        id: background
        
        anchors.fill: parent
        height: parent.height
        width: parent.width
        fillMode: Image.PreserveAspectCrop

        source: ThemeBridge.config.Background

        asynchronous: false
        cache: true
        mipmap: true
        clip: true
    }

    Item {
        id: contentPanel

        anchors {
            fill: parent
            topMargin: ThemeBridge.config.Padding
            rightMargin: ThemeBridge.config.Padding
            bottomMargin:ThemeBridge.config.Padding
            leftMargin: ThemeBridge.config.Padding
        }

        DateTimePanel {
            id: dateTimePanel

            anchors {
                top: parent.top
                right: parent.right
            }
        }
        
        LoginPanel {
            id: loginPanel
            
            anchors.fill: parent
        }
    }
}
