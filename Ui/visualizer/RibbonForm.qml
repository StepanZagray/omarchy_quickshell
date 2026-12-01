// RibbonForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// ribbon — a filled area under a smoothed curve. No column edges at all,
// so it stops competing with the transport buttons underneath it and
// reads as one continuous object.
import QtQuick
import qs.Commons

Canvas {
    id: ribbon

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent
    renderStrategy: Canvas.Cooperative

    Connections {
        function onSmoothChanged() {
            ribbon.requestPaint();
        }

        function onAvailableChanged() {
            ribbon.requestPaint();
        }

        target: ribbon.host
    }

    onPaint: {
        var ctx = ribbon.getContext("2d");
        ctx.reset();
        var w = ribbon.width;
        var h = ribbon.height;
        if (w <= 0 || h <= 0)
            return ;

        var n = ribbon.host.columnCount;
        var floorY = h - Math.max(1, Style.space(1));

        ctx.strokeStyle = ribbon.host.css(ribbon.host.grooveColor);
        ctx.lineWidth = Math.max(1, Style.space(1));
        ctx.beginPath();
        ctx.moveTo(0, floorY + 0.5);
        ctx.lineTo(w, floorY + 0.5);
        ctx.stroke();

        if (!ribbon.host.available || n < 2)
            return ;

        // Sample points at column centres, then join them with
        // midpoint quadratics: a polyline through 30 columns in 28px
        // of height reads as noise, a curve reads as a spectrum.
        var xs = [];
        var ys = [];
        for (var i = 0; i < n; i++) {
            var lv = ribbon.host.levelAt(i);
            xs.push(ribbon.host.columnX(i) + ribbon.host.exactPitch / 2);
            ys.push(floorY - floorY * (ribbon.host.floorFraction + (1 - ribbon.host.floorFraction) * lv));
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
        grad.addColorStop(0, ribbon.host.css(Util.alpha(ribbon.host.rampAt(Math.min(1, ribbon.host.energy * 1.6 + 0.3)), 0.75)));
        grad.addColorStop(0.55, ribbon.host.css(Util.alpha(ribbon.host.accentHigh, 0.3)));
        grad.addColorStop(1, ribbon.host.css(Util.alpha(ribbon.host.accentLow, 0.06)));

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
        ctx.strokeStyle = ribbon.host.css(Util.alpha(ribbon.host.coreAt(Math.min(1, ribbon.host.energy * 1.6 + 0.2)), 0.2 + 0.8 * ribbon.host.presence));
        ctx.stroke();
    }
}
