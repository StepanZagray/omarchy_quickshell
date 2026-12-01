import QtQuick
import qs.Commons

// Album-colour light thrown by the artwork, shaped by its squircle silhouette.
// Anchor to the artwork and place before it in stacking order.
//
// `variant` picks the emission model — see shaders/artworkGlow.frag for what
// each one does to the light, and tests/fixtures/panels/media.qml for the
// side-by-side. Every knob below has a per-variant default; set one explicitly
// only to override that variant's tuning.
Item {
    id: glow

    readonly property var tuning: ({
        // The original effect: colour taken from the fragment's own position
        // and smeared with a fixed kernel. Kept as the comparison baseline.
        "gradient": { "index": 0, "depth": 32, "strength": 0.45, "core": 0.2, "coreGain": 0, "spread": 0, "lumGamma": 1, "darkLift": 0, "saturation": 4, "mipBias": 0 , "falloff": 3.5 },
        // Screen bloom: light concentrated at the edge, dying fast, with a
        // faint tail. The tightest and most source-like of the three.
        "bloom": { "index": 1, "depth": 26, "strength": 0.72, "core": 0.16, "coreGain": 2.2, "spread": 1.0, "lumGamma": 1.15, "darkLift": 0, "saturation": 1.9, "mipBias": 1.9 , "falloff": 3.5 },
        // Backlight: colour fans out along the contour as it travels, so each
        // edge throws its own wash. The widest and most coloured.
        "backlight": { "index": 2, "depth": 40, "strength": 0.6, "core": 0.25, "coreGain": 0.9, "spread": 3.0, "lumGamma": 0.95, "darkLift": 0, "saturation": 2.4, "mipBias": 1.4 , "falloff": 3.5 },
        // Lit bezel: a bright contour hugging the squircle over a distant
        // haze, so the artwork reads as a panel that is lit rather than one
        // that bleeds.
        "rim": { "index": 3, "depth": 34, "strength": 0.8, "core": 0.11, "coreGain": 1.5, "spread": 1.6, "lumGamma": 1.05, "darkLift": 0, "saturation": 2.1, "mipBias": 2.1, "falloff": 3.5 },
        // The backlight model, pulled in and calmed down: shorter reach, a
        // gentler tail, more blur per pixel travelled and less of a hot rim, so
        // it reads as a thin neon tube lit behind the cover rather than a wash
        // spilling out of it. `neon` is the balance; the two either side of it
        // trade size against softness.
        "neon": { "index": 2, "depth": 15, "strength": 0.5, "core": 0.3, "coreGain": 0.7, "spread": 3.4, "lumGamma": 0.75, "darkLift": 0, "saturation": 2.6, "mipBias": 2.2, "falloff": 2.6 },
        "neon-soft": { "index": 2, "depth": 16, "strength": 0.42, "core": 0.38, "coreGain": 0.45, "spread": 3.8, "lumGamma": 0.72, "darkLift": 0, "saturation": 2.7, "mipBias": 2.7, "falloff": 2.1 },
        "neon-tight": { "index": 2, "depth": 12, "strength": 0.56, "core": 0.26, "coreGain": 0.85, "spread": 3.2, "lumGamma": 0.78, "darkLift": 0, "saturation": 2.5, "mipBias": 2.0, "falloff": 3.0 },
        // Ambient family: a blurred, saturated copy of the whole cover behind
        // itself, the YouTube ambient-mode / CSS blur-copy technique. The
        // light is the picture, so black stays black and colour is truthful.
        //   ambient       even halo on all sides, like ambient mode
        //   ambient-wide  larger and softer, more of a room wash
        //   ambient-drop  shifted down, like Apple Music's coloured shadow
        "ambient": { "index": 4, "core": 0.3, "coreGain": 0, "spread": 0, "darkLift": 0, "mipBias": 0, "depth": 20, "strength": 1.0, "gain": 1.2, "scale": 1.1, "offset": 0, "blur": 16, "lumGamma": 1.6, "saturation": 1.3, "falloff": 2.2 },
        "ambient-wide": { "index": 4, "core": 0.3, "coreGain": 0, "spread": 0, "darkLift": 0, "mipBias": 0, "depth": 32, "strength": 0.85, "gain": 1.15, "scale": 1.22, "offset": 0, "blur": 26, "lumGamma": 1.6, "saturation": 1.4, "falloff": 1.8 },
        "ambient-drop": { "index": 4, "core": 0.3, "coreGain": 0, "spread": 0, "darkLift": 0, "mipBias": 0, "depth": 22, "strength": 1.0, "gain": 1.25, "scale": 1.0, "offset": 7, "blur": 14, "lumGamma": 1.6, "saturation": 1.3, "falloff": 2.4 }
    })

    required property Item sourceItem
    property string variant: "neon-tight"
    readonly property var look: glow.tuning[glow.variant] || glow.tuning["neon-tight"]

    property real radius: Style.contentCornerRadius
    property real power: 4
    // How far the wide lobe reaches. The hot lobe is a fraction of it.
    property real depth: Style.space(glow.look.depth)
    property real strength: glow.look.strength
    property real core: glow.look.core
    property real coreGain: glow.look.coreGain
    property real spread: glow.look.spread
    property real lumGamma: glow.look.lumGamma
    // How much of a dark region's darkness is forgiven when it emits. 0 is
    // brightness-proportional light, so the dark half of a cover throws next to
    // nothing; 1 lets it throw its hue as strongly as a bright region does.
    property real darkLift: glow.look.darkLift
    property real saturation: glow.look.saturation
    property real mipBias: glow.look.mipBias
    property real falloff: glow.look.falloff
    // Ambient-only knobs; the edge models ignore them.
    property real scale: glow.look.scale !== undefined ? glow.look.scale : 1
    property real offset: Style.space(glow.look.offset || 0)
    property real blur: Style.space(glow.look.blur || 0)
    property real gain: glow.look.gain !== undefined ? glow.look.gain : 1
    readonly property real spill: Math.max(0, depth) + Math.max(0, offset) + Style.spacing.hairline
    // The mip chain the shader blurs through lives on a device-sized texture,
    // so the LOD it picks has to be told what a logical pixel is worth. Same
    // correction, same reason, as CardShadow and BorderGlow.
    readonly property real pixelRatio: Math.max(1, Screen.devicePixelRatio)

    ShaderEffectSource {
        id: artworkTexture

        // Capture the finished frame so PreserveAspectCrop and its squircle
        // mask are both retained. Never display a second copy of the artwork.
        sourceItem: glow.visible && glow.opacity > 0 ? glow.sourceItem : null
        width: glow.width
        height: glow.height
        live: glow.visible && glow.opacity > 0
        visible: false
        smooth: true
        // The mip chain is the blur. Distance picks the level, so light that
        // has travelled further arrives softer without a wider tap loop.
        mipmap: true
    }

    ShaderEffect {
        anchors.fill: parent
        anchors.margins: -glow.spill
        visible: glow.depth > 0 && glow.width > 0 && glow.height > 0

        property var source: artworkTexture
        property vector2d uSize: Qt.vector2d(width, height)
        property vector2d uArtSize: Qt.vector2d(glow.width, glow.height)
        property real uSpill: glow.spill
        property real uRadius: Math.max(0, glow.radius)
        property real uPower: Math.max(2, glow.power)
        property real uDepth: Math.max(0.001, glow.depth)
        property real uStrength: glow.strength
        property real uCore: Math.max(0.01, glow.core)
        property real uCoreGain: Math.max(0, glow.coreGain)
        property real uSpread: Math.max(0, glow.spread)
        property real uLumGamma: Math.max(0.01, glow.lumGamma)
        property real uDarkLift: Math.max(0, Math.min(1, glow.darkLift))
        property real uSaturation: Math.max(0, glow.saturation)
        property real uMipBias: Math.max(0, glow.mipBias)
        property real uFalloff: Math.max(0.25, glow.falloff)
        property real uPixelRatio: glow.pixelRatio
        property real uVariant: glow.look.index
        property real uScale: glow.scale
        property real uOffsetY: glow.offset
        property real uBlur: glow.blur
        property real uGain: glow.gain

        fragmentShader: Qt.resolvedUrl("shaders/artworkGlow.frag.qsb")
    }
}
