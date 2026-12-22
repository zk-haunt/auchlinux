.pragma library

// The outlines of end-4's cookie clock and its date bubbles, as lists of cubic
// Beziers in the unit square; ported from end-4's rounded-polygon-qmljs
// (Apache-2.0, after androidx.graphics.shapes): shapes/rounded-polygon.js,
// rounded-corner.js, cubic.js and material-shapes.js, and from end-4's
// dots-hyprland (GPL-3.0), modules/common/widgets/MaterialCookie.qml, for which
// shape a number of sides gives. Only what those shapes use is here: no
// smoothing, no feature morphing.
//
// A cubic is [x0, y0, control0x, control0y, control1x, control1y, x1, y1].

var EPS = 1e-4;

function line(x0, y0, x1, y1) {
    return [x0, y0, x0 + (x1 - x0) / 3, y0 + (y1 - y0) / 3, x0 + (x1 - x0) * 2 / 3, y0 + (y1 - y0) * 2 / 3, x1, y1];
}

// One cubic for the arc round (cx, cy) from (x0, y0) to (x1, y1).
function arc(cx, cy, x0, y0, x1, y1) {
    const r0 = Math.hypot(x0 - cx, y0 - cy), r1 = Math.hypot(x1 - cx, y1 - cy);
    const u0x = (x0 - cx) / r0, u0y = (y0 - cy) / r0;
    const u1x = (x1 - cx) / r1, u1y = (y1 - cy) / r1;
    // each radius turned a quarter, the direction the arc leaves in
    const t0x = -u0y, t0y = u0x, t1x = -u1y, t1y = u1x;
    const clockwise = t0x * (x1 - cx) + t0y * (y1 - cy) >= 0;
    const cos = u0x * u1x + u0y * u1y;
    if (cos > 0.999)
        return line(x0, y0, x1, y1);
    const k = r0 * 4 / 3 * (Math.sqrt(2 * (1 - cos)) - Math.sqrt(1 - cos * cos)) / (1 - cos) * (clockwise ? 1 : -1);
    return [x0, y0, x0 + t0x * k, y0 + t0y * k, x1 - t1x * k, y1 - t1y * k, x1, y1];
}

function zeroLength(c) {
    return Math.abs(c[0] - c[6]) < EPS && Math.abs(c[1] - c[7]) < EPS;
}

// The corner at b between a and c, rounded by `radius`: the unit vectors along
// its two sides and how far from b the rounding starts, if it had room.
function corner(a, b, c, radius) {
    const k = { b: b, radius: radius, d1x: 0, d1y: 0, d2x: 0, d2y: 0, cut: 0 };
    const v1x = a[0] - b[0], v1y = a[1] - b[1], v2x = c[0] - b[0], v2y = c[1] - b[1];
    const l1 = Math.hypot(v1x, v1y), l2 = Math.hypot(v2x, v2y);
    if (l1 > 0 && l2 > 0) {
        k.d1x = v1x / l1;
        k.d1y = v1y / l1;
        k.d2x = v2x / l2;
        k.d2y = v2y / l2;
        const cos = k.d1x * k.d2x + k.d1y * k.d2y;
        const sin = Math.sqrt(1 - cos * cos);
        // where a circle of that radius touches the sides: tan(A/2) = sin/(1+cos)
        k.cut = sin > 1e-3 ? radius * (cos + 1) / sin : 0;
    } else {
        k.radius = 0;
    }
    return k;
}

// The arc that rounds a corner, given the room its two sides leave it.
function round(k, room0, room1) {
    const room = Math.min(room0, room1);
    if (k.cut < EPS || room < EPS || k.radius < EPS)
        return [line(k.b[0], k.b[1], k.b[0], k.b[1])];
    const cut = Math.min(room, k.cut);
    const r = k.radius * cut / k.cut;
    const away = Math.sqrt(r * r + cut * cut);
    const mx = (k.d1x + k.d2x) / 2, my = (k.d1y + k.d2y) / 2, ml = Math.hypot(mx, my);
    const cx = k.b[0] + mx / ml * away, cy = k.b[1] + my / ml * away;
    return [arc(cx, cy, k.b[0] + k.d1x * cut, k.b[1] + k.d1y * cut, k.b[0] + k.d2x * cut, k.b[1] + k.d2y * cut)];
}

