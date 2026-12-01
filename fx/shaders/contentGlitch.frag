#version 440

// Popup source reveal. Surfaces construct in binary sections that resolve from
// coarse blocks to native pixels. Free-standing menus grow centre-out; frame-
// attached widgets travel along uDirection so open/close keep their established
// sweep. Every output colour comes from the source texture, and source alpha
// remains the coverage ceiling.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;
    float uProgress;
    float uQuality;
    float uSectionReveal;
    float uSectionDirectional;
    float uSectionAxisOnly;
    float uSectionRandomness;
    vec2 uDirection;
    float uSeed;
    float uSplitStrength;
    float uSplitPixels;
    float uTearFrequency;
    float uTearPixels;
    float uTearStripPixels;
    float uStripsTrackResolution;
    float uCrossResolutionPixels;
    float uResolutionPixels;
    float uVisualScale;
    float uFadeWidth;
    float uSteps;
    float uCorner;
    float uCornerPower;
    vec4 uAccent;
    vec4 uGlitchAccent;
    float uGlitchAccentStrength;
    vec4 uGlitchLight;
    float uGlitchLightShare;
    float uGlitchAccentShare;
    float uGlitchResolveStart;
    float uGlitchResolveEnd;
    float uMorphEnabled;
    float uMorphRemovalActive;
    vec2 uMorphOrigin;
    vec4 uMorphFrom;
    vec4 uMorphTo;
    vec4 uMorphEffect;
    float uMorphInset;
    float uMorphOutset;
    float uMorphDiscardStable;
    float uMorphPixelScale;
};

layout(binding = 1) uniform sampler2D source;

