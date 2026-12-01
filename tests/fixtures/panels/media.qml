// The artwork glow's permanent comparison and state gallery.
//
//   tools/headless/render.sh -f tests/fixtures/panels/media.qml -o /tmp/media.png -W 1120 -H 1660
//
// FIXTURE_VARIANT takes hyphen-separated tokens: "probe" (the fixed sheet
// tests/media-glow-shape-test.sh measures), "changed" (swap covers after load)
// and "off" (hide every glow), the last two exercised by the same buttons the
// gallery offers. The fixture logs HEADLESS_TEST PASS once the requested pose
// has been applied; an unknown token fails it.
//
// Columns are the candidate emission models; rows are cover content chosen to
// separate a real glow from a coloured plate. `split` and `corner` are the
// decisive ones: light leaves a surface through the edge nearest it, so a
// cover that is teal on top and magenta below must throw teal upward and
// magenta downward, and a cover that is dark except for one lit corner must
// throw light out of that corner and nowhere else. A position-sampled ramp
// cannot do either.
//
// The synthetic covers use literal colours on purpose. They stand in for album
// art, which is content rather than chrome, and the shell's palette is nearly
// monochrome — judging a colour-bleeding effect against it would flatter every
// candidate equally.
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Ui
import qs.fx
import "plugins/services/media" as Media

