// Design lab: the media popup's composition — cover, title block, strip,
// transport — as layout candidates of one mock. The strip form is fixed
// (mirror, adopted); what varies is where the weight sits.
//
// Every candidate is drawn at the popup's real content box (448x144 with a
// 144px cover) and shown playing, paused and with no media, so a layout is
// judged on its empty state too, not only when the strip is busy.
//
// The mock mirrors plugins/services/media/BarWidget.qml structurally; once a
// candidate is adopted its ColumnLayout is ported there.
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../fx"

Item {
    id: page

    readonly property string pageTitle: "media panel · layout"
    property string capturePreset: ""
    readonly property var presetTokens: page.capturePreset.length > 0 ? page.capturePreset.split("-") : []
    readonly property bool frozen: page.presetTokens.indexOf("frozen") >= 0

    readonly property real coverSize: Style.space(144)
    readonly property real columnWidth: Style.space(288)
    readonly property real inset: Style.space(12)

    readonly property var layouts: [
        { "id": "current", "marker": "00", "name": "current", "blurb": "text top · strip mid · buttons bottom-left" },
        { "id": "inline", "marker": "A", "name": "inline", "blurb": "transport and strip share the bottom row" },
        { "id": "spread", "marker": "B", "name": "spread", "blurb": "transport spans the column · even rhythm" },
        { "id": "hero", "marker": "C", "name": "hero", "blurb": "transport trails the title · strip as footer" },
        { "id": "stage", "marker": "D", "name": "stage", "blurb": "centred transport · play leads" }
    ]

    readonly property var scenes: [
        { "id": "live", "label": "playing", "playing": true, "media": true },
        { "id": "paused", "label": "paused", "playing": false, "media": true },
        { "id": "none", "label": "no media", "playing": false, "media": false }
    ]

    PeakBands {
        id: bandSource
        bandCount: 26
        level: driver.peak
        running: !page.frozen && !Style.reducedMotion
    }

    QtObject {
        id: driver
        property real phase: 4.7
        readonly property real peak: Math.min(1, 0.45 * (0.2 + 0.42 * Math.abs(Math.sin(driver.phase * 1.15)) + 0.38 * Math.pow(Math.max(0, Math.sin(driver.phase * 2.35)), 6)))
    }

    Timer {
        interval: 33
        repeat: true
        running: !page.frozen && !Style.reducedMotion
        onTriggered: driver.phase += 0.033
    }

    component Transport: Row {
        id: transport
        property bool playing: true
        property bool media: true
        property real size: Style.space(36)
        property real playExtra: Style.space(12)
        property bool spread: false
        property real spreadWidth: 0
        spacing: transport.spread ? Math.max(Style.space(8), (transport.spreadWidth - prevB.width - playB.width - nextB.width) / 2) : Style.space(8)

        Button { id: prevB; iconText: ""; fontFamily: "JetBrainsMono Nerd Font"; foreground: Color.panels.text; enabled: transport.media; implicitHeight: transport.size; implicitWidth: implicitHeight + Style.space(4) }
        Button { id: playB; iconText: transport.playing ? "" : ""; fontFamily: "JetBrainsMono Nerd Font"; foreground: Color.panels.text; enabled: transport.media; implicitHeight: transport.size; implicitWidth: implicitHeight + transport.playExtra }
        Button { id: nextB; iconText: ""; fontFamily: "JetBrainsMono Nerd Font"; foreground: Color.panels.text; enabled: transport.media; implicitHeight: transport.size; implicitWidth: implicitHeight + Style.space(4) }
    }

    // The strip as the panel ships it: per-bar glow at half strength.
    component Strip: Item {
        id: strip
        property bool playing: true
        property bool media: true
        property real columnPitch: Style.space(9)
        implicitHeight: Style.space(36)
        SoundVisualizer {
            id: vis
            anchors.fill: parent
            variant: "mirror"
            // Per-bar light, at the strength the panel ships.
            stemGlow: strip.media ? 0.7 : 0
            columnPitch: strip.columnPitch
            foreground: Color.panels.text
            levels: bandSource.bands
            active: strip.playing
            available: strip.media
        }
    }

    component TitleBlock: ColumnLayout {
        property bool media: true
        spacing: Style.space(4)
        Text {
            Layout.fillWidth: true
            text: media ? "Long Season" : "Nothing playing"
            color: Color.panels.text
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: Style.space(20)
            font.letterSpacing: 0.5
            font.weight: Font.Medium
        }
        Text {
            Layout.fillWidth: true
            text: media ? "Fishmans" : "Start media in any MPRIS-capable app"
            color: Style.secondaryText(Color.panels.text)
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: Style.space(13)
            font.letterSpacing: 1
        }
    }

    component PanelMock: Item {
        id: mock
        property string layout: "current"
        property bool playing: true
        property bool media: true
        property string caption: ""

        readonly property bool legacy: mock.layout === "current"
        readonly property real padTop: mock.legacy ? Style.space(8) : page.inset
        readonly property real padBottom: mock.legacy ? Style.space(16) : page.inset
        readonly property real padX: mock.legacy ? Style.space(6) : page.inset

        width: surface.width + Style.space(10)
        height: surface.height + Style.space(30)

        SquircleClipHost {
            id: surface
            width: mock.padX * 2 + page.coverSize + Style.space(16) + page.columnWidth
            height: mock.padTop + page.coverSize + mock.padBottom
            radius: Style.frameCornerRadius
            power: 4

            Rectangle { anchors.fill: parent; color: Color.panels.background }

            ArtworkGlow {
                anchors.fill: cover
                sourceItem: cover
                radius: Style.contentCornerRadius
                power: 4
                visible: mock.media
                opacity: 0.5
            }

            SquircleClipHost {
                id: cover
                x: mock.padX
                y: mock.padTop
                width: page.coverSize
                height: page.coverSize
                radius: Style.contentCornerRadius
                power: 4
                Rectangle {
                    anchors.fill: parent
                    visible: mock.media
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#2b3a4a" }
                        GradientStop { position: 1; color: "#6d4a63" }
                    }
                }
                Rectangle { anchors.fill: parent; visible: !mock.media; color: Util.alpha(Color.panels.text, 0.08) }
                Text {
                    anchors.centerIn: parent
                    text: ""
                    color: mock.media ? Util.alpha("#ffffff", 0.5) : Style.tertiaryText(Color.panels.text)
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Style.space(42)
                }
            }

            Item {
                id: column
                x: cover.x + cover.width + Style.space(16)
                y: cover.y
                width: page.columnWidth
                height: cover.height

                // ---- 00 current: text, slack, strip, buttons bottom-left
                ColumnLayout {
                    anchors.fill: parent
                    visible: mock.layout === "current"
                    spacing: Style.space(6)
                    TitleBlock { Layout.fillWidth: true; media: mock.media; spacing: Style.space(6) }
                    Item { Layout.fillHeight: true }
                    Strip { Layout.fillWidth: true; Layout.preferredHeight: Style.space(44); Layout.bottomMargin: Style.space(2); playing: mock.playing; media: mock.media }
                    Transport { Layout.alignment: Qt.AlignLeft | Qt.AlignBottom; playing: mock.playing; media: mock.media }
                }

                // ---- A inline: bottom row = transport + strip side by side
                ColumnLayout {
                    anchors.fill: parent
                    visible: mock.layout === "inline"
                    spacing: 0
                    TitleBlock { Layout.fillWidth: true; media: mock.media }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Style.space(12)
                        Transport { playing: mock.playing; media: mock.media }
                        Strip { Layout.fillWidth: true; Layout.preferredHeight: Style.space(36); Layout.alignment: Qt.AlignVCenter; columnPitch: Style.space(8); playing: mock.playing; media: mock.media }
                    }
                }

                // ---- B spread: transport spans the column under a full strip
                ColumnLayout {
                    anchors.fill: parent
                    visible: mock.layout === "spread"
                    spacing: 0
                    TitleBlock { Layout.fillWidth: true; media: mock.media }
                    Item { Layout.fillHeight: true }
                    Strip { Layout.fillWidth: true; Layout.preferredHeight: Style.space(32); playing: mock.playing; media: mock.media }
                    Item { Layout.fillHeight: true }
                    Transport { Layout.fillWidth: true; spread: true; spreadWidth: column.width; playing: mock.playing; media: mock.media }
                }

                // ---- C hero: transport trails the title, strip is the footer
                ColumnLayout {
                    anchors.fill: parent
                    visible: mock.layout === "hero"
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Style.space(12)
                        TitleBlock { Layout.fillWidth: true; media: mock.media }
                        Transport { Layout.alignment: Qt.AlignTop; size: Style.space(30); playExtra: Style.space(8); playing: mock.playing; media: mock.media }
                    }
                    Item { Layout.fillHeight: true }
                    Strip { Layout.fillWidth: true; Layout.preferredHeight: Style.space(40); playing: mock.playing; media: mock.media }
                }

                // ---- D stage: centred transport, play leads
                ColumnLayout {
                    anchors.fill: parent
                    visible: mock.layout === "stage"
                    spacing: 0
                    TitleBlock { Layout.fillWidth: true; media: mock.media }
                    Item { Layout.fillHeight: true }
                    Strip { Layout.fillWidth: true; Layout.preferredHeight: Style.space(32); playing: mock.playing; media: mock.media }
                    Item { Layout.fillHeight: true }
                    Transport { Layout.alignment: Qt.AlignHCenter; playExtra: Style.space(24); playing: mock.playing; media: mock.media }
                }
            }
        }

        Text {
            anchors.top: surface.bottom
            anchors.topMargin: Style.space(8)
            text: mock.caption
            color: Style.tertiaryText(Color.foreground)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
        }
    }

    implicitWidth: sheet.width + Style.space(56)
    implicitHeight: sheet.y + sheet.height + Style.space(32)

    Column {
        id: sheet
        x: Style.space(28)
        y: Style.space(28)
        spacing: Style.space(20)

        Text {
            text: "Media panel · layout candidates · 448 × 144 content box"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
        }

        Repeater {
            model: page.layouts
            Column {
                required property var modelData
                spacing: Style.space(4)
                Text {
                    text: modelData.marker + "  ·  " + modelData.name.toUpperCase() + "   " + modelData.blurb
                    color: Style.secondaryText(Color.foreground)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.letterSpacing: Style.sectionHeaderSpacing
                }
                Row {
                    spacing: Style.space(16)
                    Repeater {
                        model: page.scenes
                        PanelMock {
                            required property var modelData
                            layout: parent.parent.modelData.id
                            playing: modelData.playing
                            media: modelData.media
                            caption: parent.parent.modelData.marker + " " + parent.parent.modelData.name + " · " + modelData.label
                        }
                    }
                }
            }
        }
    }
}
