#version 440
// The wallpaper in 3D (desktop/DepthWallpaper.qml): the picture warped by a
// depth for each pixel, as the pointer moves, so near things shift more than
// far ones. The depth: with a subject cut out (wall-fx.py's map: R and G the
// signed distance from its silhouette, under half inside) the subject is
// near and the rest falls away behind it over a soft edge; without one, the
// bottom of the picture is near and the top far, as a landscape's ground.
//
// Build: /usr/lib/qt6/bin/qsb --qt6 -o depth.frag.qsb depth.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 crop;       // xy: offset, zw: scale, screen uv → the picture's (and the map's) uv
    vec2 size;       // the screen, px
    vec2 offset;     // the pointer from the middle, -1..1 each way
    float strength;  // how far the nearest part shifts at the edge, px
    float hasMap;    // 1: a subject's map; 0: the ground's depth
};

layout(binding = 1) uniform sampler2D pic;
layout(binding = 2) uniform sampler2D map;

float depthAt(vec2 puv)
{
    if (hasMap > 0.5) {
        vec4 m = texture(map, puv);
        float d = ((m.r * 255.0 * 256.0 + m.g * 255.0) / 65535.0 - 0.5) * 2.0;
        // near inside the subject, falling off over a little of the picture
        return 1.0 - smoothstep(-0.01, 0.12, d);
    }
    return smoothstep(0.25, 1.0, puv.y) * 0.8 + 0.1;
}

void main()
{
    vec2 uv = qt_TexCoord0;
    // the picture a little zoomed, so a shift never shows its edge
    float zoom = 1.0 + 2.2 * strength / min(size.x, size.y);
    vec2 base = 0.5 + (uv - 0.5) / zoom;
    vec2 shift = -offset * strength / size;
    // two steps: a first guess at the depth where this pixel comes from,
    // then the depth there
    vec2 p1 = crop.xy + (base + shift * (depthAt(crop.xy + base * crop.zw) - 0.5) * 2.0) * crop.zw;
    float d = depthAt(p1);
    vec2 puv = crop.xy + (base + shift * (d - 0.5) * 2.0) * crop.zw;
    fragColor = vec4(texture(pic, puv).rgb, 1.0) * qt_Opacity;
}
