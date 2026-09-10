import "../fx"
import "../fx/PanelResolution.js" as PanelResolution
import QtQuick
import qs.Commons

// Shared indicator line: the active/open underline under bar content, and —
// turned vertical — the selection rail beside a list row (Ui/ListItem). Every
// visible indicator carries the same BorderGlow that originally belonged to
// ListItem's selected rail, so callers cannot accidentally omit the halo. The
// final 80%-of-content geometry stays fixed while the panel source shader
// constructs the mark from its centre in binary pixel sections. There is
// deliberately no animated width/scale mask here: that would hide the
// irregular section edge and make the transition read like a plain scaleX
// animation.
Item {
    id: root

    property bool shown: false
    property bool vertical: false
    property real extent: 0
    property real minimumExtent: Style.space(12)
    property real thickness: Style.space(2)
    property real hoverWidth: thickness
    property real hoverHeight: thickness
    // Nudges the painted mark without moving the item, so callers keep
    // anchoring to the content edge they mean. Positive is down.
    property real visualYOffset: 1
    property color color: Color.accent1
    property int animationDuration: Math.round(Style.animationDuration / 2)
    // When true, a line created already-shown constructs with the full glitch
    // reveal instead of snapping to its settled state. The bar keeps the
    // default — its underlines exist from startup and must not replay on
    // load — while a list rail is created at the moment its row becomes
    // current and wants the reveal it would have shown had it been resident.
    property bool animateInitial: false
    // Hover state for a vertical indicator: keep the active accent/glow, but
    // use the caller's compact hover geometry. Callers flip this while the
    // pointer or keyboard cursor sits on the target without selecting it.
    property bool hover: false
    readonly property color lineColor: color
    // Geometry must outlive the logical hover state while its close shader is
    // still consuming the source. Otherwise hover -> rest resizes the source
    // back to the active rail before the first disappearing frame.
    property bool _hoverGeometryActive: false
    // Advance only the coarse-to-fine ladder ahead of the reveal. A value of
    // 2 applies an ease-out phase; 1 would match the panel timing exactly.
    property real glitchResolutionAcceleration: 2
    // Line-only glitch tuning. These values are deliberately much more
    // forceful than ContentGlitch's panel defaults because the active source is
    // only two pixels thick. Callers may override any value per line instance.
    // 2px active source + 3px on each side = an 8px effect surface.
    property real glitchOverflow: Style.space(3)
    // Panel-style coarse-to-fine resolve, capped proportionally so even a
    // short workspace underline retains several independently revealed cells.
    property real glitchBlockPixels: Style.space(8)
    property real glitchSectionRandomness: 0.75
    property real glitchTearFrequency: 0.95
    property real glitchTearPixels: Style.space(3)
    property real glitchTearStripPixels: 1
    property real glitchCrossResolutionPixels: 1
    // RGB channel splitting on a two-pixel source can collapse to a single
    // green channel when neighbouring samples are transparent. The line
    // uses the explicit section palette below instead.
    property real glitchSplitStrength: 0
    property real glitchSplitPixels: Style.space(3)
    property color glitchAccent: Color.accent2
    property real glitchAccentStrength: 1
    property color glitchLight: "#ffffff"
    property real glitchLightShare: 0.1
    property real glitchAccentShare: 0.45
    property real glitchResolveStart: 0.18
    property real glitchResolveEnd: 0.72
    property bool _ready: false
    readonly property real effectiveWidth: vertical && _hoverGeometryActive ? hoverWidth : thickness
    readonly property real effectiveExtent: vertical && _hoverGeometryActive ? hoverHeight : Math.max(minimumExtent, extent)
    readonly property real pixelBlockCap: Math.max(1, Math.min(glitchBlockPixels, effectiveExtent / 3))
    readonly property real resolutionPhase: 1 - Math.pow(1 - transition.phase, glitchResolutionAcceleration)

    function syncShown() {
        if (!_ready)
            return ;

        if (shown) {
            if (!hover)
                _hoverGeometryActive = false;

            transition.open(transition.phase < 0.0001, 1);
        } else {
            transition.close(1);
        }
    }

    function syncHoverGeometry() {
        if (hover) {
            _hoverGeometryActive = true;
            return ;
        }

        // `hover` and `shown` are sibling bindings at ListItem's callsite.
        // Defer the release until both have settled: a still-shown indicator
        // changed to the active state, while a hidden one is closing its dot.
        Qt.callLater(function() {
            if (!root.hover && root.shown)
                root._hoverGeometryActive = false;
        });
    }

    implicitWidth: vertical ? effectiveWidth : effectiveExtent
    implicitHeight: vertical ? effectiveExtent : thickness
    width: implicitWidth
    height: implicitHeight
    visible: _ready && (shown || transition.running || transition.phase > 0.0001)
    onShownChanged: syncShown()
    onHoverChanged: syncHoverGeometry()
    Component.onCompleted: {
        _ready = true;
        _hoverGeometryActive = hover;
        if (shown && animateInitial)
            transition.open(true, 1);
        else
            transition.stopAt(shown ? 1 : 0);
    }

    Item {
        id: sourceCanvas

        x: root.vertical ? -root.glitchOverflow : 0
        y: (root.vertical ? 0 : -root.glitchOverflow) + root.visualYOffset
        width: root.vertical ? root.effectiveWidth + root.glitchOverflow * 2 : root.effectiveExtent
        height: root.vertical ? root.effectiveExtent : root.thickness + root.glitchOverflow * 2
        layer.enabled: transition.layerRequired
        layer.smooth: false

        Rectangle {
            id: paintedLine

            anchors.centerIn: parent
            width: root.vertical ? root.effectiveWidth : parent.width
            height: root.vertical ? parent.height : root.thickness
            color: root.lineColor
            radius: root.vertical ? root.effectiveWidth / 2 : root.thickness / 2

            Behavior on color {
                ColorAnimation {
                    duration: root.animationDuration
                }

            }

        }

        layer.effect: ContentGlitch {
            sectionReveal: true
            sectionDirectional: false
            sectionAxisOnly: true
            sectionRandomness: root.glitchSectionRandomness
            progress: transition.progress
            quality: PanelResolution.qualityAt(root.resolutionPhase)
            resolutionPixels: Math.min(PanelResolution.pixelsAt(root.resolutionPhase), root.pixelBlockCap)
            direction: root.vertical ? Qt.vector2d(0, 1) : Qt.vector2d(1, 0)
            seed: transition.seed
            splitStrength: root.glitchSplitStrength
            splitPixels: root.glitchSplitPixels
            tearFrequency: root.glitchTearFrequency
            tearPixels: root.glitchTearPixels
            tearStripPixels: root.glitchTearStripPixels
            stripsTrackResolution: true
            crossResolutionPixels: root.glitchCrossResolutionPixels
            glitchAccent: root.glitchAccent
            glitchAccentStrength: root.glitchAccentStrength
            glitchLight: root.glitchLight
            glitchLightShare: root.glitchLightShare
            glitchAccentShare: root.glitchAccentShare
            glitchResolveStart: root.glitchResolveStart
            glitchResolveEnd: root.glitchResolveEnd
            corner: 0
            accent: root.lineColor
        }

    }

    // Keep the glow outside sourceCanvas's glitch layer so its spill is not
    // clipped to that layer's texture. This target matches the settled line's
    // painted geometry, including the caller-facing visual offset. The same
    // BorderGlow geometry and shader previously lived beside ListItem's rail.
    Item {
        id: glowTarget

        x: 0
        y: root.visualYOffset
        width: root.vertical ? root.effectiveWidth : root.effectiveExtent
        height: root.vertical ? root.effectiveExtent : root.thickness
        opacity: transition.phase * paintedLine.color.a

        BorderGlow {
            anchors.fill: parent
            radius: root.vertical ? root.effectiveWidth / 2 : root.thickness / 2
            inset: 0
            strokeWidth: root.thickness
            color: paintedLine.color
        }

    }

    PanelGlitchTransition {
        id: transition

        duration: root.animationDuration
        closeDurationFactor: 1
        openDelayFactor: 0
        freeStanding: false
        onClosed: root._hoverGeometryActive = false
    }

}