// A polygon with each vertex rounded by its radius: the arcs, and the straight
// sides between them. Where two corners want more of a side than it has, both
// take less.
function polygon(vs, radii) {
    const n = vs.length;
    const corners = vs.map((v, i) => corner(vs[(i + n - 1) % n], v, vs[(i + 1) % n], radii[i]));
    const share = vs.map((v, i) => {
        const w = vs[(i + 1) % n];
        const want = corners[i].cut + corners[(i + 1) % n].cut;
        const side = Math.hypot(v[0] - w[0], v[1] - w[1]);
        return want > side ? side / want : 1;
    });
    const rounded = corners.map((k, i) => round(k, k.cut * share[(i + n - 1) % n], k.cut * share[i]));
    const out = [];
    for (let i = 0; i < n; i++) {
        const here = rounded[i], next = rounded[(i + 1) % n];
        for (const c of here)
            out.push(c);
        const end = here[here.length - 1], start = next[0];
        out.push(line(end[6], end[7], start[0], start[1]));
    }
    return out.filter(c => !zeroLength(c));
}

function mapped(cubics, f) {
    return cubics.map(c => {
        const p0 = f(c[0], c[1]), p1 = f(c[2], c[3]), p2 = f(c[4], c[5]), p3 = f(c[6], c[7]);
        return [p0[0], p0[1], p1[0], p1[1], p2[0], p2[1], p3[0], p3[1]];
    });
}

// Turned by `deg` about the origin (clockwise on screen).
function rotated(cubics, deg) {
    const a = deg * Math.PI / 180, s = Math.sin(a), c = Math.cos(a);
    return mapped(cubics, (x, y) => [c * x - s * y, s * x + c * y]);
}

// Scaled and moved to fill the unit square, centred along the shorter side.
// The bounds are the extremes of the anchors and control points, as the
// library's calculateBounds(approximate) takes them.
function normalised(cubics) {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const c of cubics) {
        for (let i = 0; i < 8; i += 2) {
            x0 = Math.min(x0, c[i]);
            x1 = Math.max(x1, c[i]);
            y0 = Math.min(y0, c[i + 1]);
            y1 = Math.max(y1, c[i + 1]);
        }
    }
    const side = Math.max(x1 - x0, y1 - y0);
    const ox = (side - (x1 - x0)) / 2 - x0, oy = (side - (y1 - y0)) / 2 - y0;
    return mapped(cubics, (x, y) => [(x + ox) / side, (y + oy) / side]);
}

// A regular star: `n` points out to radius 1, `inner` between them.
function star(n, inner, radius) {
    const vs = [];
    for (let i = 0; i < n; i++) {
        const a = Math.PI / n * 2 * i, b = Math.PI / n * (2 * i + 1);
        vs.push([Math.cos(a), Math.sin(a)], [inner * Math.cos(b), inner * Math.sin(b)]);
    }
    return polygon(vs, vs.map(() => radius));
}

// Points [x, y, radius] repeated `reps` times round (0.5, 0.5).
function custom(points, reps) {
    const vs = [], radii = [];
    for (let i = 0; i < points.length * reps; i++) {
        const p = points[i % points.length];
        const a = Math.floor(i / points.length) * 360 / reps * Math.PI / 180;
        const dx = p[0] - 0.5, dy = p[1] - 0.5;
        vs.push([0.5 + dx * Math.cos(a) - dy * Math.sin(a), 0.5 + dx * Math.sin(a) + dy * Math.cos(a)]);
        radii.push(p[2]);
    }
    return polygon(vs, radii);
}

