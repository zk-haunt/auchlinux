import QtQuick

// City rain, a living wallpaper (Settings → Display → Live wallpaper: City
// rain; desktop/LiveWallpaper.qml shows it), our own: the night city
// hypr/scripts/wallpaper/cypher-wall.py draws (made with no rain in it: `living-wall.sh
// make city`, into `dir`), with rain falling over it in three layers, the
// neon flickering, the wet street rippling and lightning now and then
// (cityrain.frag). About 30 frames a second, and still while `moving` is
// false (a window over the desktop, the lock, fullscreen).
Item {
    id: root

    // ~/.local/share/auch/living/city
    required property string dir
    property bool moving: true
    // shown still (Settings' preview): this moment of it
    property real at: 0

    Image {
        id: city

        anchors.fill: parent
        source: "file://" + root.dir + "/city.png"
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.max(1, root.width), Math.max(1, root.height))
        asynchronous: true
        visible: false
    }

    ShaderEffect {
        id: fx

        anchors.fill: parent
        visible: city.status === Image.Ready

        property var source: city
        property real time: root.at
        property real aspect: width / Math.max(1, height)
        property real amount: 0.8

        fragmentShader: Qt.resolvedUrl("cityrain.frag.qsb")
    }

    // a frame each 33 ms while it moves: smooth enough for rain, half the
    // work of every frame
    Timer {
        property double last: 0

        interval: 33
        repeat: true
        running: root.moving && fx.visible
        onRunningChanged: last = Date.now()
        onTriggered: {
            const now = Date.now();
            fx.time += Math.min(0.1, (now - last) / 1000);
            last = now;
        }
    }
}
