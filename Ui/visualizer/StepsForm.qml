// StepsForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// steps — a mirrored stepped silhouette. Each column is a flat tread at
// its level, joined by risers into one closed outline: pixel-era, no
// curve, no cell grid, and the outline is the only bright element.
import QtQuick
import qs.Commons

Canvas {
    id: steps

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent
    renderStrategy: Canvas.Cooperative

    Connections {
        function onSmoothChanged() {
            steps.requestPaint();
        }

        function onAvailableChanged() {
            steps.requestPaint();
        }

        target: steps.host
    }

    onPaint: {
        var ctx = steps.getContext("2d");
        ctx.reset();
        var w = steps.width;
        var h = steps.height;
        if (w <= 0 || h <= 0)
            return ;

        var mid = Math.round(h / 2);
        var n = steps.host.columnCount;
        var g = Math.max(1, Style.space(1));

        if (!steps.host.available || n < 1) {
            ctx.fillStyle = steps.host.css(steps.host.grooveColor);
            ctx.fillRect(0, mid - Math.floor(g / 2), w, g);
            return ;
        }

        // Amplitudes snapped to whole pixels so treads sit on the
        // same sub-pixel phase and every riser is crisp.
        var x0 = [];
        var x1 = [];
        var amp = [];
        for (var i = 0; i < n; i++) {
            x0.push(steps.host.columnX(i));
            x1.push(steps.host.columnX(i) + steps.host.columnW(i) + steps.host.gutter);
            amp.push(Math.max(1, Math.round((h / 2 - g) * (steps.host.floorFraction + (1 - steps.host.floorFraction) * steps.host.levelAt(i)))));
        }
        x1[n - 1] = w;

        function outline(sign) {
            ctx.moveTo(x0[0], mid + sign * amp[0]);
            for (var k = 0; k < n; k++) {
                ctx.lineTo(x0[k], mid + sign * amp[k]);
                ctx.lineTo(x1[k], mid + sign * amp[k]);
            }
        }

        var tint = steps.host.rampAt(Math.min(1, steps.host.energy * 1.6 + 0.3));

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
        ctx.fillStyle = steps.host.css(Util.alpha(tint, 0.22 + 0.2 * steps.host.presence));
        ctx.fill();

        // Crisp one-pixel outline on the half-pixel grid.
        ctx.lineWidth = g;
        ctx.lineJoin = "miter";
        ctx.strokeStyle = steps.host.css(Util.alpha(steps.host.coreAt(Math.min(1, steps.host.energy * 1.6 + 0.2)), 0.35 + 0.65 * steps.host.presence));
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
