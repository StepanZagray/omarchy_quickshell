// Shadow parity fixture: the frame-attached pocket shadow and the free-standing
// card shadow, side by side over one flat opaque backdrop, both settled.
//
// Left: the real Chrome/WidgetBorder ShaderEffect (Chrome/shaders/pocketShadow
// .frag) driven by a stub frame/pocket that mirrors what Chrome/FrameBorder
// hands it. The pocket hangs off the top rail, so its bottom edge is a long
// straight free edge whose nearest join is 100px away and whose nearest convex
// corner is 20px of superellipse arc away.
//
// Right: the real Ui/BorderSurface with `shadow: true`, which loads
// fx/CardShadow.qml and fx/shaders/cardShadow.frag.
//
// Neither caster paints a body. The point is to read the two shaders' raw
// output over identical backdrop, so nothing is composited on top of either.
//
// Geometry is chosen so both fields cross zero on an integer y:
//   pocket bottom edge   -> y = 240
//   card bottom edge     -> y = 480.5 - paintInset(0.5) = 480
// so pixel row (zero + n) samples both fields at exactly n + 0.5 px out.
//
// SHADOW_PARITY_ON=0 renders the same scene with both shadows off, giving the
// baseline the test differences against.

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "Chrome"

ShellRoot {
    id: shell

    readonly property bool shadowOn: Quickshell.env("SHADOW_PARITY_ON") === "1"

    // Pocket, in frame (== output) coordinates.
    readonly property real pocketLeft: 140
    readonly property real pocketRight: 460
    readonly property real pocketTop: 40
    readonly property real pocketBottom: 240

    // Card layout box. Half-pixel offsets put the painted silhouette — which is
    // what CardShadow's field tracks, via BorderSurface.paintInset — on integers.
    readonly property real cardX: 760.5
    readonly property real cardY: 280.5
    readonly property real cardW: 300
    readonly property real cardH: 200

    // A stand-in for Chrome/FrameBorder, carrying the values it actually
    // publishes to WidgetBorder. The hole is the whole usable area, so the
    // frame rail is ~200px from the pocket's bottom edge and contributes
    // nothing to the field there.
    property QtObject stubFrame: QtObject {
        readonly property real widgetBorderWidth: 1
        readonly property real widgetBorderFadeLength: 48
        readonly property color widgetBorderColor: Qt.rgba(0.4, 0.4, 0.5, 0.32)
        readonly property real widgetShadowWidth: Style.shadow.depth
        readonly property real widgetShadowMaxAlpha: Style.shadow.alpha
        readonly property real widgetShadowFalloffStrength: Style.shadow.falloffStrength
        readonly property real widgetShadowJoinHold: 0
        readonly property real roundingPower: 4
        readonly property int cornerSteps: 48
        readonly property real holeCornerRadius: Style.frameCornerRadius
        readonly property real holeR: Style.frameCornerRadius
        readonly property real holeX: 4
        readonly property real holeY: shell.pocketTop
        readonly property real holeRight: 1276
        readonly property real holeBottom: 716
    }

    // A stand-in for FrameBorder's PocketHost slot, fully revealed, attached to
    // the top rail (neither attachLeft, attachRight nor attachBottom).
    property QtObject stubPocket: QtObject {
        readonly property real reveal: 1
        readonly property real widgetLeft: shell.pocketLeft
        readonly property real widgetRight: shell.pocketRight
        readonly property real widgetTop: shell.pocketTop
        readonly property real widgetBottom: shell.pocketBottom
        readonly property real fullTop: shell.pocketTop
        readonly property real widgetCorner: Math.min(Style.frameCornerRadius,
                                                      (shell.pocketRight - shell.pocketLeft) / 2,
                                                      (shell.pocketBottom - shell.pocketTop) / 2)
        readonly property real borderAlpha: 0
        readonly property bool attachBottom: false
        readonly property bool attachRight: false
        readonly property bool attachLeft: false
        readonly property bool drawCut: true
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: win

            required property var modelData

            screen: modelData
            // Bright and opaque: shadow alpha 0.3 then reads as ~76 luma levels
            // of darkening, which quantises far better than a dark backdrop.
            color: "#ffffff"
            WlrLayershell.namespace: "shadow-parity"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: frameSpace

                anchors.fill: parent

                WidgetBorder {
                    frame: shell.stubFrame
                    pocket: shell.stubPocket
                    drawShadow: shell.shadowOn
                    drawOutline: false
                    drawFades: false
                    animationProgress: 1
                }
            }

            BorderSurface {
                id: card

                x: shell.cardX
                y: shell.cardY
                width: shell.cardW
                height: shell.cardH
                radius: Style.frameCornerRadius
                color: "transparent"
                borderSpec: Border.none()
                shadow: shell.shadowOn
            }

            Component.onCompleted: Qt.callLater(function () {
                console.log("shadow-parity: dpr=" + Screen.devicePixelRatio
                            + " paintInset=" + card.paintInset
                            + " depth=" + Style.shadow.depth
                            + " alpha=" + Style.shadow.alpha
                            + " falloff=" + Style.shadow.falloffStrength
                            + " spill=" + Style.shadow.spill
                            + " pocketCorner=" + shell.stubPocket.widgetCorner);
            })
        }
    }
}
