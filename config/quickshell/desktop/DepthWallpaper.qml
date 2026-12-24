import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// 3D wallpaper (Settings > Display > 3D depth; after HyDE's waydeeper, our
// own code): parts shift by depth as the pointer moves over the desktop; the
// subject (wall-fx.py) stands out, else it tilts like a landscape. Sways by
// itself with nothing to follow. depth.frag warps. Over awww, under widgets;
// not for video or live wallpapers; replaces the workspace parallax.
Scope {
    id: root

    required property ShellScreen modelData

    readonly property string path: Wallpapers.currentFor(modelData.name)

    LazyLoader {
        active: Wallpapers.depthOn && root.path !== "" && !Wallpapers.isVideo(root.path) && !Bus.memoryTight

        PanelWindow {
            id: win

            readonly property string url: root.path !== "" ? "file://" + root.path.split("/").map(encodeURIComponent).join("/") : ""
            // the subject's map, when it's this picture's
            readonly property bool hasMap: WallSubject.ready && WallSubject.picture === root.path
            // pointer -1..1, eased; or a slow sway
            property real px: 0
            property real py: 0
            property real t: 0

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
            WlrLayershell.namespace: "depth-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // ~30 fps while shown: ease toward the target
            FrameAnimation {
                running: win.visible && stage.opacity > 0 && !DesktopCover.isCovered(root.modelData.name)
                onTriggered: {
                    win.t += frameTime;
                    const p = Bus.deskPointer;
                    const following = p && p.screen === root.modelData.name && Date.now() - p.at < 4000;
                    const tx = following ? p.x * 2 - 1 : Math.sin(win.t * 0.21) * 0.6;
                    const ty = following ? p.y * 2 - 1 : Math.sin(win.t * 0.13 + 1.3) * 0.4;
                    const k = Math.min(1, frameTime * 4);
                    win.px += (tx - win.px) * k;
                    win.py += (ty - win.py) * k;
                }
            }

            Item {
                id: stage

                anchors.fill: parent
                opacity: Bus.wallFxRunning || picImage.status !== Image.Ready ? 0 : 1

                Behavior on opacity {
                    NumberAnimation { duration: 400 }
                }

                Image {
                    id: picImage
                    anchors.fill: parent
                    source: win.url
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: root.modelData.width
                    visible: false
                }

                Image {
                    id: mapImage
                    source: win.hasMap ? "file://" + WallSubject.map : ""
                    asynchronous: true
                    cache: false
                    visible: false
                }

                ShaderEffect {
                    anchors.fill: parent

                    // centre crop, as awww
                    readonly property real ia: picImage.implicitWidth > 0 ? picImage.implicitWidth / picImage.implicitHeight : 16 / 9
                    readonly property real sa: width / Math.max(1, height)
                    readonly property vector4d crop: ia > sa ? Qt.vector4d((1 - sa / ia) / 2, 0, sa / ia, 1) : Qt.vector4d(0, (1 - ia / sa) / 2, 1, ia / sa)
                    readonly property vector2d size: Qt.vector2d(width, height)
                    readonly property vector2d offset: Qt.vector2d(win.px, win.py)
                    readonly property real strength: Prefs.wallDepthStrength
                    readonly property real hasMap: win.hasMap && mapImage.status === Image.Ready ? 1 : 0
                    readonly property var pic: picImage
                    readonly property var map: win.hasMap && mapImage.status === Image.Ready ? mapImage : picImage

                    fragmentShader: Qt.resolvedUrl("depth.frag.qsb")
                }
            }
        }
    }
}
