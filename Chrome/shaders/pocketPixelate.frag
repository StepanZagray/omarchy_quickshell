#version 440

// Full-frame capture with Omni-style section construction over each popup's
// chrome region (pocket fill + shadow + inverted-join flares). Geometry is
// already at full size; this pass starts every chrome pixel at alpha 0 and
// reveals binary blocks along the pocket's open direction while resolution
// climbs 32 → 1. Section order is keyed to the core pocket so the halo
// constructs on the same sweep as the body.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uSize;
    vec4 uRectA;   // expanded chrome region (xywh)
    vec4 uRectB;
    float uPixelsA;
    float uPixelsB;
    float uProgressA;
    float uProgressB;
    float uQualityA;
    float uQualityB;
    float uSeedA;
    float uSeedB;
    vec2 uDirectionA;
    vec2 uDirectionB;
    vec4 uCoreA;   // exact pocket body (xywh)
    vec4 uCoreB;
    float uMorphEnabledA;
    float uMorphEnabledB;
    vec4 uMorphFromA;
    vec4 uMorphFromB;
    vec4 uMorphToA;
    vec4 uMorphToB;
    vec4 uMorphEffectA;
    vec4 uMorphEffectB;
    float uMorphPhaseA;
    float uMorphPhaseB;
    float uMorphRemovalActiveA;
    float uMorphRemovalActiveB;
    float uMorphInset;
    float uMorphOutset;
    float uSplitStrength;
    float uSplitPixels;
    vec4 uAccent;
};

layout(binding = 1) uniform sampler2D source;

bool insideRect(vec2 px, vec4 rect) {
    return rect.z > 0.0 && rect.w > 0.0
        && px.x >= rect.x && px.y >= rect.y
        && px.x < rect.x + rect.z && px.y < rect.y + rect.w;
}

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

bool within(float value, float lo, float hi) {
    return value >= lo && value <= hi;
}

void morphZones(vec2 p, vec4 fromRect, vec4 toRect, float inset, float outset,
                out float addition, out float removal) {
    addition = 0.0;
    removal = 0.0;
    float fromR = fromRect.x + fromRect.z;
    float fromB = fromRect.y + fromRect.w;
    float toR = toRect.x + toRect.z;
    float toB = toRect.y + toRect.w;
    float unionL = min(fromRect.x, toRect.x);
    float unionT = min(fromRect.y, toRect.y);
    float unionR = max(fromR, toR);
    float unionB = max(fromB, toB);
    float inner = max(0.0, inset);
    float outer = max(0.0, outset);
    bool inUnionX = within(p.x, unionL - outer, unionR + outer);
    bool inUnionY = within(p.y, unionT - outer, unionB + outer);

    if (toRect.x < fromRect.x && inUnionY
            && within(p.x, toRect.x - outer, fromRect.x + inner))
        addition = 1.0;
    else if (toRect.x > fromRect.x && inUnionY
            && within(p.x, fromRect.x - outer, toRect.x + inner))
        removal = 1.0;

    if (toR > fromR && inUnionY
            && within(p.x, fromR - inner, toR + outer))
        addition = 1.0;
    else if (toR < fromR && inUnionY
            && within(p.x, toR - inner, fromR + outer))
        removal = 1.0;

    if (toRect.y < fromRect.y && inUnionX
            && within(p.y, toRect.y - outer, fromRect.y + inner))
        addition = 1.0;
    else if (toRect.y > fromRect.y && inUnionX
            && within(p.y, fromRect.y - outer, toRect.y + inner))
        removal = 1.0;

    if (toB > fromB && inUnionX
            && within(p.y, fromB - inner, toB + outer))
        addition = 1.0;
    else if (toB < fromB && inUnionX
            && within(p.y, toB - inner, fromB + outer))
        removal = 1.0;
}

// The open ladder itself (32 px blocks resolving to 1), the scale
// fx/ResizeGlitch gives a panel's own resize (its `pixelScale`), so a handoff,
// a resize and an open all build new area alike.
const float MORPH_PIXEL_SCALE = 1.0;

float resolutionPixelsAt(float progress) {
    float quality = pow(clamp(progress, 0.0, 1.0), 3.0);
    float levelPosition = quality * 5.0;
    float level = min(4.0, floor(levelPosition));
    float levelProgress = clamp(levelPosition - level, 0.0, 1.0);
    float fromPixels = 32.0 / pow(2.0, level);
    return mix(fromPixels, fromPixels * 0.5, levelProgress);
}

