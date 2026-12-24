import QtQuick
import Quickshell
import qs.common
import qs.services

// The wallpaper's subject redrawn over "behind subject" widgets (lock-screen
// depth effect). Only when one is shown and a subject exists
// (services/WallSubject.qml); fades in after transitions.
Item {
    id: root

    required property ShellScreen shellScreen
    property bool wanted: false

    // not over live wallpapers or screens with their own wallpaper
    readonly property bool on: wanted && WallSubject.ready && !Bus.wallFxRunning && !Prefs.liveWallpaper && !Wallpapers.depthOn
        && Wallpapers.currentFor(shellScreen.name) === Wallpapers.current

    // follows the parallax, eased the same
    readonly property real zoom: Wallpapers.parallaxOn && !Wallpapers.isVideo(Wallpapers.current) ? Wallpapers.parallaxZoom : 1
    property real along: Wallpapers.parallaxAt(shellScreen.name)

    Behavior on along {
        NumberAnimation { duration: Wallpapers.parallaxMs; easing.type: Easing.OutCubic }
    }

    // uv for this screen (centre crop), with the parallax slice
    function crop(img) {
        const iw = Math.max(1, img.implicitWidth), ih = Math.max(1, img.implicitHeight);
        const s = Math.max(width / iw, height / ih);
        const sx = width / (iw * s), sy = height / (ih * s);
        const k = (zoom - 1) / zoom;
        return Qt.vector4d((1 - sx) / 2 + sx * k * along, (1 - sy) / 2 + sy * k * 0.5, sx / zoom, sy / zoom);
    }

    anchors.fill: parent
    opacity: on && picImage.status === Image.Ready && mapImage.status === Image.Ready ? 1 : 0
    visible: opacity > 0

    Behavior on opacity {
        NumberAnimation { duration: 400 }
    }

    Image {
        id: picImage
        visible: false
        source: root.wanted && WallSubject.ready ? "file://" + WallSubject.picture.split("/").map(encodeURIComponent).join("/") : ""
        asynchronous: true
        sourceSize.width: root.width
        sourceSize.height: root.height
        fillMode: Image.PreserveAspectCrop
    }

    Image {
        id: mapImage
        visible: false
        source: root.wanted && WallSubject.ready ? "file://" + WallSubject.map : ""
        asynchronous: true
        smooth: true
    }

    ShaderEffect {
        anchors.fill: parent
        readonly property vector4d crop: root.crop(picImage)
        readonly property real feather: 1.5
        readonly property var pic: picImage
        readonly property var map: mapImage
        fragmentShader: Qt.resolvedUrl("subject.frag.qsb")
    }
}
