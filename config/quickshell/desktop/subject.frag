#version 440
// The wallpaper's subject alone (desktop/SubjectLayer.qml): the wallpaper,
// cropped as awww shows it, kept only inside the subject's silhouette, from
// wall-fx.py's map (R and G: the signed distance from the silhouette, 16 bits,
// under half inside). Drawn over the widgets set "behind the subject", it puts
// them behind the person or the animal in the picture.
//
// Build: /usr/lib/qt6/bin/qsb --qt6 -o subject.frag.qsb subject.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 crop;      // xy: offset, zw: scale, screen uv → the picture's (and the map's) uv
    float feather;  // px of soft edge
};

layout(binding = 1) uniform sampler2D pic;
layout(binding = 2) uniform sampler2D map;

void main()
{
    vec2 uv = crop.xy + qt_TexCoord0 * crop.zw;
    vec4 m = texture(map, uv);
    float d = ((m.r * 255.0 * 256.0 + m.g * 255.0) / 65535.0 - 0.5) * 2.0;
    float px = max(fwidth(d), 1e-6);
    // a pixel inside the edge, so no halo of the old background shows
    float a = 1.0 - smoothstep(-feather * px - px, -px, d);
    vec3 c = texture(pic, uv).rgb;
    fragColor = vec4(c * a, a) * qt_Opacity;
}
