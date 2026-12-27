#version 440
// macOS Tahoe's Liquid Glass for the dock (Dock.qml's LiquidGlass): the
// platter as a slab of glass with a rounded, curved rim lying on the
// wallpaper. The rim bends what's under it (refraction: content from further
// in shows at the edge, as through a lens), splits the colours a little at
// the very edge, the middle shows the wallpaper softly blurred and a little
// more saturated, and light catches the rim from above. Glass settings after
// the Golden Gate KDE theme's presets (saturation 1.33, a dark upper
// gradient). The wallpaper is the backdrop: the dock keeps its own room at
// the bottom, so nothing but the wallpaper is ever under it.
//
// Build: /usr/lib/qt6/bin/qsb --qt6 -o liquidglass.frag.qsb liquidglass.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // the glass, px
    vec2 srcSize;     // the backdrop (the screen), px
    vec2 srcOffset;   // where the glass's top left lies in the backdrop, px
    float radius;     // corner radius, px
    float bezel;      // how wide the curved rim is, px
    float strength;   // how far the rim bends what's under it, px
    float dispersion; // colour split at the rim, 0..1
    float blurLod;    // how blurred the middle is (a mip level)
    float saturation; // 1 = as it is
    float tintMix;    // 0..1 of `tint` laid over
    vec4 tint;
    float rim;        // the light on the rim, 0..1
    float topShade;   // the darker top, 0..1
};

layout(binding = 1) uniform sampler2D src;

float box(vec2 p, vec2 b, float r)
{
    vec2 q = abs(p) - b + vec2(r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// the backdrop, softly blurred: eight taps round the point at one mip level
// finer than asked, plus the point itself
vec3 soft(vec2 uv, float lod)
{
    vec2 step = exp2(lod) / srcSize;
    vec3 acc = textureLod(src, uv, lod).rgb * 2.0;
    acc += textureLod(src, uv + vec2( step.x, 0.0), lod - 1.0).rgb;
    acc += textureLod(src, uv + vec2(-step.x, 0.0), lod - 1.0).rgb;
    acc += textureLod(src, uv + vec2(0.0,  step.y), lod - 1.0).rgb;
    acc += textureLod(src, uv + vec2(0.0, -step.y), lod - 1.0).rgb;
    acc += textureLod(src, uv + step * 0.7, lod - 1.0).rgb;
    acc += textureLod(src, uv - step * 0.7, lod - 1.0).rgb;
    acc += textureLod(src, uv + vec2(step.x, -step.y) * 0.7, lod - 1.0).rgb;
    acc += textureLod(src, uv + vec2(-step.x, step.y) * 0.7, lod - 1.0).rgb;
    return acc / 10.0;
}

void main()
{
    vec2 px = qt_TexCoord0 * size;
    vec2 c = size * 0.5;
    vec2 p = px - c;
    float r = min(radius, min(c.x, c.y));
    float d = box(p, c, r);
    if (d > 1.0) {
        fragColor = vec4(0.0);
        return;
    }

    // the rim's slope: steepest at the edge, flat a bezel in
    vec2 g = vec2(box(p + vec2(1.0, 0.0), c, r) - box(p - vec2(1.0, 0.0), c, r),
                  box(p + vec2(0.0, 1.0), c, r) - box(p - vec2(0.0, 1.0), c, r));
    vec2 n = dot(g, g) > 0.0 ? normalize(g) : vec2(0.0);
    float t = clamp(-d / max(bezel, 1.0), 0.0, 1.0);
    float slope = (1.0 - t) * (1.0 - t);

    vec2 shift = -n * slope * strength;
    vec2 uv = (px + srcOffset + shift) / srcSize;
    vec2 split = n * slope * dispersion * strength / srcSize;
    float lod = max(blurLod, 1.0);
    vec3 col = vec3(soft(uv + split, lod).r, soft(uv, lod).g, soft(uv - split, lod).b);

    float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = mix(vec3(l), col, saturation);
    col = mix(col, tint.rgb, tintMix * tint.a);
    col *= 1.0 - topShade * (1.0 - smoothstep(0.0, 0.65, px.y / size.y));

    // light from above: a bright line along the very edge, a softer glow
    // just inside it, more on the top than the bottom
    float above = clamp(dot(n, vec2(-0.35, -0.94)), 0.0, 1.0);
    float edge = 1.0 - smoothstep(0.0, 1.6, -d);
    col += rim * (edge * (0.25 + 0.75 * above) + pow(1.0 - t, 5.0) * 0.18 * above);

    float alpha = clamp(0.5 - d, 0.0, 1.0);
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * alpha * qt_Opacity;
}