float directionalCoordinate(vec2 uv, vec2 direction) {
    float p0 = dot(vec2(0.0, 0.0), direction);
    float p1 = dot(vec2(1.0, 0.0), direction);
    float p2 = dot(vec2(0.0, 1.0), direction);
    float p3 = dot(vec2(1.0, 1.0), direction);
    float lo = min(min(p0, p1), min(p2, p3));
    float hi = max(max(p0, p1), max(p2, p3));
    return (dot(uv, direction) - lo) / max(hi - lo, 0.0001);
}

float sectionCoverage(vec2 localPx, vec2 rectSize, float progress,
                      float seed, vec2 direction, out float revealEdge) {
    float p = clamp(progress, 0.0, 1.0);
    revealEdge = 0.0;
    if (p <= 0.0001)
        return 0.0;
    if (p >= 0.9999)
        return 1.0;

    vec2 dir = length(direction) > 0.0001
        ? normalize(direction)
        : vec2(0.0, 1.0);
    // Fixed coarse lattice so activation order does not reshuffle as the
    // shared resolution ladder climbs from 32 px down to native.
    float block = 8.0;
    vec2 sectionId = floor(localPx / block);
    vec2 sectionCentre = (sectionId + vec2(0.5)) * block;
    vec2 uv = clamp(sectionCentre / max(rectSize, vec2(1.0)), vec2(0.0), vec2(1.0));
    float coordinate = directionalCoordinate(uv, dir);
    float randomOrder = hash21(sectionId + vec2(seed * 17.0, seed * 41.0));
    const float ringCount = 18.0;
    float order = clamp(coordinate + (randomOrder - 0.5) * 0.5,
                        0.001, 0.999);
    if (coordinate * ringCount < 1.0)
        order = 0.001;
    float coverage = step(order, p);
    revealEdge = coverage * (1.0 - step(order + 0.10, p));
    return coverage;
}

