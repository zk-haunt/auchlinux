#version 440
// Wallpaper transitions (WallpaperFx.qml): each pixel switches at its own "when".
// trace (1): uses wall-fx.py's subject map (RG = signed distance, B = angle);
//   a line rounds the silhouette, the subject fills, the world grows out.
// colonies (0): square cells spread from seeds along a crooked edge.
// 2-15: melt, peel, ripple, glitch, crt, pixelate, dissolve, shatter, stripes,
//   iris, blinds, circle, magic, duotone (notes below).
// Build: /usr/lib/qt6/bin/qsb --qt6 -o wallfx.frag.qsb wallfx.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // the screen, px
    vec4 oldCrop;     // xy: offset, zw: scale, screen uv → the old picture's uv
    vec4 newCrop;     // the same for the new picture (and the map)
    float progress;   // 0..1
    float mode;       // 0 colonies, 1 trace, 2 melt, 3 peel, 4 ripple, 5 glitch, 6 crt, 7 pixelate,
                      // 8 dissolve, 9 shatter, 10 stripes, 11 iris, 12 blinds, 13 circle,
                      // 14 magic, 15 duotone
    vec4 seedsA;      // six seeds, two to a vec4 (screen uv)
    vec4 seedsB;
    vec4 seedsC;
    float cell;       // a colony cell, px
    float maxIn;      // the deepest inside / farthest outside in the map,
    float maxOut;     // in its own units (a fraction of its diagonal)
    float spin;       // where round the subject the line starts, 0..1
    float lineWidth;  // px
    vec4 tint;        // the accent: magic's sparkles, duotone's colour
};

layout(binding = 1) uniform sampler2D oldPic;
layout(binding = 2) uniform sampler2D newPic;
layout(binding = 3) uniform sampler2D map;

float hash(vec2 p)
{
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p)
{
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec2(17.0, 9.0);
        a *= 0.5;
    }
    return v;
}

vec3 sampleOld(vec2 uv) { return texture(oldPic, oldCrop.xy + uv * oldCrop.zw).rgb; }
vec3 sampleNew(vec2 uv) { return texture(newPic, newCrop.xy + uv * newCrop.zw).rgb; }

// a light line in the new picture's colour there
vec3 ink(vec3 under) { return 1.0 - (1.0 - under) * 0.3; }

float seedDist(vec2 p, vec2 s, float aspect)
{
    float w = 0.8 + 0.45 * hash(s * 97.0);
    return length((p - s) * vec2(aspect, 1.0)) / w;
}

vec4 colonies(vec2 uv)
{
    float aspect = size.x / size.y;
    vec2 id = floor(uv * size / cell);
    vec2 c = (id + 0.5) * cell / size;
    float d = seedDist(c, seedsA.xy, aspect);
    d = min(d, seedDist(c, seedsA.zw, aspect));
    d = min(d, seedDist(c, seedsB.xy, aspect));
    d = min(d, seedDist(c, seedsB.zw, aspect));
    d = min(d, seedDist(c, seedsC.xy, aspect));
    d = min(d, seedDist(c, seedsC.zw, aspect));
    // the crooked edge, and a speckle of cells running ahead of it
    float when = d / 1.05 + (fbm(c * 5.0 + seedsA.xy * 11.0) - 0.5) * 0.42 + (hash(id + seedsB.xy) - 0.5) * 0.07;
    when = clamp(when, 0.0, 1.0);
    float front = progress * 1.25 - 0.12;
    float age = front - when;
    if (age <= 0.0)
        return vec4(sampleOld(uv), 1.0);
    // landed as one coarse pixel, sharpening as it ages
    vec3 coarse = sampleNew(c);
    vec3 fine = sampleNew(uv);
    vec3 col = mix(coarse, fine, smoothstep(0.015, 0.09, age));
    // lit up while new
    col = mix(col, ink(coarse), 0.55 * (1.0 - smoothstep(0.0, 0.035, age)));
    return vec4(col, 1.0);
}

