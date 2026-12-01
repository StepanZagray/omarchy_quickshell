// One meter for the whole shell. A meter is a *readout* — a level, a
// percentage, a peak — and is deliberately not a slider: it has no knob, no
// hit target, and no interaction. Ui/PanelSlider stays the interactive
// control; callers that need both pass a LevelMeter as the Ui/SliderRow `content`.
//
// Every meter is lit the same way: a recessed unlit groove at rest, a run
// that ramps accent1 -> accent2 -> urgent across the track, and a brighter
// core along the run's axis — the "lit tube" read, without a halo.
//
// A meter deliberately does NOT glow. In this shell fx/BorderGlow is a STATE
// signal: it means selected or hover-cursor (Ui/IndicatorLine, Ui/ListItem's
// rail, Ui/Button). A meter is a passive readout that is never the current
// thing, so a halo on it would claim an interaction state it does not have.
// Neon here comes from the accent ramp and the bright core, not from bleed.
//
// `variant` picks the form. All three read the same `value`:
//   "tube"      one continuous capsule run, bright core   (the default)
//   "ladder"    discrete cells, VU cadence
//   "spectrum"  a scrolling history of stems (live sources only)
//
// `live` is the audio contract: fast attack, slow release, and peak-hold on
// by default. Leave it false for a ratio that changes rarely (a token limit,
// a prepaid balance) and the meter settles on the shared slider easing
// instead.
import QtQuick
import qs.Commons

