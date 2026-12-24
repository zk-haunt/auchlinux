// Ported from Persona-Quickshell (Yujonpradhananga/Persona-Quickshell, MIT)
// as it is; desktop/living/TrainScene.qml uses it. Build:
// /usr/lib/qt6/bin/qsb --qt6 -o stars.vert.qsb stars.vert
#version 440

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;

layout(location = 0) out vec2 texCoord;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float strength;
    float speed;
    float frequency;
};

void main() {
    texCoord = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * qt_Vertex;
}
