#version 440

// Sparse popup glitch shared by open and close. uQuality is the actual resolve
// state: open drives 0→1, while close drives the exact reverse 1→0.
//
// Same vocabulary as bar/shaders/hoverGlitch.frag — a character-cell lattice, a
// stepped clock so the noise is redrawn rather than slid between frames, and a
// per-cell dropout resolve instead of a fade — but at a fraction of the density,
// because this one runs over a whole popup rather than one bar button.
//
// The lattice is laid out in SCREEN coordinates (uOrigin), not item ones. The
// pocket this is drawn over morphs open underneath it, so an item-space grid
// would swim sideways as the item resizes; a screen-space grid stays nailed down
// and the popup opens *through* it.
//
// Nothing is sampled: this is a pure overlay, which is why it can sit on either
// of the two layer-shell surfaces a popup is made of without either one needing
// to read the other's pixels.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uQuality;   // 0 = coarse/glitched, 1 = clean
    float uTime;      // seconds since fire(), drives the stepped flicker clock
    float uSeed;      // per-open, so no two opens land the same
    float uVisualScale; // parent popup scale, converted to screen coordinates
    vec2 uSize;       // item size, logical px
    vec2 uOrigin;     // item top-left in screen coords
    vec2 uCell;       // character cell, logical px
    float uFps;       // flicker steps per second
    float uCorner;    // popup corner radius, for the mask
    float uCornerPower; // popup superellipse power (FrameBorder uses 4)
    float uSplit;     // chromatic fringe weight
    float uDensity;   // maximum share of charged cells
    float uAlpha;     // overall ceiling
    vec4 uInk;
    vec4 uAccent;
    vec4 uAccent1;    // secondary construction accent
    vec4 uLight;      // brightest palette entry, sparse by design
    float uLightShare;
    float uAccent1Share;
    float uAccent2Share; // remaining cells fall back to uInk
    float uMorphEnabled;
    float uMorphProgress;
    float uMorphRemovalActive;
    vec4 uMorphFrom;
    vec4 uMorphTo;
    float uMorphInset;
    float uMorphOutset;
};

