#version 300 es
// Anti-flashbang (quick settings tile): a mostly bright screen is dimmed, the
// more the brighter; a few bright spots on a dark screen are left alone.
// (Hyprland 0.57 needs the #version line first, or the shader fails to link.)
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

float luma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void main() {
    vec4 color = texture(tex, v_texcoord);
    // how bright the screen is overall: the average of a 6 x 4 grid of points
    float sum = 0.0;
    for (int x = 0; x < 6; x++)
        for (int y = 0; y < 4; y++)
            sum += luma(texture(tex, vec2((float(x) + 0.5) / 6.0, (float(y) + 0.5) / 4.0)).rgb);
    float avg = sum / 24.0;
    // untouched up to an average of 0.45; an all-white screen shows at 55 %
    float dim = mix(1.0, 0.55, smoothstep(0.45, 0.95, avg));
    fragColor = vec4(color.rgb * dim, color.a);
}
