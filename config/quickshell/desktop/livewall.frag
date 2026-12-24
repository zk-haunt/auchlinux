#version 440
// "Space" live wallpaper (LiveWallpaper.qml; ideas after elifouts, our own
// drawing): sky, stars, galaxy band, moon, four hill ranges with pines,
// shooting stars, ships. `seed` picks the world; `pan` gives per-workspace
// parallax. Optional: rocks, lit bases, a lantern traveller, and sea or city
// scenes instead of the near hills.
// Build: /usr/lib/qt6/bin/qsb --qt6 -o livewall.frag.qsb livewall.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // the screen, px
    float time;       // seconds, only while it moves
    float pan;        // in screen heights
    float seed;       // the world
    vec4 skyTop;      // the sky overhead
    vec4 skyLow;      // the sky at the horizon: its glow, and the haze
    vec4 moonTint;
    vec4 hillFar;
    vec4 hillNear;
    vec4 light;       // stars, the galaxy, trails
    vec4 flags;       // x stars and galaxy, y shooting stars, z ships, w trees
    float moonAmount; // how much of the moon shows, 0..1
    float grain;      // Settings → Display → Grain on the wallpaper, 0..1
    vec4 flags2;      // x rocks and bases, y the traveller, z the scene: 0 hills, 1 sea, 2 city
};

// ── Noise ─────────────────────────────────────────────────────────────────
float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float noise1(float x) {
    float i = floor(x), f = fract(x);
    float u = f * f * (3.0 - 2.0 * f);
    return mix(hash11(i), hash11(i + 1.0), u);
}

float fbm1(float x) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise1(x);
        x = x * 2.03 + 17.1;
        a *= 0.5;
    }
    return v;
}

float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i), b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0)), d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = p * 2.02 + vec2(11.3, 7.7);
        a *= 0.5;
    }
    return v;
}

// ── The hills, far to near ────────────────────────────────────────────────
const float BASE[4] = float[4](0.40, 0.33, 0.25, 0.14);
const float AMP[4] = float[4](0.09, 0.07, 0.06, 0.055);
const float FREQ[4] = float[4](1.5, 2.1, 2.6, 1.7);
const float PAR[4] = float[4](0.15, 0.32, 0.6, 1.0);
const float FOG[4] = float[4](0.34, 0.2, 0.1, 0.0);
// the pines on each: how many per screen height, how likely, how tall
const float TDENS[4] = float[4](0.0, 26.0, 30.0, 13.0);
const float TPROB[4] = float[4](0.0, 0.42, 0.42, 0.36);
const float THEIGHT[4] = float[4](0.0, 0.032, 0.055, 0.095);

float ridge(int i, float x) {
    return BASE[i] + AMP[i] * (fbm1(x * FREQ[i] + seed * 7.31 + float(i) * 13.7) - 0.47) * 2.2;
}

// 0..1: inside one of layer i's pines
float pines(int i, float xw, float y, float px) {
    float dens = TDENS[i];
    float c = floor(xw * dens);
    float m = 0.0;
    for (int k = -1; k <= 1; k++) {
        float cc = c + float(k);
        // they grow in groves: likelier where a slow noise is high
        float grove = noise1(cc * 0.21 + seed * 3.3 + float(i) * 5.1);
        if (hash21(vec2(cc, float(i) * 7.0 + seed)) > TPROB[i] * smoothstep(0.3, 0.75, grove) * 2.0)
            continue;
        float tx = (cc + 0.15 + 0.7 * hash21(vec2(cc, 3.1 + seed))) / dens;
        float ground = ridge(i, tx);
        float th = THEIGHT[i] * (0.55 + 0.6 * hash21(vec2(cc, 9.7 + seed)));
        float t = (y - ground) / th;
        if (t < -0.1 || t > 1.0)
            continue;
        // three tiers, each a little wider at its foot
        float tier = 0.78 + 0.22 * (1.0 - fract(max(t, 0.0) * 3.0));
        float w = th * 0.13 * (1.0 - t) * tier + px * 0.5;
        m = max(m, smoothstep(px, -px, abs(xw - tx) - w));
    }
    return m;
}

