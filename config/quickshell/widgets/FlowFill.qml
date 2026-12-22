import QtQuick

// A fill whose colours drift sideways without a seam (each stop walks
// round three colours). Used by aluminium's lively bar and the edge line;
// moves only while `running`.
Rectangle {
    id: root

    property color a
    property color b
    property color c
    property bool running: true
    property real t: 0

    // the colour a fraction `x` round a → b → c → a
    function at(x) {
        const u = (((x % 1) + 1) % 1) * 3, i = Math.floor(u), f = u - i;
        const cs = [a, b, c], p = cs[i], q = cs[(i + 1) % 3];
        return Qt.rgba(p.r + (q.r - p.r) * f, p.g + (q.g - p.g) * f, p.b + (q.b - p.b) * f, p.a + (q.a - p.a) * f);
    }

    NumberAnimation on t {
        from: 1
        to: 0
        duration: 7000
        loops: Animation.Infinite
        running: root.running && root.visible
    }

    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: root.at(root.t) }
        GradientStop { position: 0.34; color: root.at(root.t + 0.22) }
        GradientStop { position: 0.67; color: root.at(root.t + 0.44) }
        GradientStop { position: 1.0; color: root.at(root.t + 0.66) }
    }
}
