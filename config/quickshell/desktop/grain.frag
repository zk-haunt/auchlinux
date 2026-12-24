#version 440
// Grain over the screen (desktop/GrainLayer.qml; Settings → Display →
// Grain): a fixed film of fine noise, light and dark specks, drawn once.
// `strength` is how strong the strongest speck is (0..1).
//
// Build: /usr/lib/qt6/bin/qsb --qt6 -o grain.frag.qsb grain.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float strength;
};

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 px = floor(qt_TexCoord0 * size);
    // two hashes: most specks faint, a few strong (a triangle, -1..1)
    float n = hash(px) + hash(px + vec2(17.0, 59.0)) - 1.0;
    float a = abs(n) * strength;
    vec3 c = n > 0.0 ? vec3(1.0) : vec3(0.0);
    // premultiplied, as the scene graph wants
    fragColor = vec4(c * a, a) * qt_Opacity;
}
