#version 440

// The one production fluid field. Rendered once, screen-space, for the whole
// shell; the mask texture carves it into per-control cutouts (red = hover,
// green = selected). Fragments outside those regions return before any noise
// work happens.
//
// Two ideas carry the look:
//
//   1. Iterated domain warping. Instead of "what colour is at this pixel", ask
//      "what colour is at this pixel after a noise field has pushed it around"
//      -- twice. The warp fields are deliberately sampled at a COARSER
//      frequency than the detail lookup: a warp that displaces by less than one
//      feature width can only add turbulence, never fold a broad ribbon.
//
// fluidDebug.frag is generated from this file: same helpers, same main(), with
// a uStage switch that stops early. Keep them in step.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;              // surface size in pixels
    float uTime;             // 0..1, one seamless loop
    float uScale;            // detail cells across the surface height
    float uWarpScale;        // absolute warp cells across the surface height
    float uWarpFold;         // warp-field self-displacement, warp cells
    float uWarpAmount;       // final displacement, detail cells
    float uBands;            // palette repeats across the field
    float uSheen;            // pale specular filaments
    float uEqualize;         // half-width of the histogram-flattening S-curve
    float uSaturation;       // 1 = unchanged, >1 more colourful
    float uBrightness;       // 1 = unchanged
    vec2 uHoverSplits;       // cumulative band boundaries, hover
    vec3 uSelectedSplits;    // cumulative band boundaries, selected
    float uHoverStrength;
    float uSelectedStrength;
    vec4 uHoverStop0;
    vec4 uHoverStop1;
    vec4 uHoverStop2;
    vec4 uSelectedStop0;
    vec4 uSelectedStop1;
    vec4 uSelectedStop2;
    vec4 uSelectedStop3;
};

layout(binding = 1) uniform sampler2D uMask;

// Deterministic pseudo-random value in [0,1) per lattice point. Dave Hoskins'
// hash: no sin(), so it does not band at low float precision. The 0.1031 must
// stay a near-irrational -- a simple fraction like 0.2 collapses the output to
// a handful of repeating values.
float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Value noise. The quintic fade has zero first *and* second derivative at the
// cell edges, so no grid creases survive being warped below.
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
               u.y);
}

// Four octaves at doubling frequency and halving amplitude. 2.07 rather than
// 2.0 detunes the lattices so no axis-aligned banding survives.
// Rotating every octave is what stops value noise's square lattice from
// showing through. Without it each octave stacks its axis-aligned structure on
// the same grid orientation and the sum reads as a diagonal shear, however
// coarse the warp is. ~37 degrees, chosen so no small multiple returns to 0.
const mat2 OCTAVE_ROT = mat2(0.8, 0.6, -0.6, 0.8);

float fbm(vec2 p) {
    float sum = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; ++i) {
        sum += amp * noise(p);
        p = OCTAVE_ROT * p * 2.07 + vec2(11.3, 7.7);
        amp *= 0.5;
    }
    return sum / 0.9375; // 0.5 + 0.25 + 0.125 + 0.0625
}

// A two-channel warp vector, centred on zero. Centring matters: raw fbm is
// non-negative, so an uncentred warp bakes in a constant translation and only
// its variation does any folding.
// The second channel is sampled from a rotated copy of the plane, not merely
// an offset one. Sharing an orientation leaves the x and y displacements
// correlated, which streaks the warp along one diagonal.
vec2 fbm2(vec2 p, vec2 offset) {
    return vec2(fbm(p), fbm(OCTAVE_ROT * p + offset)) * 2.0 - 1.0;
}

// Three-stop gradient with WEIGHTED bands. `splits` gives the cumulative
// boundaries: stop0 occupies [0, splits.x], stop1 [splits.x, splits.y], stop2
// the remainder. An evenly spaced ramp cannot express "60% clear, 20%, 20%".
// Interpolating premultiplied colours linearly is what stops an alpha-0 stop
// from dragging its neighbours toward black.
vec4 ramp(float t, vec4 stop0, vec4 stop1, vec4 stop2, vec2 splits) {
    t = clamp(t, 0.0, 1.0);
    // Fixed softness so each band keeps a readable plateau instead of the
    // whole ramp becoming one long blend.
    const float soft = 0.10;
    vec4 color = mix(stop0, stop1, smoothstep(splits.x - soft, splits.x + soft, t));
    return mix(color, stop2, smoothstep(splits.y - soft, splits.y + soft, t));
}

// Four-stop selected ramp. Transition widths shrink around narrow bands, so
// their integrated proportions remain faithful instead of a fixed-width blend
// overwhelming the 5% foreground and color2 seams.
vec4 ramp4(float t, vec4 stop0, vec4 stop1, vec4 stop2, vec4 stop3,
           vec3 splits) {
    t = clamp(t, 0.0, 1.0);
    float soft0 = min(0.10, 0.5 * min(splits.x, splits.y - splits.x));
    float soft1 = min(0.10, 0.5 * min(splits.y - splits.x, splits.z - splits.y));
    float soft2 = min(0.10, 0.5 * min(splits.z - splits.y, 1.0 - splits.z));
    vec4 color = mix(stop0, stop1,
                     smoothstep(splits.x - soft0, splits.x + soft0, t));
    color = mix(color, stop2,
                smoothstep(splits.y - soft1, splits.y + soft1, t));
    return mix(color, stop3,
               smoothstep(splits.z - soft2, splits.z + soft2, t));
}


