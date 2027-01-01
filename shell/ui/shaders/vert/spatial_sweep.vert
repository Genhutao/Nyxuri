#version 440

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec3 normal;
layout(location = 1) out vec2 grain;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float shape;
    vec4 camera;
    vec4 anchor;
    vec4 angles;
    vec4 primary;
    vec4 cool;
    vec4 warm;
    vec4 deep;
} ubuf;

const float tau = 6.28318530718;

mat3 rotation(float yaw, float pitch, float roll) {
    float a = cos(yaw), b = sin(yaw);
    float c = cos(pitch), d = sin(pitch);
    float e = cos(roll), f = sin(roll);
    return mat3(a*e-b*d*f, a*f+b*d*e, -b*c,
                -c*f, c*e, d,
                b*e+a*d*f, b*f-a*d*e, a*c);
}

// Same closed curves and cross-sections as the Canvas fallback in
// SpatialScene.js. The two axes of GridMesh wrap at 2π.
vec3 sampleRing(float t, vec2 section, float relief) {
    vec3 p, tangent;
    float s = sin(t), c = cos(t);
    float st = sin(t*3.0), ct = cos(t*3.0);
    if (ubuf.shape < 0.5) {
        float u = sin(2.0*t), v = cos(2.0*t);
        p = vec3(s+2.0*u, c-2.0*v, -1.04*st);
        tangent = vec3(c+4.0*v, -s+4.0*u, -3.12*ct);
        section *= 0.73;
    } else if (ubuf.shape < 1.5) {
        float u = sin(5.0*t), v = cos(5.0*t);
        float r = 2.17+0.73*v;
        p = vec3(s*r, -c*r, 0.63*u);
        tangent = vec3(c*r-3.65*s*u, s*r+3.65*c*u, 3.15*v);
        section *= 0.52;
    } else {
        p = vec3(s*2.45, -c*2.45, st*0.57);
        tangent = vec3(c*2.45, s*2.45, 1.71*ct);
        float u = sin(t*2.0), v = cos(t*2.0);
        section = mat2(v, u, -u, v) * (vec2(1.19,0.36) * section);
    }
    vec3 side = normalize(vec3(tangent.y, -tangent.x, 0.0));
    vec3 up = cross(normalize(tangent), side);
    p += side*section.x;
    p.z *= relief;
    return p + up*(section.y*relief);
}

void main() {
    vec2 uv = qt_MultiTexCoord0 * tau;
    float t = uv.x;
    vec2 section = vec2(cos(uv.y), sin(uv.y));
    float relief = ubuf.angles.w;
    mat3 view = rotation(ubuf.angles.x, ubuf.angles.y, ubuf.angles.z);
    vec3 v = view * sampleRing(t, section, relief);
    vec3 point = ubuf.anchor.xyz + v * ubuf.anchor.w;
    vec2 pos = ubuf.camera.xy + point.xy * ubuf.camera.z / (1.0 - point.z * ubuf.camera.w);

    // Keep the full-depth normal. Its contribution vanishes with relief.
    vec3 across = sampleRing(t, vec2(-section.y,section.x), 1.0) - sampleRing(t, vec2(0.0), 1.0);
    vec3 along = sampleRing(t+0.001, section, 1.0) - sampleRing(t-0.001, section, 1.0);
    normal = view * normalize(cross(across, along));
    grain = vec2(0.46 + 0.46 * sin(t*3.0 - 0.7), v.z * ubuf.anchor.w);
    gl_Position = ubuf.qt_Matrix * vec4(pos,0.0,qt_Vertex.w);
    // The opaque grid owns an isolated depth surface. Larger model Z
    // is nearer. Never alter depth values of adjacent shell controls.
    gl_Position.z = (0.5 - 0.10*v.z) * gl_Position.w;
}
