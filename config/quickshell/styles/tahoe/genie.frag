#version 440
// The window's picture on the genie's grid (genie.vert).
// Build: /usr/lib/qt6/bin/qsb --qt6 -o genie.frag.qsb genie.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 src;
    vec4 dst;
    float progress;
};

layout(binding = 1) uniform sampler2D source;

void main()
{
    fragColor = texture(source, qt_TexCoord0) * qt_Opacity;
}
