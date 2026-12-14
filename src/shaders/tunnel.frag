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

void main() {
    vec2 uv = qt_TexCoord0 * 2.0 - 1.0;
    uv.x *= max(uAspect, 0.5);

    float bass = clamp(uBass, 0.0, 1.5);
    float mid = clamp(uMid, 0.0, 1.5);
    float treble = clamp(uTreble, 0.0, 1.5);
    float t = uTime;

    float radius = max(length(uv), 0.001);
    float angle = atan(uv.y, uv.x);

    // Subtle polar swirl modulated by mid energy.
    float swirl = angle + 0.35 * sin(t * 0.7 + radius * 2.5) + mid * 0.4;
    float invR = 1.15 / (radius + 0.14);

    // Travelling concentric beat rings + radial prism spokes.
    float rings = sin(invR * 4.5 - t * (2.6 + bass * 2.2));
    float ringGlow = pow(smoothstep(0.15, 1.0, rings), 3.0);

    float spokes = cos(swirl * 8.0 + t * 0.8);
    float spokeGlow = pow(smoothstep(0.25, 1.0, spokes), 2.5);

    float grid = ringGlow * (0.65 + bass * 0.9) + spokeGlow * (0.28 + treble * 0.65);

    // Core energy halo.
    float core = exp(-radius * (4.5 - bass * 1.4));

    vec3 accent = uAccent.rgb;
    vec3 alt = clamp(accent.gbr * 0.8 + vec3(0.08, 0.14, 0.24), 0.0, 1.0);
    vec3 baseBg = uBg.rgb * 0.45;

    vec3 col = baseBg;
    col += mix(alt, accent, smoothstep(-0.6, 0.8, sin(invR - t))) * grid * smoothstep(0.05, 0.45, radius);
    col += accent * core * (0.45 + uRms * 1.1);
    col += vec3(1.0) * core * core * (0.15 + treble * 0.35);

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * qt_Opacity;
}
