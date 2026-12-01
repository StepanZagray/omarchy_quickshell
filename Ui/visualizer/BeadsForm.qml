// BeadsForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// beads — one disc per column, threaded on the axis. Diameter is the
// level, so the spectrum reads as a string of beads swelling and
// shrinking rather than as columns; nothing has a baseline to stand on.
import QtQuick
import qs.Commons

Item {
    id: beads

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Math.max(1, Style.space(1))
        color: beads.host.grooveColor
    }

    Repeater {
        model: beads.host.columnCount

        Item {
            id: bead

            required property int index
            readonly property real level: beads.host.levelAt(bead.index)
            readonly property real maxD: Math.min(beads.host.height, beads.host.columnW(bead.index) + Style.space(2))
            readonly property real d: beads.host.available ? Math.max(Style.space(2), Math.round(maxD * (beads.host.floorFraction + (1 - beads.host.floorFraction) * bead.level))) : Style.space(2)

            x: beads.host.columnX(bead.index)
            width: beads.host.columnW(bead.index)
            height: parent.height

            Rectangle {
                anchors.centerIn: parent
                width: bead.d
                height: bead.d
                radius: bead.d / 2
                color: beads.host.available && bead.level > 0.01 ? beads.host.rampAt(bead.level) : beads.host.unlitColor

                // Highlight off-centre toward the top, so the disc
                // reads as a bead with a surface rather than a dot.
                Rectangle {
                    visible: beads.host.available && bead.level > 0.05 && bead.d > 5
                    x: Math.round(parent.width * 0.3)
                    y: Math.round(parent.height * 0.22)
                    width: Math.max(1, Math.round(parent.width * 0.3))
                    height: width
                    radius: width / 2
                    color: Util.alpha(beads.host.coreAt(bead.level), 0.85)
                }

            }

        }

    }

}
