#version 440
// Static film grain for the design lab's "Signal" direction. Symmetric
// lighten/darken noise so the mean tone of the surface does not shift; the
// host scales it through qt_Opacity. No texture read, no time uniform.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;
};

float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 px = floor(qt_TexCoord0 * uSize);
    float n = hash(px) - 0.5;
    float a = abs(n) * 2.0 * qt_Opacity;
    vec3 tone = n > 0.0 ? vec3(1.0) : vec3(0.0);
    fragColor = vec4(tone * a, a);
}
