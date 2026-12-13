#version 300 es
// Inverted colours (shader picker, quick settings tile).
// (Hyprland 0.57 needs the #version line first, or the shader fails to link.)
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec4 color = texture(tex, v_texcoord);
    fragColor = vec4(vec3(1.0) - color.rgb, color.a);
}