ShellRoot {
    FloatingWindow {
        implicitWidth: page.implicitWidth
        implicitHeight: page.implicitHeight
        color: Color.background

        Item {
            id: page

            readonly property string capturePreset: Quickshell.env("FIXTURE_VARIANT") || ""
            property bool alternate: false
            property bool glowEnabled: true

            // Hyphen-separated tokens, in any order. "probe" swaps the
            // comparison gallery for the fixed sheet tests/media-glow-shape-test.sh
            // measures; "changed" swaps the covers; "off" hides every glow.
            readonly property var presetTokens: page.capturePreset.length > 0 ? page.capturePreset.split("-") : []
            readonly property bool probe: page.presetTokens.indexOf("probe") >= 0
            readonly property var knownTokens: ["probe", "changed", "off"]
            // The variant production actually gets — BarWidget sets no `variant`, so
            // this must equal ArtworkGlow's own default. The pixel test asserts the two
            // agree, because a probe sheet guarding a variant nobody ships is worthless.
            readonly property string productionVariant: "neon-tight"

            // The live comparison. `bloom` and `rim` stay in ArtworkGlow's tuning table
            // as earlier candidates but are off the sheet: the brief settled on the
            // backlight model, so the columns now spend their width separating the
            // three neon tunings from each other and from what they came from.
            readonly property var variants: [
                { "id": "neon-tight", "marker": "06 · shipped", "name": "neon tight", "blurb": "edge projection" },
                { "id": "ambient", "marker": "07", "name": "ambient", "blurb": "blurred copy · even halo" },
                { "id": "ambient-wide", "marker": "08", "name": "ambient wide", "blurb": "bigger, softer wash" },
                { "id": "ambient-drop", "marker": "09", "name": "ambient drop", "blurb": "coloured shadow, below" }
            ]
            readonly property var covers: [
                { "id": "photo-eye", "label": "photo · dark edges, lit middle" },
                { "id": "photo-totoro", "label": "photo · flat dark field" },
                { "id": "photo-cosmic", "label": "photo · colourful" },
                { "id": "photo-trees", "label": "photo · muted grey" },
                { "id": "album", "label": "typical cover" },
                { "id": "split", "label": "split · edge coherence" },
                { "id": "corner", "label": "one lit corner" },
                { "id": "dark", "label": "near-black · stays dark" },
                { "id": "deep", "label": "dark + saturated · keeps its hue" },
                { "id": "bright", "label": "bright cover · must carry" }
            ]

            readonly property real cellWidth: Style.space(216)
            readonly property real cellHeight: Style.space(212)
            anchors.fill: parent
            implicitWidth: page.probe ? Style.space(1040) : Style.space(180) + variants.length * cellWidth + Style.space(48)
            // Derived from the laid-out sheet, so adding a row cannot silently crop it.
            implicitHeight: page.probe ? Style.space(600) : sheet.y + sheet.height + Style.space(28)

            // Also load the production widget to catch integration/import failures.
            // The inert bar supplies typography without connecting to media services.
            Media.BarWidget {
                visible: false
                bar: QtObject {
                    property var shell: null
                    property bool vertical: false
                    property int barSize: Style.bar.sizeHorizontal
                    property string position: "top"
                    property string fontFamily: Style.font.family
                    property color barForeground: Color.foreground
                }
            }

            // Apply the capture tokens once the fixture has settled, so a still
            // capture shows the same state the buttons produce.
            Timer {
                interval: Math.max(1, Style.animationDuration)
                running: true
                onTriggered: {
                    var unknown = page.presetTokens.filter(function(token) {
                        return page.knownTokens.indexOf(token) < 0;
                    });
                    if (unknown.length) {
                        console.error("HEADLESS_TEST FAIL: " + page.capturePreset + " unknown token " + unknown.join(","));
                        return ;
                    }
                    if (page.presetTokens.indexOf("changed") >= 0)
                        page.alternate = !page.alternate;

                    if (page.presetTokens.indexOf("off") >= 0)
                        page.glowEnabled = false;

                    console.info("HEADLESS_TEST PASS");
                }
            }

            // A stand-in album cover. `kind` selects content that stresses a different
            // property of the glow; `alternate` gives every kind a second palette so
            // an artwork change is visible without a media player.
            component Cover: Item {
                id: cover

                property string kind: "album"
                property bool alternate: false
                property bool missing: false

                readonly property color hueA: cover.alternate ? "#1fb6a6" : "#e0483c"
                readonly property color hueB: cover.alternate ? "#8c3bd6" : "#f2a327"

                Rectangle {
                    anchors.fill: parent
                    color: cover.kind === "bright" ? "#f4efe6" : "#0b0c10"
                }
                // Real pictures, cropped square from the Omarchy wallpapers, because a
                // glow that only flatters flat swatches is not a glow for album art.
                Image {
                    anchors.fill: parent
                    visible: !cover.missing && cover.kind.indexOf("photo-") === 0
                    source: visible ? Qt.resolvedUrl("tests/fixtures/panels/covers/cover-" + cover.kind.slice(6) + ".jpg") : ""
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    mipmap: true
                }
                Rectangle {
                    anchors.fill: parent
                    visible: !cover.missing && cover.kind === "album"
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: cover.hueA }
                        GradientStop { position: 1; color: cover.hueB }
                    }
                }
                // Vertical halves, so a glow that respects the nearest edge paints the
                // top halo in the top colour and the bottom halo in the bottom one.
                Column {
                    anchors.fill: parent
                    visible: !cover.missing && cover.kind === "split"
                    Rectangle { width: parent.width; height: parent.height / 2; color: cover.alternate ? "#12c2c2" : "#1f7ae0" }
                    Rectangle { width: parent.width; height: parent.height / 2; color: cover.alternate ? "#e03fa0" : "#e8d43a" }
                }
                // One lit corner on an otherwise dark cover.
                Rectangle {
                    visible: !cover.missing && cover.kind === "corner"
                    width: parent.width * 0.42
                    height: parent.height * 0.42
                    x: cover.alternate ? parent.width - width : 0
                    y: 0
                    color: cover.alternate ? "#7ce8ff" : "#ffcc33"
                }
                // Near-black cover: a deep field with only a dim motif. Nothing in it
                // carries a hue anyone can see, so its halo is the one that has to come
                // out neutral rather than inventing a colour out of #0b0c10's ratio.
                Rectangle {
                    visible: !cover.missing && cover.kind === "dark"
                    anchors.centerIn: parent
                    width: parent.width * 0.5
                    height: width
                    radius: width / 2
                    color: cover.alternate ? "#2a1c3a" : "#28201a"
                }
                // Dark but saturated: the case the old brightness gate erased. Nothing
                // here is bright enough to read as lit, yet every part of it has a real
                // hue, so this halo has to arrive coloured — and, being a gradient,
                // coloured differently out of the left edge than out of the right.
                Rectangle {
                    anchors.fill: parent
                    visible: !cover.missing && cover.kind === "deep"
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: cover.alternate ? "#06251f" : "#3a0a18" }
                        GradientStop { position: 1; color: cover.alternate ? "#2a0836" : "#0d1440" }
                    }
                }
                // Bright cover: pale, low-chroma, the case where an over-saturated
                // model turns a cream sleeve into a coloured plate.
                Rectangle {
                    visible: !cover.missing && cover.kind === "bright"
                    anchors.fill: parent
                    anchors.margins: parent.width * 0.18
                    radius: width / 2
                    color: cover.alternate ? "#ffd9c2" : "#cfe4ff"
                }
                Text {
                    anchors.centerIn: parent
                    visible: cover.missing
                    text: "♪"
                    color: Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.display
                }
            }

            // The media panel's real geometry, which is most of why the glow reads as
            // a wash in the shell. plugins/services/media/BarWidget.qml gives the popup
            // 448x144 of content with padding top 8 / bottom 16 / left -2 / right -4,
            // and puts a 144x144 cover flush into the top-left of it. The panel clips
            // to its squircle, so three of the halo's four sides are cut away and only
            // the spill to the right survives — a contour you cannot see cannot read as
            // a contour. `room` reserves breathing space around the cover to show what
            // the same candidate looks like when the halo is allowed to close.
            component PanelSample: Item {
                id: panel

                property string variant: "bloom"
                property string kind: "album"
                property real room: 0
                property string caption: ""

                readonly property real artX: panel.room > 0 ? panel.room : -Style.space(2)
                readonly property real artY: panel.room > 0 ? panel.room : Style.space(8)
                readonly property real tailRoom: panel.room > 0 ? panel.room : Style.space(16)

                width: Style.space(452) + panel.room
                height: surface.height + Style.space(34)

                SquircleClipHost {
                    id: surface

                    width: Style.space(442) + panel.room
                    height: panel.artY + Style.space(144) + panel.tailRoom
                    radius: Style.frameCornerRadius
                    power: 4

                    Rectangle {
                        anchors.fill: parent
                        color: Color.panels.background
                    }
                    ArtworkGlow {
                        x: panelArt.x
                        y: panelArt.y
                        width: panelArt.width
                        height: panelArt.height
                        sourceItem: panelArt
                        variant: panel.variant
                        radius: panelArt.effectiveRadius
                        power: panelArt.power
                        visible: page.glowEnabled
                    }
                    SquircleClipHost {
                        id: panelArt

                        x: panel.artX
                        y: panel.artY
                        width: Style.space(144)
                        height: Style.space(144)
                        radius: Style.contentCornerRadius
                        power: 4

                        Cover {
                            anchors.fill: parent
                            kind: panel.kind
                            alternate: page.alternate
                        }
                    }
                    Column {
                        x: panelArt.x + panelArt.width + Style.space(16)
                        y: panelArt.y + Style.space(6)
                        spacing: Style.space(6)
                        Text {
                            text: page.alternate ? "Second Sight" : "Long Season"
                            color: Color.panels.text
                            font.family: Style.font.family
                            font.pixelSize: Style.font.heading
                        }
                        Text {
                            text: page.alternate ? "Another Artist" : "Fishmans"
                            color: Style.secondaryText(Color.panels.text)
                            font.family: Style.font.family
                            font.pixelSize: Style.font.body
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

            component Sample: Item {
                id: sample

                property string variant: page.productionVariant
                property string kind: "album"
                property bool legacyBlur: false
                property bool missing: false
                property real corner: Style.contentCornerRadius
                property real cornerPower: 4
                property real artWidth: Style.space(140)
                property real artHeight: Style.space(140)
                property real artTop: Style.space(26)
                property real progress: 1
                property string caption: ""

                width: page.cellWidth
                height: page.cellHeight

                // The pre-shader implementation, for reference only: a blurred, shrunk
                // copy of the cover, which rounds the silhouette off entirely.
                ShaderEffectSource {
                    id: oldSource
                    anchors.fill: art
                    anchors.margins: Style.space(16)
                    sourceItem: sample.legacyBlur ? art : null
                    live: sample.legacyBlur
                    visible: sample.legacyBlur && !sample.missing && page.glowEnabled
                }
                MultiEffect {
                    anchors.fill: oldSource
                    source: oldSource
                    visible: oldSource.visible
                    brightness: 0.4
                    autoPaddingEnabled: true
                    blurEnabled: true
                    blur: 1
                    blurMax: 64
                    blurMultiplier: 0
                    saturation: 3
                }
                ArtworkGlow {
                    anchors.fill: art
                    sourceItem: art
                    variant: sample.variant
                    radius: art.effectiveRadius
                    power: art.power
                    visible: !sample.legacyBlur && !sample.missing && page.glowEnabled
                    opacity: sample.progress
                }
                SquircleClipHost {
                    id: art
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: sample.artTop
                    width: sample.artWidth
                    height: sample.artHeight
                    radius: sample.corner
                    power: sample.cornerPower

                    Cover {
                        anchors.fill: parent
                        kind: sample.kind
                        alternate: page.alternate
                        missing: sample.missing
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: art.bottom
                    anchors.topMargin: Style.space(14)
                    visible: sample.caption !== ""
                    text: sample.caption
                    color: Style.tertiaryText(Color.foreground)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                }
            }

            // The regression sheet. Fixed geometry, fixed order, no variant column:
            // it measures the one configuration production ships, so the gallery above
            // it can grow rows without breaking a pixel test. Row-major order is the
            // contract tests/media-glow-shape-test.sh reads.
            component Probe: Sample {
                width: Style.space(240)
                height: Style.space(220)
                artWidth: Style.space(144)
                artHeight: Style.space(144)
                artTop: Style.space(32)
            }

            Column {
                visible: page.probe
                anchors.centerIn: parent
                spacing: 0

                Row {
                    Probe { legacyBlur: true }
                    Probe { }
                    Probe { progress: 0.5 }
                    Probe { missing: true }
                }
                Row {
                    Probe { corner: Style.space(60) }
                    Probe { corner: 0 }
                    Probe { artWidth: Style.space(192) }
                    Probe { corner: Style.space(60); cornerPower: 2 }
                }
            }

            Column {
                id: sheet

                visible: !page.probe
                anchors.horizontalCenter: parent.horizontalCenter
                y: Style.space(28)
                spacing: Style.spacing.panelGap

                Text {
                    text: "Media artwork · album-colour light"
                    color: Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.heading
                }

                // Persistent column headers, so a choice can be named out loud.
                Row {
                    x: Style.space(180)
                    Repeater {
                        model: page.variants
                        Item {
                            required property var modelData
                            width: page.cellWidth
                            height: Style.space(46)
                            Column {
                                anchors.centerIn: parent
                                spacing: Style.space(2)
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.marker + "  ·  " + modelData.name.toUpperCase()
                                    color: Color.foreground
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.body
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.blurb
                                    color: Style.tertiaryText(Color.foreground)
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.caption
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: page.covers
                    Row {
                        required property var modelData
                        Item {
                            width: Style.space(180)
                            height: page.cellHeight
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                anchors.rightMargin: Style.space(20)
                                horizontalAlignment: Text.AlignRight
                                width: Style.space(148)
                                wrapMode: Text.WordWrap
                                text: modelData.label
                                color: Style.secondaryText(Color.foreground)
                                font.family: Style.font.family
                                font.pixelSize: Style.font.caption
                            }
                        }
                        Repeater {
                            model: page.variants
                            Sample {
                                required property var modelData
                                variant: modelData.id
                                kind: parent.modelData.id
                            }
                        }
                    }
                }

                Text {
                    text: "In the media panel · real popup geometry"
                    color: Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                }
                Grid {
                    columns: 2
                    spacing: Style.space(24)
                    PanelSample { variant: "neon-tight"; kind: "photo-eye"; caption: "06 neon tight · shipped" }
                    PanelSample { variant: "ambient"; kind: "photo-eye"; caption: "07 ambient" }
                    PanelSample { variant: "neon-tight"; kind: "photo-cosmic"; caption: "06 neon tight · shipped" }
                    PanelSample { variant: "ambient"; kind: "photo-cosmic"; caption: "07 ambient" }
                    PanelSample { variant: "ambient-wide"; kind: "photo-cosmic"; caption: "08 ambient wide" }
                    PanelSample { variant: "ambient-drop"; kind: "photo-cosmic"; caption: "09 ambient drop" }
                }

                // Geometry and lifecycle states, shown on the same candidate so the
                // row compares situations rather than models.
                Text {
                    text: "Shape and state · neon tight"
                    color: Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                }
                Row {
                    x: Style.space(180)
                    Sample { kind: "album"; corner: Style.space(60); caption: "large squircle corners" }
                    Sample { kind: "album"; corner: 0; caption: "square corners" }
                    Sample { kind: "album"; artWidth: Style.space(196); caption: "wide artwork" }
                    Sample { kind: "album"; corner: Style.space(60); cornerPower: 2; caption: "corner power 2" }
                }
                Row {
                    x: Style.space(180)
                    Sample { kind: "album"; progress: 0.5; caption: "half transition" }
                    Sample { kind: "album"; missing: true; caption: "no artwork · no glow" }
                    Sample { kind: "album"; legacyBlur: true; caption: "pre-shader blurred copy" }
                    Item {
                        width: page.cellWidth
                        height: page.cellHeight
                        Column {
                            anchors.centerIn: parent
                            spacing: Style.spacing.controlGap
                            Button { id: changeArtwork; text: "Change artwork"; focusable: true; onClicked: page.alternate = !page.alternate }
                            Button { id: toggleGlow; text: page.glowEnabled ? "Hide glow" : "Show glow"; focusable: true; onClicked: page.glowEnabled = !page.glowEnabled }
                        }
                    }
                }
            }
        }
    }
}
