import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Wallpaper parallax (after end-4, our own code): drawn slightly larger and
// slid per workspace (Wallpapers.parallaxAt), over awww, under widgets; the
// subject layer follows. Not for video/live; new pictures fade in; each
// screen its own (Wallpapers.currentFor).
Scope {
    id: root

    required property ShellScreen modelData

    readonly property string path: Wallpapers.currentFor(modelData.name)

    LazyLoader {
        active: Wallpapers.parallaxOn && root.path !== "" && !Wallpapers.isVideo(root.path) && !Bus.memoryTight

        PanelWindow {
            id: win

            readonly property real zoom: Wallpapers.parallaxZoom
            // where along the picture this screen looks, 0 to 1, eased
            property real at: Wallpapers.parallaxAt(root.modelData.name)
            readonly property string want: root.path !== "" ? "file://" + root.path.split("/").map(encodeURIComponent).join("/") : ""
            property Image front: a

            // load into the lower image, which fades in on top (`asked` keeps the url)
            function load() {
                if (want === "" || front.asked === want)
                    return;
                if (front.asked === "") {
                    front.opacity = 1;
                    front.asked = want;
                    return;
                }
                const next = front === a ? b : a;
                fade.stop();
                next.opacity = 0;
                next.z = 1;
                front.z = 0;
                next.asked = want;
                if (next.status === Image.Ready)
                    fadeIn(next);
            }

            function fadeIn(img) {
                fade.target = img;
                fade.start();
            }

            onWantChanged: load()
            Component.onCompleted: load()

            Behavior on at {
                NumberAnimation { duration: Wallpapers.parallaxMs; easing.type: Easing.OutCubic }
            }

            screen: root.modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "parallax-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            NumberAnimation {
                id: fade
                property: "opacity"
                to: 1
                duration: 600
                easing.type: Easing.InOutQuad
                onFinished: {
                    const old = win.front;
                    win.front = fade.target;
                    // the old picture's memory back
                    if (old !== win.front)
                        old.asked = "";
                }
            }

            Item {
                id: stage

                width: root.modelData.width * win.zoom
                height: root.modelData.height * win.zoom
                x: -(width - root.modelData.width) * win.at
                y: -(height - root.modelData.height) / 2
                opacity: Bus.wallFxRunning ? 0 : 1

                Behavior on opacity {
                    NumberAnimation { duration: 250 }
                }

                Image {
                    id: a

                    property string asked: ""

                    source: asked
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: stage.width
                    sourceSize.height: stage.height
                    onStatusChanged: if (status === Image.Ready && win.front !== a && asked === win.want)
                        win.fadeIn(a)
                }

                Image {
                    id: b

                    property string asked: ""

                    source: asked
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    opacity: 0
                    sourceSize.width: stage.width
                    sourceSize.height: stage.height
                    onStatusChanged: if (status === Image.Ready && win.front !== b && asked === win.want)
                        win.fadeIn(b)
                }
            }
        }
    }
}