Item {
    id: root

    // ---------------------------------------------------------------- data
    // The level to draw, 0..1. Out-of-range input is clamped rather than
    // rejected: peak monitors overshoot, and a ratio against a stale
    // denominator can exceed its cap for a frame.
    property real value: 0
    // Routes the whole ramp to the urgent role — a limit at 90%, a balance
    // about to run dry. Independent of `hotStart`, which only tints the top
    // of an otherwise healthy run.
    property bool alarming: false
    // Continuously-updating source (an audio peak at frame rate) rather than
    // a ratio that changes on a poll. Drives the attack/release asymmetry and
    // turns peak-hold on.
    property bool live: false
    property bool peakHold: live

    // ---------------------------------------------------------------- form
    property string variant: "tube"
    // Track thickness for ladder/tube. Spectrum derives its own taller box
    // from this; read `barHeight` for the height any variant actually paints.
    property real thickness: Math.max(Style.space(6), Math.round(Style.spacing.controlHeight * 0.18))

    // ----------------------------------------------------------------- ink
    property color foreground: Color.foreground
    property color accentLow: Color.accent1
    property color accentHigh: Color.accent2
    property color hotColor: Color.urgent
    // Where the ramp leaves accent2 and starts heading for urgent. The top of
    // a meter should feel like it costs something.
    property real hotStart: 0.8
    property color grooveColor: Util.alpha(root.foreground, 0.1)
    property color unlitColor: Util.alpha(root.foreground, 0.13)

    // --------------------------------------------------------------- motion
    // Attack is near-instant so a transient is not swallowed; release is slow
    // so the eye can read the peak it just missed. Both derive from the one
    // shared duration.
    readonly property int attackMs: Style.reducedMotion ? 0 : Math.max(1, Math.round(Style.animationDuration * 0.09))
    readonly property int releaseMs: Style.reducedMotion ? 0 : Math.round(Style.animationDuration * 0.85)
    // A static ratio moves on the same easing as PanelSlider's fill, so a
    // meter and the slider above it settle together.
    readonly property int settleMs: Style.reducedMotion ? 0 : Math.round(Style.animationDuration * 0.47)
    readonly property int peakHoldMs: Style.reducedMotion ? 0 : 750
    readonly property real peakFallPerSecond: 0.55

    // -------------------------------------------------------------- derived
    readonly property real clampedValue: Math.max(0, Math.min(1, root.value))
    readonly property real barHeight: root.variant === "spectrum" ? Math.max(Style.space(22), Math.round(root.thickness * 3.8)) : root.thickness
    // The smoothed level everything paints against. Assigned, not bound, so
    // the Behavior below can pick a duration from the direction of travel.
    property real displayValue: 0
    property real peakValue: 0
    property bool falling: false

    // Where hotStart lands inside the current run, as a gradient position.
    // Below hotStart the run never reaches the hot leg, so the break parks
    // just short of the end and the ramp reads as one leg.
    readonly property real hotBreak: root.displayValue > root.hotStart ? Math.max(0.001, Math.min(0.999, root.hotStart / root.displayValue)) : 0.999

    // The bright axis of a lit tube. Every variant shades from rampAt() at the
    // track edges to this at the centre line, which is what separates a neon
    // meter from a coloured rectangle.
    function coreAt(t) {
        return Util.mix(root.rampAt(t), "#ffffff", 0.38);
    }

    // The ramp is the meter's whole colour story, so it is one function every
    // variant calls rather than three copies of a ternary ladder.
    function rampAt(t) {
        var x = Math.max(0, Math.min(1, t));
        if (root.alarming)
            return Util.mix(root.hotColor, "#ffffff", 0.08 * x);

        if (x <= root.hotStart)
            return Util.mix(root.accentLow, root.accentHigh, root.hotStart <= 0 ? 1 : x / root.hotStart);

        return Util.mix(root.accentHigh, root.hotColor, (x - root.hotStart) / Math.max(0.0001, 1 - root.hotStart));
    }

    implicitWidth: Style.space(120)
    implicitHeight: barHeight
    onClampedValueChanged: {
        falling = clampedValue < displayValue;
        displayValue = clampedValue;
    }
    Component.onCompleted: displayValue = clampedValue

    Behavior on displayValue {
        NumberAnimation {
            duration: root.live ? (root.falling ? root.releaseMs : root.attackMs) : root.settleMs
            easing.type: Easing.OutCubic
        }

    }

    // Peak-hold runs on its own clock rather than off displayValue changes: a
    // silent source stops emitting, and the mark still has to fall.
    Timer {
        id: peakClock

        property int age: 0

        interval: 50
        repeat: true
        running: root.peakHold && root.visible && root.width > 0
        onRunningChanged: if (!running) {
            root.peakValue = 0;
            age = 0;
        }
        onTriggered: {
            if (root.displayValue >= root.peakValue) {
                root.peakValue = root.displayValue;
                age = 0;
                return ;
            }
            age += interval;
            if (age >= root.peakHoldMs)
                root.peakValue = Math.max(root.displayValue, root.peakValue - root.peakFallPerSecond * interval / 1000);

        }
    }

    // The mark the level left behind. Brighter than the run it came from —
    // it is the one thing on the meter that is not currently true.
    component PeakMark: Item {
        id: mark

        property real position: 0

        visible: root.peakHold && mark.position > 0.01
        width: Math.max(2, Style.space(2))
        height: root.thickness + Style.space(3)
        y: -(height - root.thickness) / 2
        x: Math.max(0, Math.min(root.width - width, root.width * mark.position - width / 2))

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Util.mix(root.rampAt(mark.position), "#ffffff", 0.55)
        }

    }

    Loader {
        anchors.fill: parent
        sourceComponent: root.variant === "tube" ? tubeForm : (root.variant === "spectrum" ? spectrumForm : ladderForm)
    }

    Component {
        id: ladderForm

        Item {
            id: ladder

            // Cells are sized from a target pitch rather than a fixed count,
            // then the remainder is divided back into them, so a ladder fills
            // its width exactly at any panel size or spacing scale.
            readonly property real pitch: Math.max(Style.space(9), root.thickness * 1.8)
            readonly property int cellCount: Math.max(8, Math.min(28, Math.round(width / pitch)))
            readonly property real gutter: Math.max(1, Style.space(2))
            readonly property real exactPitch: width / Math.max(1, cellCount)

            function cellX(index) {
                return Math.round(index * ladder.exactPitch);
            }

            function cellW(index) {
                return Math.max(1, ladder.cellX(index + 1) - ladder.cellX(index) - ladder.gutter);
            }

            anchors.fill: parent

            Repeater {
                model: ladder.cellCount

                Rectangle {
                    id: cell

                    required property int index
                    // Lit from the cell's leading edge, not its centre: at low
                    // level the first cell should answer immediately.
                    readonly property bool lit: cell.index / ladder.cellCount < root.displayValue - 0.0001
                    readonly property real centre: (cell.index + 0.5) / ladder.cellCount

                    x: ladder.cellX(cell.index)
                    y: 0
                    width: ladder.cellW(cell.index)
                    height: root.thickness
                    radius: Math.max(1, Style.space(1))
                    color: cell.lit ? root.rampAt(cell.centre) : root.unlitColor

                    // A live meter snaps: displayValue already owns the
                    // smoothing, and a second easing on top reads as lag.
                    Behavior on color {
                        enabled: !root.live

                        ColorAnimation {
                            duration: root.settleMs
                        }

                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        visible: cell.lit
                        width: Math.max(1, parent.width - Style.space(2))
                        height: Math.max(1, Math.round(root.thickness * 0.3))
                        radius: height / 2
                        color: root.coreAt(cell.centre)
                    }

                }

            }

            PeakMark {
                position: root.peakValue
            }

        }

    }

    Component {
        id: tubeForm

        Item {
            id: tube

            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                radius: root.thickness / 2
                color: root.grooveColor
            }

            // The run is a capsule: fully rounded at BOTH ends, on a plain
            // radius rather than the shell's fourth-power squircle. A meter
            // track is a tube, not a panel corner — the squircle family does
            // not apply here, so don't "fix" this to SquircleSurface.
            //
            // Because the run is drawn at its own width instead of being
            // clipped out of a full-width bar, the gradient stops are remapped
            // so a colour still lands at the same *level*: the hot break sits
            // wherever hotStart falls inside the current run.
            Rectangle {
                id: run

                // Never narrower than it is tall: a 2% level should read as a
                // dot at the left end, not a sliver with no cap.
                width: root.displayValue > 0.0001 ? Math.max(root.thickness, root.width * root.displayValue) : 0
                height: root.thickness
                radius: height / 2
                visible: width > 0

                gradient: Gradient {
                    orientation: Gradient.Horizontal

                    GradientStop {
                        position: 0
                        color: root.rampAt(0)
                    }

                    GradientStop {
                        position: root.hotBreak
                        color: root.rampAt(Math.min(root.hotStart, root.displayValue))
                    }

                    GradientStop {
                        position: 1
                        color: root.rampAt(root.displayValue)
                    }

                }

                // The tube's bright axis, inset so the run's own colour still
                // rims it, and on the same remapped ramp so the core stays the
                // hue of the glass around it.
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: parent.width > root.thickness * 1.2
                    width: Math.max(1, parent.width - Style.space(4))
                    height: Math.max(1, Math.round(root.thickness * 0.3))
                    radius: height / 2

                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: root.coreAt(0)
                        }

                        GradientStop {
                            position: root.hotBreak
                            color: root.coreAt(Math.min(root.hotStart, root.displayValue))
                        }

                        GradientStop {
                            position: 1
                            color: root.coreAt(root.displayValue)
                        }

                    }

                }

            }

            PeakMark {
                position: root.peakValue
            }

        }

    }

    Component {
        id: spectrumForm

        Item {
            id: spectrum

            property var history: []
            readonly property real gutter: Math.max(1, Style.space(2))
            // Count comes from a target pitch, never from stemWidth: deriving
            // the two from each other is a binding loop.
            readonly property real stemPitch: Math.max(Style.space(5), root.thickness * 0.8)
            readonly property int stemCount: Math.max(8, Math.min(120, Math.round(width / stemPitch)))
            readonly property real exactPitch: width / Math.max(1, stemCount)

            // Pixel-snapped boundaries, as in the ladder, so neighbouring
            // stems don't land on different sub-pixel phases.
            function stemX(index) {
                return Math.round(index * spectrum.exactPitch);
            }

            function stemW(index) {
                return Math.max(1, spectrum.stemX(index + 1) - spectrum.stemX(index) - spectrum.gutter);
            }

            // Newest sample enters at the right and walks left, so the meter
            // reads like a strip chart of the last few seconds.
            function push(sample) {
                var next = spectrum.history.slice();
                while (next.length < spectrum.stemCount)next.unshift(0);
                next.push(Math.max(0, Math.min(1, sample)));
                while (next.length > spectrum.stemCount)next.shift();
                spectrum.history = next;
            }

            anchors.fill: parent

            // Pace the scroll so a full sweep always takes about the same
            // wall time, whatever the stem count works out to. A fixed
            // interval makes a wide meter crawl and a narrow one race.
            Timer {
                interval: Math.max(20, Math.round(2200 / spectrum.stemCount))
                repeat: true
                running: spectrum.visible && spectrum.width > 0
                onTriggered: spectrum.push(root.displayValue)
            }

            Item {
                id: stems

                anchors.fill: parent

                Repeater {
                    model: spectrum.stemCount

                    Item {
                        id: stem

                        required property int index
                        readonly property real level: Math.max(0, Math.min(1, Number(spectrum.history[stem.index] || 0)))

                        x: spectrum.stemX(stem.index)
                        y: 0
                        width: spectrum.stemW(stem.index)
                        height: root.barHeight

                        // Never fully empty: a floor keeps the baseline
                        // legible as a track rather than a gap.
                        readonly property real stemHeight: Math.max(Style.space(2), stem.height * (0.08 + 0.92 * stem.level))

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: stem.stemHeight
                            radius: width / 2
                            color: stem.level > 0.01 ? root.rampAt(stem.level) : root.unlitColor
                            opacity: 0.35 + 0.65 * stem.level

                            Behavior on height {
                                NumberAnimation {
                                    duration: root.settleMs
                                    easing.type: Easing.OutCubic
                                }

                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                visible: stem.level > 0.02 && parent.width > 2
                                width: Math.max(1, parent.width * 0.4)
                                height: parent.height
                                radius: width / 2
                                color: root.coreAt(stem.level)
                            }

                        }

                    }

                }

            }

        }

    }

}
