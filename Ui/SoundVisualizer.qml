// One sound visualizer for the whole shell, in ten forms.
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
// `variant` picks the form (one file each in Ui/visualizer/). All read the same `levels`:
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
import qs.Commons
import "visualizer"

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

    // The forms themselves live in Ui/visualizer/, one file each. Each reads
    // this item through `host`.

    Component {
        id: barsForm

        BarsForm {
            host: root
        }

    }

    Component {
        id: mirrorForm

        MirrorForm {
            host: root
        }

    }

    Component {
        id: ladderForm

        LadderForm {
            host: root
        }

    }

    Component {
        id: dotsForm

        DotsForm {
            host: root
        }

    }

    Component {
        id: ribbonForm

        RibbonForm {
            host: root
        }

    }

    Component {
        id: scopeForm

        ScopeForm {
            host: root
        }

    }

    Component {
        id: needlesForm

        NeedlesForm {
            host: root
        }

    }

    Component {
        id: beadsForm

        BeadsForm {
            host: root
        }

    }

    Component {
        id: waveForm

        WaveForm {
            host: root
        }

    }

    Component {
        id: stepsForm

        StepsForm {
            host: root
        }

    }

}
