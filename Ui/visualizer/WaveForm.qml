// WaveForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// wave — the ribbon folded about the axis. A filled symmetric envelope
// that fades outward from a lit spine, so the strip reads as a waveform
// with weight in it, and at rest collapses to the spine alone.
import QtQuick
import qs.Commons

Canvas {
    id: wave

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent
    renderStrategy: Canvas.Cooperative

    Connections {
        function onSmoothChanged() {
            wave.requestPaint();
        }

        function onAvailableChanged() {
            wave.requestPaint();
        }

        target: wave.host
    }

    onPaint: {
        var ctx = wave.getContext("2d");
        ctx.reset();
        var w = wave.width;
        var h = wave.height;
        if (w <= 0 || h <= 0)
            return ;

        var mid = Math.round(h / 2) + 0.5;
        var n = wave.host.columnCount;

        ctx.strokeStyle = wave.host.css(wave.host.grooveColor);
        ctx.lineWidth = Math.max(1, Style.space(1));
        ctx.beginPath();
        ctx.moveTo(0, mid);
        ctx.lineTo(w, mid);
        ctx.stroke();

        if (!wave.host.available || n < 2)
            return ;

        var xs = [];
        var amp = [];
        for (var i = 0; i < n; i++) {
            xs.push(wave.host.columnX(i) + wave.host.exactPitch / 2);
            amp.push((h / 2 - Style.space(1)) * (wave.host.floorFraction + (1 - wave.host.floorFraction) * wave.host.levelAt(i)));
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

        var tint = wave.host.rampAt(Math.min(1, wave.host.energy * 1.6 + 0.3));
        var grad = ctx.createLinearGradient(0, 0, 0, h);
        grad.addColorStop(0, wave.host.css(Util.alpha(wave.host.accentLow, 0.05)));
        grad.addColorStop(0.5, wave.host.css(Util.alpha(tint, 0.7)));
        grad.addColorStop(1, wave.host.css(Util.alpha(wave.host.accentLow, 0.05)));

        ctx.beginPath();
        trace(-1, false);
        trace(1, true);
        ctx.closePath();
        ctx.fillStyle = grad;
        ctx.fill();

        // Spine: the lit axis, the one line that never leaves.
        ctx.strokeStyle = wave.host.css(Util.alpha(wave.host.coreAt(Math.min(1, wave.host.energy * 1.6 + 0.2)), 0.25 + 0.75 * wave.host.presence));
        ctx.lineWidth = Math.max(1, Style.space(1));
        ctx.beginPath();
        ctx.moveTo(0, mid);
        ctx.lineTo(w, mid);
        ctx.stroke();
    }
}
