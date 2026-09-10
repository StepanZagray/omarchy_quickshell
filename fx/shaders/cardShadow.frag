#version 440

// Soft outward shadow for a free-standing card, in a single pass.
//
// The frame-attached counterpart is Chrome/shaders/pocketShadow.frag, which has
// to union the pocket with the frame rail and fade the join. A card that floats
// clear of the frame has no such neighbour, so the whole silhouette is one
// distance field and the shader collapses to that file's last four lines.
//
// The L4 norm stands in for length(), because Hyprland's rounding_power is 4
// and every surface in this shell samples the same superellipse — a circular
// blur would sit visibly proud of the corners it is meant to be cast by.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;       // item size, logical px
    vec4 uCard;       // card rect in item coords: left, top, right, bottom
    float uRadius;    // card corner radius
    float uDepth;     // how far the shadow reaches
    float uMaxAlpha;  // contact density (already scaled by reveal)
    float uPixel;     // one device pixel, logical units
    float uFalloffStrength;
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

// Gaussian density against normalised distance:
//
//   f(t) = (e^(-k t²) - e^(-k)) / (1 - e^(-k))
//
// Its slope starts at zero, becomes strongest after a few pixels, then eases
// into a long faint tail. Subtracting the value at t=1 makes it land on zero.
float falloff(float t) {
    t = clamp(t, 0.0, 1.0);
    float k = max(uFalloffStrength, 0.001);
    float edge = exp(-k);
    return max((exp(-k * t * t) - edge) / (1.0 - edge), 0.0);
}

void main() {
    vec2 p = qt_TexCoord0 * uSize;
    float d = sdBoxN4(p, uCard, uRadius);

    // Sub-pixel coverage of the card at this pixel. Squaring it is what the
    // compositing actually asks for: the card fill above is translucent, and
    // two partial translucent layers compose to less than their areas, which
    // left the boundary pixel lighter than either side.
    float cover = clamp(0.5 - d / uPixel, 0.0, 1.0);
    float outside = 1.0 - cover * cover;

    float alpha = uMaxAlpha * falloff(d / uDepth) * outside;
    fragColor = vec4(0.0, 0.0, 0.0, alpha) * qt_Opacity;
}
