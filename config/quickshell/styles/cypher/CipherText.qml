import QtQuick
import "cy.js" as C

// Text that decodes into place (the cypher touch): when `plain` changes or comes
// into view, letters and digits run through random glyphs and settle left to
// right in about 400 ms; spaces and punctuation stay; plain text otherwise.
Text {
    id: t

    // what it says
    property string plain: ""
    // decode again each time it comes into view
    property bool onShow: true
    // the first this many characters never scramble (only what's new does)
    property int keep: 0
    property int frame: C.decodeFrames
    property string shownText: plain

    function decode() {
        if (plain === "") {
            shownText = "";
            return;
        }
        frame = 0;
        tick.restart();
    }

    text: shownText
    font.family: C.mono

    onPlainChanged: decode()
    onVisibleChanged: if (visible && onShow) decode()
    Component.onCompleted: if (onShow) decode()

    Timer {
        id: tick

        interval: C.decodeStep
        repeat: true
        onTriggered: {
            t.frame++;
            const p = t.plain;
            if (t.frame >= C.decodeFrames) {
                stop();
                t.shownText = p;
                return;
            }
            // settled from the left, a few more each frame
            const settled = Math.max(t.keep, Math.floor(p.length * t.frame / C.decodeFrames));
            let s = "";
            for (let i = 0; i < p.length; i++) {
                const c = p[i];
                s += i < settled || !/[A-Za-z0-9]/.test(c) ? c : C.glyphs[Math.floor(Math.random() * C.glyphs.length)];
            }
            t.shownText = s;
        }
    }
}
