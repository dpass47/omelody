#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uTime;
    float uBass;
    float uMid;
    float uTreble;
    float uRms;
    float uAspect;
    vec4 uAccent;
    vec4 uBg;
};

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float amp = 0.5;
    mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    for (int i = 0; i < 4; ++i) {
        v += amp * noise(p);
        p = rot * p * 2.05;
        amp *= 0.5;
    }
    return v;
}

void main() {
    vec2 uv = qt_TexCoord0 * 2.0 - 1.0;
    uv.x *= max(uAspect, 0.5);

    float t = uTime * 0.45;
    float bass = clamp(uBass, 0.0, 1.5);
    float mid = clamp(uMid, 0.0, 1.5);
    float treble = clamp(uTreble, 0.0, 1.5);

    // Domain-warped organic nebula reacting to bass & mid frequencies.
    vec2 q = vec2(fbm(uv * 1.4 + vec2(t * 0.3, -t * 0.2)),
                  fbm(uv * 1.4 + vec2(-t * 0.25, t * 0.35) + 4.2));
    vec2 r = vec2(fbm(uv * 1.8 + 2.2 * q + vec2(t * 0.2, bass * 0.9)),
                  fbm(uv * 1.8 + 2.2 * q + vec2(mid * 0.8, -t * 0.25)));
    float f = fbm(uv * 1.5 + 1.6 * r);

    // Audio-reactive luminous ribbon waves across the horizon.
    float waveY = 0.28 * sin(uv.x * 3.1 + t * 2.0) * (0.25 + bass * 0.9)
                + 0.14 * cos(uv.x * 7.2 - t * 3.4) * (0.2 + mid * 0.8)
                + 0.06 * sin(uv.x * 15.0 + t * 5.0) * treble;
    float ribbon = exp(-abs(uv.y - waveY) * (7.5 - bass * 2.8));

    // Complementary secondary hue derived cleanly from the active accent.
    vec3 accent = uAccent.rgb;
    vec3 secondary = clamp(accent.brg * 0.85 + vec3(0.12, 0.08, 0.22), 0.0, 1.0);
    vec3 baseBg = uBg.rgb * 0.55;

    vec3 col = mix(baseBg, secondary * 0.65, smoothstep(0.22, 0.85, f));
    col = mix(col, accent, smoothstep(0.45, 0.95, f * (0.75 + uRms * 0.8)));
    col += accent * ribbon * (0.45 + bass * 0.95);
    col += vec3(1.0) * pow(ribbon, 3.0) * (0.18 + treble * 0.45);

    // Gentle radial vignette.
    float vig = 1.0 - smoothstep(0.65, 1.75, length(uv));
    col *= mix(0.55, 1.05, vig);

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * qt_Opacity;
}
