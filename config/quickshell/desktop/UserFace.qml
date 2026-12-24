import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets

// You: the picture in ~/.face (or your initial), your name, how long the
// machine has been up.
//   card       the picture, "Good evening, NAME", up for …
//   greeting   just the greeting, large, on the wallpaper
Item {
    id: root

    property var config
    readonly property string style: config?.style ?? "card"
    readonly property string user: Quickshell.env("USER") || "you"
    property int hour: new Date().getHours()
    property string uptime: ""
    readonly property string greeting: hour < 5 ? "Good night" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"

    // ~/.face if present (checked first)
    property bool hasFace: false

    Process {
        running: true
        command: ["test", "-s", Paths.home + "/.face"]
        onExited: code => root.hasFace = code === 0
    }

    FileView {
        id: proc
        path: "/proc/uptime"
        onLoaded: {
            const s = parseFloat(proc.text());
            const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
            root.uptime = h > 0 ? `${h} h ${m} min` : `${m} min`;
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            root.hour = new Date().getHours();
            proc.reload();
        }
    }

    WidgetCard {
        visible: root.style === "card"
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: Math.min(18, root.height * 0.15)
        anchors.verticalCenter: parent.verticalCenter
        visible: root.style === "card"
        spacing: root.height * 0.14

        Rectangle {
            id: avatar

            anchors.verticalCenter: parent.verticalCenter
            width: root.height * 0.62
            height: width
            radius: width / 2
            color: Theme.primaryContainer

            Label {
                anchors.centerIn: parent
                visible: face.status !== Image.Ready
                text: root.user.charAt(0).toUpperCase()
                font.pixelSize: parent.width * 0.45
                font.weight: Font.Bold
                color: Theme.primaryContainerContent
            }

            Image {
                id: face
                anchors.fill: parent
                source: root.hasFace ? "file://" + Paths.home + "/.face" : ""
                sourceSize.width: 192
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
                layer.enabled: true
                layer.effect: RoundMask {
                    circle: true
                }
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: root.greeting + ","
                font.pixelSize: Math.max(11, root.height * 0.13)
                font.weight: Font.Normal
                color: Theme.textMuted
            }

            Label {
                text: root.user
                font.pixelSize: Math.max(14, root.height * 0.22)
                font.weight: Font.Bold
            }

            Label {
                visible: root.uptime !== ""
                text: "up " + root.uptime
                font.pixelSize: Math.max(10, root.height * 0.1)
                font.weight: Font.Normal
                color: Theme.primary
            }
        }
    }

    Label {
        anchors.centerIn: parent
        visible: root.style === "greeting"
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: root.greeting + ", " + root.user
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 12
        font.pixelSize: root.height * 0.4
        font.weight: Font.Light
        color: "white"
        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.7
            shadowColor: Qt.rgba(0, 0, 0, 0.6)
            shadowVerticalOffset: 2
        }
    }
}
