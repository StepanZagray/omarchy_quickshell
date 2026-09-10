// Sound visualizer candidates for the media panel's control column.
//
//   DESIGN_LAB_PAGE=sound-visualizer bin/omarchy-design-lab
//   tools/design-lab/render-headless.sh -p sound-visualizer -o /tmp/vis.png -W 1720 -H 1600
//
// DESIGN_LAB_VARIANT accepts hyphen-separated tokens, in any order:
//   "frozen"  stop the driver on a fixed phase, so a capture is reproducible
//   "quiet"   run the driver at a whisper
//   "paused"  park every live sample in the settled state
//
// ADOPTED: "03 ladder", now shipping in plugins/services/media/BarWidget.qml
// between the artist line and the transport row. The other five stay on the
// sheet as the comparison this page exists to preserve — they cost nothing and
// the next change to the strip gets judged against them.
//
// The strip sits in a column that is 288px wide with about 47px of slack, so
// every sample here is drawn at the real width and the real height it gets in
// the panel — a visualizer judged at 600x120 and shipped at 288x32 is a
// different design.
//
// LAYOUT: rows are the candidate forms, columns are what the audio is doing.
// Only the first column runs live; the rest are frozen frames, which is both
// cheaper (one 60fps clock per row instead of six) and what makes a headless
// capture worth diffing. The panel mock-ups underneath are the decisive view:
// a form that wins on a bare strip can still fight the transport buttons.
//
// DATA: production feeds the strip Ui/SpectrumBands, a real FFT of the
// default sink (bin/omarchy-spectrum), so every column there is a measured
// frequency band. The lab cannot capture audio headlessly, so it drives
// Ui/PeakBands instead — production's fallback source, which synthesises a
// plausible band shape from one synthetic peak. Column heights here are for
// judging the FORM, not the measurement; the smoothing, ramp and geometry are
// exactly what ships.
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../fx"

