#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 frame;
    vec4 contact;
    vec4 primary;
    vec4 accent;
} ubuf;

// Map a 4 x 1 grid onto four mitred strips. Adjacent strips share
// vertices. Collapsing the inner ring also handles very small buttons.
void main() {
    float side = round(qt_MultiTexCoord0.x * 4.0);
    vec2 corner = vec2(side == 1.0 || side == 2.0 ? 1.0 : 0.0,
                       side == 2.0 || side == 3.0 ? 1.0 : 0.0);
    vec2 size = max(vec2(1.0), ubuf.frame.xy);
    float band = max(48.0 * ubuf.frame.w, ubuf.frame.z);
    vec2 pad = min(0.5 * size, vec2(band)) * qt_MultiTexCoord0.y;
    vec2 p = mix(pad, size - pad, corner);
    qt_TexCoord0 = p / size;
    gl_Position = ubuf.qt_Matrix * vec4(p, qt_Vertex.z, 1.0);
}