// Hash without trig: sin() based hashes band badly once the cell ids get large,
// and a screen-space id is already well into the hundreds.
float hash21(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// Positive outside the popup's superellipse. p is measured from the centre.
float squircleBox(vec2 p, vec2 halfSize, float radius, float power) {
    float r = min(radius, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - (halfSize - vec2(r));
    vec2 corner = max(q, vec2(0.0));
    float n = max(2.0, power);
    return pow(pow(corner.x, n) + pow(corner.y, n), 1.0 / n) - r;
}

// Whether one cell is lit, 0 or 1. No partial coverage anywhere: a cell is on or
// it is off, or it stops reading as a pixel and starts reading as a smear.
float cellCharge(vec2 id, float frame, float density, float fade) {
    float lit = step(hash21(id * 1.37 + vec2(uSeed * 37.0, frame)), density);
    // Static per cell, compared against a falling threshold, so cells drop out
    // individually in a fixed order and none flickers back once it has gone.
    float keep = step(hash21(id * 0.71 + uSeed * 13.0), fade);
    return lit * keep;
}

// Which palette entry one cell burns in. The roll is keyed to the cell id and
// the open's seed only — never to `frame` — so a cell keeps its colour for the
// whole beat instead of strobing through the palette while it is lit. Shares are
// consumed in order and the remainder falls through to ink, so a host that sets
// none of them gets the old all-accent behaviour by leaving uAccent2Share at 1.
vec3 cellColor(vec2 id) {
    float roll = hash21(id * 2.13 + vec2(uSeed * 53.0, 11.0));
    float light = clamp(uLightShare, 0.0, 1.0);
    float accent1 = clamp(uAccent1Share, 0.0, 1.0 - light);
    float accent2 = clamp(uAccent2Share, 0.0, 1.0 - light - accent1);

    if (roll < light)
        return uLight.rgb;
    if (roll < light + accent1)
        return uAccent1.rgb;
    if (roll < light + accent1 + accent2)
        return uAccent.rgb;
    return uInk.rgb;
}

bool within(float value, float lo, float hi) {
    return value >= lo && value <= hi;
}

void morphZones(vec2 p, out float addition, out float removal) {
    addition = 0.0;
    removal = 0.0;
    if (uMorphEnabled < 0.5)
        return;

    float inner = max(0.0, uMorphInset);
    float outer = max(0.0, uMorphOutset);
    float fromR = uMorphFrom.x + uMorphFrom.z;
    float fromB = uMorphFrom.y + uMorphFrom.w;
    float toR = uMorphTo.x + uMorphTo.z;
    float toB = uMorphTo.y + uMorphTo.w;
    float unionL = min(uMorphFrom.x, uMorphTo.x);
    float unionT = min(uMorphFrom.y, uMorphTo.y);
    float unionR = max(fromR, toR);
    float unionB = max(fromB, toB);
    bool inUnionX = within(p.x, unionL - outer, unionR + outer);
    bool inUnionY = within(p.y, unionT - outer, unionB + outer);

    if (uMorphTo.x < uMorphFrom.x && inUnionY
            && within(p.x, uMorphTo.x - outer, uMorphFrom.x + inner))
        addition = 1.0;
    else if (uMorphTo.x > uMorphFrom.x && inUnionY
            && within(p.x, uMorphFrom.x - outer, uMorphTo.x + inner))
        removal = 1.0;

    if (toR > fromR && inUnionY
            && within(p.x, fromR - inner, toR + outer))
        addition = 1.0;
    else if (toR < fromR && inUnionY
            && within(p.x, toR - inner, fromR + outer))
        removal = 1.0;

    if (uMorphTo.y < uMorphFrom.y && inUnionX
            && within(p.y, uMorphTo.y - outer, uMorphFrom.y + inner))
        addition = 1.0;
    else if (uMorphTo.y > uMorphFrom.y && inUnionX
            && within(p.y, uMorphFrom.y - outer, uMorphTo.y + inner))
        removal = 1.0;

    if (toB > fromB && inUnionX
            && within(p.y, fromB - inner, toB + outer))
        addition = 1.0;
    else if (toB < fromB && inUnionX
            && within(p.y, toB - inner, fromB + outer))
        removal = 1.0;
}

void main() {
    vec2 g = max(uCell, vec2(2.0));
    vec2 px = qt_TexCoord0 * uSize;
    float visualScale = max(clamp(uVisualScale, 0.0, 1.0), 0.001);
    vec2 screenPx = px * visualScale + uOrigin;

    float addition = 0.0;
    float removal = 0.0;
    morphZones(screenPx, addition, removal);
    if (uMorphEnabled > 0.5 && removal > addition
            && uMorphRemovalActive < 0.5) {
        fragColor = vec4(0.0);
        return;
    }
    float morphMask = max(addition, removal);
    if (uMorphEnabled > 0.5 && morphMask < 0.5) {
        fragColor = vec4(0.0);
        return;
    }

    float morphPhase = clamp(uMorphProgress, 0.0, 1.0);
    float quality = clamp(uQuality, 0.0, 1.0);
    if (uMorphEnabled > 0.5) {
        // The ladder rides the beat's clock (OutCubic inverted from the
        // edge's share of the way), as ContentGlitch's resize ladder does.
        float morphClock = 1.0 - pow(1.0 - morphPhase, 1.0 / 3.0);
        float localPhase = addition >= removal ? morphClock : 1.0 - morphClock;
        quality = pow(localPhase, 3.0);
    }
    float degrade = 1.0 - quality;
    float clock = uMorphEnabled > 0.5 ? morphPhase : uTime;
    float frame = floor(clock * uFps);

    // Resolve follows the whole hover-length beat. On close the same threshold
    // rises in reverse, so cells return in the opposite temporal direction.
    float fade = smoothstep(0.02, 0.95, degrade);
    float density = clamp(uDensity, 0.0, 1.0) * fade;

    // Tear. Whole rows jump sideways by whole cells — never a fraction of one,
    // or the displacement shows up as blur instead of as a block that moved.
    // Sparse and front-loaded: this is punctuation, not the body of the effect.
    float row = floor(screenPx.y / g.y);
    float gate = step(0.86, hash21(vec2(row * 3.1, frame * 0.37 + uSeed)));
    float env = smoothstep(0.08, 0.62, degrade);
    float tear = floor((hash21(vec2(row, frame + uSeed * 91.0)) - 0.5) * 5.0) * g.x;

    vec2 sp = screenPx + vec2(tear * gate * env, 0.0);
    vec2 id = floor(sp / g);

    float c = cellCharge(id, frame, density, fade);

    // Fringe only beside cells that are themselves dark: laid over lit ones the
    // two tints just desaturate the accent to a pink mush, and the point of a
    // split is that you see it beside the block it came from.
    float gap = 1.0 - step(0.001, c);
    float cr = cellCharge(id + vec2(1.0, 0.0), frame, density, fade) * gap;
    float cb = cellCharge(id - vec2(1.0, 0.0), frame, density, fade) * gap;

    // One dropped scan row at a time, dashed on the cell lattice rather than
    // solid — a clean rectangle would be the one shape on screen not made of
    // cells. Rare, because on a popup-sized grid a frequent one reads as texture
    // rather than as a fault.
    float rows = max(1.0, floor(uSize.y * visualScale / g.y));
    float pick = floor(uOrigin.y / g.y) + floor(hash21(vec2(frame * 0.83, uSeed)) * rows);
    float dash = step(0.45, hash21(vec2(floor(sp.x / g.x), pick * 1.7 + uSeed)));
    float bar = step(0.92, hash21(vec2(frame, uSeed * 3.0)))
              * step(abs(row - pick), 0.5) * dash * fade;

    // Everything else here is a step(), so the mask gets the one smoothstep: a
    // stair-stepped corner on a curve is far more visible than a soft cell.
    float mask = uCorner <= 0.001
        ? 1.0
        : 1.0 - smoothstep(-0.5, 0.5,
                           squircleBox(px - uSize * 0.5, uSize * 0.5,
                                      uCorner, uCornerPower));

    // Premultiplied, and deliberately allowed to run brighter than its own alpha
    // so the surplus composites as additive bloom on the lit cells.
    // Only the lit cell takes a palette colour. The chromatic fringe keeps its
    // fixed red/blue pair: it is a channel separation of the block beside it,
    // not another section, and tinting it per palette entry would read as more
    // coloured cells rather than as a split.
    vec3 col = cellColor(id) * c
             + vec3(1.00, 0.10, 0.15) * cr * uSplit
             + vec3(0.15, 0.50, 1.00) * cb * uSplit
             + uInk.rgb * bar * 0.30;

    float a = clamp(c + (cr + cb) * uSplit * 0.5 + bar * 0.30, 0.0, 1.0);

    fragColor = vec4(min(col, vec3(1.0)), a) * uAlpha * qt_Opacity * mask;
}
