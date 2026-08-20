#version 440

// Diagnostic companion to fluidShader.frag.
//
// Everything from `hash21` down to `swimDisplacement` is copied VERBATIM from
// fluidShader.frag, and tests/fluid-contract.sh asserts the two blocks stay
// byte-identical. Only three things differ: there is no mask (the whole surface
// draws), the palette is one four-stop ramp instead of two, and uStage stops
// the pipeline early to display an intermediate value.
//
// Stages:
//   0  hash21(floor(detail))   one random value per detail cell
//   1  noise(detail)           the same, smoothly interpolated
//   2  fbm(detail)             four octaves stacked -> clouds
//   3  w1                      first warp field (R=x, G=y, centred)
//   4  one warp                blobs dragged into commas
//   5  two warps               the commas fold over themselves
//   6  fract(field * uBands)   banding, with the hard fract() seams visible
//   7  triangle-folded bands   the same bands with the seams removed
//   8  finished film           matches fluidShader.frag's output

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;
    float uTime;
    float uScale;
    float uWarpScale;
    float uWarpFold;
    float uWarpAmount;
    float uBands;
    float uSheen;
    float uEqualize;         // half-width of the histogram-flattening S-curve
    float uStage;
    float uSaturation;
    float uBrightness;
    vec3 uSplits;
    vec4 uStop0;
    vec4 uStop1;
    vec4 uStop2;
    vec4 uStop3;
};

// ---- shared block: must match fluidShader.frag byte for byte ----
float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
               u.y);
}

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

// The second channel is sampled from a rotated copy of the plane, not merely
// an offset one. Sharing an orientation leaves the x and y displacements
// correlated, which streaks the warp along one diagonal.
vec2 fbm2(vec2 p, vec2 offset) {
    return vec2(fbm(p), fbm(OCTAVE_ROT * p + offset)) * 2.0 - 1.0;
}

// ---- end shared block ----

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

void main() {
    const float TAU = 6.28318530718;
    vec2 uv = qt_TexCoord0;
    vec2 size = max(uSize, vec2(1.0));
    float aspect = size.x / size.y;

    vec2 p = (uv - vec2(0.5)) * vec2(aspect, 1.0);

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
    float oneWarp = fbm(detail + uWarpAmount * w1);
    float field = fbm(detail + uWarpAmount * w2);


    // fbm is bell-distributed around 0.5, not uniform: mid values dominate and
    // the tails are rare, so large areas land in the same band. Pushing it
    // through an S-curve approximates that distribution's CDF and flattens the
    // histogram. This is what stops one button reading as fully covered while
    // its neighbour is fully clear.
    field = smoothstep(0.5 - uEqualize, 0.5 + uEqualize, field);

    float band = fract(field * uBands + 0.35 * sin(t));
    float ribbon = abs(band * 2.0 - 1.0);
    ribbon = ribbon * ribbon * (3.0 - 2.0 * ribbon);

    int stage = int(uStage + 0.5);
    vec3 rgb;

    if (stage == 0) {
        rgb = vec3(hash21(floor(detail)));
    } else if (stage == 1) {
        rgb = vec3(noise(detail));
    } else if (stage == 2) {
        rgb = vec3(fbm(detail));
    } else if (stage == 3) {
        // Warp vectors are centred on zero; remap to 0..1 to make the negative
        // half visible instead of clamping it to black.
        rgb = vec3(w1 * 0.5 + 0.5, 0.0);
    } else if (stage == 4) {
        rgb = vec3(oneWarp);
    } else if (stage == 5) {
        rgb = vec3(field);
    } else if (stage == 6) {
        rgb = vec3(band);
    } else if (stage == 7) {
        rgb = vec3(ribbon);
    } else {
        vec4 color = ramp4(ribbon, uStop0, uStop1, uStop2, uStop3, uSplits);
        color.rgb = grade(color.rgb, color.a, uSaturation, uBrightness);
        float crest = pow(smoothstep(0.55, 1.0, ribbon), 8.0);
        color.rgb += vec3(uSheen * crest * color.a);
        fragColor = color * qt_Opacity;
        return;
    }

    fragColor = vec4(rgb, 1.0) * qt_Opacity;
}
