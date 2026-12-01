// NeedlesForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// needles — hairline strokes mirrored about the axis. Dense and thin, so
// the strip reads as an oscilloscope comb rather than a bar chart; level
// is carried twice, by reach and by ink weight, so a quiet passage fades
// toward the axis instead of leaving short stubs standing.
import QtQuick
import qs.Commons

Item {
    id: needles

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Math.max(1, Style.space(1))
        color: needles.host.grooveColor
    }

    Repeater {
        model: needles.host.columnCount

        Item {
            id: needle

            required property int index
            readonly property real level: needles.host.levelAt(needle.index)
            readonly property real half: Math.max(1, Math.round(needles.host.height * 0.5 * (needles.host.floorFraction + (1 - needles.host.floorFraction) * needle.level)))
            readonly property real ink: needles.host.available ? 0.28 + 0.72 * Math.min(1, needle.level * 1.6) : 0

            x: needles.host.columnX(needle.index)
            width: needles.host.columnW(needle.index)
            height: parent.height

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(1, Style.space(1))
                height: needle.half * 2
                visible: needles.host.available
                color: Util.alpha(needles.host.rampAt(needle.level), needle.ink)
            }

            // The lit axis: one bright pixel row where every needle
            // crosses the centre, hotter with level.
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(1, Style.space(1))
                height: Math.max(1, Style.space(2))
                visible: needles.host.available && needle.level > 0.02
                color: Util.alpha(needles.host.coreAt(needle.level), needle.ink)
            }

        }

    }

}