float hash21(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

vec3 straightRgb(vec4 premultiplied) {
    return premultiplied.a > 0.0001
        ? premultiplied.rgb / premultiplied.a
        : vec3(0.0);
}

float squircleMask(vec2 px, vec2 size, float radius, float power) {
    if (radius <= 0.001)
        return 1.0;

    vec2 halfSize = size * 0.5;
    float r = min(radius, min(halfSize.x, halfSize.y));
    vec2 q = abs(px - halfSize) - (halfSize - vec2(r));
    vec2 corner = max(q, vec2(0.0));
    float n = max(2.0, power);
    float distance = pow(pow(corner.x, n) + pow(corner.y, n),
                         1.0 / n) - r;
    return 1.0 - smoothstep(-0.5, 0.5, distance);
}

// Projection normalized over all four texture corners. A positive Y vector
// therefore starts at the top and travels downward; negative Y starts at the
// bottom, and the same rule applies horizontally or diagonally.
float directionalCoordinate(vec2 uv, vec2 direction) {
    float p0 = dot(vec2(0.0, 0.0), direction);
    float p1 = dot(vec2(1.0, 0.0), direction);
    float p2 = dot(vec2(0.0, 1.0), direction);
    float p3 = dot(vec2(1.0, 1.0), direction);
    float lo = min(min(p0, p1), min(p2, p3));
    float hi = max(max(p0, p1), max(p2, p3));
    return (dot(uv, direction) - lo) / max(hi - lo, 0.0001);
}

bool within(float value, float lo, float hi) {
    return value >= lo && value <= hi;
}

bool insideRect(vec2 p, vec4 rect) {
    return rect.z > 0.0 && rect.w > 0.0
        && p.x >= rect.x && p.y >= rect.y
        && p.x < rect.x + rect.z && p.y < rect.y + rect.w;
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

float resolutionPixelsAt(float progress) {
    float quality = pow(clamp(progress, 0.0, 1.0), 3.0);
    float levelPosition = quality * 5.0;
    float level = min(4.0, floor(levelPosition));
    float levelProgress = clamp(levelPosition - level, 0.0, 1.0);
    float fromPixels = 32.0 / pow(2.0, level);
    return mix(fromPixels, fromPixels * 0.5, levelProgress);
}

void main() {
    vec2 size = max(uSize, vec2(1.0));
    vec2 uv = qt_TexCoord0;
    vec2 px = uv * size;

    float progress = clamp(uProgress, 0.0, 1.0);
    vec2 direction = length(uDirection) > 0.0001
        ? normalize(uDirection)
        : vec2(0.0, 1.0);
    float frame = floor(progress * max(1.0, uSteps));
    // Counter-scale pixel distances and convert the local source position to
    // the same screen-space coordinate system as the geometry delta.
    float visualScale = max(clamp(uVisualScale, 0.0, 1.0), 0.05);
    vec2 majorAxis = abs(direction.y) >= abs(direction.x)
        ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
    vec2 tearAxis = vec2(-majorAxis.y, majorAxis.x);

    // Resolution is supplied directly by the one shared popup ladder. Edge
    // noise can still tear and split pixels, but it cannot choose a different
    // tier or schedule for frame-attached and free-standing surfaces.
    vec2 screenPx = px * visualScale + uMorphOrigin;
    float addition = 0.0;
    float removal = 0.0;
    morphZones(screenPx, addition, removal);
    if (uMorphEnabled > 0.5 && removal > addition
            && uMorphRemovalActive < 0.5) {
        if (uMorphDiscardStable > 0.5) {
            fragColor = vec4(0.0);
            return;
        }
        vec4 settledSample = texture(source, uv);
        float settledAlpha = settledSample.a
            * squircleMask(px, size, uCorner, uCornerPower);
        vec3 settledRgb = straightRgb(settledSample);
        fragColor = vec4(settledRgb * settledAlpha, settledAlpha) * qt_Opacity;
        return;
    }
    bool retainedMorphPixel = uMorphEnabled > 0.5
        && insideRect(screenPx, uMorphFrom)
        && insideRect(screenPx, uMorphTo);
    if (uMorphDiscardStable > 0.5 && insideRect(screenPx, uMorphTo)) {
        fragColor = vec4(0.0);
        return;
    }
    if (uMorphEnabled > 0.5 && max(addition, removal) < 0.5) {
        if (uMorphDiscardStable > 0.5) {
            fragColor = vec4(0.0);
            return;
        }
        vec4 stableSample = texture(source, uv);
        float stableAlpha = stableSample.a
            * squircleMask(px, size, uCorner, uCornerPower);
        vec3 stableRgb = straightRgb(stableSample);
        fragColor = vec4(stableRgb * stableAlpha, stableAlpha) * qt_Opacity;
        return;
    }
    // A resize splits its one progress in two. Coverage rides the edge: the
    // strip constructs as the edge reaches it (`progress` is the share of the
    // way the edge has travelled). The block ladder rides the beat's clock,
    // recovered by inverting the hosts' OutCubic edge easing, so a resize
    // steps 32 -> 16 -> 8 -> 4 -> 2 -> 1 at the pace of open/close instead of
    // racing through the coarse steps while the eased edge is still fast.
    float ladder = progress;
    if (uMorphEnabled > 0.5) {
        float clock = 1.0 - pow(1.0 - progress, 1.0 / 3.0);
        bool adding = addition >= removal;
        progress = adding ? progress : 1.0 - progress;
        ladder = adding ? clock : 1.0 - clock;
    }

    float quality = uMorphEnabled > 0.5
        ? pow(ladder, 3.0)
        : clamp(uQuality, 0.0, 1.0);
    // The layer texture is transformed with its popup after this shader runs.
    // uMorphPixelScale scales the resize ladder (1 = the open ladder itself).
    float resolutionPixels = uMorphEnabled > 0.5
        ? max(1.0, resolutionPixelsAt(ladder) * uMorphPixelScale)
        : uResolutionPixels;
    float block = max(1.0, resolutionPixels / visualScale);

    float coverage = 0.0;
    float revealEdge = 0.0;
    float revealCarrier = 0.0;
    float activationOrder = 0.0;

    if (uSectionReveal > 0.5) {
        // Every block receives one stable activation threshold. Binary alpha:
        // a section is entirely absent or retains the sampled source pixel's
        // original alpha. No smoothstep or progress multiplier.
        vec2 sectionId = floor(px / block);
        vec2 sectionCentre = (sectionId + vec2(0.5)) * block;
        float randomOrder = hash21(sectionId + vec2(uSeed * 17.0,
                                                    uSeed * 41.0));
        const float ringCount = 18.0;
        float randomness = clamp(uSectionRandomness, 0.0, 0.75);
        float order = 0.001;

        if (uSectionAxisOnly > 0.5) {
            // Thin marks construct only along their long axis. All pixels
            // across the thickness share a threshold, so the first visible
            // centre section is already the mark's full rounded thickness.
            float longSize = max(1.0, dot(size, majorAxis));
            float sectionIndex = floor(dot(px, majorAxis) / block);
            float sectionLongCentre = (sectionIndex + 0.5) * block;
            float centreOrder = clamp(abs(sectionLongCentre - longSize * 0.5)
                                      / max(longSize * 0.5, 1.0),
                                      0.0, 1.0);
            randomOrder = hash21(vec2(sectionIndex + uSeed * 17.0,
                                      uSeed * 41.0));
            order = clamp(centreOrder
                          + (randomOrder - 0.5) * randomness,
                          0.001, 0.999);
            if (centreOrder * ringCount < 1.0)
                order = 0.001;
        } else if (uSectionDirectional > 0.5) {
            // Frame widgets: construct along the established open direction so
            // the sweep matches the old directional fade, with Omni's binary
            // section mask and resolution ladder.
            vec2 revealUv = sectionCentre / size;
            if (uMorphEnabled > 0.5) {
                vec2 sectionScreen = sectionCentre * visualScale + uMorphOrigin;
                revealUv = clamp((sectionScreen - uMorphEffect.xy)
                                 / max(uMorphEffect.zw, vec2(1.0)),
                                 vec2(0.0), vec2(1.0));
            }
            float coordinate = directionalCoordinate(revealUv, direction);
            order = clamp(coordinate
                          + (randomOrder - 0.5) * randomness,
                          0.001, 0.999);
            if (coordinate * ringCount < 1.0)
                order = 0.001;
        } else {
            // Free-standing menus: square distance from the true surface
            // centre keeps the overall construction centred, while a broad
            // seeded band lets neighbouring rings interleave.
            vec2 halfSize = max(size * 0.5, vec2(1.0));
            vec2 centreOffset = (sectionCentre - halfSize) / halfSize;
            float squareOrder = clamp(max(abs(centreOffset.x),
                                          abs(centreOffset.y)),
                                      0.0, 1.0);
            // The area enclosed by a square radius grows with radius². Using
            // that area coordinate makes progress describe the approximate
            // percentage of popup sections already present.
            float areaOrder = squareOrder * squareOrder;
            float ringIndex = floor(squareOrder * ringCount);
            order = clamp(areaOrder
                          + (randomOrder - 0.5) * randomness,
                          0.001, 0.999);
            if (ringIndex < 0.5)
                order = 0.001;
        }

        activationOrder = order;
        coverage = step(order, progress);
        revealEdge = coverage * (1.0 - step(order + 0.10, progress));
        revealCarrier = coverage;
    } else {
        // Legacy directional fade kept for any host that opts out of sections.
        float coordinate = directionalCoordinate(uv, direction);
        float fadeWidth = clamp(uFadeWidth, 0.01, 0.45);
        float front = progress;
        float insideFront = 1.0 - step(front, coordinate);
        float directionalFade = 1.0
            - smoothstep(front - fadeWidth, front, coordinate);
        directionalFade *= insideFront;
        coverage = progress * directionalFade;

        float age = front - coordinate;
        revealEdge = directionalFade
            * (1.0 - smoothstep(0.015, 0.30, max(age, 0.0)));
        revealCarrier = directionalFade;
    }

    if (retainedMorphPixel) {
        coverage = 1.0;
        revealCarrier = 1.0;
    }

    // `uQuality` follows the independent late-resolve schedule. Visible
    // sections stay coarse, displaced, and split until that schedule resolves.
    float resolutionDegrade = 1.0 - quality;
    float glitchAmount = revealCarrier
        * max(revealEdge, resolutionDegrade);

    // Quantize to whole source pixels and shift occasional strips along the
    // edge. Clamp every lookup to this same texture: no synthetic pixels and
    // no sampling beyond the popup-content layer.
    //
    // Strip orientation stays axis-aligned even when the reveal direction is
    // diagonal (corner frame widgets). Keying strips to a diagonal direction
    // paints visible diagonal seam lines across the whole surface while
    // resolution is still resolving.
    float crossBlock = uCrossResolutionPixels > 0.0
        ? max(1.0, uCrossResolutionPixels / visualScale)
        : block;
    vec2 sampleBlock = majorAxis * block + abs(tearAxis) * crossBlock;
    vec2 samplePx = (floor(px / sampleBlock) + vec2(0.5)) * sampleBlock;
    float stripSize = max(1.0, uTearStripPixels) / visualScale;
    if (uStripsTrackResolution > 0.5)
        stripSize = max(stripSize, block);
    float strip = floor(dot(px, majorAxis) / stripSize);
    float tearGate = step(1.0 - clamp(uTearFrequency, 0.0, 1.0),
                          hash21(vec2(strip, frame + uSeed * 31.0)));
    float tearCells = round((hash21(vec2(strip * 1.7,
                                        frame + uSeed)) - 0.5) * 2.0);
    float tearDistance = uTearPixels >= 0.0
        ? uTearPixels / visualScale : block;
    samplePx += tearAxis * tearCells * tearDistance * tearGate * glitchAmount;
    vec2 sampleUv = clamp(samplePx / size, vec2(0.5) / size,
                          vec2(1.0) - vec2(0.5) / size);

    vec4 centreSample = texture(source, sampleUv);
    vec3 centre = straightRgb(centreSample);

    // Split channels by resampling neighbouring source pixels.
    float splitPx = max(0.0, uSplitPixels) / visualScale * glitchAmount;
    vec2 splitUv = tearAxis * splitPx / size;
    vec3 positive = straightRgb(texture(source, clamp(sampleUv + splitUv,
        vec2(0.5) / size, vec2(1.0) - vec2(0.5) / size)));
    vec3 negative = straightRgb(texture(source, clamp(sampleUv - splitUv,
        vec2(0.5) / size, vec2(1.0) - vec2(0.5) / size)));
    vec3 split = vec3(positive.r, centre.g, negative.b);
    // Concentrate the subtle source-channel split on pixels already close to
    // Quickshell's accent. The accent is only a mask reference; output colour
    // still comes entirely from sampled source channels.
    float accentMask = 1.0 - smoothstep(0.16, 0.58,
                                       distance(centre, uAccent.rgb));
    float splitMix = clamp(uSplitStrength, 0.0, 1.0)
        * glitchAmount * mix(0.45, 1.0, accentMask);
    vec3 rgb = mix(centre, split,
                   splitMix);

    // Optional per-section construction palette. A stable hash assigns each
    // one-pixel strip to light, secondary accent, or the source accent. Its
    // colour begins resolving only after that section has been visible for a
    // while; older centre sections therefore turn blue while newer outer
    // sections are still gray/purple. Close naturally runs this in reverse.
    if (uSectionReveal > 0.5 && uGlitchAccentStrength > 0.001) {
        float paletteRoll = hash21(vec2(strip + uSeed * 71.0,
                                        uSeed * 97.0 + 23.0));
        float lightShare = clamp(uGlitchLightShare, 0.0, 1.0);
        float accentShare = clamp(uGlitchAccentShare, 0.0,
                                  1.0 - lightShare);
        vec3 initialSectionColor = uAccent.rgb;
        if (paletteRoll < lightShare)
            initialSectionColor = uGlitchLight.rgb;
        else if (paletteRoll < lightShare + accentShare)
            initialSectionColor = uGlitchAccent.rgb;

        float sectionLifetime = max(1.0 - activationOrder, 0.05);
        float sectionAge = clamp((progress - activationOrder)
                                 / sectionLifetime, 0.0, 1.0);
        float resolveStart = clamp(uGlitchResolveStart, 0.0, 0.99);
        float resolveEnd = max(resolveStart + 0.01,
                               clamp(uGlitchResolveEnd, 0.01, 1.0));
        float resolve = smoothstep(resolveStart, resolveEnd, sectionAge);
        vec3 sectionColor = mix(initialSectionColor, uAccent.rgb, resolve);
        rgb = mix(rgb, sectionColor,
                  clamp(uGlitchAccentStrength, 0.0, 1.0));
    }

    // Alpha travels with the displaced source sample, making the glitch an
    // actual reposition rather than a colour change locked inside the old
    // silhouette. It remains source-only: no synthetic coverage is generated.
    float alpha = centreSample.a * coverage
                * squircleMask(px, size, uCorner, uCornerPower);
    fragColor = vec4(rgb * alpha, alpha) * qt_Opacity;
}
