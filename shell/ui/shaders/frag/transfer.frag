#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 frame; // width, height, vertical, end feather
    vec4 phase; // mix, density, gain, actual seam in strip
    vec4 primary;
    vec4 accent;
} ubuf;

// Stable cells move with the seam. No random frame seed, texture or clock.
vec3 seed(vec2 cell) {
    vec3 p = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
    p += dot(p, p.yzx + 19.19);
    return fract((p.xxy + p.yzz) * p.zyx);
}
void main() {
    vec2 pos = qt_TexCoord0 * ubuf.frame.xy;
    vec2 uv = mix(pos, pos.yx, ubuf.frame.z);
    float t = ubuf.phase.x;
    float dp = ubuf.phase.y;
    float x = (uv.x - ubuf.phase.w) / dp;
    float y = uv.y / dp;
    vec2 field = vec2(x + 14.0 * t, y - 8.0 * t) / 10.0;
    vec3 noise = seed(floor(field));
    vec2 z = (fract(field) - 0.5) * 10.0 - (noise.xy - 0.5) * 5.2;
    float dist = mix(length(z), abs(z.x) + abs(z.y), step(0.58, noise.y));
    float radius = 0.7 + 1.55 * noise.z;
    float grain = 1.0 - smoothstep(radius - 0.55, radius + 0.55, dist);
    float wave = x - 1.3 * sin(0.048 * y + 5.0 * t);
    float core = exp2(-abs(wave) * 0.85);
    float mist = exp2(-abs(wave) * 0.16);
    float spread = 1.0 - smoothstep(2.0, 33.0, abs(x + 5.0));
    float dust = grain * spread * (0.2 + 0.8 * noise.z);
    float alpha = (0.46 * core + 0.16 * mist + 0.68 * dust) * ubuf.phase.z;
    vec3 tone = mix(ubuf.primary.rgb, ubuf.accent.rgb, smoothstep(-12.0, 14.0, wave));
    tone = mix(tone, vec3(1.0), 0.38 * core + 0.28 * dust);
    float span = mix(ubuf.frame.y, ubuf.frame.x, ubuf.frame.z);
    float fade = smoothstep(0.0, ubuf.frame.w, min(uv.y, span - uv.y));
    fragColor = vec4(tone, 1.0) * min(1.0, alpha) * fade * ubuf.qt_Opacity;
}