// Lift saturation and brightness after the ramp. Colours arrive premultiplied,
// so they are divided out first: scaling premultiplied rgb alone would change
// the apparent alpha rather than the colour.
vec3 grade(vec3 rgb, float alpha, float saturation, float brightness) {
    vec3 straight = alpha > 0.0001 ? rgb / alpha : rgb;
    float luma = dot(straight, vec3(0.2126, 0.7152, 0.0722));
    straight = mix(vec3(luma), straight, saturation) * brightness;
    return straight * alpha;
}

vec4 finishPalette(float ribbon, float strength, float coverage,
                   vec4 stop0, vec4 stop1, vec4 stop2, vec2 splits) {
    vec4 color = ramp(ribbon, stop0, stop1, stop2, splits);
    // Added to rgb but not alpha: in premultiplied space that is an additive
    // highlight, the cue that reads as a film rather than a gradient.
    color.rgb = grade(color.rgb, color.a, uSaturation, uBrightness);
    float crest = pow(smoothstep(0.55, 1.0, ribbon), 8.0);
    color.rgb += vec3(uSheen * crest * color.a);
    return color * clamp(strength * coverage, 0.0, 1.0);
}

vec4 finishPalette4(float ribbon, float strength, float coverage,
                    vec4 stop0, vec4 stop1, vec4 stop2, vec4 stop3,
                    vec3 splits) {
    vec4 color = ramp4(ribbon, stop0, stop1, stop2, stop3, splits);
    color.rgb = grade(color.rgb, color.a, uSaturation, uBrightness);
    float crest = pow(smoothstep(0.55, 1.0, ribbon), 8.0);
    color.rgb += vec3(uSheen * crest * color.a);
    return color * clamp(strength * coverage, 0.0, 1.0);
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 size = max(uSize, vec2(1.0));
    vec4 mask = texture(uMask, uv);
    float hoverCoverage = mask.r;
    float selectedCoverage = mask.g;

    // Texture filtering can expose an edge-aligned mask texel on the physical
    // output perimeter. Fade only the outermost pixel; button borders compose
    // above this surface and already cover that inset.
    vec2 edgePixels = min(uv, vec2(1.0) - uv) * size;
    float outputEdgeCoverage = smoothstep(1.0, 2.5, min(edgePixels.x, edgePixels.y));
    hoverCoverage *= outputEdgeCoverage;
    selectedCoverage *= outputEdgeCoverage;
    if (max(hoverCoverage, selectedCoverage) < 0.001) {
        discard;
        return;
    }

    const float TAU = 6.28318530718;
    float aspect = size.x / size.y;

    // Displace in pixels, then convert to field units, so the swimmer's radius
    // and speed stay in screen terms no matter what uScale is set to.
    vec2 p = (uv - vec2(0.5)) * vec2(aspect, 1.0);

    // Every use of time is a sin/cos of the loop phase, so uTime == 1 is
    // bit-identical to uTime == 0 and the loop is seamless.
    float t = uTime * TAU;
    vec2 driftA = vec2(cos(t), sin(t)) * 0.45;
    vec2 driftB = vec2(cos(t * 2.0 + 1.7), sin(t * 2.0 + 1.7)) * 0.28;

    vec2 detail = p * uScale;
    // uWarpScale is an ABSOLUTE cell count across the surface height, not a
    // fraction of uScale. Expressed as a fraction it silently collapsed to
    // under one cell per screen, and a warp field sampled inside a single
    // lattice cell is very nearly affine -- a global shear, which makes the
    // underlying value-noise grid visible as a repeating pattern.
    vec2 warp = p * uWarpScale;

    vec2 w1 = fbm2(warp + driftA, vec2(5.2, 1.3));
    vec2 w2 = fbm2(warp + uWarpFold * w1 + driftB, vec2(8.3, 2.8));
    float field = fbm(detail + uWarpAmount * w2);

    // Triangle-fold the repeat so band N meets band N+1 on the same colour;
    // raw fract() would leave a hard seam at every wrap.

    // fbm is bell-distributed around 0.5, not uniform: mid values dominate and
    // the tails are rare, so large areas land in the same band. Pushing it
    // through an S-curve approximates that distribution's CDF and flattens the
    // histogram. This is what stops one button reading as fully covered while
    // its neighbour is fully clear.
    field = smoothstep(0.5 - uEqualize, 0.5 + uEqualize, field);

    float band = fract(field * uBands + 0.35 * sin(t));
    float ribbon = abs(band * 2.0 - 1.0);
    ribbon = ribbon * ribbon * (3.0 - 2.0 * ribbon);

    vec4 hover = finishPalette(ribbon, uHoverStrength, hoverCoverage,
                               uHoverStop0, uHoverStop1, uHoverStop2,
                               uHoverSplits);
    vec4 selected = finishPalette4(ribbon, uSelectedStrength, selectedCoverage,
                                   uSelectedStop0, uSelectedStop1,
                                   uSelectedStop2, uSelectedStop3,
                                   uSelectedSplits);

    // Source-over keeps state cross-fades and overlapping cutouts well behaved
    // without ever exposing the mask channels themselves.
    fragColor = (selected + hover * (1.0 - selected.a)) * qt_Opacity;
}
