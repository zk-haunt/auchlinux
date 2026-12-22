import QtQuick

// Smooth wheel and touchpad scrolling for a Flickable, as a browser glides
// (Qt's own flings and brakes). Each notch moves a goal the view eases
// toward, so quick notches blend; a touchpad follows the fingers, then coasts.
// Put it inside the Flickable and set `flickable`. scrollTo(y), by(dy),
// page(dir), toTop() and toBottom() glide too (the scrolling keys use them).
WheelHandler {
    id: root

    required property Flickable flickable
    // pixels per notch of a mouse wheel
    property real step: 110
    // half-life to the goal, ms: per notch, for a jump to an end, coasting
    property real halfLife: 55
    property real jumpHalfLife: 45
    property real coastHalfLife: 140

    readonly property bool gliding: glide.running
    // where the view is heading, and the half-life in use
    property real goal: 0
    property real settle: halfLife
    // the fingers' last speed (px/s) and when
    property real speed: 0
    property double lastAt: 0

    signal moved

    function top() {
        return flickable.originY - flickable.topMargin;
    }

    function bottom() {
        return Math.max(top(), flickable.originY + flickable.contentHeight + flickable.bottomMargin - flickable.height);
    }

    function clamp(y) {
        return Math.max(top(), Math.min(bottom(), y));
    }

    function scrollTo(y, half) {
        goal = clamp(y);
        settle = half ?? halfLife;
        glide.start();
    }

    // from where it's heading, so notches add up
    function by(dy, half) {
        scrollTo((glide.running ? goal : flickable.contentY) + dy, half);
    }

    function page(dir) {
        by(dir * flickable.height * 0.9);
    }

    function toTop() {
        scrollTo(-Infinity, jumpHalfLife);
    }

    function toBottom() {
        scrollTo(Infinity, jumpHalfLife);
    }

    // the fingers moved the content by `dy` px (positive: down)
    function finger(dy) {
        const now = Date.now();
        const dt = lastAt > 0 ? Math.max(4, now - lastAt) : 16;
        // a short average, so one odd event doesn't throw the speed
        const v = -dy / dt * 1000;
        speed = lastAt > 0 && now - lastAt < 100 ? speed * 0.5 + v * 0.5 : v;
        lastAt = now;
        glide.stop();
        goal = clamp(flickable.contentY - dy);
        flickable.contentY = goal;
        liftTimer.restart();
        moved();
    }

    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    orientation: Qt.Vertical

    onWheel: event => {
        const pixels = event.pixelDelta.y !== 0;
        const dy = pixels ? event.pixelDelta.y : event.angleDelta.y / 120 * root.step;
        if (dy === 0) {
            event.accepted = false;
            return;
        }
        if (pixels)
            root.finger(dy);
        else
            root.by(-dy);
    }

    property FrameAnimation glide: FrameAnimation {
        onTriggered: {
            const f = root.flickable;
            // the content can change size mid-glide
            root.goal = root.clamp(root.goal);
            const d = root.goal - f.contentY;
            const share = 1 - Math.pow(0.5, Math.min(frameTime, 0.05) * 1000 / root.settle);
            // under half a pixel a frame: land and stop
            if (Math.abs(d) * share < 0.4) {
                f.contentY = root.goal;
                stop();
            } else {
                f.contentY += d * share;
            }
            root.moved();
        }
    }

    // no finger event for a moment: they lifted; coast at their speed
    property Timer liftTimer: Timer {
        interval: 60
        onTriggered: {
            if (Math.abs(root.speed) > 150)
                root.by(Math.max(-2500, Math.min(2500, root.speed * 0.3)), root.coastHalfLife);
            root.speed = 0;
            root.lastAt = 0;
        }
    }
}
