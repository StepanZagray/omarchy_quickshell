// Real per-band spectrum of the default sink, for Ui/SoundVisualizer.
//
// Runs bin/omarchy-spectrum (an FFT over the sink's monitor stream, see
// tools/spectrum/spectrum.c) while `running` is true and publishes each
// frame as `bands`: low frequency first, 0..1 each, `bandCount` long. Unlike
// Ui/PeakBands, every column here is measured — a kick lifts the left, a
// hi-hat the right, and a passage with more mids than bass looks like it.
//
// Lifecycle: the process only lives while `running` is true, so a closed
// panel costs nothing and holds no PipeWire capture stream. The analyser
// prints one all-zero frame on silence and then goes quiet, so a paused
// player does not keep the visualizer's clock awake either.
//
// Failure: if the analyser cannot start (no C compiler, no pw-record) or dies
// repeatedly, `failed` latches true and `bands` is cleared. Callers that want
// a strip regardless can fall back to Ui/PeakBands on that flag; an ordinary
// crash (PipeWire restarting, say) is retried a few times first.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    // ---------------------------------------------------------------- data
    property bool running: false
    property int bandCount: 26
    property int fps: 30
    // The analyser executable. Overridable so a fixture can substitute a stub.
    property string program: Quickshell.shellDir + "/bin/omarchy-spectrum"

    // ------------------------------------------------------------- output
    property var bands: []
    // True once a frame has been received from the current process.
    readonly property bool live: root.frames > 0
    // Latched when the source is unusable on this machine.
    property bool failed: false

    property int frames: 0
    property int crashes: 0
    readonly property int maxCrashes: 3

    function publishSilence() {
        var n = Math.max(1, root.bandCount);
        var zeros = new Array(n);
        for (var i = 0; i < n; i++) zeros[i] = 0;
        root.bands = zeros;
    }

    function consume(line) {
        if (!line || line[0] !== "{")
            return;
        var frame;
        try {
            frame = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (!frame || !Array.isArray(frame.bands) || frame.bands.length === 0)
            return;
        root.frames += 1;
        root.bands = frame.bands;
    }

    property Process analyser: Process {
        command: [root.program, "--bands", String(root.bandCount), "--fps", String(root.fps)]
        running: root.running && !root.failed
        stdout: SplitParser {
            onRead: function(line) { root.consume(line) }
        }
        stderr: SplitParser {
            onRead: function(line) { console.warn("SpectrumBands:", String(line).trim()) }
        }
        onStarted: root.frames = 0
        onExited: function(code, status) {
            // A deliberate stop (running went false) exits 0 on SIGTERM and
            // is not a failure. Anything else while we still want frames is.
            if (!root.running)
                return ;

            // 64 usage, 69 no compiler, 70 compile failed, 127 no pw-record:
            // nothing a retry can fix.
            if (code === 64 || code === 69 || code === 70 || code === 127 || root.crashes >= root.maxCrashes) {
                console.warn("SpectrumBands: analyser unavailable (exit " + code + "), giving up");
                root.failed = true;
                root.publishSilence();
                return ;
            }
            root.crashes += 1;
            retry.restart();
        }
    }

    property Timer retry: Timer {
        interval: 2000
        onTriggered: {
            if (root.running && !root.failed && !root.analyser.running)
                root.analyser.running = true;
        }
    }

    onRunningChanged: {
        if (running) {
            root.crashes = 0;
        } else {
            retry.stop();
            root.publishSilence();
        }
    }
    onBandCountChanged: root.publishSilence()
    Component.onCompleted: root.publishSilence()
}
