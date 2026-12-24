import QtQuick

// One typed character as a shape (a copy of PasswordShape in the lock's
// quickshell/lock/LockSurface.qml, after end-4's): clover, rounded triangle,
// circle, burst, diamond, pill, pentagon (`kind`, 0-6), drawn at any size.
Canvas {
    id: root

    property int kind: 0
    // drawn solid and faded as a whole: a see-through colour would show where
    // the clover's leaves and the rounded edges overlap
    property color color: "white"

    width: 18
    height: 18
    opacity: 0.82

    onColorChanged: requestPaint()
    onKindChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        const r = Math.min(width, height) / 2;
        ctx.reset();
        ctx.translate(width / 2, height / 2);
        ctx.fillStyle = root.color;
        ctx.strokeStyle = root.color;
        ctx.lineJoin = "round";

        // a polygon of `n` corners, rounded by a thick round-joined edge
        const polygon = (n, turn, size) => {
            ctx.beginPath();
            for (let i = 0; i < n; i++) {
                const a = turn + i * 2 * Math.PI / n;
                const x = Math.sin(a) * size, y = -Math.cos(a) * size;
                if (i === 0)
                    ctx.moveTo(x, y);
                else
                    ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.lineWidth = r * 0.35;
            ctx.stroke();
            ctx.fill();
        };

        switch (root.kind % 7) {
        case 0:
            // clover: four round leaves
            for (const [x, y] of [[0, -0.42], [0.42, 0], [0, 0.42], [-0.42, 0]]) {
                ctx.beginPath();
                ctx.arc(x * r, y * r, r * 0.56, 0, 2 * Math.PI);
                ctx.fill();
            }
            break;
        case 1:
            ctx.translate(0, r * 0.12);
            polygon(3, 0, r * 0.82);
            break;
        case 2:
            ctx.beginPath();
            ctx.arc(0, 0, r * 0.95, 0, 2 * Math.PI);
            ctx.fill();
            break;
        case 3:
            // burst: a soft ten-point sun
            ctx.beginPath();
            for (let i = 0; i <= 120; i++) {
                const a = i * 2 * Math.PI / 120;
                const rr = r * (0.84 + 0.14 * Math.cos(10 * a));
                const x = Math.sin(a) * rr, y = -Math.cos(a) * rr;
                if (i === 0)
                    ctx.moveTo(x, y);
                else
                    ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.fill();
            break;
        case 4:
            polygon(4, 0, r * 0.8);
            break;
        case 5:
            // pill: a rounded bar, wider than tall
            ctx.beginPath();
            ctx.moveTo(-r * 0.55, -r * 0.5);
            ctx.lineTo(r * 0.55, -r * 0.5);
            ctx.arc(r * 0.55, 0, r * 0.5, -Math.PI / 2, Math.PI / 2);
            ctx.lineTo(-r * 0.55, r * 0.5);
            ctx.arc(-r * 0.55, 0, r * 0.5, Math.PI / 2, 3 * Math.PI / 2);
            ctx.closePath();
            ctx.fill();
            break;
        default:
            polygon(5, 0, r * 0.8);
        }
    }
}
