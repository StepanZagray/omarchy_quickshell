// MirrorForm — one of Ui/SoundVisualizer's forms, picked by its `variant`.
// Owns only this form's drawing; data, smoothing, columns and the colour
// ramp stay on the visualizer, reached through `host`.
//
// mirror — the same stems fanned about a centre axis. Reads as a waveform
// envelope rather than a bar chart, and the axis gives the strip a spine
// when everything is quiet.
import QtQuick
import qs.Commons

Item {
    id: mirror

    // The SoundVisualizer this form paints for: levels, geometry, ramp.
    property Item host: null

    anchors.fill: parent

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Math.max(1, Style.space(1))
        color: mirror.host.grooveColor
    }

    // Per-stem light, drawn under the stems: one blurred copy of
    // the stems per pass in mirror.host.stemGlowPasses, stacked. See that
    // property for why a single pass cannot look like light.
    //
    // The source is the EXACT stem silhouette and never a grown one,
    // for the same reason: growing the source only adds an opaque
    // plateau before the ramp even starts.
    Repeater {
        model: mirror.host.stemGlow > 0.001 && mirror.host.available ? mirror.host.stemGlowPasses : []

        StemLight {
            required property var modelData

            anchors.fill: parent
            host: mirror.host
            reach: mirror.host.stemGlowReach * modelData.reach
            alphaGain: modelData.gain
            hot: modelData.hot
            opacity: mirror.host.stemGlow * modelData.weight
        }

    }

    Repeater {
        model: mirror.host.columnCount

        Item {
            id: fan

            required property int index
            readonly property real level: mirror.host.levelAt(fan.index)
            readonly property real half: Math.max(Style.space(1), Math.round(mirror.host.height * 0.5 * (mirror.host.floorFraction + (1 - mirror.host.floorFraction) * fan.level)))

            x: mirror.host.columnX(fan.index)
            width: mirror.host.columnW(fan.index)
            height: parent.height

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: fan.half * 2
                radius: Math.min(width, height) / 2
                visible: mirror.host.available
                color: fan.level > 0.01 ? mirror.host.rampAt(fan.level) : mirror.host.unlitColor

                // Brightest along the axis and falling off to both
                // rims, so the spine stays the hottest line on screen.
                Rectangle {
                    anchors.centerIn: parent
                    visible: fan.level > 0.04 && parent.width > 2
                    width: Math.max(1, Math.round(parent.width * 0.44))
                    height: Math.max(1, parent.height - Style.space(2))
                    radius: width / 2

                    gradient: Gradient {
                        orientation: Gradient.Vertical

                        GradientStop {
                            position: 0
                            color: Util.alpha(mirror.host.coreAt(fan.level), 0.15)
                        }

                        GradientStop {
                            position: 0.5
                            color: mirror.host.coreAt(fan.level)
                        }

                        GradientStop {
                            position: 1
                            color: Util.alpha(mirror.host.coreAt(fan.level), 0.15)
                        }

                    }

                }

            }

        }

    }

}
