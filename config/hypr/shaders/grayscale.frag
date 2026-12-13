#version 300 es
// Grayscale (shader picker, quick settings tile).
// (Hyprland 0.57 needs the #version line first, or the shader fails to link.)
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec4 color = texture(tex, v_texcoord);
    float gray = dot(color.rgb, vec3(0.299, 0.587, 0.114));
    fragColor = vec4(vec3(gray), color.a);
}
