// Design lab page: Ui/LevelMeter — the shell's one meter. `tube` is the
// adopted form; `ladder` and `spectrum` stay as the comparison the choice was
// made against, and as the regression surface for the next change to meter
// paint. Each is shown across every state a meter can be in, plus a live
// strip driven by a synthetic peak signal so a still capture still shows the
// attack/release asymmetry and the peak-hold mark.
//
//   DESIGN_LAB_PAGE=level-meter bin/omarchy-design-lab
//   tools/design-lab/render-headless.sh -p level-meter -s 3.0
import QtQuick
import qs.Commons
import qs.Ui

Item {
    id: page

    readonly property string pageTitle: "level meter variants"
    property string capturePreset: ""

    // A deterministic stand-in for PwNodePeakMonitor: a slow swell with a fast
    // transient riding on it. Pure function of `tick`, so a capture at a fixed
    // settle time reproduces — raise render-headless.sh's -s to move the beat.
    property int tick: 0
    readonly property real liveSignal: {
        var t = page.tick * 0.033;
        var swell = 0.26 + 0.16 * Math.sin(t * 1.1);
        var transient = Math.pow(Math.max(0, Math.sin(t * 5.3)), 12) * 0.34;
        return Math.max(0, Math.min(1, swell + transient));
    }

    implicitWidth: 1280
    implicitHeight: 860

    Timer {
        interval: 33
        repeat: true
        running: true
        onTriggered: page.tick++
    }

    component Caption: Text {
        color: Color.foreground
        opacity: 0.42
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1.5
    }

    // Every state that changes what a meter paints. A variant that only looks
    // good at 55% is not a design, so they are all on one row.
    component StateStrip: Row {
        id: strip

        required property string variant

        spacing: Style.space(14)

        Repeater {
            model: [
                {
                    "caption": "idle",
                    "value": 0,
                    "alarming": false,
                    "muted": false
                },
                {
                    "caption": "low · 18%",
                    "value": 0.18,
                    "alarming": false,
                    "muted": false
                },
                {
                    "caption": "mid · 55%",
                    "value": 0.55,
                    "alarming": false,
                    "muted": false
                },
                {
                    "caption": "hot · 94%",
                    "value": 0.94,
                    "alarming": false,
                    "muted": false
                },
                {
                    "caption": "alarming",
                    "value": 0.94,
                    "alarming": true,
                    "muted": false
                },
                {
                    "caption": "muted",
                    "value": 0.55,
                    "alarming": false,
                    "muted": true
                }
            ]

            Column {
                id: stateCell

                required property var modelData

                width: Style.space(168)
                spacing: Style.space(7)

                Item {
                    width: parent.width
                    height: Style.space(30)

                    LevelMeter {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        variant: strip.variant
                        value: stateCell.modelData.value
                        alarming: stateCell.modelData.alarming
                        opacity: stateCell.modelData.muted ? 0.35 : 1
                    }

                }

                Caption {
                    text: stateCell.modelData.caption
                    font.letterSpacing: 0
                }

            }

        }

    }

    component VariantCard: BorderSurface {
        id: card

        required property string variant
        required property string marker
        required property string description

        radius: Style.frameCornerRadius
        color: Color.panels.background
        borderSpec: Border.flat(Util.alpha(Color.foreground, 0.13), 1)

        Column {
            anchors.fill: parent
            anchors.margins: Style.space(16)
            spacing: Style.space(10)

            Text {
                width: parent.width
                text: card.marker + "  " + card.variant.toUpperCase()
                color: Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.subtitle
                font.weight: Font.DemiBold
                font.letterSpacing: 1.3
            }

            Text {
                width: parent.width
                text: card.description
                color: Color.foreground
                opacity: 0.55
                wrapMode: Text.Wrap
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                lineHeight: 1.1
            }

            Caption {
                text: "STATE MATRIX  ·  STATIC RATIO"
            }

            StateStrip {
                variant: card.variant
            }

            Caption {
                text: "LIVE  ·  INPUT PEAK + PEAK HOLD"
            }

            Item {
                width: parent.width
                height: Style.space(30)

                LevelMeter {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    variant: card.variant
                    live: true
                    value: page.liveSignal
                }

            }

        }

    }

    Column {
        anchors.fill: parent
        anchors.margins: Style.space(20)
        spacing: Style.space(12)

        Row {
            width: parent.width
            height: Style.space(28)

            Text {
                width: parent.width / 2
                text: "DESIGN LAB / LEVEL METER"
                color: Color.foreground
                opacity: 0.78
                font.family: Style.font.family
                font.pixelSize: Style.font.title
                font.letterSpacing: 2.5
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                width: parent.width / 2
                text: "Ui/LevelMeter · ACCENT RAMP + LIT CORE · NO HALO · LIVE THEME"
                color: Color.foreground
                opacity: 0.42
                horizontalAlignment: Text.AlignRight
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: 1.4
                anchors.verticalCenter: parent.verticalCenter
            }

        }

        VariantCard {
            width: parent.width
            height: Style.space(246)
            marker: "01  ·  ADOPTED"
            variant: "tube"
            description: "One continuous capsule run — fully rounded at both ends on a plain radius, not a squircle — carrying the accent ramp with a brighter core along its axis. No halo: a meter reports, it is never the selected thing."
        }

        VariantCard {
            width: parent.width
            height: Style.space(246)
            marker: "02"
            variant: "ladder"
            description: "Discrete cells with a lit core and a decaying peak-hold tick. Countable, and the closest form to the shell's binary-section glitch language. Kept as a comparison, not in use."
        }

        VariantCard {
            width: parent.width
            height: Style.space(258)
            marker: "03"
            variant: "spectrum"
            description: "A scrolling strip chart of the last few seconds. Kinetic for a live source, but it degenerates to a uniform wall for any static ratio — see the state matrix. Kept as a comparison, not in use."
        }

    }

}