void main() {
    vec2 px = qt_TexCoord0 * uSize;
    vec4 rect = vec4(0.0);
    vec4 core = vec4(0.0);
    float block = 1.0;
    float progress = 1.0;
    float quality = 1.0;
    float seed = 0.0;
    vec2 direction = vec2(0.0, 1.0);
    bool inChrome = false;
    float morphEnabled = 0.0;
    vec4 morphFrom = vec4(0.0);
    vec4 morphTo = vec4(0.0);
    vec4 morphEffect = vec4(0.0);
    float morphPhase = 1.0;
    float morphRemovalActive = 0.0;

    if (insideRect(px, uRectA)) {
        rect = uRectA;
        core = uCoreA.z > 0.0 ? uCoreA : uRectA;
        block = max(1.0, uPixelsA);
        progress = uProgressA;
        quality = uQualityA;
        seed = uSeedA;
        direction = uDirectionA;
        morphEnabled = uMorphEnabledA;
        morphFrom = uMorphFromA;
        morphTo = uMorphToA;
        morphEffect = uMorphEffectA;
        morphPhase = uMorphPhaseA;
        morphRemovalActive = uMorphRemovalActiveA;
        inChrome = true;
    } else if (insideRect(px, uRectB)) {
        rect = uRectB;
        core = uCoreB.z > 0.0 ? uCoreB : uRectB;
        block = max(1.0, uPixelsB);
        progress = uProgressB;
        quality = uQualityB;
        seed = uSeedB;
        direction = uDirectionB;
        morphEnabled = uMorphEnabledB;
        morphFrom = uMorphFromB;
        morphTo = uMorphToB;
        morphEffect = uMorphEffectB;
        morphPhase = uMorphPhaseB;
        morphRemovalActive = uMorphRemovalActiveB;
        inChrome = true;
    }

    if (!inChrome) {
        fragColor = texture(source, qt_TexCoord0) * qt_Opacity;
        return;
    }

    // Halo pixels map onto the nearest core edge so shadow/joins share the
    // body's directional activation order instead of getting their own sweep.
    vec2 bodyPx = clamp(px, core.xy, core.xy + max(core.zw, vec2(1.0)));
    vec2 coverageOrigin = core.xy;
    vec2 coverageSize = max(core.zw, vec2(1.0));
    float addition = 0.0;
    float removal = 0.0;
    bool retainedMorphPixel = false;
    if (morphEnabled > 0.5) {
        // Test the real chrome coordinate: clamping to the body made every
        // halo pixel look like an edge pixel instead of an exact 8px band.
        morphZones(px, morphFrom, morphTo, uMorphInset, uMorphOutset,
                   addition, removal);
        // The moving edge is already drawn at its correct presented geometry.
        // Release masking/resampling only when the full global contraction
        // beat finishes, matching the expansion timeline.
        if (removal > addition && morphRemovalActive < 0.5) {
            fragColor = texture(source, qt_TexCoord0) * qt_Opacity;
            return;
        }
        if (max(addition, removal) < 0.5) {
            fragColor = texture(source, qt_TexCoord0) * qt_Opacity;
            return;
        }
        // Coverage rides the edge: `morphPhase` is Chrome/FrameBorder's
        // OutCubic-eased morphProgress, the share of the way the edge has
        // travelled. The block ladder rides the beat's clock, recovered by
        // inverting OutCubic, so a handoff steps 32 -> 1 at the pace of
        // open/close, exactly as fx/ResizeGlitch does for a panel's resize.
        float edge = clamp(morphPhase, 0.0, 1.0);
        float clock = 1.0 - pow(1.0 - edge, 1.0 / 3.0);
        bool adding = addition >= removal;
        progress = adding ? edge : 1.0 - edge;
        float ladder = adding ? clock : 1.0 - clock;
        quality = pow(ladder, 3.0);
        block = max(1.0, resolutionPixelsAt(ladder) * MORPH_PIXEL_SCALE);
        coverageOrigin = morphEffect.xy;
        coverageSize = max(morphEffect.zw, vec2(1.0));
        retainedMorphPixel = insideRect(px, morphFrom)
            && insideRect(px, morphTo);
    }
    vec2 coreLocal = clamp(bodyPx - coverageOrigin, vec2(0.0),
                           coverageSize);
    float revealEdge = 0.0;
    float coverage = sectionCoverage(coreLocal, coverageSize,
                                     progress, seed, direction, revealEdge);
    if (retainedMorphPixel)
        coverage = 1.0;
    if (coverage < 0.5) {
        fragColor = vec4(0.0);
        return;
    }

    float resolutionDegrade = 1.0 - clamp(quality, 0.0, 1.0);
    float glitchAmount = coverage * max(revealEdge, resolutionDegrade);
    vec2 dir = length(direction) > 0.0001
        ? normalize(direction)
        : vec2(0.0, 1.0);
    vec2 majorAxis = abs(dir.y) >= abs(dir.x)
        ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
    vec2 tearAxis = vec2(-majorAxis.y, majorAxis.x);

    // Use the same source-pixel vocabulary as ContentGlitch across the complete
    // chrome capture, not only the body. Keeping the shadow, inverted joins and
    // rail gradients native made their finished edges appear on the first
    // construction frame while the pocket itself was still pixelated.
    vec2 sampleMin = rect.xy + vec2(0.5);
    vec2 sampleMax = max(sampleMin, rect.xy + rect.zw - vec2(0.5));
    vec2 samplePx = px;
    if (block > 1.001) {
        vec2 local = px - rect.xy;
        samplePx = rect.xy
            + (floor(local / block) + vec2(0.5)) * block;
        samplePx = clamp(samplePx, sampleMin, sampleMax);

        float frame = floor(clamp(progress, 0.0, 1.0) * 18.0);
        float strip = floor(dot(px, majorAxis) / 5.0);
        float tearGate = step(0.78, hash21(vec2(strip, frame + seed * 31.0)));
        float tearCells = round((hash21(vec2(strip * 1.7, frame + seed)) - 0.5) * 2.0);
        samplePx += tearAxis * tearCells * block * tearGate * glitchAmount;
        samplePx = clamp(samplePx, sampleMin, sampleMax);
    }

    vec4 centreSample = texture(source, samplePx / uSize);
    vec3 centre = straightRgb(centreSample);

    // Identical RGB channel resampling to the non-frame ContentGlitch pass.
    float splitPx = max(0.0, uSplitPixels) * glitchAmount;
    vec2 splitOffset = tearAxis * splitPx;
    vec2 positivePx = clamp(samplePx + splitOffset, sampleMin, sampleMax);
    vec2 negativePx = clamp(samplePx - splitOffset, sampleMin, sampleMax);
    vec3 positive = straightRgb(texture(source, positivePx / uSize));
    vec3 negative = straightRgb(texture(source, negativePx / uSize));
    vec3 split = vec3(positive.r, centre.g, negative.b);
    float accentMask = 1.0 - smoothstep(0.16, 0.58,
                                       distance(centre, uAccent.rgb));
    float splitMix = clamp(uSplitStrength, 0.0, 1.0)
        * glitchAmount * mix(0.45, 1.0, accentMask);
    vec3 rgb = mix(centre, split, splitMix);

    // Alpha follows the displaced centre sample just as it does for non-frame
    // popups, so pixels genuinely move rather than only changing colour.
    float alpha = centreSample.a * coverage;
    fragColor = vec4(rgb * alpha, alpha) * qt_Opacity;
}
