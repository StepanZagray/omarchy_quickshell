import "../fx"
import "../fx/PopupResolution.js" as PopupResolution
import QtQuick
import qs.Commons

// Shared active/open underline for bar content. The final 80%-of-content
// geometry stays fixed while the popup source shader constructs the mark from
// its centre in binary pixel sections. There is deliberately no animated
// width/scale mask here: that would hide the irregular section edge and make
// the transition read like a plain scaleX animation.
Item {
    id: root

    property bool shown: false
    property bool vertical: false
    property real extent: 0
    property real minimumExtent: Style.space(12)
    property real thickness: Style.space(2)
    property real visualYOffset: 0
    property color color: Color.accent1
    property int animationDuration: Math.round(Style.animationDuration / 2)
    // Advance only the coarse-to-fine ladder ahead of the reveal. A value of
    // 2 applies an ease-out phase; 1 would match the popup timing exactly.
    property real glitchResolutionAcceleration: 2
    // Underline-only glitch tuning. These values are deliberately much more
    // forceful than ContentGlitch's popup defaults because the source is only
    // two pixels thick. Callers may override any value per underline instance.
    // 2px source + 3px on each side = an 8px effect surface.
    property real glitchOverflow: Style.space(3)
    // Popup-style coarse-to-fine resolve, capped proportionally so even a
    // short workspace underline retains several independently revealed cells.
    property real glitchBlockPixels: Style.space(8)
    property real glitchSectionRandomness: 0.75
    property real glitchTearFrequency: 0.95
    property real glitchTearPixels: Style.space(3)
    property real glitchTearStripPixels: 1
    property real glitchCrossResolutionPixels: 1
    // RGB channel splitting on a two-pixel source can collapse to a single
    // green channel when neighbouring samples are transparent. The underline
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
    readonly property real effectiveExtent: Math.max(minimumExtent, extent)
    readonly property real pixelBlockCap: Math.max(1, Math.min(glitchBlockPixels, effectiveExtent / 3))
    readonly property real resolutionPhase: 1 - Math.pow(1 - transition.phase, glitchResolutionAcceleration)

    function syncShown() {
        if (!_ready)
            return ;

        if (shown)
            transition.open(transition.phase < 0.0001, 1);
        else
            transition.close(1);
    }

    implicitWidth: vertical ? thickness : effectiveExtent
    implicitHeight: vertical ? effectiveExtent : thickness
    width: implicitWidth
    height: implicitHeight
    visible: _ready && (shown || transition.running || transition.phase > 0.0001)
    onShownChanged: syncShown()
    Component.onCompleted: {
        _ready = true;
        transition.stopAt(shown ? 1 : 0);
    }

    Item {
        id: sourceCanvas

        x: root.vertical ? -root.glitchOverflow : 0
        y: (root.vertical ? 0 : -root.glitchOverflow) + root.visualYOffset
        width: root.vertical ? root.thickness + root.glitchOverflow * 2 : root.effectiveExtent
        height: root.vertical ? root.effectiveExtent : root.thickness + root.glitchOverflow * 2
        layer.enabled: transition.layerRequired
        layer.smooth: false

        Rectangle {
            anchors.centerIn: parent
            width: root.vertical ? root.thickness : parent.width
            height: root.vertical ? parent.height : root.thickness
            color: root.color
            radius: root.thickness / 2
        }

        layer.effect: ContentGlitch {
            sectionReveal: true
            sectionDirectional: false
            sectionAxisOnly: true
            sectionRandomness: root.glitchSectionRandomness
            progress: transition.progress
            quality: PopupResolution.qualityAt(root.resolutionPhase)
            resolutionPixels: Math.min(PopupResolution.pixelsAt(root.resolutionPhase), root.pixelBlockCap)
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
            accent: root.color
        }

    }

    PopupGlitchTransition {
        id: transition

        duration: root.animationDuration
        closeDurationFactor: 1
        openDelayFactor: 0
        freeStanding: false
    }

}
