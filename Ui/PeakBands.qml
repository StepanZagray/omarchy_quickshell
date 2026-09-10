// Turns one amplitude into a band frame for Ui/SoundVisualizer.
//
// FALLBACK AND LAB SOURCE ONLY. Production uses Ui/SpectrumBands, a real FFT
// of the sink's monitor; this is what the media widget falls back to when
// that analyser cannot run (no C compiler or pw-record), and what the design
// lab drives for reproducible stills.
//
// READ THIS BEFORE TRUSTING THE OUTPUT. This is NOT an FFT. PipeWire's
// PwNodePeakMonitor reports a single loudness number per frame — how loud the
// stream is right now, and nothing about which frequencies are in it. So
// exactly one thing here is real:
//
//   real      the overall level, and therefore the strip's total energy,
//             its transients, and when it goes quiet
//   invented  which band is tall at any given moment
//
// The band SHAPE is a deterministic function of (phase, level): a spectral
// tilt so the low bands dominate the way a real mix does, plus two detuned
// oscillators per band so neighbours never march in step. It is a plausible
// silhouette driven by a true envelope, not a measurement. Do not add a
// frequency readout, a band-number axis, or anything else that would invite
// someone to read a value off it.
//
// For real bands use Ui/SpectrumBands (bin/omarchy-spectrum, system-wide
// off the default sink). `cliamp visstream` is another real source, but only
// while cliamp is the player (see winamp-background/shell.qml).
import QtQuick
import qs.Commons

QtObject {
    id: root

    // ---------------------------------------------------------------- data
    // The measured amplitude, 0..1. Feed PwNodePeakMonitor.peak straight in.
    property real level: 0
    // Stop the clock when nothing is looking. The frame decays to silence
    // first so a reopened panel does not start mid-transient.
    property bool running: false
    property int bandCount: 26

    // Peak monitors sit low for ordinary listening levels — normal music
    // rarely pushes `peak` past ~0.35 — so a linear map leaves the strip
    // permanently asleep. This is the same perceptual lift
    // winamp-background/shell.qml applies to cliamp's bands.
    readonly property real drive: Math.pow(Math.max(0, Math.min(1, root.level)), 0.55)

    // ------------------------------------------------------------- output
    property var bands: []

    // Pure function of (phase, level), which is what lets the design lab
    // render a reproducible still of exactly what production will paint.
    function frameAt(phase, level) {
        var n = Math.max(1, root.bandCount);
        var out = new Array(n);
        var lift = Math.pow(Math.max(0, Math.min(1, level)), 0.55);
        if (lift <= 0) {
            for (var z = 0; z < n; z++) out[z] = 0;

            return out;
        }
        // A slow swell so a sustained passage still breathes rather than
        // freezing into a fixed comb.
        var swell = 0.72 + 0.28 * Math.sin(phase * 0.41);
        for (var i = 0; i < n; i++) {
            var f = n <= 1 ? 0 : i / (n - 1);
            var tilt = 0.44 + 0.56 * Math.pow(1 - f, 0.7);
            var wobA = 0.5 + 0.5 * Math.sin(phase * (1.63 + i * 0.37) + i * 1.13);
            var wobB = 0.5 + 0.5 * Math.sin(phase * (3.07 - i * 0.09) + i * 2.71);
            out[i] = Math.max(0, Math.min(1, tilt * (0.34 * wobA + 0.3 * wobB + 0.36) * swell * lift * 1.75));
        }
        return out;
    }

    property real phase: 4.7

    // Whether the shape is actually advancing. `running` is the caller's
    // intent; this is the effective state, and the reset below has to watch
    // THIS one — a reduced-motion setting flipped mid-playback stops the clock
    // without touching `running`, and a reset keyed on intent alone would
    // leave the last frame's comb frozen on screen forever.
    readonly property bool clocking: root.running && !Style.reducedMotion

    // True once a silent frame has been published. Republishing identical
    // zeros costs real work downstream: SoundVisualizer wakes its own 60fps
    // clock on every `levels` assignment, so a paused panel would never idle.
    property bool settled: false

    // The clock only advances the shape; the level it multiplies is already
    // live, so this can run slower than the renderer without the strip
    // looking stepped — SoundVisualizer owns the smoothing.
    property Timer clock: Timer {
        interval: 33
        repeat: true
        running: root.clocking
        onTriggered: {
            root.phase += 0.033;
            if (root.level <= 0.0001) {
                if (root.settled)
                    return ;

                root.settled = true;
            } else {
                root.settled = false;
            }
            root.bands = root.frameAt(root.phase, root.level);
        }
    }

    onClockingChanged: if (!clocking) {
        root.settled = true;
        root.bands = root.frameAt(root.phase, 0);
    }
    Component.onCompleted: {
        root.settled = root.level <= 0.0001;
        root.bands = root.frameAt(root.phase, root.level);
    }
}
