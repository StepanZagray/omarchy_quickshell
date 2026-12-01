// BarsForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// bars — stems standing on a groove baseline. The plainest reading of a
// spectrum, and the one that survives being 28px tall.
import QtQuick
import qs.Commons

Item {
    id: bars

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.max(1, Style.space(1))
        color: bars.host.grooveColor
    }

    Repeater {
        model: bars.host.columnCount

        Item {
            id: stem

            required property int index
            readonly property real level: bars.host.levelAt(stem.index)
            readonly property real stemHeight: Math.max(Style.space(2), Math.round(bars.host.height * (bars.host.floorFraction + (1 - bars.host.floorFraction) * stem.level)))

            x: bars.host.columnX(stem.index)
            width: bars.host.columnW(stem.index)
            height: parent.height

            Rectangle {
                id: body

                anchors.bottom: parent.bottom
                width: parent.width
                height: stem.stemHeight
                radius: Math.min(width, height) / 2
                color: bars.host.unlitColor
                visible: bars.host.available

                // Ramp runs bottom-to-top so a column's colour reports
                // its own height, exactly as the meter's runs left to
                // right. The foot stays dim so the stem reads as
                // standing in the groove rather than floating on it.
                gradient: Gradient {
                    orientation: Gradient.Vertical

                    GradientStop {
                        position: 0
                        color: stem.level > 0.01 ? bars.host.rampAt(stem.level) : bars.host.unlitColor
                    }

                    GradientStop {
                        position: 1
                        color: stem.level > 0.01 ? Util.alpha(bars.host.rampAt(stem.level * 0.3), 0.7) : bars.host.unlitColor
                    }

                }

                // The crest, not a full-height core: at 28px tall a
                // stripe down the whole stem just bleaches it, while a
                // bright cap draws the spectrum's outline and leaves
                // the body free to carry the ramp.
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    visible: stem.level > 0.03 && parent.height > Style.space(4)
                    width: parent.width
                    height: Math.max(1, Style.space(2))
                    radius: height / 2
                    color: bars.host.coreAt(stem.level)
                }

            }

        }

    }

}
