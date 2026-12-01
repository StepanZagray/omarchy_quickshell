// LadderForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// ladder — discrete segments with a falling peak cap. The VU cadence from
// Ui/LevelMeter's ladder, stood upright and repeated per band. With
// `ladderMirror` the rows are counted per half and every cell has a twin
// across the centre line, so the origin sits in the middle.
import QtQuick
import qs.Commons

Item {
    id: ladder

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent

    readonly property bool mirror: ladder.host.ladderMirror
    readonly property real cellPitch: Math.max(Style.space(3), Style.space(4))
    readonly property real gap: Math.max(1, Style.space(1))
    // Rows on one side of the origin: the whole height upright, half
    // of it per side when mirrored.
    readonly property real span: ladder.mirror ? ladder.host.height / 2 : ladder.host.height
    readonly property int rowCount: Math.max(ladder.mirror ? 2 : 3, Math.min(24, Math.floor(ladder.span / ladder.cellPitch)))
    readonly property real exactRow: ladder.span / Math.max(1, ladder.rowCount)
    readonly property int centreY: Math.round(ladder.host.height / 2)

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
            return ladder.host.height - ladder.rowOffset(fromOrigin + 1) + ladder.gap;

        if (lower)
            return ladder.centreY + ladder.rowOffset(fromOrigin) + ladder.gap;

        return ladder.centreY - ladder.rowOffset(fromOrigin) - ladder.gap - ladder.rowH(fromOrigin);
    }

    Repeater {
        model: ladder.host.columnCount

        Item {
            id: column

            required property int index
            readonly property real level: ladder.host.levelAt(column.index)
            readonly property real peak: ladder.host.peakAt(column.index)

            x: ladder.host.columnX(column.index)
            width: ladder.host.columnW(column.index)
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
                    readonly property bool lit: ladder.host.available && cell.fromOrigin / ladder.rowCount < column.level - 0.0001
                    // The cap is the mark the level left behind — the
                    // one thing on the strip that is not currently true.
                    // Clamped: a peak of exactly 1.0 floors to rowCount,
                    // which is one past the top cell, so an unclamped
                    // test drops the cap for the whole hold every time a
                    // band pegs — which loud passages do constantly.
                    readonly property int capRow: Math.min(ladder.rowCount - 1, Math.floor(column.peak * ladder.rowCount))
                    readonly property bool cap: ladder.host.available && ladder.host.peakHold && !cell.lit && column.peak > 0.02 && cell.capRow === cell.fromOrigin

                    // With no source at all the matrix collapses to
                    // its origin row, so "nothing playing" reads the
                    // same across every form: one dim baseline, not a
                    // full unlit grid that looks like a paused one.
                    // Without the grid, unlit cells are simply absent.
                    visible: ladder.host.available ? (cell.lit || cell.cap || ladder.host.ladderGrid) : cell.fromOrigin === 0
                    x: 0
                    y: ladder.cellY(cell.fromOrigin, cell.lower)
                    width: parent.width
                    height: ladder.rowH(cell.fromOrigin)
                    radius: Math.max(1, Style.space(1))
                    color: cell.cap ? Util.mix(ladder.host.rampAt(cell.t), "#ffffff", 0.55) : (cell.lit ? ladder.host.rampAt(cell.t) : (ladder.host.available ? ladder.host.unlitColor : ladder.host.grooveColor))
                    opacity: cell.lit || cell.cap ? 1 : 0.75

                    // The outermost lit segment takes the bright core,
                    // so the spectrum's outline stays readable through
                    // the segmentation.
                    Rectangle {
                        anchors.fill: parent
                        visible: cell.lit && (cell.fromOrigin + 1) / ladder.rowCount >= column.level - 0.0001
                        radius: parent.radius
                        color: ladder.host.coreAt(cell.t)
                    }
                }

            }

        }

    }

}
