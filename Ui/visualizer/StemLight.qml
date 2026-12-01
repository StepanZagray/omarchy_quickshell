// StemLight — the per-bar bloom layer under Ui/visualizer/MirrorForm (its
// `stemGlow` passes). Owns one blurred copy of the stems; geometry and ramp
// come from `host`, the SoundVisualizer.
//
// One blurred copy of the stems. Instantiated more than once per strip at
// different radii — see the mirror form for why a single pass cannot look
// like light. `host` is the visualizer; the layer reads its geometry and
// ramp so the light always agrees with the bars it comes from.
import QtQuick
import QtQuick.Effects
import qs.Commons

Item {
    id: lightLayer

    property var host: null
    property real reach: 0
    // Blur spreads a thin source thin. This is what puts the alpha back,
    // so a bar at an ordinary listening level still arrives as light.
    property real alphaGain: 1
    // 0 emits the bar's own ramp colour, 1 its white-mixed core.
    property real hot: 0

    // The layer, its texture and its blur pass only exist while they would
    // paint something, so a strip with the glow off costs what it did
    // before the glow existed.
    layer.enabled: lightLayer.visible
    layer.effect: MultiEffect {
        blurEnabled: true
        blur: 1
        // Auto padding grows the OUTPUT past the strip, so a bar at full
        // height still throws light above and below it instead of having
        // it cut at the edge of the layer.
        autoPaddingEnabled: true
        blurMax: Math.max(2, Math.round(lightLayer.reach))
    }

    Repeater {
        model: lightLayer.host ? lightLayer.host.columnCount : 0

        Rectangle {
            id: emitter

            required property int index
            readonly property var host: lightLayer.host
            readonly property real level: emitter.host.levelAt(emitter.index)
            readonly property real half: Math.max(Style.space(1), Math.round(lightLayer.height * 0.5 * (emitter.host.floorFraction + (1 - emitter.host.floorFraction) * emitter.level)))
            // How much of the strip this pill fills, 0..1 — the one number
            // its light is scaled by. A brighter source is still visible
            // further out once the blur has spread it, so reach follows
            // size without the kernel having to change per bar.
            readonly property real fill: lightLayer.height > 0 ? Math.min(1, (emitter.half * 2) / lightLayer.height) : 0

            x: emitter.host.columnX(emitter.index)
            y: Math.round(lightLayer.height / 2) - emitter.half
            width: emitter.host.columnW(emitter.index)
            height: emitter.half * 2
            radius: Math.min(width, height) / 2
            // At rest a bar throws nothing, so silence stays dark rather
            // than glowing at the floor level.
            visible: emitter.level > 0.02
            color: Util.alpha(Util.mix(emitter.host.rampAt(emitter.level), emitter.host.coreAt(emitter.level), lightLayer.hot), Math.min(1, emitter.fill * lightLayer.alphaGain))
        }

    }

}