vec4 trace(vec2 uv)
{
    vec4 m = texture(map, newCrop.xy + uv * newCrop.zw);
    float d = ((m.r * 255.0 * 256.0 + m.g * 255.0) / 65535.0 - 0.5) * 2.0;
    float px = max(fwidth(d), 1e-6);   // the map's units per screen pixel
    float angle = fract(m.b - spin);

    vec3 oldCol = sampleOld(uv);
    vec3 newCol = sampleNew(uv);

    // 1. the outline, drawn round the subject; the old picture dims a little
    float draw = smoothstep(0.0, 0.3, progress);
    float dim = 0.18 * smoothstep(0.0, 0.25, progress);
    float onOutline = 1.0 - smoothstep(lineWidth * 0.5, lineWidth * 0.5 + 1.0, abs(d) / px);
    float drawn = 1.0 - smoothstep(draw - 0.012, draw, angle);
    float head = exp(-abs(angle - draw) * 60.0) * step(draw, 0.999);

    // 2. the subject fills in from its outline, the world grows out of it
    float grow = clamp((progress - 0.26) / 0.74, 0.0, 1.0);
    float inner = smoothstep(0.0, 0.3, grow) * (maxIn + 0.01);
    float outer = grow * grow * (3.0 - 2.0 * grow) * (maxOut + 0.03);
    // a slow wobble, so the edge isn't the silhouette's copy
    float wob = (fbm(uv * 4.0 + vec2(spin * 7.0)) - 0.5) * 0.035 * smoothstep(0.0, 0.1, outer);
    float de = d + wob;
    float soft = 1.5 * px;
    float shown = d < 0.0 ? 1.0 - smoothstep(inner - soft, inner, -d) : 1.0 - smoothstep(outer - soft, outer, de);
    if (grow <= 0.0)
        shown = 0.0;

    vec3 col = mix(oldCol * (1.0 - dim), newCol, shown);
    // outline line, fading behind the world, spark at its head
    float outline = onOutline * drawn * (1.0 - smoothstep(0.2, 0.55, grow));
    col = mix(col, ink(newCol), outline);
    col += vec3(1.0) * head * onOutline * 0.6;
    // the line riding the world's edge, and a glow behind it
    float edge = abs(de - outer) / px;
    float riding = (1.0 - smoothstep(lineWidth * 0.5, lineWidth * 0.5 + 1.0, edge)) * step(0.0, d) * (1.0 - smoothstep(0.85, 1.0, grow)) * step(0.001, grow);
    float glow = exp(-edge / 18.0) * 0.22 * step(0.0, d) * step(0.0, outer - de) * (1.0 - smoothstep(0.7, 1.0, grow));
    col = mix(col, ink(newCol), riding);
    col += ink(newCol) * glow;
    return vec4(col, 1.0);
}

// ── More transitions (modes 2-7; after end4-pC's set, our own shaders) ──────
const float PI = 3.14159265;

// melt (2): columns run down, accelerating
vec4 melt(vec2 uv)
{
    float col = floor(uv.x * size.x / 6.0);
    float delay = noise(vec2(col * 0.08, spin * 13.0)) * 0.35 + hash(vec2(col, spin * 7.0)) * 0.06;
    float t = clamp(progress * 1.45 - delay, 0.0, 1.0);
    float drop = t * t * 1.15;
    if (uv.y < drop)
        return vec4(sampleNew(uv) * (1.0 - 0.35 * exp(-(drop - uv.y) * 30.0) * step(0.001, drop)), 1.0);
    return vec4(sampleOld(vec2(uv.x, uv.y - drop)), 1.0);
}

// peel (3): page curl from a corner with a pale back and shadow
vec4 peel(vec2 uv)
{
    float aspect = size.x / size.y;
    float k = floor(seedsA.z * 4.0);
    vec2 corner = vec2(mod(k, 2.0) < 0.5 ? 1.0 : 0.0, k < 1.5 ? 1.0 : 0.0);
    vec2 P = uv * vec2(aspect, 1.0);
    vec2 C = corner * vec2(aspect, 1.0);
    vec2 D = normalize((vec2(1.0) - corner) * vec2(aspect, 1.0) - C);
    float x = dot(P - C, D);
    float maxX = length(vec2(aspect, 1.0));
    float r = 0.09;
    float f = progress * (maxX + 2.0 * r);
    if (x > f)
        return vec4(sampleOld(uv) * (1.0 - 0.3 * exp(-(x - f) / (r * 0.5)) * step(0.001, f)), 1.0);
    float band = r * 1.6;
    if (x > f - band) {
        float srcX = f + (f - x) * 0.6;
        vec2 src = (P + D * (srcX - x)) / vec2(aspect, 1.0);
        if (src.x >= 0.0 && src.x <= 1.0 && src.y >= 0.0 && src.y <= 1.0) {
            float shade = 0.72 + 0.28 * sin((f - x) / band * PI);
            return vec4(mix(sampleOld(src), vec3(1.0), 0.55) * shade, 1.0);
        }
    }
    return vec4(sampleNew(uv) * (1.0 - 0.38 * exp(-max(0.0, f - band - x) / (r * 0.7))), 1.0);
}

