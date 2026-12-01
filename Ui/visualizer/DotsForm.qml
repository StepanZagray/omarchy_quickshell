// DotsForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// dots — every cell drawn, lit ones ramped. The most typographic form:
// a fixed matrix that reads as texture from across the room and as data
// up close, and the one that changes silhouette least between silence and
// a chorus.
import QtQuick
import qs.Commons

Item {
    id: matrix

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent

    readonly property real dotPitch: Math.max(Style.space(4), Style.space(5))
    readonly property int rowCount: Math.max(3, Math.min(16, Math.floor(matrix.host.height / matrix.dotPitch)))
    readonly property real exactRow: matrix.host.height / Math.max(1, matrix.rowCount)
    readonly property real dotSize: Math.max(1, Math.min(Math.round(matrix.exactRow) - Math.max(1, Style.space(1)), Math.round(matrix.host.exactPitch) - matrix.host.gutter))

    Repeater {
        model: matrix.host.columnCount

        Item {
            id: dotColumn

            required property int index
            readonly property real level: matrix.host.levelAt(dotColumn.index)

            x: matrix.host.columnX(dotColumn.index)
            width: matrix.host.columnW(dotColumn.index)
            height: parent.height

            Repeater {
                model: matrix.rowCount

                Rectangle {
                    id: dot

                    required property int index
                    readonly property int fromBottom: matrix.rowCount - 1 - dot.index
                    readonly property real t: (dot.fromBottom + 0.5) / matrix.rowCount
                    readonly property bool lit: matrix.host.available && dot.fromBottom / matrix.rowCount < dotColumn.level - 0.0001

                    visible: matrix.host.available || dot.fromBottom === 0
                    width: matrix.dotSize
                    height: matrix.dotSize
                    radius: width / 2
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(matrix.exactRow * dot.index + (matrix.exactRow - height) / 2)
                    color: dot.lit ? matrix.host.rampAt(dot.t) : matrix.host.grooveColor
                    // The top lit dot of each column is the crest and
                    // takes the bright core, so the outline of the
                    // spectrum stays readable inside the texture.
                    opacity: dot.lit ? 1 : 0.7

                    Rectangle {
                        anchors.centerIn: parent
                        visible: dot.lit && dot.fromBottom + 1 >= dotColumn.level * matrix.rowCount - 1 && parent.width > 3
                        width: Math.max(1, Math.round(parent.width * 0.5))
                        height: width
                        radius: width / 2
                        color: matrix.host.coreAt(dot.t)
                    }

                }

            }

        }

    }

}