Item {
    id: page

    readonly property string pageTitle: "sound visualizer · media panel"
    property string capturePreset: ""

    readonly property var presetTokens: page.capturePreset.length > 0 ? page.capturePreset.split("-") : []
    readonly property bool frozen: page.presetTokens.indexOf("frozen") >= 0

    property bool playing: page.presetTokens.indexOf("paused") < 0
    property real drive: page.presetTokens.indexOf("quiet") >= 0 ? 0.12 : 0.45

    // The real strip. plugins/services/media/BarWidget.qml gives the panel
    // 448x144 of content with a 144px cover and 16px of row spacing, so the
    // detail column — and therefore this — is 288 wide.
    readonly property real stripWidth: Style.space(288)
    // 36: the ladder's cell pitch is 4, so this is nine upright rows, or
    // four per side when mirrored. Every sample and the panel mocks read
    // this, so the sheet cannot drift from what the panel ships.
    readonly property real stripHeight: Style.space(36)

    // `mirror`, `grid`, `peak` are the ladder's options; other forms ignore
    // them. The first entry is what the media panel ships today.
    readonly property var forms: [
        { "id": "mirror", "marker": "02", "name": "mirror", "blurb": "fanned about a centre axis · ADOPTED" },
        { "id": "ladder", "marker": "00", "name": "ladder · mirrored", "blurb": "segments from the centre, no grid, no caps", "mirror": true, "grid": false, "peak": false },
        { "id": "needles", "marker": "07", "name": "needles", "blurb": "hairline comb · ink weight by level" },
        { "id": "beads", "marker": "08", "name": "beads", "blurb": "discs on the axis · diameter by level" },
        { "id": "wave", "marker": "09", "name": "wave", "blurb": "mirrored envelope · lit spine" },
        { "id": "steps", "marker": "10", "name": "steps", "blurb": "stepped silhouette · flat fill · crisp outline" },
        { "id": "bars", "marker": "01", "name": "bars", "blurb": "stems on a groove baseline" },
        { "id": "ladder", "marker": "03", "name": "ladder", "blurb": "LED segments · peak caps · grid" },
        { "id": "dots", "marker": "04", "name": "dots", "blurb": "dot matrix · fixed silhouette" },
        { "id": "ribbon", "marker": "05", "name": "ribbon", "blurb": "filled curve · no column edges" },
        { "id": "scope", "marker": "06", "name": "scope", "blurb": "stroked outline · quietest" }
    ]

    // Column 0 is live; the rest are frames the driver produced at a fixed
    // phase, so they settle and their clocks stop.
    //
    // `peak` is a PwNodePeakMonitor reading, NOT an abstract 0..1 loudness:
    // PeakBands applies the perceptual lift itself, so feeding it a tidy 1.0
    // here would preview a strip permanently pegged at the top of its scale.
    // Ordinary music reports somewhere around 0.2-0.45; a quiet passage is
    // well under 0.1. These are the numbers production will actually see.
    readonly property var scenes: [
        { "id": "live", "label": "playing · live", "live": true },
        { "id": "loud", "label": "loud · peak 0.45", "gain": 0.45 },
        { "id": "quiet", "label": "quiet · peak 0.06", "gain": 0.06 },
        { "id": "rest", "label": "paused · settled", "gain": 0 },
        { "id": "none", "label": "no media", "gain": -1 }
    ]

    // Fires the strip to full scale and lets it go, over and over. A band at
    // exactly 1.0 is the case that used to lose its peak cap for the whole
    // hold, and it is unreachable from any steady level, so it gets its own
    // driven sample rather than a column in the matrix.
    property bool pegged: false
    readonly property var transientFrame: {
        var out = [];
        for (var i = 0; i < 26; i++) out.push(page.pegged ? 1 : 0.12);
        return out;
    }

    readonly property real cellWidth: page.stripWidth + Style.space(22)
    readonly property real cellHeight: Style.space(74)
    readonly property real labelWidth: Style.space(150)

    implicitWidth: Style.space(40) + page.labelWidth + page.scenes.length * page.cellWidth
    implicitHeight: sheet.y + sheet.height + Style.space(32)

    // The lab drives production's FALLBACK band source, Ui/PeakBands, fed a
    // synthetic envelope with a kick in it so transients are visible. The
    // live source (Ui/SpectrumBands) needs a PipeWire sink to listen to,
    // which a headless capture does not have.
    PeakBands {
        id: bandSource

        bandCount: 26
        // Driven exactly the way BarWidget drives it — `level` in, `bands`
        // out, its own clock advancing the shape. The live column below reads
        // `bands`, not frameAt(), so this page exercises the production path
        // rather than a parallel one that could quietly diverge from it.
        level: driver.peak
        running: !page.frozen && !Style.reducedMotion
    }

    QtObject {
        id: driver

        // Fixed start so "frozen" and the still frames below always land on
        // the same audio, and a headless capture is diffable.
        property real phase: 4.7
        // Stand-in for PwNodePeakMonitor.peak: a slow swell with a kick on
        // top, which is roughly what the monitor reports on real music.
        readonly property real peak: page.playing ? Math.min(1, page.drive * (0.2 + 0.42 * Math.abs(Math.sin(driver.phase * 1.15)) + 0.38 * Math.pow(Math.max(0, Math.sin(driver.phase * 2.35)), 6))) : 0
        readonly property var live: bandSource.running ? bandSource.bands : bandSource.frameAt(driver.phase, driver.peak)
    }

    Timer {
        interval: 33
        repeat: true
        running: !page.frozen && !Style.reducedMotion
        onTriggered: driver.phase += 0.033
    }

    // Runs even under "frozen": the cap is a function of history, not of the
    // driver phase, so a still capture has to have been through a peg.
    Timer {
        interval: 1200
        repeat: true
        running: !Style.reducedMotion
        onTriggered: page.pegged = !page.pegged
    }

    // One sample: the strip at production size on the panel's own background,
    // so a form is never judged against a colour it will not sit on.
    component Sample: Item {
        id: sample

        property string form: "bars"
        property var spec: ({})
        property var levels: []
        property bool active: true
        property bool available: true
        property string caption: ""

        width: page.cellWidth
        height: page.cellHeight

        Rectangle {
            id: bed

            anchors.horizontalCenter: parent.horizontalCenter
            y: Style.space(10)
            width: page.stripWidth + Style.space(16)
            height: page.stripHeight + Style.space(12)
            radius: Style.space(6)
            color: Color.panels.background
        }

        SoundVisualizer {
            anchors.centerIn: bed
            width: page.stripWidth
            height: page.stripHeight
            variant: sample.form
            ladderMirror: sample.spec.mirror === true
            ladderGrid: sample.spec.grid !== false
            peakHold: sample.spec.peak !== false && sample.form === "ladder"
            levels: sample.levels
            active: sample.active
            available: sample.available
            foreground: Color.panels.text
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: bed.bottom
            anchors.topMargin: Style.space(8)
            visible: sample.caption.length > 0
            text: sample.caption
            color: Style.tertiaryText(Color.foreground)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
        }

    }

    // The media panel at its real geometry, with the candidate in the slot it
    // would actually occupy. Everything here mirrors
    // plugins/services/media/BarWidget.qml: a 448x144 content box, a 144px
    // cover flush left, 16px between the cover and the detail column, and a
    // 36px transport row pinned to the bottom.
    component PanelSample: Item {
        id: panel

        property string form: "bars"
        property var spec: ({})
        property string caption: ""

        width: Style.space(452)
        height: surface.height + Style.space(34)

        SquircleClipHost {
            id: surface

            width: Style.space(442)
            height: Style.space(8) + Style.space(144) + Style.space(16)
            radius: Style.frameCornerRadius
            power: 4

            Rectangle {
                anchors.fill: parent
                color: Color.panels.background
            }

            SquircleClipHost {
                id: cover

                x: -Style.space(2)
                y: Style.space(8)
                width: Style.space(144)
                height: Style.space(144)
                radius: Style.contentCornerRadius
                power: 4

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: "#2b3a4a"
                        }

                        GradientStop {
                            position: 1
                            color: "#6d4a63"
                        }

                    }

                }

                Text {
                    anchors.centerIn: parent
                    text: ""
                    color: Util.alpha("#ffffff", 0.5)
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Style.space(42)
                }

            }

            // Structurally identical to mediaDetails in
            // plugins/services/media/BarWidget.qml — the same ColumnLayout,
            // spacing, Layout attachments and margins, not a lookalike built
            // from anchors. That is the point: the strip has to fit a fixed
            // 144px column next to a square cover, and this page is where a
            // regression in that fit shows up.
            ColumnLayout {
                id: details

                x: cover.x + cover.width + Style.space(16)
                y: cover.y
                width: Style.space(288)
                height: cover.height
                spacing: Style.space(6)

                Text {
                    Layout.fillWidth: true
                    text: "Long Season"
                    color: Color.panels.text
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.WordWrap
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Style.space(20)
                    font.letterSpacing: 1
                    font.weight: Font.Medium
                }

                Text {
                    Layout.fillWidth: true
                    text: "Fishmans"
                    color: Style.secondaryText(Color.panels.text)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Style.space(13)
                    font.letterSpacing: 1.5
                }

                Item {
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                }

                SoundVisualizer {
                    variant: panel.form
                    ladderMirror: panel.spec.mirror === true
                    ladderGrid: panel.spec.grid !== false
                    peakHold: panel.spec.peak !== false && panel.form === "ladder"
                    Layout.fillWidth: true
                    Layout.preferredHeight: page.stripHeight
                    Layout.minimumHeight: Style.space(14)
                    Layout.maximumHeight: page.stripHeight
                    Layout.bottomMargin: Style.space(2)
                    foreground: Color.panels.text
                    levels: driver.live
                    active: page.playing
                }

                Row {
                    Layout.alignment: Qt.AlignLeft | Qt.AlignBottom
                    spacing: Style.space(8)

                    Button {
                        iconText: "\uf048"
                        fontFamily: "JetBrainsMono Nerd Font"
                        foreground: Color.panels.text
                        implicitHeight: Style.space(36)
                        implicitWidth: implicitHeight + Style.space(4)
                    }

                    Button {
                        iconText: page.playing ? "\uf04c" : "\uf04b"
                        fontFamily: "JetBrainsMono Nerd Font"
                        foreground: Color.panels.text
                        implicitHeight: Style.space(36)
                        implicitWidth: implicitHeight + Style.space(12)
                    }

                    Button {
                        iconText: "\uf051"
                        fontFamily: "JetBrainsMono Nerd Font"
                        foreground: Color.panels.text
                        implicitHeight: Style.space(36)
                        implicitWidth: implicitHeight + Style.space(4)
                    }

                }

            }

        }

        Text {
            anchors.top: surface.bottom
            anchors.topMargin: Style.space(12)
            text: panel.caption
            color: Style.tertiaryText(Color.foreground)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
        }

    }

    Column {
        id: sheet

        anchors.horizontalCenter: parent.horizontalCenter
        y: Style.space(28)
        spacing: Style.spacing.panelGap

        Text {
            text: "Sound visualizer · media panel strip · 288 × 36"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.heading
        }

        // Persistent scene headers, so a choice can be named out loud.
        Row {
            x: page.labelWidth

            Repeater {
                model: page.scenes

                Item {
                    required property var modelData

                    width: page.cellWidth
                    height: Style.space(30)

                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: Style.secondaryText(Color.foreground)
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                    }

                }

            }

        }

        Repeater {
            model: page.forms

            Row {
                required property var modelData

                Item {
                    width: page.labelWidth
                    height: page.cellHeight

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        anchors.rightMargin: Style.space(18)
                        spacing: Style.space(2)

                        Text {
                            anchors.right: parent.right
                            text: modelData.marker + "  ·  " + modelData.name.toUpperCase()
                            color: Color.foreground
                            font.family: Style.font.family
                            font.pixelSize: Style.font.body
                        }

                        Text {
                            anchors.right: parent.right
                            horizontalAlignment: Text.AlignRight
                            width: Style.space(126)
                            wrapMode: Text.WordWrap
                            text: modelData.blurb
                            color: Style.tertiaryText(Color.foreground)
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                        }

                    }

                }

                Repeater {
                    model: page.scenes

                    Sample {
                        required property var modelData

                        form: parent.modelData.id
                        spec: parent.modelData
                        available: modelData.gain !== -1
                        active: modelData.live ? page.playing : modelData.gain > 0
                        levels: modelData.live ? driver.live : bandSource.frameAt(4.7, Math.max(0, modelData.gain))
                    }

                }

            }

        }

        Text {
            text: "Top of scale · a pegged band releasing · the peak cap must survive it"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
        }

        Row {
            x: page.labelWidth

            Sample {
                form: "ladder"
                levels: page.transientFrame
                caption: "03 ladder · caps ride above the run"
            }

            Sample {
                form: "bars"
                levels: page.transientFrame
                caption: "01 bars · no caps, for comparison"
            }

        }

        Text {
            text: "In the media panel · real popup geometry, live"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
        }

        Grid {
            columns: 2
            spacing: Style.space(24)

            PanelSample { form: "mirror"; caption: "02 mirror · ADOPTED" }
            PanelSample { form: "ladder"; spec: page.forms[1]; caption: "00 ladder · mirrored" }
            PanelSample { form: "needles"; caption: "07 needles" }
            PanelSample { form: "beads"; caption: "08 beads" }
            PanelSample { form: "wave"; caption: "09 wave" }
            PanelSample { form: "steps"; caption: "10 steps" }
        }

        Row {
            spacing: Style.spacing.controlGap

            Button {
                text: page.playing ? "Pause" : "Play"
                focusable: true
                onClicked: page.playing = !page.playing
            }

            Button {
                text: page.drive > 0.3 ? "Quiet source" : "Loud source"
                focusable: true
                onClicked: page.drive = page.drive > 0.3 ? 0.12 : 0.45
            }

        }

    }

}
