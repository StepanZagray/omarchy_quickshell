import QtQuick
import qs.Commons

// Soft outward shadow for a free-standing panel surface — see
// shaders/cardShadow.frag. Frame-attached pockets are cast by
// Chrome/WidgetBorder instead, off the same Style.shadow tokens, so a panel
// that changes attachment keeps one shadow rather than swapping between two.
//
// Most callers want `BorderSurface.shadow` rather than this directly. Reach for
// it here when the surface clips or is layered — both capture children to the
// item's own bounds, which would cut the tail off at the card edge — and then
// declare it as a sibling *before* the surface, filling it:
//
//   CardShadow {
//       anchors.fill: card
//       radius: card.radius
//   }
//
// The negative margins are applied here; the caller supplies only the target
// and its radius. The host window must have `spill` worth of room outside the
// surface on every side. Full-screen layer-shell overlays always do; an
// xdg-popup sized to its content does not, and has to be grown by `spill` with
// the surface inset into the middle of it.
ShaderEffect {
    id: shadow

    // Corner radius of the surface casting the shadow, in logical px.
    property real radius: Style.frameCornerRadius
    // How far inside its own bounds the caster actually paints. SquircleSurface
    // holds its fill and stroke back by `paintInset` to keep AA inside the
    // layout box, and the shadow has to stop exactly where that paint starts:
    // masking against the item rect instead left an unpainted ring between the
    // two, which reads as a pale hairline tracing the card — brightest over a
    // light wallpaper, where the gap is full-strength backdrop sitting between
    // the shadow's darkest pixel and the card's own edge.
    property real inset: 0
    // Gate rather than `visible`, which would clobber the degenerate-size guard.
    property bool active: true
    // Whether the surface this belongs to is currently shown. Density follows it
    // through the same controller Chrome/WidgetBorder gives the pocket shadow:
    // hold for one global animation, then come up over half of one, and reverse
    // over that half on close. Hosts with no open/close beat of their own —
    // tooltips, dropdowns, modal dialogs whose whole window simply appears —
    // leave it at the default and the shadow is present from the first frame.
    property bool open: true
    property real depth: Style.shadow.depth
    property real maxAlpha: Style.shadow.alpha
    property real falloffStrength: Style.shadow.falloffStrength
    readonly property real spill: Style.shadow.spill
    readonly property real progress: presentation.progress
    readonly property real pixelRatio: Math.max(1, Screen.devicePixelRatio)

    // Grow past the target by the full tail. Set here rather than at each call
    // site so `anchors.fill: card` is the whole contract.
    anchors.margins: -spill
    visible: active && maxAlpha > 0 && depth > 0 && width > 0 && height > 0
             && presentation.progress > 0.001
    onOpenChanged: open ? presentation.open(true) : presentation.close()
    Component.onCompleted: presentation.stopAt(open ? 1 : 0)
    // Resolved explicitly against this file. A bare relative path is resolved
    // against whichever file instantiates the component, which for a shared
    // effect like this one is never the directory holding the shader.
    fragmentShader: Qt.resolvedUrl("shaders/cardShadow.frag.qsb")

    // The painted silhouette, not the caster's layout box — see `inset`.
    readonly property real cardEdge: spill + inset

    property vector2d uSize: Qt.vector2d(width, height)
    property vector4d uCard: Qt.vector4d(shadow.cardEdge, shadow.cardEdge,
                                         Math.max(shadow.cardEdge, width - shadow.cardEdge),
                                         Math.max(shadow.cardEdge, height - shadow.cardEdge))
    // SquircleSurface shrinks its corner by the same inset, so the field keeps
    // tracking the arc rather than pulling away from it.
    property real uRadius: Math.max(0, shadow.radius - shadow.inset)
    property real uDepth: shadow.depth
    property real uMaxAlpha: shadow.maxAlpha * presentation.progress
    property real uPixel: 1 / shadow.pixelRatio
    property real uFalloffStrength: shadow.falloffStrength

    // Density follows the pocket's controller — see ChromeTransition. Shares it
    // with the surface's border fade, as `widgetShadowMaxAlpha *
    // borderTransition.progress` and the pocket outline do on the frame side.
    ChromeTransition {
        id: presentation
    }

    // A resize drops the shadow at once and brings it back as a fresh open:
    // held for one global animation (the resize beat), then up over half of
    // one — the pocket shadow's morph behaviour (Chrome/FrameBorder).
    function dropAndReturn() {
        if (!open)
            return;
        presentation.stopAt(0);
        presentation.open(true);
    }
}
