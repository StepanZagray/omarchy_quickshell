#version 440

// Album-colour light thrown by the artwork, shaped by its squircle silhouette.
//
// The first version of this effect took each outside fragment's colour from a
// UV derived from that fragment's own position and low-passed it with a fixed
// kernel. The result was a smooth two-dimensional colour ramp wearing a
// squircle mask — a background gradient, not a light. Three things were
// missing, and all three are what the eye actually reads as "glow":
//
//   * light leaves a surface through its edge. Here every outside fragment is
//     projected onto the nearest point of the contour along the distance
//     field's gradient and takes its colour from the cover *there*, so the
//     halo is edge-coherent: the red corner of a cover throws red, and only
//     out of that corner.
//   * light spreads as it travels. Blur radius grows with distance — through
//     the source's mip chain, and for the wide variants through a tangential
//     gather — instead of being one fixed smear everywhere.
//   * light has an intensity. Density is two lobes, a hot rim that dies
//     within a few pixels over a long faint tail. What the cover contributes
//     to that is its colour and not its brightness — a dark region of a cover
//     is still a region of a cover and still throws light. See the emission
//     block for how it does that without throwing dark instead.
//
// uVariant picks the emission model; see ArtworkGlow.qml for the names.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;         // effect item size, logical px
    vec2 uArtSize;      // artwork size, logical px
    float uSpill;       // margin the effect grows past the artwork
    float uRadius;      // artwork corner radius
    float uPower;       // superellipse exponent of that corner
    float uDepth;       // reach of the wide halo
    float uStrength;    // peak density
    float uCore;        // hot-rim reach, as a fraction of uDepth
    float uCoreGain;    // how much brighter that rim is than the tail
    float uSpread;      // tangential gather width per unit distance
    float uLumGamma;    // emission curve applied to that amount
    float uDarkLift;    // how little a region's darkness dims it: 1 ignores it
    float uSaturation;  // chroma boost around the sampled luminance
    float uMipBias;     // mip levels climbed per unit distance
    float uFalloff;     // tail shape: lower is a gentler, more even fade
    float uPixelRatio;  // device pixels per logical px
    float uVariant;   // emission model, see ArtworkGlow.qml (float: no int in std140 here)
};
layout(binding = 1) uniform sampler2D source;

const vec3 kLuma = vec3(0.2126, 0.7152, 0.0722);

// Same superellipse and radius clamp as squircleClip.frag, so the halo's
// contour is the artwork's contour and not a rounded-rectangle approximation.
float squircleDistance(vec2 p, vec2 size) {
    vec2 halfSize = size * 0.5;
    float r = min(uRadius, min(halfSize.x, halfSize.y));
    vec2 q = abs(p - halfSize) - (halfSize - vec2(r));
    vec2 corner = max(q, vec2(0.0));
    float n = max(2.0, uPower);
    float curve = pow(pow(corner.x, n) + pow(corner.y, n), 1.0 / n);
    return min(max(q.x, q.y), 0.0) + curve - r;
}

// Outward unit normal of that field in .xy, and the field's gradient magnitude
// in .z. Central differences over a sub-pixel step; the field is smooth outside
// the contour, which is the only region this effect paints.
//
// The magnitude matters. squircleDistance is a true Euclidean distance only
// along the flat edges, where |grad| is exactly 1. Inside the corner arcs the
// superellipse norm compresses it — at power 4 on the diagonal |grad| is
// 0.841, so the raw field value understates the real distance by 16%. Stepping
// `p - n * d` with that value stops short of the contour and samples the wrong
// texel; dividing by the magnitude converts the field back to the Euclidean
// distance the projection actually needs.
vec3 fieldFrame(vec2 p, vec2 size) {
    const float e = 0.6;
    vec2 g = vec2(squircleDistance(p + vec2(e, 0.0), size) - squircleDistance(p - vec2(e, 0.0), size),
                  squircleDistance(p + vec2(0.0, e), size) - squircleDistance(p - vec2(0.0, e), size)) / (2.0 * e);
    float len = length(g);
    // On the exact centreline the gradient vanishes; any direction will do.
    return len > 1e-4 ? vec3(g / len, len) : vec3(0.0, -1.0, 1.0);
}

