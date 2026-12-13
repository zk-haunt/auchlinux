#version 300 es
// Paper: ink on warm paper for long reading (idea from Persona-Quickshell's
// reading mode): an S-curve, then a fine dither and still grain on the light parts.
// (Hyprland 0.57 needs the #version line first, or the shader fails to link.)
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float bayer(vec2 p) {
    ivec2 i = ivec2(mod(p, 4.0));
    return BAYER[i.x + i.y * 4] / 16.0;
}

// the same value for a spot every frame, so the grain doesn't crawl
float grain(vec2 p) {
    vec2 q = fract(p * vec2(0.1031, 0.1030));
    q += dot(q, q.yx + 33.33);
    return fract((q.x + q.y) * q.x);
}

void main() {
    vec4 c = texture(tex, v_texcoord);
    float y = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
    y = smoothstep(0.06, 0.94, y);
    vec2 px = gl_FragCoord.xy;
    float light = smoothstep(0.45, 0.95, y);
    y += (bayer(px) - 0.5) * 0.03 * light;
    y += (grain(floor(px * 0.5)) - 0.5) * 0.05 * light;
    y = clamp(y, 0.0, 1.0);
    vec3 ink = vec3(0.11, 0.11, 0.13);
    vec3 paper = vec3(0.95, 0.93, 0.87);
    fragColor = vec4(mix(ink, paper, y), c.a);
}
