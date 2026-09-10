// Soft neon glow hugging a squircle border — see shaders/borderGlow.frag.
// A band of the given color centred on the surface's painted stroke, fading
// from both stroke edges equally outward and inward, so a lit control's border
// reads like a neon tube. Layer it above the surface paint but below the surface
// content; putting it behind an opaque fill hides the inward half. The negative
// margins grow the effect past the target:
//   BorderGlow {
//       anchors.fill: control
//       radius: control.radius
//       inset: control.paintInset
//       strokeWidth: 2
//       color: control.accent
//   }

// The host needs `spill` worth of room outside the target on every side.
// Drive `opacity` for state transitions; the effect gates itself off at zero.
import QtQuick
import qs.Commons

ShaderEffect {
    id: glow

    // Corner radius of the surface the glow wraps, in logical px.
    property real radius: Style.cornerRadius
    // Outer paint edge and visible stroke width. Together they place the glow
    // on the stroke centreline; depth is then measured from either stroke edge.
    property real inset: 0
    property real strokeWidth: 0
    property color color: Color.accent2
    // Reach on each side of the edge, and density at the edge. Deliberately
    // softer and shorter than Style.shadow — a glow is an accent, not depth.
    property real depth: Style.borderGlow.depth
    property real maxAlpha: 0.1
    property real saturation: 1.5
    property real falloffStrength: 5
    readonly property real spill: depth + 2
    readonly property real pixelRatio: Math.max(1, Screen.devicePixelRatio)
    readonly property real lineInset: inset + strokeWidth / 2
    readonly property real cardEdge: spill + lineInset
    property vector2d uSize: Qt.vector2d(width, height)
    property vector4d uCard: Qt.vector4d(glow.cardEdge, glow.cardEdge, Math.max(glow.cardEdge, width - glow.cardEdge), Math.max(glow.cardEdge, height - glow.cardEdge))
    property real uRadius: Math.max(0, glow.radius - glow.lineInset)
    property real uDepth: glow.depth
    property real uMaxAlpha: glow.maxAlpha
    property real uPixel: 1 / glow.pixelRatio
    property real uFalloffStrength: glow.falloffStrength
    property real uHalfWidth: glow.strokeWidth / 2
    property real uSaturation: glow.saturation
    property color uColor: glow.color

    anchors.margins: -spill
    visible: opacity > 0.001 && width > 0 && height > 0
    fragmentShader: Qt.resolvedUrl("shaders/borderGlow.frag.qsb")
}
