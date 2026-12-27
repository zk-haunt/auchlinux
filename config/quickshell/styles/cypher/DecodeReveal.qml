import QtQuick
import "cy.js" as C

// Arrives and leaves with a wipe, as if decoded line by line: uncovered top
// down behind a bright scan line, covered bottom up on leaving. Its children
// are what it shows; `shown` says whether it's there.
Item {
    id: g

    property bool shown: false
    default property alias content: inner.data
    // how much of it shows: 0 none, 1 all
    property real p: shown ? 1 : 0
    // still on its way in or out
    readonly property bool busy: p > 0 && p < 1

    visible: shown || p > 0

    Behavior on p {
        NumberAnimation {
            duration: g.shown ? C.revealIn : C.revealOut
            easing.type: g.shown ? Easing.OutCubic : Easing.InCubic
        }
    }

    Item {
        id: clipper

        width: g.width
        height: Math.ceil(g.height * g.p)
        clip: g.p < 1
        opacity: 0.4 + 0.6 * g.p

        Item {
            id: inner

            width: g.width
            height: g.height
        }
    }

    // the scan line where the wipe has got to
    Rectangle {
        y: Math.max(0, clipper.height - 2)
        width: g.width
        height: 2
        color: C.cyan
        visible: g.busy
        opacity: 0.9
    }
}
