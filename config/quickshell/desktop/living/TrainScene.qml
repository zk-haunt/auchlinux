import QtQuick

// Night train live wallpaper (LiveWallpaper.qml). Ported from
// Persona-Quickshell's WallpaperEngine.qml (MIT) as an item, without audio
// bars, still while `moving` is false: scene with flowing clouds/water
// (ripple.frag), stars (stars.frag), passing window bars (motion.frag), all
// shifted toward the pointer by depth (parallax.frag). Pictures from
// living-wall.sh into `dir`.
Item {
    id: root

    // ~/.local/share/auch/living/train
    required property string dir
    // the pointer, -1..1 each way from the middle
    property real pointerX: 0
    property real pointerY: 0
    property bool moving: true
    // the pictures are big (3840 wide): read at the screen's size
    readonly property size grain: Qt.size(Math.max(1, width), Math.max(1, height))

    function pic(name) {
        return "file://" + dir + "/" + name;
    }

    component Layer: Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: root.grain
        smooth: true
        asynchronous: true
        visible: false
    }

    Layer {
        id: bgRaw
        source: root.pic("bg.png")
    }
    Layer {
        id: cloudMaskRaw
        source: root.pic("cloudmask.png")
    }
    Layer {
        id: normalMapRipple
        source: root.pic("ripple-normal.png")
    }
    Layer {
        id: barsRaw
        source: root.pic("bars.png")
    }
    Layer {
        id: depthMapRaw
        source: root.pic("depth.png")
    }

    // ── 1. The clouds and the water ──
    ShaderEffect {
        id: clouds
        anchors.fill: parent

        property var source: bgRaw
        property var normalMap: normalMapRipple
        property var depthMask: cloudMaskRaw
        property real time: 0
        property real flowStrength: 0.006
        property real speed: 2.5
        property real frequency: 1.0

        NumberAnimation on time {
            from: 0
            to: 10
            duration: 800000
            loops: Animation.Infinite
            running: true
            paused: !root.moving
        }

        vertexShader: Qt.resolvedUrl("ripple.vert.qsb")
        fragmentShader: Qt.resolvedUrl("ripple.frag.qsb")
    }

    ShaderEffectSource {
        id: cloudsOut
        sourceItem: clouds
        anchors.fill: parent
        visible: false
        hideSource: true
        live: root.moving
    }

    // ── 2. The stars ──
    ShaderEffect {
        id: stars
        anchors.fill: parent
        visible: false

        property var source: cloudsOut
        property real time: 0
        property real strength: 50
        property real speed: 5.5
        property real frequency: 10.0

        NumberAnimation on time {
            from: 0
            to: 1000
            duration: 500000
            loops: Animation.Infinite
            running: true
            paused: !root.moving
        }

        vertexShader: Qt.resolvedUrl("stars.vert.qsb")
        fragmentShader: Qt.resolvedUrl("stars.frag.qsb")
    }

    // ── 3. The bars going by, the foreground ──
    Item {
        id: composite
        anchors.fill: parent
        visible: false

        ShaderEffectSource {
            sourceItem: stars
            anchors.fill: parent
            hideSource: true
            live: root.moving
        }

        ShaderEffect {
            anchors.fill: parent

            property var source: barsRaw
            property real time: 0
            property real speed: 1

            NumberAnimation on time {
                from: 0
                to: 10000
                duration: 10000000
                loops: Animation.Infinite
                running: true
                paused: !root.moving
            }

            vertexShader: Qt.resolvedUrl("motion.vert.qsb")
            fragmentShader: Qt.resolvedUrl("motion.frag.qsb")
        }

        Image {
            anchors.fill: parent
            source: root.pic("fg.png")
            fillMode: Image.PreserveAspectCrop
            sourceSize: root.grain
            smooth: true
            asynchronous: true
        }
    }

    ShaderEffectSource {
        id: compositeOut
        sourceItem: composite
        anchors.fill: parent
        visible: false
        hideSource: true
        live: root.moving
    }

    // ── 4. Depth towards the pointer ──
    ShaderEffect {
        anchors.fill: parent

        property var source: compositeOut
        property real offsetX: root.pointerX
        property real offsetY: root.pointerY
        property real parallaxStrength: 0.03
        property real aspectRatio: width / height
        property var depthMap: depthMapRaw

        Behavior on offsetX {
            SmoothedAnimation { velocity: 1.5 }
        }
        Behavior on offsetY {
            SmoothedAnimation { velocity: 1.5 }
        }

        vertexShader: Qt.resolvedUrl("parallax.vert.qsb")
        fragmentShader: Qt.resolvedUrl("parallax.frag.qsb")
    }
}
