#version 440

// Soft neon glow hugging a squircle border, in a single pass. Adapted from
// cardShadow.frag: the same L4 superellipse distance field, but the density
// is a band centred on the painted stroke — bleeding equally from both stroke
// edges outward and inward — so the border reads like a lit neon tube, and the
// color comes from a uniform instead of shadow black.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;       // item size, logical px
    vec4 uCard;       // surface rect in item coords: left, top, right, bottom
    float uRadius;    // surface corner radius
    float uDepth;     // how far the glow reaches past the edge
    float uMaxAlpha;  // density at the edge
    float uPixel;     // one device pixel, logical units
    float uFalloffStrength;
    float uHalfWidth; // half of the visible border stroke
    float uSaturation;
    vec4 uColor;      // glow color, straight alpha ignored (density owns it)
};

// Superellipse norm, n = 4.
float n4(vec2 v) {
    vec2 q = v * v;
    q = q * q;
    return pow(q.x + q.y, 0.25);
}

// Signed distance to a box whose corners are superellipse arcs.
float sdBoxN4(vec2 p, vec4 rect, float r) {
    vec2 centre = 0.5 * (rect.xy + rect.zw);
    vec2 extent = 0.5 * (rect.zw - rect.xy);
    vec2 d = abs(p - centre) - extent + r;
    return min(max(d.x, d.y), 0.0) + n4(max(d, vec2(0.0))) - r;
}

// Gaussian density against normalised distance — see cardShadow.frag.
float falloff(float t) {
    t = clamp(t, 0.0, 1.0);
    float k = max(uFalloffStrength, 0.001);
    float edge = exp(-k);
    return max((exp(-k * t * t) - edge) / (1.0 - edge), 0.0);
}

void main() {
    vec2 p = qt_TexCoord0 * uSize;
    float d = sdBoxN4(p, uCard, uRadius);

    // The distance field follows the stroke centreline. Subtracting its half
    // width makes uDepth the visible reach beyond either edge, instead of
    // spending most of a compact glow underneath the stroke itself.
    float fromStroke = max(abs(d) - uHalfWidth, 0.0);
    float alpha = uMaxAlpha * falloff(fromStroke / uDepth);

    // Preserve luminance while intensifying chroma, so the smaller, quieter
    // halo stays recognisably neon rather than merely becoming brighter.
    float luminance = dot(uColor.rgb, vec3(0.2126, 0.7152, 0.0722));
    vec3 saturated = clamp(vec3(luminance) +
                           (uColor.rgb - vec3(luminance)) * uSaturation,
                           vec3(0.0), vec3(1.0));
    fragColor = vec4(saturated * alpha, alpha) * qt_Opacity;
}
