// City rain, a living wallpaper (desktop/living/CityScene.qml): our own.
// Over the city cypher-wall.py draws without rain: three layers of rain
// streaks falling at a slant (near ones longer, faster and brighter), the
// neon signs and lit windows flickering now and then, the wet street at the
// foot rippling its glow, and a lightning flash every so often.
// Build: /usr/lib/qt6/bin/qsb --qt6 -o cityrain.frag.qsb cityrain.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    float time;      // seconds
    float aspect;    // width / height
    float amount;    // 0..1: how hard it rains
};
layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

// one layer of streaks: `cols` columns across the screen, each cell holding
// at most one streak `len` of its height long, `thick` of its width wide
float rain(vec2 uv, float cols, float speed, float len, float thick, float seed) {
    vec2 p = vec2(uv.x * aspect + uv.y * 0.18, uv.y);
    vec2 g = vec2(p.x * cols / aspect, p.y * cols * 0.22 - time * speed);
    vec2 id = floor(g);
    vec2 f = fract(g);
    float here = step(1.0 - amount * 0.55, hash(id + seed));
    float x = 0.15 + 0.7 * hash(id + seed + 7.3);
    float y0 = hash(id + seed + 3.1) * (1.0 - len);
    float across = smoothstep(thick, 0.0, abs(f.x - x));
    // brighter towards the drop's head (its lower end)
    float along = smoothstep(y0, y0 + len, f.y) * step(f.y, y0 + len);
    return here * across * along;
}

void main() {
    vec2 texCoord = qt_TexCoord0;
    vec2 uv = texCoord;

    // the wet street: its glow rippling sideways
    float street = smoothstep(0.80, 0.92, uv.y);
    uv.x += street * sin(uv.y * 220.0 + time * 2.6) * 0.0016;
    vec3 col = texture(source, uv).rgb;

    // the neon and the lit windows: bright, strongly coloured pixels; now and
    // then a block of them dips or goes dark for a moment
    float hi = max(col.r, max(col.g, col.b));
    float sat = hi - min(col.r, min(col.g, col.b));
    float neon = smoothstep(0.30, 0.55, sat) * smoothstep(0.35, 0.7, hi);
    vec2 block = floor(texCoord * vec2(26.0, 15.0));
    float tick = floor(time * 9.0);
    float off = step(0.985, hash(block + tick * 0.37)) * 0.75;
    float hum = 0.94 + 0.06 * sin(time * 13.0 + hash(block) * 40.0);
    col *= mix(1.0, hum * (1.0 - off), neon);

    // lightning: a period in every 17 s, maybe; two quick flashes
    float n = floor(time / 17.0);
    float ph = time - n * 17.0;
    float strike = step(0.55, hash(vec2(n, 4.2)));
    float flash = strike * (exp(-pow((ph - 0.10) * 22.0, 2.0)) + 0.6 * exp(-pow((ph - 0.32) * 16.0, 2.0)));
    col += flash * vec3(0.20, 0.22, 0.30) * (1.0 - uv.y * 0.6);

    // the rain, far to near
    float r = rain(texCoord, 150.0, 14.0, 0.30, 0.05, 1.0) * 0.20
            + rain(texCoord, 85.0, 11.0, 0.38, 0.05, 11.0) * 0.34
            + rain(texCoord, 42.0, 10.0, 0.46, 0.04, 23.0) * 0.55;
    col += r * vec3(0.62, 0.78, 1.0) * (0.7 + 0.6 * flash);

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * qt_Opacity;
}
