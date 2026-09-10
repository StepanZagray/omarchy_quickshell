// One OSD card, in either of the shell's two OSD placements. Pure
// presentation: the host owns the state, the timers, and where the card sits.
//   placement: "corner" — the chip cut into the desktop frame's bottom-right.
//              Fixed slot widths, so the meter keeps its place as the icon
//              changes and a volume nudge never shifts the bar sideways.
//              Frame-attached, so the frame casts its border and shadow.
//   placement: "centre" — the free-standing card at bottom centre. Hugs its
//              content between a floor and a ceiling, elides past the ceiling,
//              and carries its own border, shadow and symmetric padding.

import "../../fx"
import QtQuick
import qs.Commons
import qs.Ui

// Both forms render the same three shapes — icon + meter + value, icon +
// message, message alone — so a producer's payload looks the same wherever it
// is routed.
BorderSurface {
    id: card

    property string placement: "corner"
    property var shell: null
    // ------------------------------------------------------------ state
    property bool open: false
    property string icon: ""
    property string message: ""
    property int value: 0
    property int maxValue: 100
    property bool hasProgress: false
    property color ink: Color.panels.text
    property color seal: Color.accent
    property color iconColor: card.ink
    property string mono: Style.font.family
    // Frame attachment is the corner card's alone: the frame cuts a pocket for
    // it and paints its outline, so the card itself draws no border or shadow.
    property bool frameAttached: false
    property real joinRadius: 0
    // How much room the host can spare. The centre card never grows past it.
    property real availableWidth: Style.space(560)
    readonly property bool centred: placement === "centre"
    readonly property bool busy: contentTransition.phase > 0.001
    readonly property bool contentVisible: contentTransition.contentVisible
    // ------------------------------------------------------- corner geometry
    // The ported chip metrics. `barChipWidth` is a fixed composition on
    // purpose: the meter must not move when the icon or the readout changes.
    readonly property int chipPad: Style.space(12)
    readonly property int chipGap: Style.space(16)
    readonly property int iconSlot: Style.space(16)
    readonly property int barSlot: Style.space(120)
    readonly property int valueSlot: Style.space(16)
    readonly property int chipHeight: Style.space(32)
    readonly property int barChipWidth: chipPad * 2 + iconSlot + chipGap + barSlot + chipGap + valueSlot
    // The message form must pay for its icon band too. `chipPad * 2` is the
    // sum of the content insets below (16 left + 8 right), so a progress chip
    // still resolves to exactly `barChipWidth`.
    readonly property int statusContentWidth: (icon === "" ? 0 : iconSlot + chipGap) + Math.ceil(messageMetrics.advanceWidth)
    readonly property int statusChipWidth: Math.max(Style.space(120), statusContentWidth + chipPad * 2)
    readonly property int chipWidth: hasProgress ? barChipWidth : statusChipWidth
    readonly property int cardHeight: chipHeight + Style.space(8)
    // ------------------------------------------------------- centre geometry
    // Symmetric padding, unlike the corner chip: nothing is joined to a frame
    // edge here, so there is no join to bias the insets towards.
    readonly property int noticePaddingX: Style.spacing.panelCardPadding
    readonly property int noticePaddingY: Style.space(10)
    readonly property int noticeGap: Style.space(12)
    readonly property int noticeMinWidth: Style.space(200)
    readonly property int noticeMaxWidth: Math.max(noticeMinWidth, Math.min(Style.space(560), card.availableWidth))
    // Measured, not read back from the laid-out Text: a width that depended on
    // its child's width, which is then clamped by that width, is a binding loop.
    readonly property int noticeIconWidth: card.icon === "" ? 0 : Math.ceil(iconMetrics.advanceWidth)
    readonly property int noticeValueWidth: Math.ceil(valueMetrics.advanceWidth)
    readonly property int noticeMessageWidth: Math.ceil(messageMetrics.advanceWidth)
    readonly property int noticeIconBand: noticeIconWidth > 0 ? noticeIconWidth + noticeGap : 0
    readonly property int noticeContentWidth: hasProgress ? noticeIconBand + barSlot + noticeGap + noticeValueWidth : noticeIconBand + noticeMessageWidth
    readonly property int noticeWidth: Math.max(noticeMinWidth, Math.min(noticeMaxWidth, noticeContentWidth + noticePaddingX * 2))
    readonly property int noticeHeight: noticePaddingY * 2 + Math.max(chipHeight - Style.space(8), Math.ceil(messageMetrics.height))
    // What the message may occupy once the icon band is spent.
    readonly property int noticeMessageBand: Math.max(0, noticeWidth - noticePaddingX * 2 - noticeIconBand)
    // ------------------------------------------------------------- content
    readonly property int contentGap: centred ? noticeGap : chipGap
    readonly property int iconBandWidth: centred ? noticeIconWidth : iconSlot
    readonly property int valueBandWidth: centred ? noticeValueWidth : valueSlot
    readonly property int rowHeight: centred ? (noticeHeight - noticePaddingY * 2) : chipHeight

    signal dismissed()

    implicitWidth: centred ? noticeWidth : chipWidth
    implicitHeight: centred ? noticeHeight : cardHeight
    // The corner chip is a frame pocket, so the frame paints its shell; the
    // centre card is free-standing and carries its own.
    color: frameAttached ? "transparent" : Util.alpha(Color.background, 0.97)
    borderSpec: frameAttached ? Border.none() : Border.surfaceSpec("panels", "border", Color.panels.border, Math.max(1, Style.space(2)))
    radius: shell ? shell.frameCornerRadius : Style.frameCornerRadius
    padding: 0
    shadow: !frameAttached
    chromeOpen: card.open
    onOpenChanged: {
        if (card.open)
            contentTransition.open(contentTransition.phase < 0.001);
        else
            contentTransition.close();
    }
    Component.onCompleted: contentTransition.stopAt(card.open ? 1 : 0)

    TextMetrics {
        id: messageMetrics

        font.family: card.mono
        font.pixelSize: Style.font.subtitle
        font.letterSpacing: 0.5
        text: card.message
    }

    TextMetrics {
        id: iconMetrics

        font.family: card.mono
        font.pixelSize: card.hasProgress ? Style.font.iconLarge : Style.font.subtitle
        text: card.icon
    }

    TextMetrics {
        id: valueMetrics

        font.family: card.mono
        font.pixelSize: Style.font.subtitle
        font.letterSpacing: 0.5
        text: "100"
    }

    Item {
        anchors.fill: parent
        // The corner chip is inset towards its frame join; the centre card is
        // padded evenly on every side.
        anchors.topMargin: card.centred ? card.noticePaddingY : Style.space(8)
        anchors.bottomMargin: card.centred ? card.noticePaddingY : 0
        anchors.leftMargin: card.centred ? card.noticePaddingX : Style.space(16) + card.joinRadius
        anchors.rightMargin: card.centred ? card.noticePaddingX : Style.space(8) + card.joinRadius
        visible: card.contentVisible
        layer.enabled: contentTransition.layerRequired
        layer.smooth: false

        Row {
            id: progressRow

            visible: card.hasProgress
            anchors.centerIn: parent
            spacing: card.contentGap
            height: card.rowHeight

            Item {
                width: card.iconBandWidth
                height: parent.height
                visible: width > 0

                Text {
                    anchors.centerIn: parent
                    text: card.icon
                    color: card.iconColor
                    font.family: card.mono
                    font.pixelSize: Style.font.iconLarge
                }

            }

            Item {
                width: card.barSlot
                height: parent.height

                // The shell's one meter, on its adopted tube colours.
                // A static ratio, so no live attack/release and no
                // peak tick.
                LevelMeter {
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    value: card.value / Math.max(1, card.maxValue)
                    thickness: Style.space(8)
                    peakHold: false
                    live: false
                }

            }

            Item {
                width: card.valueBandWidth
                height: parent.height

                Text {
                    anchors.centerIn: parent
                    text: Math.round(card.value * 100 / card.maxValue)
                    color: Style.secondaryText(card.ink)
                    font.family: card.mono
                    font.pixelSize: Style.font.subtitle
                    font.letterSpacing: 0.5
                }

            }

        }

        Row {
            visible: !card.hasProgress && card.icon !== ""
            anchors.centerIn: parent
            spacing: card.contentGap
            height: card.rowHeight

            Item {
                width: card.iconBandWidth
                height: parent.height

                Text {
                    anchors.centerIn: parent
                    text: card.icon
                    color: card.iconColor
                    font.family: card.mono
                    font.pixelSize: Style.font.subtitle
                }

            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: card.message
                color: Style.secondaryText(card.ink)
                font.family: card.mono
                font.pixelSize: Style.font.subtitle
                font.letterSpacing: 0.5
                // Only the centre card is bounded; the corner chip sizes
                // itself to its message.
                width: card.centred ? Math.min(card.noticeMessageWidth, card.noticeMessageBand) : implicitWidth
                elide: Text.ElideRight
            }

        }

        Text {
            visible: !card.hasProgress && card.icon === ""
            anchors.centerIn: parent
            text: card.message
            color: Style.secondaryText(card.ink)
            font.family: card.mono
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 0.5
            width: card.centred ? Math.min(card.noticeMessageWidth, card.noticeMessageBand) : implicitWidth
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        layer.effect: ContentGlitch {
            sectionReveal: true
            sectionDirectional: card.frameAttached
            progress: contentTransition.progress
            quality: contentTransition.quality
            resolutionPixels: contentTransition.resolutionPixels
            direction: Qt.vector2d(0, 1)
            seed: contentTransition.seed
            splitStrength: contentTransition.splitStrength
            splitPixels: contentTransition.splitPixels
            corner: card.frameAttached ? 0 : (card.shell ? card.shell.contentCornerRadius : Style.contentCornerRadius)
            cornerPower: card.shell ? card.shell.contentCornerPower : 4
            accent: card.seal
        }

    }

    PanelContentTransition {
        id: contentTransition

        duration: card.shell ? card.shell.animationDuration : Style.animationDuration
        onClosed: card.dismissed()
    }

}
