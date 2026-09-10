// Three durable directions for the keyboard-language panel. Every option uses
// the production Ui/ListItem geometry and state vocabulary; the old boxed
// language-code hero is intentionally absent.
import QtQuick
import qs.Commons
import qs.Ui

Item {
    id: page

    readonly property string pageTitle: "keyboard language panel"
    property string capturePreset: ""
    property int cursorIndex: capturePreset === "cursor-last" ? 2 : 1

    implicitWidth: 1280
    implicitHeight: 720

    component LanguageRow: ListItem {
        id: languageRow

        required property string code
        required property string label

        width: parent ? parent.width : implicitWidth
        size: "compact"
        foreground: Color.panels.text
        accent1: Color.accent1
        accent2: Color.accent2

        icon: Text {
            anchors.centerIn: parent
            text: languageRow.code
            color: languageRow.contentColor
            font.family: Style.font.family
            font.pixelSize: languageRow.detailFontSize
            font.bold: true
            font.letterSpacing: Style.spaceReal(0.5)
        }

        content: Text {
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            text: languageRow.label
            color: languageRow.contentColor
            elide: Text.ElideRight
            font.family: Style.font.family
            font.pixelSize: languageRow.labelFontSize
        }

        endIconVisible: languageRow.current
        endIcon: Text {
            width: Style.space(42)
            anchors.verticalCenter: parent.verticalCenter
            text: "ACTIVE"
            color: languageRow.contentColor
            opacity: 0.72
            horizontalAlignment: Text.AlignHCenter
            font.family: Style.font.family
            font.pixelSize: languageRow.detailFontSize
            font.bold: true
            font.letterSpacing: Style.spaceReal(0.6)
        }
    }

    component LanguagePanel: BorderSurface {
        id: preview

        required property int direction
        readonly property bool activeFirst: direction === 2
        readonly property string directionLabel: direction === 0 ? "01 / SIGNAL LIST"
            : (direction === 1 ? "02 / COMMAND LIST" : "03 / ACTIVE FIRST")

        radius: Style.frameCornerRadius
        color: Color.panels.background
        borderSpec: Border.flat(Color.panels.border, Style.spacing.hairline)

        Column {
            id: panelContent

            anchors.fill: parent
            anchors.margins: Style.spacing.panelPadding
            spacing: Style.spacing.panelGap

            Text {
                text: preview.directionLabel
                color: Color.panels.text
                opacity: 0.46
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: Style.spaceReal(1.2)
            }

            Row {
                width: parent.width
                height: preview.activeFirst ? Style.space(54) : Style.space(42)
                spacing: preview.activeFirst ? Style.spacing.xl : 0

                Text {
                    visible: preview.activeFirst
                    width: visible ? Style.space(62) : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "EN"
                    color: Color.accent2
                    font.family: Style.font.family
                    font.pixelSize: Style.font.displayLarge
                    font.bold: true
                }

                Column {
                    width: parent.width - x
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.spacing.xxs

                    Text {
                        width: parent.width
                        text: preview.direction === 0 ? "Keyboard language"
                            : (preview.direction === 1 ? "Switch input language" : "English (US)")
                        color: Color.panels.text
                        elide: Text.ElideRight
                        font.family: Style.font.family
                        font.pixelSize: Style.font.title
                        font.bold: true
                    }

                    Text {
                        width: parent.width
                        text: preview.direction === 0 ? "English (US) is active"
                            : (preview.direction === 1 ? "J/K MOVE  ·  ENTER SELECT" : "CURRENT INPUT")
                        color: Color.panels.text
                        opacity: 0.52
                        elide: Text.ElideRight
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                        font.bold: true
                        font.letterSpacing: preview.direction === 0 ? 0 : Style.spaceReal(0.8)
                    }
                }
            }

            PanelSeparator {
                foreground: Color.panels.text
            }

            Column {
                width: parent.width
                spacing: Style.spacing.md

                PanelSectionHeader {
                    width: parent.width
                    text: preview.direction === 0 ? "AVAILABLE LAYOUTS"
                        : (preview.direction === 1 ? "CHOOSE A LAYOUT" : "ALL LAYOUTS")
                    foreground: Color.panels.text
                    fontFamily: Style.font.family
                }

                Repeater {
                    model: [{
                        "code": "EN",
                        "label": "English (US)"
                    }, {
                        "code": "UA",
                        "label": "Ukrainian"
                    }, {
                        "code": "DE",
                        "label": "German"
                    }]

                    delegate: LanguageRow {
                        required property var modelData
                        required property int index

                        code: modelData.code
                        label: modelData.label
                        current: index === 0
                        hasCursor: index === page.cursorIndex
                    }
                }
            }

            Item {
                width: 1
                height: Math.max(0, preview.height - y - footer.implicitHeight - Style.spacing.panelPadding)
            }

            Text {
                id: footer

                visible: preview.direction !== 1
                width: parent.width
                text: "Click a row to switch"
                color: Color.panels.text
                opacity: 0.38
                horizontalAlignment: Text.AlignLeft
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
            }
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: Style.space(28)
        spacing: Style.space(20)

        Column {
            width: parent.width
            spacing: Style.spacing.xs

            Text {
                text: "KEYBOARD LANGUAGE / PANEL REDESIGN"
                color: Color.foreground
                opacity: 0.82
                font.family: Style.font.family
                font.pixelSize: Style.font.title
                font.bold: true
                font.letterSpacing: Style.spaceReal(2)
            }

            Text {
                text: "UNBOXED LANGUAGE IDENTITY  ·  PRODUCTION LISTITEM ROWS  ·  LIVE THEME"
                color: Color.foreground
                opacity: 0.4
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: Style.spaceReal(1.2)
            }
        }

        Row {
            id: directions

            width: parent.width
            height: Style.space(500)
            spacing: Style.space(16)

            Repeater {
                model: 3

                delegate: LanguagePanel {
                    required property int index

                    width: (directions.width - directions.spacing * 2) / 3
                    height: directions.height
                    direction: index
                }
            }
        }
    }
}
