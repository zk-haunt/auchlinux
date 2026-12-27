#version 440
// The genie (Minimizer.qml): a window poured into the dock as macOS does.
// The ShaderEffect covers the whole screen and is a grid of vertices; each
// takes its place from the window's rect (`src`) to a thin slot at the dock
// (`dst`), its bottom rows first, its sides pulled in more the lower down
// the screen they are, so it narrows like a funnel and slides in.
//
// Build: /usr/lib/qt6/bin/qsb --qt6 -o genie.vert.qsb genie.vert

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 src;       // the window: x, y, width, height (px, in the item)
    vec4 dst;       // the dock's slot: centre x, top y, width, height
    float progress; // 0: the window, 1: in the dock
};

out gl_PerVertex { vec4 gl_Position; };

void main()
{
    vec2 uv = qt_MultiTexCoord0;
    qt_TexCoord0 = uv;
    vec2 s = src.xy + uv * src.zw;
    vec2 f = vec2(dst.x + (uv.x - 0.5) * dst.z, dst.y + uv.y * dst.w);
    // the bottom rows set off first
    float t = clamp(progress * 1.7 - (1.0 - uv.y) * 0.7, 0.0, 1.0);
    t = t * t * (3.0 - 2.0 * t);
    float y = mix(s.y, f.y, t);
    // how far down towards the dock this point is: the funnel's narrowing
    float k = clamp((y - src.y) / max(1.0, dst.y - src.y), 0.0, 1.0);
    float pull = smoothstep(0.0, 1.0, k) * smoothstep(0.0, 0.4, progress);
    float x = mix(s.x, f.x, max(pull, t));
    gl_Position = qt_Matrix * vec4(x, y, 0.0, 1.0);
}
