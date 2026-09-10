// One sound visualizer for the whole shell, in six forms.
//
// A visualizer is a *readout*, exactly like Ui/LevelMeter: it reports what the
// audio is doing and has no hit target, no knob, and no interaction state. So
// it obeys the same two rules that meter does — it never uses fx/BorderGlow
// (a halo would claim a selection/hover state it does not have), and its
// presence comes from the accent ramp, a brighter core along the lit axis, and
// a recessed unlit groove underneath.
//
// `stemGlow` is the one exception, and it is opt-in and off by default: the
// light it throws is emitted BY the bars, per bar, scaled by that bar's own
// level. It reports the signal rather than claiming a state, which is why it
// is not fx/BorderGlow and must never be wired to hover or selection.
//
// Where LevelMeter draws ONE value, this draws a BAND ARRAY: `levels` is a
// low-frequency-first list of 0..1 magnitudes, resampled to however many
// columns the width affords. That is the whole difference; the colour ramp,
// the attack/release asymmetry, and the peak-hold behaviour are deliberately
// the same functions so a visualizer and a meter in the same panel read as one
// family.
//
// `variant` picks the form. All six read the same `levels`:
//   "bars"    bottom-anchored stems on a groove baseline      (the default)
//   "mirror"  stems fanned symmetrically about a centre axis
//   "ladder"  discrete LED segments per column, falling peak caps
//   "dots"    a dot matrix — every cell drawn, lit ones ramp
//   "ribbon"  a filled area under a smoothed curve
//   "scope"   a stroked symmetric outline, no fill
//   "needles" hairline strokes mirrored about the axis, ink weight by level
//   "beads"   one disc per column on the axis, diameter by level
//   "wave"    a mirrored filled envelope with a lit spine
//   "steps"   a mirrored stepped silhouette, flat fill, crisp outline
//
// Motion contract: the caller pushes raw band frames at whatever rate its
// source emits; this item owns the smoothing. Attack is near-instant so a
// transient survives, release is slow so the eye can read a peak it missed,
// and the internal clock stops once everything has settled — a paused panel
// full of visualizers costs nothing. Under reduced motion the clock never runs
// and the rest silhouette is what shows.
import QtQuick
import QtQuick.Effects
import qs.Commons

