// ScopeForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// scope — a stroked symmetric outline and nothing else. The quietest
// option: at rest it is a single hairline through the middle of the strip,
// so the panel loses no ink when nothing is playing.
import QtQuick
import qs.Commons

Canvas {
    id: scope

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent
    renderStrategy: Canvas.Cooperative

    Connections {
        function onSmoothChanged() {
            scope.requestPaint();
        }

        function onAvailableChanged() {
            scope.requestPaint();
        }

        target: scope.host
    }

    onPaint: {
        var ctx = scope.getContext("2d");
        ctx.reset();
        var w = scope.width;
        var h = scope.height;
        if (w <= 0 || h <= 0)
            return ;

        var mid = Math.round(h / 2) + 0.5;
        var n = scope.host.columnCount;

        if (!scope.host.available || n < 2) {
            ctx.strokeStyle = scope.host.css(scope.host.grooveColor);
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
            xs.push(scope.host.columnX(i) + scope.host.exactPitch / 2);
            amp.push((h / 2 - Style.space(1)) * (scope.host.floorFraction + (1 - scope.host.floorFraction) * scope.host.levelAt(i)));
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

        var tint = scope.host.rampAt(Math.min(1, scope.host.energy * 1.6 + 0.2));
        ctx.lineJoin = "round";
        ctx.lineCap = "round";

        // Outer pass is the envelope, the thin inner pass is the lit
        // axis — the same "tube" reading as the meter, drawn in line
        // weight instead of fill.
        ctx.strokeStyle = scope.host.css(Util.alpha(tint, 0.18 + 0.67 * scope.host.presence));
        ctx.lineWidth = Math.max(1, Style.space(2));
        ctx.beginPath();
        trace(-1);
        ctx.stroke();
        ctx.beginPath();
        trace(1);
        ctx.stroke();

        ctx.strokeStyle = scope.host.css(Util.alpha(scope.host.coreAt(Math.min(1, scope.host.energy * 1.6 + 0.2)), 0.12 + 0.78 * scope.host.presence));
        ctx.lineWidth = Math.max(1, Style.space(1));
        ctx.beginPath();
        trace(-1);
        ctx.stroke();
        ctx.beginPath();
        trace(1);
        ctx.stroke();
    }
}
