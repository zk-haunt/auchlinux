import QtQuick
import QtQuick.Shapes

// The bar's strip in the tabs look (Settings → Appearance → Corners: Tabs; after
// the Eclipse style's Convex bar, drawn here): a thin band
// along the bar's edge, the frame's width, with a tab hanging from it for
// each group of the bar (the start, the middle, the end), as deep as the bar.
// Each tab flares out where it meets the band and has rounded feet, so the
// band and the tabs read as one piece of the frame; between them the desktop
// shows. The tabs follow their groups as they grow and shrink (the middle
// one with the dynamic island: the volume coming up widens it).
//
// Drawn once for a bar along the top and turned for the other edges: every
// point (control points too) goes through `at(u, v)`, u along the bar, v in
// from its edge.
Shape {
    id: s

    // "top", "bottom", "left" or "right"
    property string edge: "top"
    // how deep the tabs are, and the band between them
    property real depth: 40
    property real band: 8
    property color fill: "black"
    // the tabs along the bar: [[from, to], ...], in order; one that runs
    // into the next becomes one with it
    property var tabs: []
    // how far a tab's top flares out, how tall the flare is, its feet's radius
    property real flare: 16
    property real flareHeight: 12
    property real foot: 14

    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property real length: vertical ? height : width

    function at(u, v) {
        const x = edge === "left" ? v : edge === "right" ? width - v : u;
        const y = edge === "top" ? v : edge === "bottom" ? height - v : u;
        return x.toFixed(2) + " " + y.toFixed(2);
    }

    function path() {
        const L = length, D = depth, b = band, fw = flare, fh = flareHeight, br = foot;
        if (L <= 0 || D <= 0)
            return "";
        // the tabs in order, merged where they would meet
        const list = [];
        const sorted = tabs.slice().sort((p, q) => p[0] - q[0]);
        for (const t of sorted) {
            const a = Math.max(0, Math.min(L, t[0])), e = Math.max(0, Math.min(L, t[1]));
            if (e - a < 2 * (fw + br))
                continue;
            const last = list[list.length - 1];
            if (last && a < last[1] + 2 * fw + 2 * br)
                last[1] = Math.max(last[1], e);
            else
                list.push([a, e]);
        }
        const P = (u, v) => s.at(u, v);
        let p = "M " + P(0, 0) + " ";
        let u = 0;
        // down the screen's edge if the first tab starts there, else the band
        if (list.length && list[0][0] <= 0.5)
            p += "L " + P(0, D) + " ";
        else
            p += "L " + P(0, b) + " ";
        for (let i = 0; i < list.length; i++) {
            const a = list[i][0], e = list[i][1];
            if (a > 0.5) {
                // along the band, then flare down into the tab
                p += "L " + P(a, b) + " ";
                p += "C " + P(a + fw * 0.55, b) + ", " + P(a + fw, b + fh * 0.45) + ", " + P(a + fw, b + fh) + " ";
                if (D - br > b + fh)
                    p += "L " + P(a + fw, D - br) + " ";
                p += "C " + P(a + fw, D - br * 0.45) + ", " + P(a + fw + br * 0.45, D) + ", " + P(a + fw + br, D) + " ";
            }
            if (e < L - 0.5) {
                // the tab's foot, and back up into the band
                p += "L " + P(e - fw - br, D) + " ";
                p += "C " + P(e - fw - br * 0.45, D) + ", " + P(e - fw, D - br * 0.45) + ", " + P(e - fw, D - br) + " ";
                if (D - br > b + fh)
                    p += "L " + P(e - fw, b + fh) + " ";
                p += "C " + P(e - fw, b + fh * 0.45) + ", " + P(e - fw * 0.55, b) + ", " + P(e, b) + " ";
                u = e;
            } else {
                p += "L " + P(L, D) + " ";
                u = L;
            }
        }
        if (u < L - 0.5)
            p += "L " + P(L, b) + " ";
        p += "L " + P(L, 0) + " Z";
        return p;
    }

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: s.fill
        strokeColor: "transparent"
        strokeWidth: 0

        PathSvg {
            path: s.path()
        }
    }
}