Item {
    id: root

    // ---------------------------------------------------------------- data
    // Band magnitudes, 0..1, low frequency first. Length is free: the columns
    // are derived from the available width and the array is resampled into
    // them, so a 16-band source and a 64-band source both fill the strip.
    property var levels: []
    // The source is producing sound. False parks the target at silence and
    // lets the release curve take everything down to rest — a paused player
    // should visibly settle rather than freeze mid-transient.
    property bool active: true
    // A source exists at all. False drops to the unlit groove with no run.
    property bool available: true

    // ---------------------------------------------------------------- form
    property string variant: "bars"
    // Columns come from a target pitch and the width; the column WIDTH is then
    // derived from the count. Never the other way round — a count derived from
    // a size derived from the count is a binding loop.
    // Each form wants a different sampling density, so the default is keyed on
    // the variant rather than shared: a curve needs points to be smooth, a
    // ladder needs cells wide enough to read as segments. Still overridable.
    property real columnPitch: {
        switch (root.variant) {
        case "ladder":
            return Style.space(13);
        case "dots":
            return Style.space(10);
        case "ribbon":
        case "scope":
        case "wave":
            return Style.space(6);
        case "needles":
            return Style.space(4);
        case "beads":
            return Style.space(11);
        case "steps":
            return Style.space(8);
        default:
            return Style.space(9);
        }
    }
    property real gutter: Math.max(1, Style.space(2))
    // Only the ladder draws peak caps, so only the ladder pays for them: the
    // peak pass keeps the clock alive for the whole hold plus the fall, which
    // is dead cost on a form that never renders the result.
    property bool peakHold: root.variant === "ladder"
    // Ladder only. Mirrored: segments grow from the centre line both ways,
    // so the middle is the origin and the strip reads as a symmetric
    // envelope. Grid: draw the unlit cells too, so the full matrix shows as a
    // faint lattice; off, only lit segments are painted.
    property bool ladderMirror: false
    property bool ladderGrid: true
    // Floor keeps the baseline legible as a track rather than a gap.
    property real floorFraction: 0.06
    // Per-stem glow, 0..1 (mirror only — the other forms draw no stems, or
    // draw them too densely for a halo to stay per-bar). Every bar throws its
    // own light, sized to that bar and tinted from its point on the ramp, so
    // the strip reads as a row of lit tubes instead of one plate. 0 skips the
    // whole pass: no layer, no blur, no texture.
    property real stemGlow: 0
    // How far a bar's light reaches at full brightness. Both the reach and the
    // strength of a halo are functions of the pill that throws it: a bar
    // filling the strip lights the room, a bar at the floor barely smoulders.
    property real stemGlowReach: Style.space(8)
    // The bloom, as a list of passes. Blur is a linear ramp, so ONE blurred
    // copy can only ever produce a uniform skirt around a pill — which is what
    // reads as a second translucent pill rather than as light. Several copies
    // at rising radii do what light does: right against a bar every pass lands
    // and the glow is hot, further out only the widest survives and it fades
    // away. The tightest pass barely blurs at all, and that is deliberate —
    // it is the bright rim that makes the bar read as a lit tube rather than
    // as a shape sitting in haze. `hot` runs the near passes up the ramp
    // toward the white core, which is how the glow gets brighter without the
    // halo getting bigger — alpha is already saturated there, so luminance is
    // the only headroom left. `reach` is a fraction of stemGlowReach,
    // `weight` of stemGlow.
    readonly property var stemGlowPasses: [{
        "reach": 0.11,
        "gain": 3.2,
        "weight": 1,
        "hot": 0.95
    }, {
        "reach": 0.3,
        "gain": 2.8,
        "weight": 1,
        "hot": 0.5
    }, {
        "reach": 0.6,
        "gain": 2.4,
        "weight": 0.96,
        "hot": 0.18
    }, {
        "reach": 1,
        "gain": 2,
        "weight": 0.88,
        "hot": 0
    }]

    // ----------------------------------------------------------------- ink
    property color foreground: Color.foreground
    property color accentLow: Color.accent1
    property color accentHigh: Color.accent2
    property color hotColor: Color.urgent
    // Where the ramp leaves accent2 and heads for urgent. Higher than
    // LevelMeter's 0.8: music hits the top of the scale constantly, and a
    // strip that is urgent-red half the time stops meaning anything.
    property real hotStart: 0.86
    property color grooveColor: Util.alpha(root.foreground, 0.1)
    property color unlitColor: Util.alpha(root.foreground, 0.13)

    // -------------------------------------------------------------- motion
    // Time constants, not durations: the clock integrates them per frame, so
    // the feel is frame-rate independent. Both derive from the one shared
    // animation duration like everything else in the shell.
    readonly property int frameMs: 16
    readonly property real attackTau: Math.max(8, Style.animationDuration * 0.09)
    readonly property real releaseTau: Math.max(40, Style.animationDuration * 0.55)
    readonly property int peakHoldMs: 620
    readonly property real peakFallPerSecond: 0.9

    // ------------------------------------------------------------- derived
    readonly property int columnCount: Math.max(6, Math.min(96, Math.round(root.width / Math.max(2, root.columnPitch))))
    readonly property real exactPitch: root.width / Math.max(1, root.columnCount)
    // The smoothed frame everything paints against. Reassigned wholesale by
    // the clock so column bindings re-evaluate together.
    property var smooth: []
    property var peaks: []
    // Overall loudness of the smoothed frame, for forms that want one number.
    property real energy: 0
    // How present the strip should be. The curve forms collapse to a single
    // line at rest, and a line drawn at full core brightness reads as more ink
    // than a quiet passage does — so their weight rides this instead.
    readonly property real presence: root.available ? Math.min(1, root.energy * 2.4) : 0

    implicitWidth: Style.space(180)
    // 32 rather than a round 28: the ladder's cell pitch is 4, so this is the
    // height at which its segments come out uniform — eight rows of equal
    // cells instead of seven, or eight that alternate 3px and 2px.
    implicitHeight: Style.space(32)

    // Pixel-snapped column boundaries. Fractional repeated geometry lands
    // neighbours on different sub-pixel phases and a uniform row renders as
    // uneven dashes, so the edges are rounded and the width is the difference.
    function columnX(index) {
        return Math.round(index * root.exactPitch);
    }

    function columnW(index) {
        return Math.max(1, root.columnX(index + 1) - root.columnX(index) - root.gutter);
    }

    function levelAt(index) {
        var v = root.smooth[index];
        return v === undefined ? 0 : v;
    }

    function peakAt(index) {
        var v = root.peaks[index];
        return v === undefined ? 0 : v;
    }

    // The ramp is the whole colour story, so it is one function every form
    // calls rather than six copies of a ternary ladder. Same shape as
    // Ui/LevelMeter.rampAt so the two agree wherever they share a panel.
    function rampAt(t) {
        var x = Math.max(0, Math.min(1, t));
        if (x <= root.hotStart)
            return Util.mix(root.accentLow, root.accentHigh, root.hotStart <= 0 ? 1 : x / root.hotStart);

        return Util.mix(root.accentHigh, root.hotColor, (x - root.hotStart) / Math.max(0.0001, 1 - root.hotStart));
    }

    // The bright axis of a lit body — what separates a neon readout from a
    // coloured rectangle, and the only "glow" this component is allowed.
    function coreAt(t) {
        return Util.mix(root.rampAt(t), "#ffffff", 0.38);
    }

    // Canvas takes CSS colour strings; Qt's own "#aarrggbb" is not one.
    function css(c) {
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a.toFixed(3) + ")";
    }

    // Resample the caller's band array onto this width's columns. Linear
    // between neighbours, so a coarse source spreads instead of stepping.
    function targetAt(index) {
        if (!root.available || !root.active)
            return 0;

        var src = root.levels;
        var n = src ? src.length : 0;
        if (n === 0)
            return 0;

        if (n === 1)
            return Math.max(0, Math.min(1, Number(src[0]) || 0));

        var pos = root.columnCount <= 1 ? 0 : (index / (root.columnCount - 1)) * (n - 1);
        var lo = Math.floor(pos);
        var hi = Math.min(n - 1, lo + 1);
        var f = pos - lo;
        var a = Number(src[lo]) || 0;
        var b = Number(src[hi]) || 0;
        return Math.max(0, Math.min(1, a + (b - a) * f));
    }

    // One integration step. Returns true while anything is still moving, so
    // the clock can stop itself on a settled frame instead of burning a
    // timer per idle visualizer.
    function step() {
        var n = root.columnCount;
        var prev = root.smooth;
        var prevPeaks = root.peaks;
        var next = new Array(n);
        var nextPeaks = new Array(n);
        var attack = 1 - Math.exp(-root.frameMs / root.attackTau);
        var release = 1 - Math.exp(-root.frameMs / root.releaseTau);
        var fall = root.peakFallPerSecond * root.frameMs / 1000;
        // Under reduced motion the clock never repeats, so a single damped
        // step would leave the strip parked part-way through a decay. Snap to
        // the frame instead: the readout stays truthful, only the travel goes.
        var snap = Style.reducedMotion;
        var moving = false;
        var sum = 0;

        for (var i = 0; i < n; i++) {
            var target = root.targetAt(i);
            var was = prev[i] === undefined ? 0 : prev[i];
            var now = snap ? target : was + (target - was) * (target > was ? attack : release);
            if (Math.abs(now - was) < 0.0005)
                now = target;
            else
                moving = true;

            next[i] = now;
            sum += now;

            if (!root.peakHold) {
                nextPeaks[i] = 0;
                continue;
            }

            var peak = prevPeaks[i] === undefined ? 0 : prevPeaks[i];
            if (snap || now >= peak) {
                nextPeaks[i] = now;
                peakAge.hold[i] = 0;
            } else {
                var age = (peakAge.hold[i] === undefined ? 0 : peakAge.hold[i]) + root.frameMs;
                peakAge.hold[i] = age;
                nextPeaks[i] = age >= root.peakHoldMs ? Math.max(now, peak - fall) : peak;
            }

            // A cap standing above the level still has to come down, and
            // during its hold it is deliberately unchanged. Reporting only
            // "did a value change" would let the clock stop mid-hold — and
            // since the age counter stops with it, the cap would then hang
            // there forever. A cap that is above the run is unfinished work.
            if (nextPeaks[i] > now + 0.0005)
                moving = true;
        }

        root.smooth = next;
        root.peaks = nextPeaks;
        root.energy = n > 0 ? sum / n : 0;
        return moving;
    }

    onLevelsChanged: clock.wake()
    onActiveChanged: clock.wake()
    onAvailableChanged: clock.wake()
    onColumnCountChanged: {
        peakAge.hold = {};
        clock.wake();
    }
    onWidthChanged: clock.wake()
    // wake() refuses to start a clock for an invisible or zero-width strip,
    // so becoming visible has to knock again — otherwise a panel reopened
    // while its level happened to be steady would render a frozen frame.
    onVisibleChanged: clock.wake()
    Component.onCompleted: clock.wake()

    QtObject {
        id: peakAge

        property var hold: ({})
    }

    Timer {
        id: clock

        // Idle visualizers must not hold a 60fps timer: `wake()` starts the
        // clock on new input and `step()` stops it again once the release
        // curve has fully settled and every peak cap has landed.
        function wake() {
            if (Style.reducedMotion) {
                root.step();
                return ;
            }
            if (root.visible && root.width > 0)
                clock.running = true;
        }

        interval: root.frameMs
        repeat: true
        running: false
        onTriggered: {
            if (!root.step())
                clock.running = false;
        }
    }

    // One blurred copy of the stems. Instantiated more than once per strip at
    // different radii — see the mirror form for why a single pass cannot look
    // like light. `host` is the visualizer; the layer reads its geometry and
    // ramp so the light always agrees with the bars it comes from.
    component StemLight: Item {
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

    Loader {
        anchors.fill: parent
        sourceComponent: {
            switch (root.variant) {
            case "mirror":
                return mirrorForm;
            case "ladder":
                return ladderForm;
            case "dots":
                return dotsForm;
            case "ribbon":
                return ribbonForm;
            case "scope":
                return scopeForm;
            case "needles":
                return needlesForm;
            case "beads":
                return beadsForm;
            case "wave":
                return waveForm;
            case "steps":
                return stepsForm;
            default:
                return barsForm;
            }
        }
    }

    // ---------------------------------------------------------------------
    // bars — stems standing on a groove baseline. The plainest reading of a
    // spectrum, and the one that survives being 28px tall.
    Component {
        id: barsForm

        Item {
            anchors.fill: parent

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.max(1, Style.space(1))
                color: root.grooveColor
            }

            Repeater {
                model: root.columnCount

                Item {
                    id: stem

                    required property int index
                    readonly property real level: root.levelAt(stem.index)
                    readonly property real stemHeight: Math.max(Style.space(2), Math.round(root.height * (root.floorFraction + (1 - root.floorFraction) * stem.level)))

                    x: root.columnX(stem.index)
                    width: root.columnW(stem.index)
                    height: parent.height

                    Rectangle {
                        id: body

                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: stem.stemHeight
                        radius: Math.min(width, height) / 2
                        color: root.unlitColor
                        visible: root.available

                        // Ramp runs bottom-to-top so a column's colour reports
                        // its own height, exactly as the meter's runs left to
                        // right. The foot stays dim so the stem reads as
                        // standing in the groove rather than floating on it.
                        gradient: Gradient {
                            orientation: Gradient.Vertical

                            GradientStop {
                                position: 0
                                color: stem.level > 0.01 ? root.rampAt(stem.level) : root.unlitColor
                            }

                            GradientStop {
                                position: 1
                                color: stem.level > 0.01 ? Util.alpha(root.rampAt(stem.level * 0.3), 0.7) : root.unlitColor
                            }

                        }

                        // The crest, not a full-height core: at 28px tall a
                        // stripe down the whole stem just bleaches it, while a
                        // bright cap draws the spectrum's outline and leaves
                        // the body free to carry the ramp.
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            visible: stem.level > 0.03 && parent.height > Style.space(4)
                            width: parent.width
                            height: Math.max(1, Style.space(2))
                            radius: height / 2
                            color: root.coreAt(stem.level)
                        }

                    }

                }

            }

        }

    }

    // ---------------------------------------------------------------------
    // mirror — the same stems fanned about a centre axis. Reads as a waveform
    // envelope rather than a bar chart, and the axis gives the strip a spine
    // when everything is quiet.
    Component {
        id: mirrorForm

        Item {
            anchors.fill: parent

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Math.max(1, Style.space(1))
                color: root.grooveColor
            }

            // Per-stem light, drawn under the stems: one blurred copy of
            // the stems per pass in root.stemGlowPasses, stacked. See that
            // property for why a single pass cannot look like light.
            //
            // The source is the EXACT stem silhouette and never a grown one,
            // for the same reason: growing the source only adds an opaque
            // plateau before the ramp even starts.
            Repeater {
                model: root.stemGlow > 0.001 && root.available ? root.stemGlowPasses : []

                StemLight {
                    required property var modelData

                    anchors.fill: parent
                    host: root
                    reach: root.stemGlowReach * modelData.reach
                    alphaGain: modelData.gain
                    hot: modelData.hot
                    opacity: root.stemGlow * modelData.weight
                }

            }

            Repeater {
                model: root.columnCount

                Item {
                    id: fan

                    required property int index
                    readonly property real level: root.levelAt(fan.index)
                    readonly property real half: Math.max(Style.space(1), Math.round(root.height * 0.5 * (root.floorFraction + (1 - root.floorFraction) * fan.level)))

                    x: root.columnX(fan.index)
                    width: root.columnW(fan.index)
                    height: parent.height

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: fan.half * 2
                        radius: Math.min(width, height) / 2
                        visible: root.available
                        color: fan.level > 0.01 ? root.rampAt(fan.level) : root.unlitColor

                        // Brightest along the axis and falling off to both
                        // rims, so the spine stays the hottest line on screen.
                        Rectangle {
                            anchors.centerIn: parent
                            visible: fan.level > 0.04 && parent.width > 2
                            width: Math.max(1, Math.round(parent.width * 0.44))
                            height: Math.max(1, parent.height - Style.space(2))
                            radius: width / 2

                            gradient: Gradient {
                                orientation: Gradient.Vertical

                                GradientStop {
                                    position: 0
                                    color: Util.alpha(root.coreAt(fan.level), 0.15)
                                }

                                GradientStop {
                                    position: 0.5
                                    color: root.coreAt(fan.level)
                                }

                                GradientStop {
                                    position: 1
                                    color: Util.alpha(root.coreAt(fan.level), 0.15)
                                }

                            }

                        }

                    }

                }

            }

        }

    }

    // ---------------------------------------------------------------------
    // ladder — discrete segments with a falling peak cap. The VU cadence from
    // Ui/LevelMeter's ladder, stood upright and repeated per band. With
    // `ladderMirror` the rows are counted per half and every cell has a twin
    // across the centre line, so the origin sits in the middle.
    Component {
        id: ladderForm

        Item {
            id: ladder

            anchors.fill: parent

            readonly property bool mirror: root.ladderMirror
            readonly property real cellPitch: Math.max(Style.space(3), Style.space(4))
            readonly property real gap: Math.max(1, Style.space(1))
            // Rows on one side of the origin: the whole height upright, half
            // of it per side when mirrored.
            readonly property real span: ladder.mirror ? root.height / 2 : root.height
            readonly property int rowCount: Math.max(ladder.mirror ? 2 : 3, Math.min(24, Math.floor(ladder.span / ladder.cellPitch)))
            readonly property real exactRow: ladder.span / Math.max(1, ladder.rowCount)
            readonly property int centreY: Math.round(root.height / 2)

            function rowOffset(fromOrigin) {
                return Math.round(fromOrigin * ladder.exactRow);
            }

            function rowH(fromOrigin) {
                return Math.max(1, ladder.rowOffset(fromOrigin + 1) - ladder.rowOffset(fromOrigin) - ladder.gap);
            }

            // Upright: cells stack up from the bottom edge. Mirrored: the
            // upper twin ends `gap` above the centre line and the lower one
            // starts `gap` below it, so the axis stays a visible seam.
            function cellY(fromOrigin, lower) {
                if (!ladder.mirror)
                    return root.height - ladder.rowOffset(fromOrigin + 1) + ladder.gap;

                if (lower)
                    return ladder.centreY + ladder.rowOffset(fromOrigin) + ladder.gap;

                return ladder.centreY - ladder.rowOffset(fromOrigin) - ladder.gap - ladder.rowH(fromOrigin);
            }

            Repeater {
                model: root.columnCount

                Item {
                    id: column

                    required property int index
                    readonly property real level: root.levelAt(column.index)
                    readonly property real peak: root.peakAt(column.index)

                    x: root.columnX(column.index)
                    width: root.columnW(column.index)
                    height: parent.height

                    Repeater {
                        model: ladder.mirror ? ladder.rowCount * 2 : ladder.rowCount

                        Rectangle {
                            id: cell

                            required property int index
                            // Counted from the origin (bottom edge, or the
                            // centre line when mirrored), and lit from the
                            // cell's leading edge: at a whisper the first
                            // segment should answer immediately.
                            readonly property bool lower: ladder.mirror && cell.index >= ladder.rowCount
                            readonly property int fromOrigin: cell.lower ? cell.index - ladder.rowCount : cell.index
                            readonly property real t: (cell.fromOrigin + 0.5) / ladder.rowCount
                            readonly property bool lit: root.available && cell.fromOrigin / ladder.rowCount < column.level - 0.0001
                            // The cap is the mark the level left behind — the
                            // one thing on the strip that is not currently true.
                            // Clamped: a peak of exactly 1.0 floors to rowCount,
                            // which is one past the top cell, so an unclamped
                            // test drops the cap for the whole hold every time a
                            // band pegs — which loud passages do constantly.
                            readonly property int capRow: Math.min(ladder.rowCount - 1, Math.floor(column.peak * ladder.rowCount))
                            readonly property bool cap: root.available && root.peakHold && !cell.lit && column.peak > 0.02 && cell.capRow === cell.fromOrigin

                            // With no source at all the matrix collapses to
                            // its origin row, so "nothing playing" reads the
                            // same across every form: one dim baseline, not a
                            // full unlit grid that looks like a paused one.
                            // Without the grid, unlit cells are simply absent.
                            visible: root.available ? (cell.lit || cell.cap || root.ladderGrid) : cell.fromOrigin === 0
                            x: 0
                            y: ladder.cellY(cell.fromOrigin, cell.lower)
                            width: parent.width
                            height: ladder.rowH(cell.fromOrigin)
                            radius: Math.max(1, Style.space(1))
                            color: cell.cap ? Util.mix(root.rampAt(cell.t), "#ffffff", 0.55) : (cell.lit ? root.rampAt(cell.t) : (root.available ? root.unlitColor : root.grooveColor))
                            opacity: cell.lit || cell.cap ? 1 : 0.75

                            // The outermost lit segment takes the bright core,
                            // so the spectrum's outline stays readable through
                            // the segmentation.
                            Rectangle {
                                anchors.fill: parent
                                visible: cell.lit && (cell.fromOrigin + 1) / ladder.rowCount >= column.level - 0.0001
                                radius: parent.radius
                                color: root.coreAt(cell.t)
                            }
                        }

                    }

                }

            }

        }

    }

    // ---------------------------------------------------------------------
    // dots — every cell drawn, lit ones ramped. The most typographic form:
    // a fixed matrix that reads as texture from across the room and as data
    // up close, and the one that changes silhouette least between silence and
    // a chorus.
    Component {
        id: dotsForm

        Item {
            id: matrix

            anchors.fill: parent

            readonly property real dotPitch: Math.max(Style.space(4), Style.space(5))
            readonly property int rowCount: Math.max(3, Math.min(16, Math.floor(root.height / matrix.dotPitch)))
            readonly property real exactRow: root.height / Math.max(1, matrix.rowCount)
            readonly property real dotSize: Math.max(1, Math.min(Math.round(matrix.exactRow) - Math.max(1, Style.space(1)), Math.round(root.exactPitch) - root.gutter))

            Repeater {
                model: root.columnCount

                Item {
                    id: dotColumn

                    required property int index
                    readonly property real level: root.levelAt(dotColumn.index)

                    x: root.columnX(dotColumn.index)
                    width: root.columnW(dotColumn.index)
                    height: parent.height

                    Repeater {
                        model: matrix.rowCount

                        Rectangle {
                            id: dot

                            required property int index
                            readonly property int fromBottom: matrix.rowCount - 1 - dot.index
                            readonly property real t: (dot.fromBottom + 0.5) / matrix.rowCount
                            readonly property bool lit: root.available && dot.fromBottom / matrix.rowCount < dotColumn.level - 0.0001

                            visible: root.available || dot.fromBottom === 0
                            width: matrix.dotSize
                            height: matrix.dotSize
                            radius: width / 2
                            x: Math.round((parent.width - width) / 2)
                            y: Math.round(matrix.exactRow * dot.index + (matrix.exactRow - height) / 2)
                            color: dot.lit ? root.rampAt(dot.t) : root.grooveColor
                            // The top lit dot of each column is the crest and
                            // takes the bright core, so the outline of the
                            // spectrum stays readable inside the texture.
                            opacity: dot.lit ? 1 : 0.7

                            Rectangle {
                                anchors.centerIn: parent
                                visible: dot.lit && dot.fromBottom + 1 >= dotColumn.level * matrix.rowCount - 1 && parent.width > 3
                                width: Math.max(1, Math.round(parent.width * 0.5))
                                height: width
                                radius: width / 2
                                color: root.coreAt(dot.t)
                            }

                        }

                    }

                }

            }

        }

    }

    // ---------------------------------------------------------------------
    // ribbon — a filled area under a smoothed curve. No column edges at all,
    // so it stops competing with the transport buttons underneath it and
    // reads as one continuous object.
    Component {
        id: ribbonForm

        Canvas {
            id: ribbon

            anchors.fill: parent
            renderStrategy: Canvas.Cooperative

            Connections {
                function onSmoothChanged() {
                    ribbon.requestPaint();
                }

                function onAvailableChanged() {
                    ribbon.requestPaint();
                }

                target: root
            }

            onPaint: {
                var ctx = ribbon.getContext("2d");
                ctx.reset();
                var w = ribbon.width;
                var h = ribbon.height;
                if (w <= 0 || h <= 0)
                    return ;

                var n = root.columnCount;
                var floorY = h - Math.max(1, Style.space(1));

                ctx.strokeStyle = root.css(root.grooveColor);
                ctx.lineWidth = Math.max(1, Style.space(1));
                ctx.beginPath();
                ctx.moveTo(0, floorY + 0.5);
                ctx.lineTo(w, floorY + 0.5);
                ctx.stroke();

                if (!root.available || n < 2)
                    return ;

                // Sample points at column centres, then join them with
                // midpoint quadratics: a polyline through 30 columns in 28px
                // of height reads as noise, a curve reads as a spectrum.
                var xs = [];
                var ys = [];
                for (var i = 0; i < n; i++) {
                    var lv = root.levelAt(i);
                    xs.push(root.columnX(i) + root.exactPitch / 2);
                    ys.push(floorY - floorY * (root.floorFraction + (1 - root.floorFraction) * lv));
                }

                function trace() {
                    ctx.moveTo(xs[0], ys[0]);
                    for (var k = 1; k < n - 1; k++) {
                        var mx = (xs[k] + xs[k + 1]) / 2;
                        var my = (ys[k] + ys[k + 1]) / 2;
                        ctx.quadraticCurveTo(xs[k], ys[k], mx, my);
                    }
                    ctx.lineTo(xs[n - 1], ys[n - 1]);
                }

                var grad = ctx.createLinearGradient(0, 0, 0, floorY);
                grad.addColorStop(0, root.css(Util.alpha(root.rampAt(Math.min(1, root.energy * 1.6 + 0.3)), 0.75)));
                grad.addColorStop(0.55, root.css(Util.alpha(root.accentHigh, 0.3)));
                grad.addColorStop(1, root.css(Util.alpha(root.accentLow, 0.06)));

                ctx.beginPath();
                trace();
                ctx.lineTo(xs[n - 1], floorY);
                ctx.lineTo(xs[0], floorY);
                ctx.closePath();
                ctx.fillStyle = grad;
                ctx.fill();

                // The crest is the bright core of this form: one lit edge
                // riding the top of the fill.
                ctx.beginPath();
                trace();
                ctx.lineWidth = Math.max(1, Style.space(2));
                ctx.lineJoin = "round";
                ctx.lineCap = "round";
                ctx.strokeStyle = root.css(Util.alpha(root.coreAt(Math.min(1, root.energy * 1.6 + 0.2)), 0.2 + 0.8 * root.presence));
                ctx.stroke();
            }
        }

    }

    // ---------------------------------------------------------------------
    // scope — a stroked symmetric outline and nothing else. The quietest
    // option: at rest it is a single hairline through the middle of the strip,
    // so the panel loses no ink when nothing is playing.
    Component {
        id: scopeForm

        Canvas {
            id: scope

            anchors.fill: parent
            renderStrategy: Canvas.Cooperative

            Connections {
                function onSmoothChanged() {
                    scope.requestPaint();
                }

                function onAvailableChanged() {
                    scope.requestPaint();
                }

                target: root
            }

            onPaint: {
                var ctx = scope.getContext("2d");
                ctx.reset();
                var w = scope.width;
                var h = scope.height;
                if (w <= 0 || h <= 0)
                    return ;

                var mid = Math.round(h / 2) + 0.5;
                var n = root.columnCount;

                if (!root.available || n < 2) {
                    ctx.strokeStyle = root.css(root.grooveColor);
                    ctx.lineWidth = Math.max(1, Style.space(1));
                    ctx.beginPath();
                    ctx.moveTo(0, mid);
                    ctx.lineTo(w, mid);
                    ctx.stroke();
                    return ;
                }

                var xs = [];
                var amp = [];
                for (var i = 0; i < n; i++) {
                    xs.push(root.columnX(i) + root.exactPitch / 2);
                    amp.push((h / 2 - Style.space(1)) * (root.floorFraction + (1 - root.floorFraction) * root.levelAt(i)));
                }

                function trace(sign) {
                    ctx.moveTo(xs[0], mid + sign * amp[0]);
                    for (var k = 1; k < n - 1; k++) {
                        var mx = (xs[k] + xs[k + 1]) / 2;
                        var my = mid + sign * (amp[k] + amp[k + 1]) / 2;
                        ctx.quadraticCurveTo(xs[k], mid + sign * amp[k], mx, my);
                    }
                    ctx.lineTo(xs[n - 1], mid + sign * amp[n - 1]);
                }

                var tint = root.rampAt(Math.min(1, root.energy * 1.6 + 0.2));
                ctx.lineJoin = "round";
                ctx.lineCap = "round";

                // Outer pass is the envelope, the thin inner pass is the lit
                // axis — the same "tube" reading as the meter, drawn in line
                // weight instead of fill.
                ctx.strokeStyle = root.css(Util.alpha(tint, 0.18 + 0.67 * root.presence));
                ctx.lineWidth = Math.max(1, Style.space(2));
                ctx.beginPath();
                trace(-1);
                ctx.stroke();
                ctx.beginPath();
                trace(1);
                ctx.stroke();

                ctx.strokeStyle = root.css(Util.alpha(root.coreAt(Math.min(1, root.energy * 1.6 + 0.2)), 0.12 + 0.78 * root.presence));
                ctx.lineWidth = Math.max(1, Style.space(1));
                ctx.beginPath();
                trace(-1);
                ctx.stroke();
                ctx.beginPath();
                trace(1);
                ctx.stroke();
            }
        }

    }

    // ---------------------------------------------------------------------
    // needles — hairline strokes mirrored about the axis. Dense and thin, so
    // the strip reads as an oscilloscope comb rather than a bar chart; level
    // is carried twice, by reach and by ink weight, so a quiet passage fades
    // toward the axis instead of leaving short stubs standing.
    Component {
        id: needlesForm

        Item {
            anchors.fill: parent

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Math.max(1, Style.space(1))
                color: root.grooveColor
            }

            Repeater {
                model: root.columnCount

                Item {
                    id: needle

                    required property int index
                    readonly property real level: root.levelAt(needle.index)
                    readonly property real half: Math.max(1, Math.round(root.height * 0.5 * (root.floorFraction + (1 - root.floorFraction) * needle.level)))
                    readonly property real ink: root.available ? 0.28 + 0.72 * Math.min(1, needle.level * 1.6) : 0

                    x: root.columnX(needle.index)
                    width: root.columnW(needle.index)
                    height: parent.height

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(1, Style.space(1))
                        height: needle.half * 2
                        visible: root.available
                        color: Util.alpha(root.rampAt(needle.level), needle.ink)
                    }

                    // The lit axis: one bright pixel row where every needle
                    // crosses the centre, hotter with level.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(1, Style.space(1))
                        height: Math.max(1, Style.space(2))
                        visible: root.available && needle.level > 0.02
                        color: Util.alpha(root.coreAt(needle.level), needle.ink)
                    }

                }

            }

        }

    }

    // ---------------------------------------------------------------------
    // beads — one disc per column, threaded on the axis. Diameter is the
    // level, so the spectrum reads as a string of beads swelling and
    // shrinking rather than as columns; nothing has a baseline to stand on.
    Component {
        id: beadsForm

        Item {
            anchors.fill: parent

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Math.max(1, Style.space(1))
                color: root.grooveColor
            }

            Repeater {
                model: root.columnCount

                Item {
                    id: bead

                    required property int index
                    readonly property real level: root.levelAt(bead.index)
                    readonly property real maxD: Math.min(root.height, root.columnW(bead.index) + Style.space(2))
                    readonly property real d: root.available ? Math.max(Style.space(2), Math.round(maxD * (root.floorFraction + (1 - root.floorFraction) * bead.level))) : Style.space(2)

                    x: root.columnX(bead.index)
                    width: root.columnW(bead.index)
                    height: parent.height

                    Rectangle {
                        anchors.centerIn: parent
                        width: bead.d
                        height: bead.d
                        radius: bead.d / 2
                        color: root.available && bead.level > 0.01 ? root.rampAt(bead.level) : root.unlitColor

                        // Highlight off-centre toward the top, so the disc
                        // reads as a bead with a surface rather than a dot.
                        Rectangle {
                            visible: root.available && bead.level > 0.05 && bead.d > 5
                            x: Math.round(parent.width * 0.3)
                            y: Math.round(parent.height * 0.22)
                            width: Math.max(1, Math.round(parent.width * 0.3))
                            height: width
                            radius: width / 2
                            color: Util.alpha(root.coreAt(bead.level), 0.85)
                        }

                    }

                }

            }

        }

    }

    // ---------------------------------------------------------------------
    // wave — the ribbon folded about the axis. A filled symmetric envelope
    // that fades outward from a lit spine, so the strip reads as a waveform
    // with weight in it, and at rest collapses to the spine alone.
    Component {
        id: waveForm

        Canvas {
            id: wave

            anchors.fill: parent
            renderStrategy: Canvas.Cooperative

            Connections {
                function onSmoothChanged() {
                    wave.requestPaint();
                }

                function onAvailableChanged() {
                    wave.requestPaint();
                }

                target: root
            }

            onPaint: {
                var ctx = wave.getContext("2d");
                ctx.reset();
                var w = wave.width;
                var h = wave.height;
                if (w <= 0 || h <= 0)
                    return ;

                var mid = Math.round(h / 2) + 0.5;
                var n = root.columnCount;

                ctx.strokeStyle = root.css(root.grooveColor);
                ctx.lineWidth = Math.max(1, Style.space(1));
                ctx.beginPath();
                ctx.moveTo(0, mid);
                ctx.lineTo(w, mid);
                ctx.stroke();

                if (!root.available || n < 2)
                    return ;

                var xs = [];
                var amp = [];
                for (var i = 0; i < n; i++) {
                    xs.push(root.columnX(i) + root.exactPitch / 2);
                    amp.push((h / 2 - Style.space(1)) * (root.floorFraction + (1 - root.floorFraction) * root.levelAt(i)));
                }

                function trace(sign, reverse) {
                    if (!reverse) {
                        ctx.moveTo(xs[0], mid + sign * amp[0]);
                        for (var k = 1; k < n - 1; k++) {
                            var mx = (xs[k] + xs[k + 1]) / 2;
                            var my = mid + sign * (amp[k] + amp[k + 1]) / 2;
                            ctx.quadraticCurveTo(xs[k], mid + sign * amp[k], mx, my);
                        }
                        ctx.lineTo(xs[n - 1], mid + sign * amp[n - 1]);
                    } else {
                        ctx.lineTo(xs[n - 1], mid + sign * amp[n - 1]);
                        for (var j = n - 2; j > 0; j--) {
                            var rx = (xs[j] + xs[j - 1]) / 2;
                            var ry = mid + sign * (amp[j] + amp[j - 1]) / 2;
                            ctx.quadraticCurveTo(xs[j], mid + sign * amp[j], rx, ry);
                        }
                        ctx.lineTo(xs[0], mid + sign * amp[0]);
                    }
                }

                var tint = root.rampAt(Math.min(1, root.energy * 1.6 + 0.3));
                var grad = ctx.createLinearGradient(0, 0, 0, h);
                grad.addColorStop(0, root.css(Util.alpha(root.accentLow, 0.05)));
                grad.addColorStop(0.5, root.css(Util.alpha(tint, 0.7)));
                grad.addColorStop(1, root.css(Util.alpha(root.accentLow, 0.05)));

                ctx.beginPath();
                trace(-1, false);
                trace(1, true);
                ctx.closePath();
                ctx.fillStyle = grad;
                ctx.fill();

                // Spine: the lit axis, the one line that never leaves.
                ctx.strokeStyle = root.css(Util.alpha(root.coreAt(Math.min(1, root.energy * 1.6 + 0.2)), 0.25 + 0.75 * root.presence));
                ctx.lineWidth = Math.max(1, Style.space(1));
                ctx.beginPath();
                ctx.moveTo(0, mid);
                ctx.lineTo(w, mid);
                ctx.stroke();
            }
        }

    }

    // ---------------------------------------------------------------------
    // steps — a mirrored stepped silhouette. Each column is a flat tread at
    // its level, joined by risers into one closed outline: pixel-era, no
    // curve, no cell grid, and the outline is the only bright element.
    Component {
        id: stepsForm

        Canvas {
            id: steps

            anchors.fill: parent
            renderStrategy: Canvas.Cooperative

            Connections {
                function onSmoothChanged() {
                    steps.requestPaint();
                }

                function onAvailableChanged() {
                    steps.requestPaint();
                }

                target: root
            }

            onPaint: {
                var ctx = steps.getContext("2d");
                ctx.reset();
                var w = steps.width;
                var h = steps.height;
                if (w <= 0 || h <= 0)
                    return ;

                var mid = Math.round(h / 2);
                var n = root.columnCount;
                var g = Math.max(1, Style.space(1));

                if (!root.available || n < 1) {
                    ctx.fillStyle = root.css(root.grooveColor);
                    ctx.fillRect(0, mid - Math.floor(g / 2), w, g);
                    return ;
                }

                // Amplitudes snapped to whole pixels so treads sit on the
                // same sub-pixel phase and every riser is crisp.
                var x0 = [];
                var x1 = [];
                var amp = [];
                for (var i = 0; i < n; i++) {
                    x0.push(root.columnX(i));
                    x1.push(root.columnX(i) + root.columnW(i) + root.gutter);
                    amp.push(Math.max(1, Math.round((h / 2 - g) * (root.floorFraction + (1 - root.floorFraction) * root.levelAt(i)))));
                }
                x1[n - 1] = w;

                function outline(sign) {
                    ctx.moveTo(x0[0], mid + sign * amp[0]);
                    for (var k = 0; k < n; k++) {
                        ctx.lineTo(x0[k], mid + sign * amp[k]);
                        ctx.lineTo(x1[k], mid + sign * amp[k]);
                    }
                }

                var tint = root.rampAt(Math.min(1, root.energy * 1.6 + 0.3));

                // Flat fill: one alpha, no gradient. The silhouette is the
                // whole statement.
                ctx.beginPath();
                ctx.moveTo(x0[0], mid - amp[0]);
                for (var a = 0; a < n; a++) {
                    ctx.lineTo(x0[a], mid - amp[a]);
                    ctx.lineTo(x1[a], mid - amp[a]);
                }
                for (var b = n - 1; b >= 0; b--) {
                    ctx.lineTo(x1[b], mid + amp[b]);
                    ctx.lineTo(x0[b], mid + amp[b]);
                }
                ctx.closePath();
                ctx.fillStyle = root.css(Util.alpha(tint, 0.22 + 0.2 * root.presence));
                ctx.fill();

                // Crisp one-pixel outline on the half-pixel grid.
                ctx.lineWidth = g;
                ctx.lineJoin = "miter";
                ctx.strokeStyle = root.css(Util.alpha(root.coreAt(Math.min(1, root.energy * 1.6 + 0.2)), 0.35 + 0.65 * root.presence));
                ctx.beginPath();
                ctx.moveTo(x0[0], mid - amp[0] + 0.5);
                for (var c = 0; c < n; c++) {
                    ctx.lineTo(x0[c] + 0.5, mid - amp[c] + 0.5);
                    ctx.lineTo(x1[c] - 0.5, mid - amp[c] + 0.5);
                }
                ctx.stroke();
                ctx.beginPath();
                ctx.moveTo(x0[0], mid + amp[0] - 0.5);
                for (var d = 0; d < n; d++) {
                    ctx.lineTo(x0[d] + 0.5, mid + amp[d] - 0.5);
                    ctx.lineTo(x1[d] - 0.5, mid + amp[d] - 0.5);
                }
                ctx.stroke();
            }
        }

    }

}