// Un-premultiplied cover colour at an artwork-space point. Clamping inside the
// border keeps the squircle's transparent corners out of the sample, and the
// alpha divide keeps the antialiased rim from reading as a dark fringe.
vec3 sampleArt(vec2 q, float lod) {
    vec2 uv = clamp(q / max(uArtSize, vec2(1.0)), vec2(0.01), vec2(0.99));
    vec4 c = textureLod(source, uv, lod);
    return c.rgb / max(c.a, 0.004);
}

// The colour a sample is able to emit: its chromaticity at full value, so that
// how dark a region is no longer decides whether it throws light at all.
//
// Faded to neutral as the sample darkens, because a ratio stops meaning
// anything near black. This shell's own dark test cover is #0b0c10 — a
// blue-grey no eye reads as blue, whose components nonetheless divide out to a
// vivid periwinkle, and where one 8-bit step swings the result by a fifth.
// Emitted literally that paints a black sleeve electric and makes its colour
// crawl as the artwork changes. Fading to white instead lets an unlit region
// throw unlit-looking light, and leaves the full hue to samples with enough
// light in them to have a real one.
vec3 litHue(vec3 c) {
    float v = max(c.r, max(c.g, c.b));
    return mix(vec3(1.0), c / max(v, 0.004), smoothstep(0.02, 0.35, v));
}

