// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P E T   C R E A T U R E                                                │
// │   the pet drawn as itself · one silhouette per species                   │
// │                                                                          │
// │   github.com/andreumassanet/impasto                                      │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

// Ported from impasto (andreumassanet/impasto, GPL-3.0): PetCreature, PetEgg
// and PetSoftFace (inline, below) in one file; their kit's colours written in
// (shine #ffffff, face #141414, default coat #cba6f7, blush our accent).
import QtQuick
import QtQuick.Shapes
import qs.common as Our

// One animal per species id: a cat with a tail, a seed under two leaves, a
// flame, a sun in its corona, a cloud with long ears; an unknown id is round.
Item {
    id: root

    property var kind: ({ id: "dot", ears: "round" })
    property color coat: "#cba6f7"
    property real size: 40
    property string mood: "content"
    property bool egg: false
    property real blink: 1
    // where it looks, -1..1 each way (BarPet.qml, towards the pointer): its eyes follow
    property real lookX: 0
    property real lookY: 0

    readonly property real s: root.size
    readonly property color dark: Qt.darker(root.coat, 1.75)
    readonly property color mid: Qt.darker(root.coat, 1.28)
    readonly property color light: Qt.lighter(root.coat, 1.35)
    readonly property string id: root.kind.id ?? "dot"

    // · where the face sits, and whether the body carries a belly
    readonly property var build: ({
        dot:    { faceY: 0.44, gap: 0.16, mouthY: 0.70, belly: false },
        sprout: { faceY: 0.50, gap: 0.15, mouthY: 0.76, belly: true },
        ember:  { faceY: 0.50, gap: 0.15, mouthY: 0.76, belly: false },
        sol:    { faceY: 0.46, gap: 0.17, mouthY: 0.72, belly: false },
        drift:  { faceY: 0.48, gap: 0.16, mouthY: 0.74, belly: false }
    })[root.id] ?? ({ faceY: 0.45, gap: 0.16, mouthY: 0.72, belly: false })

    PetEgg {
        anchors.fill: parent
        visible: root.egg
        size: root.s
        coat: root.coat
    }

    Item {
        anchors.fill: parent
        visible: !root.egg

        // ── BEHIND THE BODY ─────────────────────────────────────────────────

        Shape {
            visible: root.id === "dot"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.mid
                strokeWidth: root.s * 0.08
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                startX: root.s * 0.72
                startY: root.s * 0.86

                PathCubic {
                    control1X: root.s * 1.00; control1Y: root.s * 0.92
                    control2X: root.s * 1.02; control2Y: root.s * 0.50
                    x: root.s * 0.86;         y: root.s * 0.38
                }
            }
        }

        Repeater {
            model: root.id === "dot" ? [-1, 1] : []

            Shape {
                required property int modelData

                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: root.mid
                    strokeColor: root.mid
                    strokeWidth: root.s * 0.07
                    joinStyle: ShapePath.RoundJoin
                    startX: root.s * (0.5 + modelData * 0.26)
                    startY: root.s * 0.06

                    PathLine { x: root.s * (0.5 + modelData * 0.38); y: root.s * 0.34 }
                    PathLine { x: root.s * (0.5 + modelData * 0.14); y: root.s * 0.30 }
                    PathLine { x: root.s * (0.5 + modelData * 0.26); y: root.s * 0.06 }
                }
            }
        }

        Repeater {
            model: root.id === "sol" ? 12 : 0

            Rectangle {
                required property int index

                readonly property real angle: index * (Math.PI * 2 / 12) - Math.PI / 2

                x: root.s * 0.5 + Math.cos(angle) * root.s * 0.44 - width / 2
                y: root.s * 0.56 + Math.sin(angle) * root.s * 0.44 - height / 2
                width: root.s * 0.12
                height: root.s * 0.05
                radius: height / 2
                rotation: angle * 180 / Math.PI
                color: root.light
            }
        }

        Repeater {
            model: root.id === "drift" ? [-1, 1] : []

            Rectangle {
                required property int modelData

                x: root.s * 0.5 + modelData * root.s * 0.43 - width / 2
                y: root.s * 0.46
                width: root.s * 0.16
                height: root.s * 0.46
                radius: width / 2
                rotation: modelData * 24
                color: root.mid
            }
        }

        // ── THE BODIES ──────────────────────────────────────────────────────

        // A round cat.
        Shape {
            visible: root.id !== "sprout" && root.id !== "ember"
                && root.id !== "sol" && root.id !== "drift"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: root.s * 0.16
                    x2: 0; y2: root.s * 0.96

                    GradientStop { position: 0.0; color: root.light }
                    GradientStop { position: 0.48; color: root.coat }
                    GradientStop { position: 1.0; color: root.mid }
                }

                startX: root.s * 0.5
                startY: root.s * 0.16

                PathCubic {
                    control1X: root.s * 0.74; control1Y: root.s * 0.16
                    control2X: root.s * 0.84; control2Y: root.s * 0.38
                    x: root.s * 0.84;         y: root.s * 0.58
                }
                PathCubic {
                    control1X: root.s * 0.84; control1Y: root.s * 0.84
                    control2X: root.s * 0.72; control2Y: root.s * 0.96
                    x: root.s * 0.5;          y: root.s * 0.96
                }
                PathCubic {
                    control1X: root.s * 0.28; control1Y: root.s * 0.96
                    control2X: root.s * 0.16; control2Y: root.s * 0.84
                    x: root.s * 0.16;         y: root.s * 0.58
                }
                PathCubic {
                    control1X: root.s * 0.16; control1Y: root.s * 0.38
                    control2X: root.s * 0.26; control2Y: root.s * 0.16
                    x: root.s * 0.5;          y: root.s * 0.16
                }
            }
        }

        // A seed, narrow at the top.
        Shape {
            visible: root.id === "sprout"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: root.s * 0.22
                    x2: 0; y2: root.s * 0.97

                    GradientStop { position: 0.0; color: root.light }
                    GradientStop { position: 0.48; color: root.coat }
                    GradientStop { position: 1.0; color: root.mid }
                }

                startX: root.s * 0.5
                startY: root.s * 0.22

                PathCubic {
                    control1X: root.s * 0.66; control1Y: root.s * 0.22
                    control2X: root.s * 0.84; control2Y: root.s * 0.44
                    x: root.s * 0.84;         y: root.s * 0.66
                }
                PathCubic {
                    control1X: root.s * 0.84; control1Y: root.s * 0.87
                    control2X: root.s * 0.70; control2Y: root.s * 0.97
                    x: root.s * 0.5;          y: root.s * 0.97
                }
                PathCubic {
                    control1X: root.s * 0.30; control1Y: root.s * 0.97
                    control2X: root.s * 0.16; control2Y: root.s * 0.87
                    x: root.s * 0.16;         y: root.s * 0.66
                }
                PathCubic {
                    control1X: root.s * 0.16; control1Y: root.s * 0.44
                    control2X: root.s * 0.34; control2Y: root.s * 0.22
                    x: root.s * 0.5;          y: root.s * 0.22
                }
            }
        }

        Rectangle {
            visible: root.id === "sprout"
            x: root.s * 0.48
            y: root.s * 0.06
            width: root.s * 0.04
            height: root.s * 0.22
            radius: width / 2
            color: root.mid
        }

        Repeater {
            model: root.id === "sprout" ? [-1, 1] : []

            Rectangle {
                required property int modelData

                x: root.s * 0.5 + modelData * root.s * 0.16 - width / 2
                y: root.s * 0.02
                width: root.s * 0.30
                height: root.s * 0.17
                topLeftRadius: modelData < 0 ? height : 0
                bottomRightRadius: modelData < 0 ? height : 0
                topRightRadius: modelData < 0 ? 0 : height
                bottomLeftRadius: modelData < 0 ? 0 : height
                rotation: modelData * 22
                color: root.light
            }
        }

        // A flame.
        Shape {
            visible: root.id === "ember"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: root.s * 0.02
                    x2: 0; y2: root.s * 0.97

                    GradientStop { position: 0.0; color: Qt.lighter(root.coat, 1.7) }
                    GradientStop { position: 0.32; color: root.light }
                    GradientStop { position: 0.62; color: root.coat }
                    GradientStop { position: 1.0; color: root.mid }
                }

                startX: root.s * 0.5
                startY: root.s * 0.02

                PathCubic {
                    control1X: root.s * 0.60; control1Y: root.s * 0.22
                    control2X: root.s * 0.86; control2Y: root.s * 0.36
                    x: root.s * 0.86;         y: root.s * 0.64
                }
                PathCubic {
                    control1X: root.s * 0.86; control1Y: root.s * 0.86
                    control2X: root.s * 0.72; control2Y: root.s * 0.97
                    x: root.s * 0.5;          y: root.s * 0.97
                }
                PathCubic {
                    control1X: root.s * 0.28; control1Y: root.s * 0.97
                    control2X: root.s * 0.14; control2Y: root.s * 0.86
                    x: root.s * 0.14;         y: root.s * 0.64
                }
                PathCubic {
                    control1X: root.s * 0.14; control1Y: root.s * 0.36
                    control2X: root.s * 0.40; control2Y: root.s * 0.22
                    x: root.s * 0.5;          y: root.s * 0.02
                }
            }
        }

        // A sun.
        Shape {
            visible: root.id === "sol"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: root.s * 0.20
                    x2: 0; y2: root.s * 0.92

                    GradientStop { position: 0.0; color: root.light }
                    GradientStop { position: 0.48; color: root.coat }
                    GradientStop { position: 1.0; color: root.mid }
                }

                startX: root.s * 0.5
                startY: root.s * 0.20

                PathCubic {
                    control1X: root.s * 0.70; control1Y: root.s * 0.20
                    control2X: root.s * 0.86; control2Y: root.s * 0.36
                    x: root.s * 0.86;         y: root.s * 0.56
                }
                PathCubic {
                    control1X: root.s * 0.86; control1Y: root.s * 0.76
                    control2X: root.s * 0.70; control2Y: root.s * 0.92
                    x: root.s * 0.5;          y: root.s * 0.92
                }
                PathCubic {
                    control1X: root.s * 0.30; control1Y: root.s * 0.92
                    control2X: root.s * 0.14; control2Y: root.s * 0.76
                    x: root.s * 0.14;         y: root.s * 0.56
                }
                PathCubic {
                    control1X: root.s * 0.14; control1Y: root.s * 0.36
                    control2X: root.s * 0.30; control2Y: root.s * 0.20
                    x: root.s * 0.5;          y: root.s * 0.20
                }
            }
        }

        // A cloud.
        Shape {
            visible: root.id === "drift"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: root.s * 0.22
                    x2: 0; y2: root.s * 0.94

                    GradientStop { position: 0.0; color: root.light }
                    GradientStop { position: 0.5; color: root.coat }
                    GradientStop { position: 1.0; color: root.mid }
                }

                startX: root.s * 0.12
                startY: root.s * 0.66

                PathCubic {
                    control1X: root.s * 0.06; control1Y: root.s * 0.46
                    control2X: root.s * 0.16; control2Y: root.s * 0.30
                    x: root.s * 0.32;         y: root.s * 0.32
                }
                PathCubic {
                    control1X: root.s * 0.36; control1Y: root.s * 0.16
                    control2X: root.s * 0.60; control2Y: root.s * 0.14
                    x: root.s * 0.66;         y: root.s * 0.30
                }
                PathCubic {
                    control1X: root.s * 0.84; control1Y: root.s * 0.28
                    control2X: root.s * 0.94; control2Y: root.s * 0.44
                    x: root.s * 0.88;         y: root.s * 0.66
                }
                PathCubic {
                    control1X: root.s * 0.92; control1Y: root.s * 0.88
                    control2X: root.s * 0.74; control2Y: root.s * 0.96
                    x: root.s * 0.5;          y: root.s * 0.96
                }
                PathCubic {
                    control1X: root.s * 0.26; control1Y: root.s * 0.96
                    control2X: root.s * 0.08; control2Y: root.s * 0.88
                    x: root.s * 0.12;         y: root.s * 0.66
                }
            }
        }

        // ── SHADING AND FACE ────────────────────────────────────────────────

        Rectangle {
            visible: root.build.belly
            x: root.s * 0.32
            y: root.s * 0.62
            width: root.s * 0.36
            height: root.s * 0.30
            radius: width / 2
            opacity: 0.45
            color: root.light
        }

        Rectangle {
            x: root.s * 0.26
            y: root.s * (root.id === "ember" ? 0.28 : 0.22)
            width: root.s * 0.26
            height: root.s * 0.10
            radius: height / 2
            rotation: -26
            opacity: 0.22
            color: "#ffffff"
        }

        PetSoftFace {
            anchors.fill: parent
            size: root.s
            lookX: root.lookX
            lookY: root.lookY
            mood: root.mood
            blink: root.blink
            blush: root.dark
            faceY: root.build.faceY
            gap: root.build.gap
            mouthY: root.build.mouthY
        }
    }

    // The egg: an ovoid lit from above, speckled in the coming pet's coat.
    component PetEgg: Item {
        id: root

        property real size: 40
        property color coat: "#cba6f7"

        readonly property real s: root.size
        readonly property color shell: "#ffffff"

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: root.s * 0.06
                    x2: 0; y2: root.s * 0.97

                    GradientStop { position: 0.0; color: root.shell }
                    GradientStop { position: 0.6; color: Qt.darker(root.shell, 1.08) }
                    GradientStop { position: 1.0; color: Qt.darker(root.shell, 1.26) }
                }

                startX: root.s * 0.5
                startY: root.s * 0.06

                PathCubic {
                    control1X: root.s * 0.74; control1Y: root.s * 0.20
                    control2X: root.s * 0.84; control2Y: root.s * 0.50
                    x: root.s * 0.84;         y: root.s * 0.66
                }
                PathCubic {
                    control1X: root.s * 0.84; control1Y: root.s * 0.86
                    control2X: root.s * 0.70; control2Y: root.s * 0.97
                    x: root.s * 0.5;          y: root.s * 0.97
                }
                PathCubic {
                    control1X: root.s * 0.30; control1Y: root.s * 0.97
                    control2X: root.s * 0.16; control2Y: root.s * 0.86
                    x: root.s * 0.16;         y: root.s * 0.66
                }
                PathCubic {
                    control1X: root.s * 0.16; control1Y: root.s * 0.50
                    control2X: root.s * 0.26; control2Y: root.s * 0.20
                    x: root.s * 0.5;          y: root.s * 0.06
                }
            }
        }

        Repeater {
            model: [
                { x: 0.30, y: 0.34, r: 0.09 },
                { x: 0.58, y: 0.26, r: 0.06 },
                { x: 0.62, y: 0.52, r: 0.10 },
                { x: 0.34, y: 0.66, r: 0.07 },
                { x: 0.50, y: 0.80, r: 0.05 }
            ]

            Rectangle {
                required property var modelData

                x: root.s * modelData.x
                y: root.s * modelData.y
                width: root.s * modelData.r
                height: width
                radius: width / 2
                opacity: 0.85
                color: root.coat
            }
        }

        Rectangle {
            x: root.s * 0.28
            y: root.s * 0.18
            width: root.s * 0.16
            height: root.s * 0.07
            radius: height / 2
            rotation: -34
            opacity: 0.9
            color: root.shell
        }
    }

    // The face: glossy eyes, a blush and a mouth per mood, all in fractions of
    // `size`, so the body says where it sits.
    component PetSoftFace: Item {
        id: root

        property real size: 40
        property string mood: "content"
        // 1 open, 0 shut (the blink)
        property real blink: 1
        // where it looks, -1..1 each way (our addition): the eyes shift, the
        // shine stays put
        property real lookX: 0
        property real lookY: 0
        property color ink: "#141414"
        property color blush: Our.Theme.primary

        // · where the face sits on the body
        property real faceY: 0.45
        property real gap: 0.16
        property real mouthY: 0.72

        readonly property bool asleep: root.mood === "asleep"
        readonly property real s: root.size

        // ── EYES ────────────────────────────────────────────────────────────────

        Repeater {
            model: root.asleep ? [] : [-1, 1]

            Item {
                id: eye

                required property int modelData

                x: root.s * 0.5 + eye.modelData * root.s * root.gap - width / 2 + root.lookX * root.s * 0.06
                y: root.s * root.faceY + root.lookY * root.s * 0.045
                width: root.s * 0.19
                height: root.s * 0.24

                transform: Scale {
                    origin.y: eye.height / 2
                    yScale: root.blink
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: root.ink
                }

                Rectangle {
                    x: parent.width * 0.14
                    y: parent.height * 0.12
                    width: parent.width * 0.42
                    height: width
                    radius: width / 2
                    color: "#ffffff"
                }

                Rectangle {
                    x: parent.width * 0.48
                    y: parent.height * 0.64
                    width: parent.width * 0.24
                    height: width
                    radius: width / 2
                    opacity: 0.5
                    color: "#ffffff"
                }
            }
        }

        // Shut, and curved the way an eye closes.
        Repeater {
            model: root.asleep ? [-1, 1] : []

            Shape {
                required property int modelData

                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: root.ink
                    strokeWidth: root.s * 0.04
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    startX: root.s * (0.5 + modelData * root.gap) - root.s * 0.08
                    startY: root.s * (root.faceY + 0.10)

                    PathQuad {
                        controlX: root.s * (0.5 + modelData * root.gap)
                        controlY: root.s * (root.faceY + 0.02)
                        x: root.s * (0.5 + modelData * root.gap) + root.s * 0.08
                        y: root.s * (root.faceY + 0.10)
                    }
                }
            }
        }

        // ── COLOUR UNDER THE EYES ───────────────────────────────────────────────

        Repeater {
            model: [-1, 1]

            Rectangle {
                required property int modelData

                x: root.s * 0.5 + modelData * root.s * 0.28 - width / 2
                y: root.s * (root.mouthY - 0.07)
                width: root.s * 0.12
                height: root.s * 0.06
                radius: height / 2
                opacity: 0.4
                color: root.blush
            }
        }

        // ── MOUTH ───────────────────────────────────────────────────────────────

        Shape {
            visible: root.mood === "content" || root.asleep
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.ink
                strokeWidth: root.s * 0.045
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                startX: root.s * 0.43
                startY: root.s * root.mouthY

                PathQuad {
                    controlX: root.s * 0.5
                    controlY: root.s * (root.mouthY + (root.asleep ? 0.05 : 0.08))
                    x: root.s * 0.57
                    y: root.s * root.mouthY
                }
            }
        }

        // Open, flat on top and round below.
        Shape {
            visible: root.mood === "beaming"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: root.ink
                strokeWidth: 0
                startX: root.s * 0.38
                startY: root.s * (root.mouthY - 0.01)

                PathLine { x: root.s * 0.62; y: root.s * (root.mouthY - 0.01) }
                PathCubic {
                    control1X: root.s * 0.62; control1Y: root.s * (root.mouthY + 0.15)
                    control2X: root.s * 0.38; control2Y: root.s * (root.mouthY + 0.15)
                    x: root.s * 0.38;         y: root.s * (root.mouthY - 0.01)
                }
            }
        }

        Rectangle {
            visible: root.mood === "peckish"
            x: root.s * 0.5 - width / 2
            y: root.s * (root.mouthY + 0.01)
            width: root.s * 0.16
            height: root.s * 0.045
            radius: height / 2
            color: root.ink
        }

        Shape {
            visible: root.mood === "lonely"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.ink
                strokeWidth: root.s * 0.045
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                startX: root.s * 0.43
                startY: root.s * (root.mouthY + 0.05)

                PathQuad {
                    controlX: root.s * 0.5; controlY: root.s * (root.mouthY - 0.03)
                    x: root.s * 0.57;       y: root.s * (root.mouthY + 0.05)
                }
            }
        }
    }
}
