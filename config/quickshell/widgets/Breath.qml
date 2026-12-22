import QtQuick

// A slow breath for a resting character (the bar pet, Bubbles): `value`
// goes 0 → 1 → 0 once per `duration`, `loops` times (or while `running`).
// A timer steps it 15 times a second: an endless animation would redraw the
// whole layer at 60 fps all day.
QtObject {
    id: root

    // one breath, in and out
    property int duration: 3400
    // breaths per start(); -1: until `running` is set false
    property int loops: -1
    property bool running: false
    property real value: 0

    property real _from: 0
    property int _left: 0

    function start() {
        _left = loops;
        running = true;
    }

    function stop() {
        running = false;
    }

    onRunningChanged: {
        if (running) {
            _from = Date.now();
            if (_left === 0)
                _left = loops;
        } else {
            value = 0;
            _left = 0;
        }
    }

    property Timer _tick: Timer {
        interval: 66
        repeat: true
        running: root.running
        onTriggered: {
            const t = (Date.now() - root._from) / Math.max(1, root.duration);
            if (root.loops > 0 && t >= root._left) {
                root.running = false;
                return;
            }
            root.value = (1 - Math.cos(2 * Math.PI * t)) / 2;
        }
    }
}