// a landed ship: a long low wedge, its nose up the slope
float camp(float xw, float y, float px) {
    float sx = 0.25 + 1.3 * hash11(seed * 5.17 + 2.0);
    float ground = ridge(2, sx);
    float len = 0.055, h = 0.011;
    float u = (xw - sx) / len;          // 0 tail .. 1 nose
    float v = y - ground + 0.002;
    if (u < 0.0 || u > 1.0)
        return 0.0;
    float top = h * (1.0 - u * u) + 0.002;
    float fin = (u > 0.08 && u < 0.24) ? h * 1.7 * (1.0 - (u - 0.08) / 0.16) : 0.0;
    float hull = smoothstep(px, -px, v - max(top, fin));
    return hull * step(-0.004, v);
}

// rocks along the near hills: low rounded humps, a few to a screen
float rocks(float xw, float y, float px) {
    float dens = 9.0;
    float c = floor(xw * dens);
    float m = 0.0;
    for (int k = -1; k <= 1; k++) {
        float cc = c + float(k);
        if (hash21(vec2(cc, 21.0 + seed)) > 0.45)
            continue;
        float rx = (cc + 0.2 + 0.6 * hash21(vec2(cc, 5.5 + seed))) / dens;
        float ground = ridge(3, rx);
        float w = 0.018 + 0.03 * hash21(vec2(cc, 8.8 + seed));
        float h = w * (0.45 + 0.3 * hash21(vec2(cc, 2.2 + seed)));
        float u = (xw - rx) / w;
        if (abs(u) > 1.0)
            continue;
        float top = ground + h * sqrt(max(0.0, 1.0 - u * u)) * (1.0 + 0.15 * sin(u * 7.0 + cc));
        m = max(m, smoothstep(px, -px, y - top) * step(ground - 0.02, y));
    }
    return m;
}

// base: dome, lit window, mast light (returns the shape; `lit` = glow)
float bases(float xw, float y, float px, out float lit) {
    lit = 0.0;
    float dens = 2.2;
    float c = floor(xw * dens);
    float m = 0.0;
    for (int k = -1; k <= 1; k++) {
        float cc = c + float(k);
        if (hash21(vec2(cc, 33.0 + seed)) > 0.4)
            continue;
        float bx = (cc + 0.25 + 0.5 * hash21(vec2(cc, 6.1 + seed))) / dens;
        float ground = ridge(1, bx);
        float r = 0.012;
        vec2 d = vec2(xw - bx, y - ground);
        float dome = smoothstep(px, -px, length(d * vec2(1.0, 1.4)) - r) * step(0.0, d.y);
        float mast = smoothstep(px, -px, abs(d.x - r * 1.6) - px * 0.6) * step(0.0, d.y) * step(d.y, r * 2.4);
        m = max(m, max(dome, mast));
        float win = smoothstep(px * 1.5, 0.0, length(d - vec2(0.0, r * 0.45)) - px * 1.6);
        float tip = smoothstep(px * 4.0, 0.0, length(d - vec2(r * 1.6, r * 2.4)) - px) * (0.5 + 0.5 * sin(time * 2.1 + cc));
        lit = max(lit, max(win, tip));
    }
    return m;
}

// cloaked traveller with a lantern on the second range's peak, 2/3 of the time
float traveller(float xw, float y, float px, out float lamp) {
    lamp = 0.0;
    float best = -1.0, bx = 0.0;
    for (int k = 0; k < 24; k++) {
        float x = 0.1 + float(k) / 24.0 * 1.6;
        float r = ridge(1, x);
        if (r > best) {
            best = r;
            bx = x;
        }
    }
    float k = floor(time / 40.0);
    if (hash11(k * 1.7 + seed) > 0.66)
        return 0.0;
    float hgt = 0.026;
    vec2 d = vec2(xw - bx, y - best);
    if (d.y < -0.002 || d.y > hgt * 1.2 || abs(d.x) > hgt)
        return 0.0;
    float t = d.y / hgt;
    // the cloak: wide at the foot, narrowing to the shoulders, then a head
    float body = smoothstep(px, -px, abs(d.x) - mix(0.0075, 0.0035, clamp(t / 0.78, 0.0, 1.0))) * step(t, 0.78);
    float head = smoothstep(px, -px, length(d - vec2(0.0, hgt * 0.88)) - 0.0034);
    float staff = smoothstep(px, -px, abs(d.x - 0.008) - px * 0.6) * step(t, 1.05);
    lamp = smoothstep(px * 10.0, 0.0, length(d - vec2(0.008, hgt * 1.05)) - px * 1.5) * (0.75 + 0.25 * sin(time * 3.0));
    return max(max(body, head), staff);
}