// Interleaved-gradient-style hash, used only to dither the final density. A
// wide low-alpha ramp banks hard in 8-bit; the banding is a large part of what
// made the old halo read as a CSS gradient.
float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 p = qt_TexCoord0 * uSize - vec2(uSpill);
    float sd = squircleDistance(p, uArtSize);
    // Well inside the contour the cover is opaque and hides every pixel this
    // would paint. That is over half the effect's fill on a typical cover, all
    // of it texture fetches thrown away behind the artwork. The margin keeps a
    // couple of pixels of glow under the mask's antialiased rim, where the
    // cover is only partly opaque and a bare cut would show as a dark hairline
    // tracing the artwork.
    if (sd <= -2.0) {
        fragColor = vec4(0.0);
        return;
    }

    float d = max(sd, 0.0);
    float t = clamp(d / uDepth, 0.0, 1.0);

    // Finite Gaussian tail: reaches exactly zero at uDepth, so the effect's
    // rectangular bounds never clip a still-visible value into a hard edge.
    // uFalloff shapes it — high values dump most of the density in the first
    // few pixels and leave a thin tail, low values spread it evenly across the
    // whole reach, which is what reads as a smooth glow rather than a rim.
    float k = max(uFalloff, 0.25);
    float tail = (exp(-k * t * t) - exp(-k)) / (1.0 - exp(-k));

    vec3 rgb;
    float density;

    if (uVariant < 0.5) {
        // Legacy: position-mapped colour, fixed-width kernel, flat density.
        // Kept so the lab can show what the redesign replaced.
        vec2 uv = clamp(p / max(uArtSize, vec2(1.0)), vec2(0.0), vec2(1.0));
        uv = mix(vec2(0.18), vec2(0.82), uv);
        vec4 tint = vec4(0.0);
        for (int y = -1; y <= 1; ++y) {
            for (int x = -1; x <= 1; ++x) {
                float weight = float((x == 0 ? 2 : 1) * (y == 0 ? 2 : 1));
                tint += texture(source, uv + vec2(x, y) * 0.12) * weight;
            }
        }
        tint /= 16.0;
        rgb = tint.rgb / max(tint.a, 0.001);
        float luminance = dot(rgb, kLuma);
        rgb = clamp(mix(vec3(luminance), rgb, 4.0) * 1.4, 0.0, 1.0);
        density = tail * tint.a;
        fragColor = vec4(rgb, 1.0) * clamp(uStrength * density, 0.0, 1.0) * qt_Opacity;
        return;
    }

    // Everything below emits from the contour. Project onto the nearest edge
    // point, then step a little further in: the outermost texels are the mask's
    // antialiased ramp and sampling them dilutes the colour that gets thrown.
    vec3 frame = fieldFrame(p, uArtSize);
    vec2 n = frame.xy;
    vec2 edge = p - n * (d / max(frame.z, 0.25));
    vec2 inward = n * (2.0 + d * 0.12);
    // Blur radius has to grow roughly *as* the distance travelled, not as a
    // tenth of it: the mip level is what turns a projected copy of the cover
    // into light. uMipBias of 1 is the honest scale — one logical pixel of blur
    // per pixel of travel, what a real convolution would do. The variants ship
    // at about twice that on purpose: light that has left a surface should not
    // still be carrying the surface's edges, and overblurring is what dissolves
    // a cover's internal colour boundaries into a wash instead of throwing them
    // outward as seams. It is also the cheapest blur available here, since the
    // mip chain has already computed every level this asks for.
    //
    // d is in logical px but a mip level is in texels, and the layer texture is
    // device-sized — so without uPixelRatio the same cover renders a halo half
    // as soft on a 2x screen as on a 1x one. The headless harness pins scale 1,
    // so no capture here can catch that; CardShadow and BorderGlow carry the
    // same correction for the same reason.
    //
    // Both blur terms scale with the distance travelled, which means both of
    // them vanish at the contour: a cover with a hard internal colour boundary
    // throws that boundary at the rim exactly as hard as it started, and no
    // amount of scaling them up can soften it, because the seam lives where
    // they are zero. So the travel gets a floor. Light entering the halo has
    // already crossed the mask's own antialiased rim and a little of the cover
    // behind it; starting the blur a quarter of the halo's reach in is what
    // lets a seam arrive pre-softened instead of knife-edged.
    float travelled = d + uDepth * 0.25;
    float lod = log2(1.0 + travelled * uMipBias * max(uPixelRatio, 1.0));

    // Gather along the contour's tangent over a window that widens with
    // distance. Straight projection alone is not enough: every fragment out
    // beyond a flat edge lands on the same texel row, so a hard-edged motif in
    // the cover is thrown outward as a hard-edged streak. Fanning the samples
    // sideways is both what spill light does and what dissolves the streak.
    vec2 tangent = vec2(-n.y, n.x);
    float spread = travelled * uSpread;
    // ...but only while the fan is wider than the texel the mip already hands
    // back. Below that the nine taps land inside one texel and re-average a
    // number the mip chain has computed already — pure cost. A tight variant
    // like `bloom` spends most of its area on the near side of this line.
    float texel = 1.0 + travelled * uMipBias * max(uPixelRatio, 1.0);
    if (2.0 * spread <= texel) {
        rgb = sampleArt(edge - inward, lod);
    } else {
        vec3 acc = vec3(0.0);
        float wsum = 0.0;
        for (int i = -4; i <= 4; ++i) {
            float o = float(i) * 0.25;
            float w = exp(-2.0 * o * o);
            acc += sampleArt(edge + tangent * (o * spread) - inward, lod) * w;
            wsum += w;
        }
        rgb = acc / wsum;
    }

    // Emission. Two separate things come out of the sampled colour: what
    // colour the light is, and how much of it there is. Taking both straight
    // from the sample charges a region for its darkness twice — a near-black
    // sample is already almost nothing once premultiplied, and density was then
    // scaled by that same brightness again. That product is why the dark half
    // of a cover threw no light at all whatever its hue: a maroon at value 0.15
    // arrived at a couple of percent of what a white region did, which reads as
    // exactly zero.
    //
    // So the two are split. Brightness is measured here, off the sample as it
    // was gathered, and then spent once, at the bottom. Weighted toward value
    // rather than pure luminance, so a deep saturated cover — a red sitting at
    // luminance 0.2 but value 0.8 — is not read as very nearly black.
    float value = max(rgb.r, max(rgb.g, rgb.b));
    float brightness = clamp(mix(dot(rgb, kLuma), value, 0.6), 0.0, 1.0);

    // The light's colour is that emissible hue: a navy corner throws navy, a
    // maroon one maroon, and neither arrives as a darker shade of the panel
    // behind it. Renormalising is also what makes lifting the density safe.
    // Emitting a near-black sample as it is, premultiplied, is
    // vec4(0, 0, 0, alpha) — a black ring, a drop shadow rather than a halo,
    // hidden on this shell's dark panel and a smear on a light theme — and that
    // hazard, not the darkness itself, is what the old brightness gate was
    // really guarding against. A hue at full value can never be that colour, so
    // density no longer has to be given up to avoid it.
    //
    // Which hue, though, is a second question once the sample is nearly black:
    // its own is the noise it happens to carry. Below that the light takes the
    // cover's average colour instead — the only defensible answer to "what
    // colour is this black corner", and the one that keeps a black-and-crimson
    // sleeve throwing crimson out of its dark edges. The 1x1 top of the mip
    // chain is that average, one texel every fragment shares, and it is trusted
    // by its own brightness exactly as the local sample is.
    vec3 mean = sampleArt(uArtSize * 0.5, 32.0);
    rgb = mix(litHue(mean), litHue(rgb), smoothstep(0.0, 0.06, value));

    float luminance = dot(rgb, kLuma);
    rgb = clamp(mix(vec3(luminance), rgb, uSaturation), 0.0, 1.0);

    // Brightness, spent once. uDarkLift is how much of a region's darkness is
    // forgiven: 0 keeps emission proportional to brightness the way it was
    // (minus the doubling), 1 ignores darkness entirely and lets a black corner
    // throw its hue as strongly as a white one does.
    float emitted = pow(mix(brightness, 1.0, uDarkLift), uLumGamma);

    // Two lobes. The exponential rim carries the sense of a source; the
    // Gaussian tail carries the ambience. One lobe alone is a ramp. The rim is
    // trimmed to zero at uDepth the same way the tail is: an exponential still
    // carries a fraction of a level at the effect's rectangular bounds, and a
    // fraction of a level cut off along a straight line is exactly the kind of
    // faint box outline that gives a soft effect away.
    float coreK = max(uCore * uDepth, 0.5);
    float coreEnd = exp(-uDepth / coreK);
    float core = max((exp(-d / coreK) - coreEnd) / (1.0 - coreEnd), 0.0);

    // Both lobes are normalised so the sum peaks at exactly 1 at the contour.
    // Left unnormalised they saturate against the clamp for the first several
    // pixels, and a halo that starts at full alpha and stays there for a while
    // has no readable falloff — which is the plateau that made the old effect
    // look painted on rather than emitted.
    if (uVariant > 2.5) {
        // Rim + haze: the near lobe is tightened to a lit contour that traces
        // the squircle, and the tail is pushed out and thinned to a haze, so
        // the artwork reads as a lit panel rather than a bleeding one.
        float litK = max(uCore * uDepth, 0.5);
        float litEnd = exp(-(uDepth * uDepth) / (litK * litK));
        float lit = max((exp(-(d * d) / (litK * litK)) - litEnd) / (1.0 - litEnd), 0.0);
        density = (lit * uCoreGain + tail * 0.35) / (uCoreGain + 0.35);
    } else {
        density = (tail + core * uCoreGain) / (1.0 + uCoreGain);
    }

    density *= emitted;

    // Dither only where there is a ramp to break up. Added unconditionally it
    // lays half a level of noise across the whole effect rectangle, including
    // well outside the falloff, and a rectangle of noise is its own artifact.
    float dither = (hash12(gl_FragCoord.xy) - 0.5) * (1.6 / 255.0);
    float alpha = clamp(uStrength * density + dither * smoothstep(0.0, 0.02, density), 0.0, 1.0);
    fragColor = vec4(rgb * alpha, alpha) * qt_Opacity;
}
