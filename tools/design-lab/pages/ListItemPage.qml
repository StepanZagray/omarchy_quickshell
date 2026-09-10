// Design lab page: the production Ui/ListItem — the "signal rail" treatment
// picked in round 2 — rendered with the real shell theme and cursor contract.
// Selection charges a vertical IndicatorLine (the bar underline's glitch
// reveal) whose energy bleeds into the row.
//
// Selected with DESIGN_LAB_PAGE=list-item (the default page).
import QtQuick
import qs.Commons
import qs.Ui

Item {
    id: page

    // Every page publishes the canvas it wants; shell.qml sizes the window
    // from whichever page is loaded.
    readonly property string pageTitle: "list item variants"
    // Injected by shell.qml from DESIGN_LAB_VARIANT.
    property string capturePreset: ""
    property int cursorIndex: capturePreset === "cursor-top" ? 0
        : (capturePreset === "cursor-bottom" ? 2 : 1)
    property bool cursorActive: true
    property int liveSelectedIndex: 0

    // Capture preset for the rail's construction beat: move the live
    // selection at a known instant so render-headless.sh can catch the
    // IndicatorLine mid-glitch (e.g. -v glitch-beat -s 1.27).
    Timer {
        interval: 1200
        running: page.capturePreset === "glitch-beat"
        onTriggered: page.liveSelectedIndex = 1
    }

    implicitWidth: 1280
    implicitHeight: 720

    component PreviewRow: ListItem {
        id: previewRow

        property string label: "Wired Network"
        property string detail: ""
        property string glyph: "󰤨"
        readonly property int prototypeMotionDuration: Style.reducedMotion
            ? 0 : Math.round(Style.animationDuration * 0.55)

        height: previewRow.rowHeight

        icon: Text {
            text: previewRow.glyph
            color: previewRow.contentColor
            font.family: Style.font.family
            font.pixelSize: previewRow.iconFontSize
            anchors.centerIn: parent
        }

        content: Column {
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)

            Text {
                width: parent.width
                text: previewRow.label
                color: previewRow.contentColor
                elide: Text.ElideRight
                font.family: Style.font.family
                font.pixelSize: previewRow.labelFontSize
            }

            Text {
                width: parent.width
                text: previewRow.detail
                visible: previewRow.detail.length > 0
                color: previewRow.contentColor
                opacity: 0.58
                elide: Text.ElideRight
                font.family: Style.font.family
                font.pixelSize: previewRow.detailFontSize
            }
        }

        endIcon: Text {
            text: previewRow.current ? "›" : ""
            color: previewRow.contentColor
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            width: Style.space(10)
            horizontalAlignment: Text.AlignHCenter
            anchors.centerIn: parent
        }
    }

    component VariantCard: BorderSurface {
        id: card

        required property string rowSize
        required property string marker
        required property string titleText
        required property string description

        radius: Style.frameCornerRadius
        color: Color.panels.background
        borderSpec: Border.flat(Util.alpha(Color.foreground, 0.13), 1)
        clip: true

        Column {
            id: cardContent

            anchors.fill: parent
            anchors.margins: Style.space(12)
            spacing: Style.space(5)

            Row {
                width: parent.width
                height: Style.space(22)

                Text {
                    width: parent.width
                    text: card.marker + "  " + card.titleText.toUpperCase()
                    color: Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.subtitle
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.3
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                width: parent.width
                height: Style.space(28)
                text: card.description
                color: Color.foreground
                opacity: 0.55
                wrapMode: Text.Wrap
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                lineHeight: 1.1
            }

            Text {
                text: "STATE MATRIX"
                color: Color.foreground
                opacity: 0.42
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: 1.5
            }

            Repeater {
                model: [{
                    "label": "Rest",
                    "cursor": false,
                    "current": false
                }, {
                    "label": "Cursor / hover",
                    "cursor": true,
                    "current": false
                }, {
                    "label": "Selected / active",
                    "cursor": false,
                    "current": true
                }, {
                    "label": "Cursor on selected",
                    "cursor": true,
                    "current": true
                }]

                delegate: PreviewRow {
                    required property var modelData

                    width: cardContent.width
                    size: card.rowSize
                    hasCursor: modelData.cursor
                    current: modelData.current
                    label: modelData.label
                    detail: modelData.current ? "connected" : ""
                }
            }

            Text {
                text: "GRID CELLS"
                color: Color.foreground
                opacity: 0.42
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: 1.5
            }

            Row {
                spacing: Style.space(4)

                Repeater {
                    model: ["·", "↗", "◆", "◎"]

                    delegate: ListItem {
                        id: gridCell

                        required property string modelData
                        required property int index

                        width: Style.space(36)
                        height: Style.space(36)
                        hasCursor: index === 1 || index === 3
                        current: index === 2 || index === 3
                        // Square cell: the glyph centres across the whole
                        // cell rather than sitting in the content band.
                        contentX: 0
                        contentWidth: width

                        content: Text {
                            text: gridCell.modelData
                            color: gridCell.contentColor
                            anchors.centerIn: parent
                            font.family: Style.font.family
                            font.pixelSize: Style.font.title
                        }
                    }
                }
            }

            Text {
                text: "LIVE / CLICK OR ⏎ SELECTS · HOVER OR J·K MOVES"
                color: Color.foreground
                opacity: 0.42
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: 1.5
            }

            Repeater {
                id: liveList

                model: [{
                    "label": "Home Wi-Fi",
                    "glyph": "󰤨"
                }, {
                    "label": "Office 5G",
                    "glyph": "󰤥"
                }, {
                    "label": "Cafe Guest",
                    "glyph": "󰤢"
                }]

                delegate: PreviewRow {
                    id: liveRow

                    required property var modelData
                    required property int index

                    width: cardContent.width
                    size: card.rowSize
                    hasCursor: page.cursorActive && page.cursorIndex === liveRow.index
                    current: page.liveSelectedIndex === liveRow.index
                    label: liveRow.modelData.label
                    glyph: liveRow.modelData.glyph

                    MouseArea {
                        z: 3
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: {
                            if (containsMouse) {
                                page.cursorActive = true;
                                page.cursorIndex = liveRow.index;
                            }
                        }
                        onClicked: page.liveSelectedIndex = liveRow.index
                    }
                }
            }
        }
    }

    Item {
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
                page.cursorActive = true;
                page.cursorIndex = Math.min(page.cursorIndex + 1, 2);
                event.accepted = true;
            } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
                page.cursorActive = true;
                page.cursorIndex = Math.max(page.cursorIndex - 1, 0);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                page.liveSelectedIndex = page.cursorIndex;
                event.accepted = true;
            }
        }

        Column {
            anchors.fill: parent
            anchors.margins: Style.space(20)
            spacing: Style.space(10)

            Row {
                width: parent.width
                height: Style.space(28)

                Text {
                    width: parent.width / 2
                    text: "DESIGN LAB / LIST ITEM REDESIGN"
                    color: Color.foreground
                    opacity: 0.78
                    font.family: Style.font.family
                    font.pixelSize: Style.font.title
                    font.letterSpacing: 2.5
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    width: parent.width / 2
                    text: "PRODUCTION Ui/ListItem · SIGNAL RAIL · LIVE THEME"
                    color: Color.foreground
                    opacity: 0.42
                    horizontalAlignment: Text.AlignRight
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.letterSpacing: 1.4
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                id: comparison

                width: parent.width
                height: Style.space(520)
                spacing: Style.space(10)

                VariantCard {
                    width: (comparison.width - comparison.spacing) / 2
                    height: comparison.height
                    rowSize: "compact"
                    marker: "01"
                    titleText: "Compact — bar panels"
                    description: "The dense row: audio, network, bluetooth, tailscale, monitor, clipboard, dropdowns. Indicator, icon slot, content slot, end-icon slot."
                }

                VariantCard {
                    width: (comparison.width - comparison.spacing) / 2
                    height: comparison.height
                    rowSize: "large"
                    marker: "02"
                    titleText: "Large — launcher & menu"
                    description: "Same four bands and the same rail, scaled up: taller row, wider icon column, heading-size label."
                }
            }

            BorderSurface {
                width: parent.width
                height: Style.space(92)
                radius: Style.frameCornerRadius
                color: Color.panels.background
                borderSpec: Border.flat(Util.alpha(Color.foreground, 0.13), 1)

                Row {
                    anchors.fill: parent
                    anchors.margins: Style.space(12)
                    spacing: Style.space(16)

                    Column {
                        width: Style.space(142)
                        spacing: Style.space(4)

                        Text {
                            text: "SHARED KIT"
                            color: Color.foreground
                            opacity: 0.6
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                            font.letterSpacing: 1.5
                        }

                        Text {
                            width: parent.width
                            text: "Context check for the shell's existing interaction language."
                            color: Color.foreground
                            opacity: 0.4
                            wrapMode: Text.Wrap
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                        }
                    }

                    Column {
                        spacing: Style.space(5)

                        Text {
                            text: "BUTTONS"
                            color: Color.foreground
                            opacity: 0.42
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                            font.letterSpacing: 1.5
                        }

                        Row {
                            spacing: Style.space(8)

                            Button { text: "Rest" }
                            Button { text: "Selected"; selected: true }
                            Button { text: "Cursor"; hasCursor: true }
                        }
                    }

                    Column {
                        spacing: Style.space(5)

                        Text {
                            text: "INTERACTIVE CONTAINER"
                            color: Color.foreground
                            opacity: 0.42
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                            font.letterSpacing: 1.5
                        }

                        InteractiveContainer {
                            width: Style.space(188)
                            height: Style.space(36)

                            Text {
                                text: "hover me"
                                color: Color.foreground
                                opacity: 0.62
                                anchors.centerIn: parent
                                font.family: Style.font.family
                                font.pixelSize: Style.font.bodySmall
                            }
                        }
                    }
                }
            }
        }
    }
}