// ── Lights in the sky ─────────────────────────────────────────────────────
float stars(vec2 p, float band, float px) {
    float s = 0.0;
    for (int layer = 0; layer < 2; layer++) {
        // as many per pixel on any screen, and few in a small preview
        float scale = (layer == 0 ? 150.0 : 55.0) * clamp(size.y / 1080.0, 0.15, 2.0);
        float thr = (layer == 0 ? 0.976 : 0.991) - band * 0.03;
        vec2 q = p * scale;
        vec2 c = floor(q);
        float h = hash21(c + seed * 1.3 + float(layer) * 41.0);
        if (h < thr)
            continue;
        vec2 o = vec2(hash21(c + 1.7), hash21(c + 4.3));
        vec2 sp = (c + 0.2 + 0.6 * o) / scale;
        float d = length(p - sp) / px;
        float b = (h - thr) / (1.0 - thr);
        float tw = 0.6 + 0.4 * sin(time * (0.7 + 2.2 * o.x) + o.y * 6.283);
        float r = layer == 0 ? 1.1 : 1.7;
        s += smoothstep(r + 0.6, 0.0, d) * (0.3 + 0.7 * b) * tw;
    }
    return s;
}

float segment(vec2 p, vec2 a, vec2 b, out float along) {
    vec2 ab = b - a;
    float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
    along = t;
    return length(p - a - ab * t);
}

