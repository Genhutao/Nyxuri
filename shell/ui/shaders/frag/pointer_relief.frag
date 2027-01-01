#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 frame;       // surface size, resolved corner radius and stroke width
    vec4 contact;     // light position in -1..1, contact energy and passage
    vec4 primary;
    vec4 accent;
} ubuf;

// One pass over the decoration. No source texture or readback of the page.
void main() {
    vec2 h = ubuf.frame.xy * 0.5;
    float radius = ubuf.frame.z;
    vec2 uv = qt_TexCoord0 * 2.0 - 1.0;
    vec2 p = uv * h;
    vec2 q = abs(p) - h + radius;
    // Keep both sides of the anti-aliased contour inside the primitive.
    float inset = radius - length(max(q, vec2(0.0))) - min(max(q.x, q.y), 0.0) - 1.0;
    float pixel = max(0.25, fwidth(inset));
    float stroke = max(pixel, ubuf.frame.w);
    float rim = 1.0 - smoothstep(0.65 * stroke, 0.65 * stroke + pixel, inset);
    float coverage = smoothstep(-0.5 * pixel, 0.5 * pixel, inset);

    vec2 lamp = ubuf.contact.xy;
    float turn = ubuf.contact.w;
    float energy = max(ubuf.contact.z, turn);
    // Bias the reflected light towards the closest edge. Isotropic distances
    // keep the caustic the same size on long shelves and portrait drawers.
    vec2 v = (p - clamp(lamp * 1.35, -1.0, 1.0) * h) / max(64.0, min(h.x, h.y));
    float r2 = dot(v, v);
    float halo = 1.0 / (1.0 + 2.4 * r2);
    float spot = halo * halo;
    float edge = exp2(-max(0.0, inset) / (stroke * (5.0 + 6.0 * turn)));
    float facing = clamp(0.5 + 0.36 * dot(uv, lamp), 0.0, 1.0);
    vec3 ink = mix(ubuf.accent.rgb, ubuf.primary.rgb, facing);
    float lit = smoothstep(0.39, 0.73, dot(ink, vec3(0.213, 0.715, 0.072)));
    vec3 light = mix(ink, vec3(1.0), (0.07 + 0.65 * spot * rim) * lit);
    // A shorter, complementary reflection on the trailing face.
    vec2 echo = (p + clamp(lamp * 1.27, -1.0, 1.0) * h) / max(64.0, min(h.x, h.y));
    float reflection = rim / (1.0 + 11.0 * dot(echo, echo));
    light = mix(light, ubuf.accent.rgb, reflection);
    float glass = 0.006 + 0.027 * halo + 0.016 * turn;
    float gleam = edge * (0.02 + 0.16 * spot + 0.10 * turn * halo);
    float line = rim * (0.09 + 0.16 * facing + 0.54 * spot + 0.11 * turn) + 0.30 * reflection;
    float band = max(48.0 * ubuf.frame.w, radius);
    float fade = 1.0 - smoothstep(0.38 * band, band - 1.0, inset);
    float alpha = coverage * fade * min(0.96, energy * (glass + gleam + line));
    fragColor = vec4(light * alpha, alpha) * ubuf.qt_Opacity;
}
