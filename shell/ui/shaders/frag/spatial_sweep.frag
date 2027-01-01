#version 440

layout(location = 0) in vec3 normal;
layout(location = 1) in vec2 grain;
layout(location = 0) out vec4 fragColor;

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

void main() {
    vec3 n = normalize(normal);
    float key = max(0.0, dot(n, vec3(-0.39,-0.76,0.48)));
    float rim = 1.0 - max(n.z, 0.0);
    float specular = pow(max(0.0,dot(n,vec3(-0.21,-0.41,0.887))),18.0);
    float reflection = pow(max(0.0,dot(n,vec3(0.58,0.69,0.43))),9.0);
    float shade = clamp(0.18 + key*0.87 + clamp(grain.y/255.0,-0.18,0.18),0.0,1.0);
    vec3 dye = mix(ubuf.cool.rgb, ubuf.warm.rgb, grain.x);
    vec3 tone = mix(ubuf.deep.rgb, dye, shade);
    tone = mix(tone, ubuf.warm.rgb, 0.8*reflection);
    tone = mix(tone, vec3(1.0), min(1.0, 0.05+0.39*rim*rim+0.88*specular));
    fragColor = vec4(mix(ubuf.primary.rgb, tone, ubuf.angles.w), 1.0) * ubuf.qt_Opacity;
}
