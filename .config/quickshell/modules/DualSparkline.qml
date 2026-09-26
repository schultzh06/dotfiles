import QtQuick
import "../"

// Two Sparkline traces sharing one 0..100 axis and canvas -- used where two
// related series (e.g. two GPUs) should read as one graph rather than two
// stacked tiles. No fills (just strokes): with two series overlaid, a fill
// on either would obscure whichever line runs underneath it.
Canvas {
    id: root
    property var valuesA: []
    property var valuesB: []
    property color colorA: Theme.accent
    property color colorB: Theme.subtext1

    property var _displayA: []
    property var _displayB: []

    onValuesAChanged: _sync()
    onValuesBChanged: _sync()

    function _sync() {
        if (root._displayA.length === 0) root._displayA = root.valuesA.slice();
        if (root._displayB.length === 0) root._displayB = root.valuesB.slice();
        smoothTimer.restart();
    }

    function _step(display, target) {
        var next = display.slice();
        var len = Math.max(next.length, target.length);
        var changed = false;
        for (var i = 0; i < len; i++) {
            var cur = next[i] !== undefined ? next[i] : (target[i] || 0);
            var tgt = target[i] !== undefined ? target[i] : 0;
            var d = tgt - cur;
            if (Math.abs(d) > 0.3) {
                next[i] = cur + d * 0.28;
                changed = true;
            } else {
                next[i] = tgt;
            }
        }
        return { values: next, changed: changed };
    }

    Timer {
        id: smoothTimer
        interval: 16
        repeat: true
        running: false
        property int ticks: 0
        onTriggered: {
            var a = root._step(root._displayA, root.valuesA);
            var b = root._step(root._displayB, root.valuesB);
            root._displayA = a.values;
            root._displayB = b.values;
            root.requestPaint();
            ticks++;
            if ((!a.changed && !b.changed) || ticks > 60) {
                running = false;
                ticks = 0;
            }
        }
    }

    function _stroke(ctx, data, color) {
        if (!data || data.length < 2) return;
        var w = width, h = height;
        var n = data.length;
        var stepX = w / (n - 1);
        ctx.beginPath();
        for (var i = 0; i < n; i++) {
            var x = i * stepX;
            var y = h - (Math.max(0, Math.min(100, data[i])) / 100) * h;
            if (i === 0) ctx.moveTo(x, y);
            else ctx.lineTo(x, y);
        }
        ctx.strokeStyle = color;
        ctx.lineWidth = 1.4;
        ctx.stroke();
    }

    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        _stroke(ctx, root._displayA, root.colorA);
        _stroke(ctx, root._displayB, root.colorB);
    }
}