// ripple (4): a wave leaves the new picture behind it
vec4 ripple(vec2 uv)
{
    float aspect = size.x / size.y;
    vec2 o = seedsA.xy;
    vec2 v = (uv - o) * vec2(aspect, 1.0);
    float d = length(v);
    vec2 radial = d > 0.0001 ? normalize(uv - o) : vec2(0.0);
    float maxD = length(vec2(max(o.x, 1.0 - o.x) * aspect, max(o.y, 1.0 - o.y)));
    float w = 0.14;
    float R = progress * (maxD + w);
    if (d > R)
        return vec4(sampleOld(uv), 1.0);
    if (d < R - w) {
        vec2 u = uv + radial * sin(d * 55.0 - progress * 30.0) * 0.004 * (1.0 - progress);
        return vec4(sampleNew(u), 1.0);
    }
    float k = (R - d) / w;
    float wave = sin(k * PI * 3.0) * (1.0 - k);
    vec2 u = uv - radial * wave * 0.03 * (1.0 - progress * 0.5);
    vec3 c = mix(sampleOld(u), sampleNew(u), smoothstep(0.25, 0.75, k));
    return vec4(c + 0.09 * wave, 1.0);
}

// glitch (5): torn rows, colour split, scanlines; lands row by row
vec4 glitch(vec2 uv)
{
    float g = sin(progress * PI);
    float st = floor(progress * 24.0);
    float rows = mix(12.0, 40.0, hash(vec2(st, 1.0)));
    float by = floor(uv.y * rows);
    float r = hash(vec2(by, st + spin * 50.0));
    float off = r > 0.55 ? (hash(vec2(by * 1.7, st)) - 0.5) * 0.22 * g : 0.0;
    vec2 u = vec2(fract(uv.x + off), uv.y);
    float split = 0.012 * g;
    bool useNew = hash(vec2(by * 3.1, st * 1.3)) < smoothstep(0.25, 0.75, progress);
    vec3 c = useNew
        ? vec3(sampleNew(u + vec2(split, 0.0)).r, sampleNew(u).g, sampleNew(u - vec2(split, 0.0)).b)
        : vec3(sampleOld(u + vec2(split, 0.0)).r, sampleOld(u).g, sampleOld(u - vec2(split, 0.0)).b);
    c *= 1.0 - 0.18 * g * step(0.5, fract(uv.y * size.y / 3.0));
    c += (hash(uv * size + st) - 0.5) * 0.12 * g;
    return vec4(c, 1.0);
}

// crt (6): squeeze to a line and dot, then open the same way
vec4 crt(vec2 uv)
{
    vec2 c = uv - 0.5;
    float lineH = 2.0 / size.y;
    vec3 col = vec3(0.0);
    if (progress < 0.42) {
        float a = progress / 0.42;
        float sy = mix(1.0, lineH, a * a);
        if (abs(c.y) < sy * 0.5)
            col = sampleOld(vec2(uv.x, c.y / sy + 0.5)) * (1.0 + a * 1.8);
        col += vec3(0.9, 0.95, 1.0) * exp(-abs(c.y) / max(sy * 0.5, lineH) * 3.0) * a * 0.35;
    } else if (progress < 0.58) {
        float a = (progress - 0.42) / 0.16;
        float sx = a < 0.5 ? mix(1.0, 0.004, a * 2.0) : mix(0.004, 1.0, (a - 0.5) * 2.0);
        float line = step(abs(c.y), lineH) * step(abs(c.x), sx * 0.5);
        float glow = exp(-length(c * vec2(size.x / size.y, 1.0)) * 18.0);
        col = vec3(0.92, 0.96, 1.0) * max(line, glow * (1.0 - abs(a - 0.5) * 2.0) * 1.4);
    } else {
        float a = (progress - 0.58) / 0.42;
        float e = 1.0 - (1.0 - a) * (1.0 - a);
        float sy = mix(lineH, 1.0, e);
        if (abs(c.y) < sy * 0.5)
            col = sampleNew(vec2(uv.x, c.y / sy + 0.5)) * (1.0 + (1.0 - e) * 1.5);
    }
    return vec4(col, 1.0);
}

