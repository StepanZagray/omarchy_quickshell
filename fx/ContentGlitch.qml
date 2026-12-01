import QtQuick
import "PanelMorph.js" as PanelMorph

// Source-only panel reveal. Free-standing surfaces construct centre-out;
// frame-attached surfaces use the same binary sections travelling along
// `direction` so open/close keep their established sweep.
ShaderEffect {
    id: fx

    property var source
    property real progress: 1
    property real quality: 1
    property bool sectionReveal: false
    // When set with sectionReveal, sections activate along `direction`
    // instead of growing from the surface centre.
    property bool sectionDirectional: false
    // Collapse centre-out ordering onto the dominant direction axis. This is
    // useful for very thin marks: their full thickness appears at once while
    // independently ordered pixel sections construct along their length.
    property bool sectionAxisOnly: false
    // Width of the randomized activation band around the centre-out order.
    // 0 is a strict geometric wave; 0.5 lets neighbouring rings interleave.
    property real sectionRandomness: 0.5
    // Travel direction. Open reveals along this vector; close is the same
    // animation in reverse. Cardinal examples:
    //   ( 1, 0) left -> right       (-1, 0) right -> left
    //   ( 0, 1) top  -> bottom      ( 0,-1) bottom -> top
    property vector2d direction: Qt.vector2d(0, 1)
    property real seed: 0
    property real splitStrength: 0.18
    property real splitPixels: 1.25
    // Per-host tear controls. Defaults preserve the panel treatment; compact
    // components can opt into denser, shorter, explicitly sized tears without
    // changing panel/panel rendering.
    property real tearFrequency: 0.22
    property real tearPixels: -1
    property real tearStripPixels: 5
    // When enabled, tear and palette groups inherit the current coarse source
    // block size, then split into smaller sections as resolution improves.
    property bool stripsTrackResolution: false
    property real crossResolutionPixels: -1
    // Optional transition-only section palette. Shares describe the initial
    // light/accent allocation; the remainder starts in the source accent. Each
    // section resolves independently to the source accent as it ages.
    // Transparent/zero defaults leave existing panel hosts unchanged.
    property color glitchAccent: "transparent"
    property real glitchAccentStrength: 0
    property color glitchLight: "transparent"
    property real glitchLightShare: 0
    property real glitchAccentShare: 0
    property real glitchResolveStart: 0.18
    property real glitchResolveEnd: 0.72
    // Exact source-sampling block size supplied by PanelGlitchTransition.
    property real resolutionPixels: 1
    // Parent panel scale. The shader compensates source-pixel distances so
    // blocks, tears, and channel separation retain their screen-space size.
    property real visualScale: 1
    property real fadeWidth: 0.16
    property real steps: 18
    // Final output clip. Free-standing panel hosts pass their shared outer
    // squircle here so displaced samples cannot square off its corners.
    property real corner: 0
    property real cornerPower: 4
    property color accent: "transparent"
    // Optional live-resize mask. Rectangles and origin share screen-space
    // coordinates; unchanged pixels bypass the glitch entirely.
    property bool morphMaskEnabled: false
    property vector2d morphOrigin: Qt.vector2d(0, 0)
    property vector4d morphFromRect: Qt.vector4d(0, 0, 0, 0)
    property vector4d morphToRect: Qt.vector4d(0, 0, 0, 0)
    property vector4d morphEffectRect: Qt.vector4d(0, 0, 0, 0)
    property real morphInset: PanelMorph.effectInset()
    property real morphOutset: PanelMorph.effectOutset()
    // Frozen closing snapshots draw only the disappearing delta; live content
    // leaves this false so retained pixels pass through untouched.
    property bool morphDiscardStable: false
    // Scales the morph's own 32 → 1 px resolution ladder.
    property real morphPixelScale: 1
    property vector2d uSize: Qt.vector2d(width, height)
    property real uProgress: fx.progress
    property real uQuality: fx.quality
    property real uSectionReveal: fx.sectionReveal ? 1 : 0
    property real uSectionDirectional: fx.sectionDirectional ? 1 : 0
    property real uSectionAxisOnly: fx.sectionAxisOnly ? 1 : 0
    property real uSectionRandomness: fx.sectionRandomness
    property vector2d uDirection: fx.direction
    property real uSeed: fx.seed
    property real uSplitStrength: fx.splitStrength
    property real uSplitPixels: fx.splitPixels
    property real uTearFrequency: fx.tearFrequency
    property real uTearPixels: fx.tearPixels
    property real uTearStripPixels: fx.tearStripPixels
    property real uStripsTrackResolution: fx.stripsTrackResolution ? 1 : 0
    property real uCrossResolutionPixels: fx.crossResolutionPixels
    property real uResolutionPixels: fx.resolutionPixels
    property real uVisualScale: fx.visualScale
    property real uFadeWidth: fx.fadeWidth
    property real uSteps: fx.steps
    property real uCorner: fx.corner
    property real uCornerPower: fx.cornerPower
    property color uAccent: fx.accent
    property color uGlitchAccent: fx.glitchAccent
    property real uGlitchAccentStrength: fx.glitchAccentStrength
    property color uGlitchLight: fx.glitchLight
    property real uGlitchLightShare: fx.glitchLightShare
    property real uGlitchAccentShare: fx.glitchAccentShare
    property real uGlitchResolveStart: fx.glitchResolveStart
    property real uGlitchResolveEnd: fx.glitchResolveEnd
    property real uMorphEnabled: fx.morphMaskEnabled ? 1 : 0
    property real uMorphRemovalActive: PanelMorph.removalEffectActive(fx.progress) ? 1 : 0
    property vector2d uMorphOrigin: fx.morphOrigin
    property vector4d uMorphFrom: fx.morphFromRect
    property vector4d uMorphTo: fx.morphToRect
    property vector4d uMorphEffect: fx.morphEffectRect
    property real uMorphInset: fx.morphInset
    property real uMorphOutset: fx.morphOutset
    property real uMorphDiscardStable: fx.morphDiscardStable ? 1 : 0
    property real uMorphPixelScale: fx.morphPixelScale

    fragmentShader: Qt.resolvedUrl("shaders/contentGlitch.frag.qsb")
}
