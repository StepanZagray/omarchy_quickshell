import QtQuick
import "PanelResolution.js" as PanelResolution
import "PanelMorph.js" as PanelMorph
import qs.Commons

// Glitch pass for panel open and close. It keeps the hover glitch's normalized
// 18-step linear beat, compressed into the panel's native open/close durations.
//
// A panel is made of two layer-shell surfaces: frame-attached ones get their
// background from FrameBorder's pocket (omarchy-shell-visual) and only their
// glyphs from CardWindow (omarchy-card); free-standing ones draw both in
// CardWindow. A shader cannot sample across wl_surfaces, so this is a pure
// overlay with no source texture — which lets whichever surface actually owns
// the panel's background host it, and only that one.
//
// Declared before the host's content so the cells sit underneath it, same as
// bar/Glitch.qml.
Item {
    id: fx

    required property var theme

    // This item's top-left in screen coordinates. The lattice is laid out in
    // screen space so the pattern stays put while the pocket morphs open —
    // an item-space grid would swim sideways as the item resizes.
    property real originX: 0
    property real originY: 0
    // Scale applied by the panel parent. Shader coordinates are converted back
    // to physical screen space so the overlay lattice does not shrink with it.
    property real visualScale: 1

    property real corner: 0
    property real cornerPower: 4
    property real strength: 0.35
    property real density: 0.14
    property real split: 0.55
    property size cell: Qt.size(5, 4)
    // Construction palette for the lit cells, in the same spirit as
    // IndicatorLine's section palette but proportioned for a panel: the two
    // accents split every cell between them, with no light or ink entry.
    // Shares are consumed in order and must leave no remainder, or the leftover
    // cells burn in `theme.ink`. `accent2` deliberately reads from
    // `theme.accent` so a host that supplies its own accent still drives it.
    property color accent1: Color.accent1
    property color accent2: fx.theme.accent
    property color light: "#ffffff"
    property real lightShare: 0
    property real accent1Share: 0.40
    property real accent2Share: 0.60
    // Defaults to this pass's own linear transition progress. Hosts with a
    // shared ContentGlitch controller bind this property to the controller's
    // value so both passes sample the exact same blocks on every frame.
    property real resolutionPixels: PanelResolution.pixelsAt(fx.quality)
    readonly property size resolvedCell: Qt.size(
        Math.max(1, resolutionPixels), Math.max(1, resolutionPixels))

    property int openDuration: fx.theme.animationDuration
    property real closeDurationFactor: 1
    readonly property int closeDuration: Math.round(fx.openDuration * fx.closeDurationFactor)
    property int currentDuration: openDuration

    // `quality` is raw linear panel progress: 0 = closed, 1 = open. The shared
    // helper turns it into the ease-in quality / pixel curve.
    property real quality: 1
    property real phase: 1
    property real seed: 0
    property bool closing: false
    // Geometry morphs reuse this overlay but limit it to changed edge strips.
    // Rectangles are in screen coordinates, matching `uOrigin`.
    property bool externallyActive: false
    property bool morphMaskEnabled: false
    property real morphProgress: 1
    property vector4d morphFromRect: Qt.vector4d(0, 0, 0, 0)
    property vector4d morphToRect: Qt.vector4d(0, 0, 0, 0)
    property real morphInset: PanelMorph.effectInset()
    property real morphOutset: PanelMorph.effectOutset()
    readonly property bool active: qualityOpenAnim.running
        || qualityCloseAnim.running || phaseAnim.running

    function start(toValue, resetValue, durationMs) {
        qualityOpenAnim.stop();
        qualityCloseAnim.stop();
        phaseAnim.stop();
        if (resetValue >= 0)
            fx.quality = resetValue;

        const distance = Math.abs(toValue - fx.quality);
        fx.currentDuration = Math.max(1, Math.round(durationMs * distance));
        fx.closing = toValue < fx.quality;
        fx.seed = Math.random() * 997;
        fx.phase = 0;
        const qualityAnimation = fx.closing ? qualityCloseAnim : qualityOpenAnim;
        qualityAnimation.from = fx.quality;
        qualityAnimation.to = toValue;
        qualityAnimation.duration = fx.currentDuration;
        phaseAnim.duration = fx.currentDuration;
        qualityAnimation.start();
        phaseAnim.start();
    }

    function open(reset) {
        fx.start(1, reset ? 0 : -1, fx.openDuration);
    }

    function close() {
        fx.start(0, -1, fx.closeDuration);
    }

    function stopAt(value) {
        qualityOpenAnim.stop();
        qualityCloseAnim.stop();
        phaseAnim.stop();
        fx.quality = value;
        fx.phase = 1;
        fx.closing = false;
    }

    // Compatibility for existing callers: a fresh open.
    function fire() {
        fx.open(true);
    }

    ShaderEffect {
        anchors.fill: parent
        // Nothing to draw outside the beat, and an idle ShaderEffect sitting on
        // the frame surface is not free.
        visible: fx.active || fx.externallyActive
        fragmentShader: "shaders/bootGlitch.frag.qsb"

        property real uQuality: PanelResolution.qualityAt(fx.quality)
        property real uTime: fx.phase * fx.currentDuration / 1000
        property real uSeed: fx.seed
        property real uVisualScale: fx.visualScale
        property vector2d uSize: Qt.vector2d(width, height)
        property vector2d uOrigin: Qt.vector2d(fx.originX, fx.originY)
        property vector2d uCell: Qt.vector2d(fx.resolvedCell.width,
                                             fx.resolvedCell.height)
        // Preserve the hover's 18 stepped redraws across the same global beat
        // in both directions.
        property real uFps: 18 / Math.max(0.001, fx.currentDuration / 1000)
        property real uCorner: fx.corner
        property real uCornerPower: fx.cornerPower
        property real uSplit: fx.split
        property real uDensity: fx.density
        property real uAlpha: fx.strength
        property color uInk: fx.theme.ink
        property color uAccent: fx.accent2
        property color uAccent1: fx.accent1
        property color uLight: fx.light
        property real uLightShare: fx.lightShare
        property real uAccent1Share: fx.accent1Share
        property real uAccent2Share: fx.accent2Share
        property real uMorphEnabled: fx.morphMaskEnabled ? 1 : 0
        property real uMorphProgress: fx.morphProgress
        property real uMorphRemovalActive: PanelMorph.removalEffectActive(fx.morphProgress) ? 1 : 0
        property vector4d uMorphFrom: fx.morphFromRect
        property vector4d uMorphTo: fx.morphToRect
        property real uMorphInset: fx.morphInset
        property real uMorphOutset: fx.morphOutset
    }

    // Linear raw progress lets PanelResolution apply the same ease-in curve
    // as ContentGlitch. Close traverses the same function backwards.
    NumberAnimation {
        id: qualityOpenAnim

        target: fx
        property: "quality"
        duration: fx.currentDuration
        easing.type: Easing.Linear
    }

    NumberAnimation {
        id: qualityCloseAnim

        target: fx
        property: "quality"
        duration: fx.currentDuration
        easing.type: Easing.Linear
    }

    NumberAnimation {
        id: phaseAnim

        target: fx
        property: "phase"
        from: 0
        to: 1
        duration: fx.currentDuration
        easing.type: Easing.InOutCubic
    }

}