// pixelate (7): coarsen, swap, sharpen
vec4 pixelate(vec2 uv)
{
    float tri = 1.0 - abs(progress * 2.0 - 1.0);
    float px = mix(1.0, 48.0, tri * tri);
    vec2 u = px > 1.5 ? (floor(uv * size / px) + 0.5) * px / size : uv;
    return vec4(mix(sampleOld(u), sampleNew(u), smoothstep(0.42, 0.58, progress)), 1.0);
}

// ── Five more (modes 8-12; from end4-pC's list, our own) ────────────────────────

// dissolve (8): burning holes with ember edges in the new colours
vec4 dissolve(vec2 uv)
{
    float aspect = size.x / size.y;
    float n = fbm(uv * vec2(aspect, 1.0) * 3.2 + seedsA.xy * 40.0);
    float th = progress * 1.25 - 0.12;
    float edge = 0.075;
    vec3 nw = sampleNew(uv);
    if (n < th - edge)
        return vec4(nw, 1.0);
    if (n > th)
        return vec4(sampleOld(uv) * (1.0 - 0.25 * smoothstep(th + 0.05, th, n) * step(0.0, th)), 1.0);
    float k = (n - (th - edge)) / edge;
    vec3 glow = mix(nw, vec3(1.0, 0.82, 0.55), 0.35) * (1.4 + 1.2 * k);
    return vec4(mix(nw, glow, smoothstep(0.0, 1.0, k)), 1.0);
}

// a cell's seed in a Voronoi grid (shatter), fixed per change
vec2 vseed(vec2 c)
{
    return vec2(hash(c * 1.31 + spin * 17.0), hash(c * 2.77 - spin * 11.0)) * 0.8 + 0.1;
}

// the nearest cell (xy) and the distance to its edge (z), in grid units
vec3 voronoi(vec2 p)
{
    vec2 n = floor(p);
    vec2 f = fract(p);
    vec2 mg = vec2(0.0);
    vec2 mr = vec2(0.0);
    float md = 8.0;
    for (int j = -1; j <= 1; j++)
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 r = g + vseed(n + g) - f;
            float d = dot(r, r);
            if (d < md) {
                md = d;
                mr = r;
                mg = g;
            }
        }
    float ed = 8.0;
    for (int j = -2; j <= 2; j++)
        for (int i = -2; i <= 2; i++) {
            vec2 g = mg + vec2(float(i), float(j));
            vec2 r = g + vseed(n + g) - f;
            if (dot(mr - r, mr - r) > 0.00001)
                ed = min(ed, dot(0.5 * (mr + r), normalize(r - mr)));
        }
    return vec3(n + mg, ed);
}

// shatter (9): cracks spread, shards fall nearest first
vec4 shatter(vec2 uv)
{
    float aspect = size.x / size.y;
    float grid = 7.0;
    vec2 gs = vec2(aspect, 1.0) * grid;
    vec2 o = seedsA.xy;
    float maxD = length(vec2(max(o.x, 1.0 - o.x) * aspect, max(o.y, 1.0 - o.y)));
    vec3 v = voronoi(uv * gs);
    vec2 centre = (v.xy + vseed(v.xy)) / gs;
    float dist = length((centre - o) * vec2(aspect, 1.0)) / maxD;
    float delay = dist * 0.55 + hash(v.xy * 3.3) * 0.12;
    float t = clamp((progress - 0.18 - delay * 0.62) / 0.3, 0.0, 1.0);
    if (t >= 1.0)
        return vec4(sampleNew(uv), 1.0);
    // the cracks, reaching out from the point over the first fifth
    float reach = smoothstep(0.0, 0.22, progress) * 1.1;
    float crack = (1.0 - smoothstep(0.0, 1.6 / size.y * gs.y, v.z)) * step(dist, reach);
    if (t <= 0.0)
        return vec4(mix(sampleOld(uv), vec3(1.0), crack * 0.85), 1.0);
    // a shard slides down and tips
    float drop = t * t * 0.55;
    vec2 src = uv - vec2((hash(v.xy) - 0.5) * 0.06 * t, drop);
    vec3 at = voronoi(src * gs);
    if (any(greaterThan(abs(at.xy - v.xy), vec2(0.5))) || src.y < 0.0)
        return vec4(sampleNew(uv), 1.0);
    float shade = 1.0 - 0.35 * t + 0.25 * (1.0 - smoothstep(0.0, 0.08, at.z));
    return vec4(sampleOld(src) * shade, 1.0);
}