void main() {
    float aspect = size.x / size.y;
    float px = 1.0 / size.y;
    vec2 p = vec2(qt_TexCoord0.x * aspect, 1.0 - qt_TexCoord0.y);

    // ── The sky ───────────────────────────────────────────────────────────
    float t = smoothstep(0.26, 0.95, p.y);
    vec3 col = mix(skyLow.rgb, skyTop.rgb, pow(t, 0.55));
    col += skyLow.rgb * 0.3 * exp(-max(0.0, p.y - 0.32) * 10.0);

    // where the moon is, so it hides the stars behind it
    vec2 mc = vec2(aspect * (0.36 + 0.28 * hash11(seed * 3.7 + 1.0)) - pan * 0.08, 0.46);
    float mr = 0.3;
    float md = length(p - mc);
    float behindMoon = smoothstep(mr + px, mr - px, md) * moonAmount;

    vec2 ps = p + vec2(pan * 0.03, 0.0);
    // the galaxy: a soft band across, cloudy, thick with stars
    float band = 0.0;
    if (flags.x > 0.5) {
        vec2 n = normalize(vec2(0.42, 1.0));
        float d = dot(ps - vec2(0.2 * aspect, 0.98), n);
        band = exp(-(d * d) / (0.11 * 0.11));
        if (band > 0.01) {
            float cloud = fbm2(ps * vec2(3.2, 5.0) + seed);
            col += light.rgb * band * (0.25 + 0.75 * cloud) * 0.09 * smoothstep(0.35, 0.7, p.y);
        }
        float sky = smoothstep(0.34, 0.7, p.y) * (1.0 - behindMoon * 0.95);
        col += light.rgb * stars(ps, band, px) * sky;
    }

    // ── The moon ──────────────────────────────────────────────────────────
    if (moonAmount > 0.0) {
        col += moonTint.rgb * 0.09 * moonAmount * exp(-max(0.0, md - mr) * 7.0);
        if (md < mr + px * 2.0) {
            float disc = smoothstep(mr + px, mr - px, md);
            float maria = fbm2((p - mc) * 5.0 + seed * 2.0);
            float craters = noise2((p - mc) * 26.0 + seed);
            vec3 mcol = moonTint.rgb * (0.78 + 0.3 * maria - 0.06 * craters);
            mcol *= 0.82 + 0.18 * sqrt(max(0.0, 1.0 - (md / mr) * (md / mr)));
            col = mix(col, mcol, disc * moonAmount);
        }
    }

    // ── A shooting star now and then ──────────────────────────────────────
    if (flags.y > 0.5) {
        float period = 6.5;
        float k = floor(time / period);
        if (hash11(k * 1.37 + seed) < 0.6) {
            float off = hash11(k * 2.11 + 0.5) * (period - 1.2);
            float tt = (time - k * period - off) / 0.9;
            if (tt >= 0.0 && tt <= 1.0) {
                float side = hash11(k * 3.3) < 0.5 ? -1.0 : 1.0;
                vec2 s = vec2(aspect * (0.15 + 0.7 * hash11(k * 4.9)), 0.68 + 0.27 * hash11(k * 6.1));
                vec2 dir = normalize(vec2(side, -0.42));
                vec2 head = s + dir * 0.5 * tt;
                vec2 tail = head - dir * 0.11 * (1.0 - 0.5 * tt);
                float along;
                float d = segment(p, tail, head, along);
                col += light.rgb * smoothstep(1.4 * px, 0.0, d) * along * along * (1.0 - tt) * 1.3;
            }
        }
    }

    // ── A ship crossing, with its trail ───────────────────────────────────
    float shipMask = 0.0;
    if (flags.z > 0.5) {
        float period = 24.0;
        float k = floor(time / period);
        float tt = (time - k * period) / 16.0;
        if (hash11(k * 1.91 + seed) < 0.75 && tt <= 1.0) {
            float dir = hash11(k * 2.7) < 0.5 ? -1.0 : 1.0;
            float y = 0.56 + 0.24 * hash11(k * 3.9);
            float x = dir > 0.0 ? mix(-0.15, aspect + 0.15, tt) : mix(aspect + 0.15, -0.15, tt);
            float u = (p.x - x) * dir;          // ahead of the nose: > 0
            float v = p.y - y;
            // the trail: a thin line behind it, fading
            if (u < 0.0 && u > -0.4) {
                float fade = pow(1.0 + u / 0.4, 1.6);
                col += light.rgb * smoothstep(1.3 * px, 0.0, abs(v)) * fade * 0.75;
            }
            // the ship: a dart, nose first, with swept wings
            if (u < 0.002 && u > -0.03) {
                float back = -u / 0.03;
                float body = smoothstep(px, -px, abs(v) - (0.0012 + 0.0035 * back));
                float wing = (back > 0.45 && back < 0.95) ? smoothstep(px, -px, abs(v + 0.002) - 0.006 * (back - 0.45)) : 0.0;
                shipMask = max(body, wing);
            }
        }
    }
    col = mix(col, hillNear.rgb, shipMask * 0.9);

    // ── Hills and pines ──
    // (sea and city keep only the far ranges)
    int scene = int(flags2.z + 0.5);
    int layers = scene == 0 ? 4 : 2;
    float glow = 0.0;
    for (int i = 0; i < layers; i++) {
        float xw = p.x + pan * PAR[i];
        float r = ridge(i, xw);
        float m = smoothstep(r + px, r - px, p.y);
        if (flags.w > 0.5 && i > 0)
            m = max(m, pines(i, xw, p.y, px));
        if (flags.z > 0.5 && i == 2)
            m = max(m, camp(xw, p.y, px));
        if (flags2.x > 0.5 && i == 3)
            m = max(m, rocks(xw, p.y, px));
        if (flags2.x > 0.5 && i == 1) {
            float lit;
            m = max(m, bases(xw, p.y, px, lit));
            glow = max(glow, lit);
        }
        if (flags2.y > 0.5 && i == 1) {
            float lamp;
            m = max(m, traveller(xw, p.y, px, lamp));
            glow = max(glow, lamp);
        }
        if (m <= 0.0)
            continue;
        vec3 lc = mix(hillFar.rgb, hillNear.rgb, pow(float(i) / 3.0, 0.7));
        lc = mix(lc, skyLow.rgb, FOG[i]);
        // the top of each range a little lighter, so the ranges part
        float rim = smoothstep(r - 0.07, r, p.y);
        lc = mix(lc, mix(lc, skyLow.rgb, 0.3), rim * (0.4 - 0.1 * float(i)));
        col = mix(col, lc, m);
        // haze lying in the valley in front of it
        if (i < 3) {
            float haze = exp(-max(0.0, p.y - (BASE[i + 1] - AMP[i + 1])) * 14.0) * 0.18 * FOG[i];
            col = mix(col, skyLow.rgb, clamp(haze, 0.0, 1.0));
        }
    }

    // the bases' windows and the traveller's lantern, warm
    col += vec3(1.0, 0.78, 0.45) * glow * 0.9;

    // ── The sea: in front of the far ranges, the moon's path on it ───────
    if (scene == 1) {
        float horizon = BASE[1] - AMP[1] * 0.6;
        if (p.y < horizon) {
            float depth = (horizon - p.y) / horizon;          // 0 far .. 1 near
            vec3 water = mix(mix(skyLow.rgb, hillFar.rgb, 0.55), hillNear.rgb, pow(depth, 0.6));
            // waves: lines that get bigger and slower towards you
            float wy = p.y * (60.0 / (0.25 + depth * 2.0));
            float wave = sin(wy * 6.283 + time * (0.6 + depth) + noise1(p.x * 3.0 + wy) * 4.0);
            water += light.rgb * smoothstep(0.92, 1.0, wave) * 0.06 * (1.0 - depth * 0.5);
            // the moon's (or the glow's) path, broken by the waves
            float mx = mc.x;
            float path = exp(-pow((p.x - mx) * (3.0 + depth * 6.0), 2.0)) * smoothstep(0.2, 1.0, wave * 0.5 + 0.5 + noise2(vec2(p.x * 40.0, wy)) * 0.6);
            water += mix(skyLow.rgb, moonTint.rgb, moonAmount) * path * 0.45;
            col = water;
            // the shore line under the far ranges, a little lighter
            col = mix(col, skyLow.rgb, exp(-(horizon - p.y) * 260.0) * 0.25);
        }
    }

    // ── The city: towers in front of the far ranges, windows lit ──────────
    if (scene == 2) {
        float xw = p.x + pan * 0.7;
        float bw = 0.034;
        float c = floor(xw / bw);
        float hgt = 0.08 + 0.2 * pow(hash21(vec2(c, 7.0 + seed)), 1.6) + 0.05 * noise1(c * 0.3 + seed);
        float near = hash21(vec2(c, 2.0 + seed)) > 0.5 ? 1.0 : 0.0;
        float top = 0.05 + hgt * (0.7 + 0.3 * near);
        float inX = fract(xw / bw);
        float gap = step(0.08, inX) * step(inX, 0.94);
        // an antenna on some, its light blinking
        float ant = step(0.7, hash21(vec2(c, 4.4 + seed))) * smoothstep(px, -px, abs(inX - 0.5) * bw - px * 0.7) * step(top, p.y) * step(p.y, top + 0.03);
        float b = max(step(p.y, top) * gap, ant);
        if (p.y < 0.05)
            b = 1.0;
        if (b > 0.0) {
            vec3 bc = mix(hillFar.rgb, hillNear.rgb, 0.6 + 0.4 * near);
            // windows: a grid, some lit, some flickering on and off
            vec2 wg = vec2(inX * 6.0, p.y * 140.0);
            vec2 wc = floor(wg);
            float on = step(0.62, hash21(wc + c * 13.0 + seed)) * step(0.3, fract(wg.x)) * step(0.35, fract(wg.y)) * step(p.y, top - 0.006) * gap;
            on *= step(0.15, fract(time * 0.03 + hash21(wc + c)) );
            bc += vec3(1.0, 0.82, 0.5) * on * 0.55;
            col = mix(col, bc, b);
            float blink = smoothstep(px * 5.0, 0.0, length(vec2((inX - 0.5) * bw, p.y - top - 0.03)) - px) * step(0.7, hash21(vec2(c, 4.4 + seed))) * step(0.5, fract(time * 0.8 + c * 0.37));
            col += vec3(1.0, 0.25, 0.2) * blink;
        }
        // the street's glow under it all
        col += vec3(1.0, 0.7, 0.4) * exp(-p.y * 40.0) * 0.08;
    }

    // a touch of noise so the long gradients don't band, and the grain asked for
    col += (hash21(gl_FragCoord.xy + fract(seed)) - 0.5) / 255.0;
    if (grain > 0.0) {
        vec2 gp = floor(gl_FragCoord.xy);
        float n = hash21(gp) + hash21(gp + vec2(17.0, 59.0)) - 1.0;
        col = mix(col, n > 0.0 ? vec3(1.0) : vec3(0.0), abs(n) * grain);
    }
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * qt_Opacity;
}