// The face: end-4's MaterialCookie. 4, 6, 7, 9 and 12 sides are Material's own
// cookies; any other number is a star with that many points, its corners
// rounded the less the more there are. 0 and 1 are a circle.
function cookie(sides) {
    sides = Math.max(0, Math.round(sides));
    if (sides <= 1)
        return normalised(rotated(polygon(Array.from({ length: 10 }, (_, i) => {
            const a = Math.PI / 10 * 2 * i, r = 1 / Math.cos(Math.PI / 10);
            return [r * Math.cos(a), r * Math.sin(a)];
        }), new Array(10).fill(1)), 45));
    if (sides === 4)
        return normalised(custom([[1.237, 1.236, 0.258], [0.5, 0.918, 0.233]], 4));
    if (sides === 6)
        return normalised(custom([[0.723, 0.884, 0.394], [0.5, 1.099, 0.398]], 6));
    if (sides === 7) {
        // turned 5 x 360/28 degrees, then fitted again
        return normalised(rotated(normalised(star(7, 0.75, 0.5)), 5 * 360 / 28));
    }
    if (sides === 9)
        return normalised(rotated(star(9, 0.8, 0.5), 30));
    if (sides === 12)
        return normalised(rotated(star(12, 0.8, 0.5), 30));
    return normalised(rotated(star(sides, 0.8, (sides < 17 ? 1.5 : 1.1) / sides), 30));
}

// end-4's first face (SineCookie.qml, their "old sine wave cookie"): a circle
// with a sine wave round its edge, `sides` crests, a fiftieth of the size high,
// as 360 straight steps.
function sine(sides) {
    const amp = 1 / 50, steps = 360, out = [];
    const at = i => {
        const a = i / steps * 2 * Math.PI;
        const r = 0.5 - amp + Math.sin(a * sides + Math.PI / 2) * amp;
        return [0.5 + Math.cos(a) * r, 0.5 + Math.sin(a) * r];
    };
    for (let i = 0; i < steps; i++) {
        const p = at(i), q = at(i + 1);
        out.push(line(p[0], p[1], q[0], q[1]));
    }
    return out;
}

// The day's bubble in the date style "bubble".
function pentagon() {
    return normalised(custom([[0.828, 0.97, 0.169], [0.172, 0.97, 0.169], [-0.03, 0.365, 0.164], [0.5, -0.009, 0.172], [1.03, 0.365, 0.164]], 1));
}

// The month's.
function pill() {
    return normalised(rotated(custom([[0.428, -0.001, 0.426], [0.961, 0.039, 0.426], [1.001, 0.428, 0], [1.0, 0.609, 1.0]], 2), 180));
}

// An outline as `n` distances from the middle of the square, one every
// 360/n degrees from 3 o'clock, so one shape can be blended into another
// (the faces are all star-shaped about the middle).
function radii(cubics, n) {
    const turn = 2 * Math.PI;
    const th = [], rr = [];
    for (const c of cubics) {
        for (let i = 0; i < 16; i++) {
            const t = i / 16, u = 1 - t;
            const x = u * u * u * c[0] + 3 * t * u * u * c[2] + 3 * t * t * u * c[4] + t * t * t * c[6] - 0.5;
            const y = u * u * u * c[1] + 3 * t * u * u * c[3] + 3 * t * t * u * c[5] + t * t * t * c[7] - 0.5;
            let a = Math.atan2(y, x);
            if (th.length > 0)
                a += Math.round((th[th.length - 1] - a) / turn) * turn;
            th.push(a);
            rr.push(Math.hypot(x, y));
        }
    }
    if (th[th.length - 1] < th[0]) {
        th.reverse();
        rr.reverse();
    }
    th.push(th[0] + turn);
    rr.push(rr[0]);
    const out = [];
    for (let i = 0; i < n; i++) {
        let a = turn * i / n;
        a += Math.ceil((th[0] - a) / turn) * turn;
        let lo = 0, hi = th.length - 1;
        while (hi - lo > 1) {
            const mid = (lo + hi) >> 1;
            if (th[mid] <= a)
                lo = mid;
            else
                hi = mid;
        }
        out.push(rr[lo] + (rr[hi] - rr[lo]) * ((a - th[lo]) / (th[hi] - th[lo] || 1)));
    }
    return out;
}