// stripes (10): slanted bands sweep in, alternating direction
vec4 stripes(vec2 uv)
{
    float aspect = size.x / size.y;
    vec2 p = uv * vec2(aspect, 1.0);
    vec2 dir = normalize(vec2(1.0, -0.42));
    vec2 nrm = vec2(-dir.y, dir.x);
    float across = dot(p, nrm);
    float along = dot(p, dir);
    float lo = min(0.0, aspect * nrm.x) + min(0.0, nrm.y);
    float hi = max(0.0, aspect * nrm.x) + max(0.0, nrm.y);
    float n = 11.0;
    float bandF = (across - lo) / (hi - lo) * n;
    float band = floor(bandF);
    float aLo = min(0.0, aspect * dir.x) + min(0.0, dir.y);
    float aHi = max(0.0, aspect * dir.x) + max(0.0, dir.y);
    float x = (along - aLo) / (aHi - aLo);
    if (mod(band, 2.0) > 0.5)
        x = 1.0 - x;
    float t = clamp(progress * 1.7 - band / n * 0.7, 0.0, 1.0);
    float e = 1.0 - pow(1.0 - t, 3.0);
    if (x < e) {
        float lead = exp(-(e - x) * 90.0) * step(0.001, t) * (1.0 - t);
        return vec4(sampleNew(uv) + lead * 0.55, 1.0);
    }
    return vec4(sampleOld(uv) * (1.0 - 0.3 * exp(-(x - e) * 40.0) * step(0.001, t)), 1.0);
}

// iris (11): closes on a point, opens from it
vec4 iris(vec2 uv)
{
    float aspect = size.x / size.y;
    vec2 o = mix(vec2(0.5), seedsB.xy, 0.6);
    float d = length((uv - o) * vec2(aspect, 1.0));
    float maxD = length(vec2(max(o.x, 1.0 - o.x) * aspect, max(o.y, 1.0 - o.y))) + 0.02;
    float soft = 3.0 / size.y;
    bool first = progress < 0.5;
    float a = first ? progress * 2.0 : (progress - 0.5) * 2.0;
    float r = first ? maxD * (1.0 - a * a * (3.0 - 2.0 * a)) : maxD * a * a * (3.0 - 2.0 * a);
    vec3 pic = first ? sampleOld(uv) : sampleNew(uv);
    float inside = 1.0 - smoothstep(r - soft, r + soft, d);
    float ring = exp(-abs(d - r) * size.y / 6.0) * 0.35 * (1.0 - abs(a - 0.5) * 1.2);
    return vec4(pic * inside + vec3(ring), 1.0);
}

// blinds (12): slats flip, old on front, new on back
vec4 blinds(vec2 uv)
{
    float n = 12.0;
    float slat = floor(uv.y * n);
    float y = fract(uv.y * n) - 0.5;
    float t = clamp(progress * 1.5 - (slat / n) * 0.5, 0.0, 1.0);
    float ang = (1.0 - pow(1.0 - t, 2.0)) * PI;
    float c = cos(ang);
    float h = abs(c);
    // between the slats: the new picture, dim, as if seen through them
    if (abs(y) > 0.5 * h + 0.5 / size.y * n)
        return vec4(sampleNew(uv) * 0.28, 1.0);
    float sy = h > 0.001 ? y / h : 0.0;
    vec2 src = vec2(uv.x, (slat + 0.5 + sy) / n);
    vec3 col = c > 0.0 ? sampleOld(src) : sampleNew(src);
    float light = 0.55 + 0.45 * h + 0.18 * sin(ang) * (y > 0.0 ? -1.0 : 1.0);
    return vec4(col * light, 1.0);
}

// circle (13): grows from a point with a bright rim, settling from a zoom
vec4 circle(vec2 uv)
{
    float aspect = size.x / size.y;
    vec2 o = mix(vec2(0.5), seedsA.zw, 0.5);
    float d = length((uv - o) * vec2(aspect, 1.0));
    float maxD = length(vec2(max(o.x, 1.0 - o.x) * aspect, max(o.y, 1.0 - o.y))) + 0.05;
    float e = progress * progress * (3.0 - 2.0 * progress);
    float r = e * maxD;
    float soft = 2.5 / size.y;
    float inside = 1.0 - smoothstep(r - soft, r + soft, d);
    vec2 zuv = o + (uv - o) / (1.0 + 0.08 * (1.0 - e));
    vec3 nw = sampleNew(zuv);
    vec3 od = sampleOld(uv) * (1.0 - 0.3 * e);
    float rim = exp(-abs(d - r) * size.y / 5.0) * 0.55 * (1.0 - e);
    return vec4(mix(od, nw, inside) + mix(vec3(1.0), tint.rgb, 0.4) * rim, 1.0);
}

// magic (14): swirl while cells appear along a spiral with accent sparkles
vec4 magic(vec2 uv)
{
    float aspect = size.x / size.y;
    vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
    float ang = atan(p.y, p.x);
    float rad = length(p);
    float spiral = fract(ang / (2.0 * PI) + rad * 1.6);
    float px = 18.0;
    vec2 g = floor(uv * size / px);
    float t0 = clamp(rad * 0.55 + spiral * 0.22 + hash(g) * 0.18, 0.0, 1.0) * 0.82;
    float sw = 0.3 * progress * max(0.0, 1.0 - rad);
    vec2 q = vec2(cos(ang + sw), sin(ang + sw)) * rad;
    vec3 od = sampleOld(0.5 + q / vec2(aspect, 1.0));
    vec3 nw = sampleNew(uv);
    float k = smoothstep(t0, t0 + 0.06, progress);
    vec2 f = fract(uv * size / px) - 0.5;
    float star = max(0.0, 1.0 - abs(f.x) * abs(f.y) * 70.0 - length(f) * 1.9);
    float flash = exp(-pow((progress - t0 - 0.03) * 32.0, 2.0)) * star;
    return vec4(mix(od, nw, k) + (tint.rgb * 1.1 + 0.4) * flash, 1.0);
}

// duotone (15): accent duotone first, then full colour sweeps in
vec4 duotone(vec2 uv)
{
    vec3 nw = sampleNew(uv);
    float lum = dot(nw, vec3(0.299, 0.587, 0.114));
    vec3 duo = mix(tint.rgb * 0.16, mix(tint.rgb, vec3(1.0), 0.55), lum);
    if (progress < 0.35)
        return vec4(mix(sampleOld(uv), duo, smoothstep(0.0, 0.35, progress)), 1.0);
    float s = (progress - 0.32) / 0.6 * 1.25;
    float x = uv.x * 0.8 + (1.0 - uv.y) * 0.2;
    float ahead = smoothstep(s - 0.16, s, x);
    float band = exp(-pow((x - s) * 12.0, 2.0)) * 0.3;
    return vec4(mix(nw, duo, ahead) + mix(tint.rgb, vec3(1.0), 0.6) * band, 1.0);
}

void main()
{
    vec2 uv = qt_TexCoord0;
    int m = int(mode + 0.5);
    vec4 c = m == 1 ? trace(uv) : m == 2 ? melt(uv) : m == 3 ? peel(uv) : m == 4 ? ripple(uv)
        : m == 5 ? glitch(uv) : m == 6 ? crt(uv) : m == 7 ? pixelate(uv)
        : m == 8 ? dissolve(uv) : m == 9 ? shatter(uv) : m == 10 ? stripes(uv) : m == 11 ? iris(uv)
        : m == 12 ? blinds(uv) : m == 13 ? circle(uv) : m == 14 ? magic(uv) : m == 15 ? duotone(uv)
        : colonies(uv);
    if (progress >= 1.0)
        c = vec4(sampleNew(uv), 1.0);
    fragColor = c * qt_Opacity;
}
