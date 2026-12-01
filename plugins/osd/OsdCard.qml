// One OSD card, in either of the shell's two OSD placements. Pure
// presentation: the host owns the state, the timers, and where the card sits.
//   placement: "corner" — the chip cut into the desktop frame's bottom-right.
//              Fixed slot widths, so the meter keeps its place as the icon
//              changes and a volume nudge never shifts the bar sideways.
//              Frame-attached, so the frame casts its border and shadow.
//   placement: "centre" — the free-standing card at bottom centre. Hugs its
//              content between a floor and a ceiling, elides past the ceiling,
//              and carries its own border, shadow and symmetric padding.

import qs.fx
import QtQuick
import qs.Commons
import qs.Ui

// Both forms render the same three shapes — icon + meter + value, icon +
// message, message alone — so a producer's payload looks the same wherever it
// is routed.
Item {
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
    // The frame's pocket corner radius. The pocket's joins sit outside the
    // card rect, so it does not inset the content; kept for the host contract.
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
    // The chip's content insets lean towards its frame join: extra room at the
    // top and on the left, where the pocket meets the rail, and none at the
    // bottom. Free-standing there is no join to lean towards, so the same
    // totals split evenly and the row sits square in the card instead of low
    // and right of centre. The totals are what `chipWidth` and `cardHeight`
    // below are sized against, so they must not change with attachment.
    readonly property int chipInsetTotalX: Style.space(16) + Style.space(8)
    readonly property int chipInsetTotalY: Style.space(8)
    readonly property int chipInsetLeft: frameAttached ? Style.space(16) : Math.round(chipInsetTotalX / 2)
    readonly property int chipInsetRight: frameAttached ? Style.space(8) : chipInsetTotalX - chipInsetLeft
    readonly property int chipInsetTop: frameAttached ? chipInsetTotalY : Math.round(chipInsetTotalY / 2)
    readonly property int chipInsetBottom: frameAttached ? 0 : chipInsetTotalY - chipInsetTop
    readonly property int barChipWidth: chipPad * 2 + iconSlot + chipGap + barSlot + chipGap + valueSlot
    // The message form must pay for its icon band too. `chipPad * 2` is the
    // sum of the content insets below (16 left + 8 right), so a progress chip
    // still resolves to exactly `barChipWidth`.
    readonly property int statusContentWidth: (icon === "" ? 0 : iconSlot + chipGap) + Math.ceil(messageMetrics.advanceWidth)
    readonly property int statusChipWidth: Math.max(Style.space(120), statusContentWidth + chipPad * 2)
    readonly property int chipWidth: hasProgress ? barChipWidth : statusChipWidth
    readonly property int cardHeight: chipHeight + chipInsetTotalY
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
    // fx/BootGlitch reads `accent`, `ink` and `animationDuration` off its theme.
    // The card already resolves all three, so it does not need the shell's
    // chromeTheme to exist — a test fixture can hand in a bare host.
    readonly property int radius: shell ? shell.frameCornerRadius : Style.frameCornerRadius
    readonly property QtObject glitchTheme: QtObject {
        readonly property color accent: card.seal
        readonly property color ink: card.ink
        readonly property int animationDuration: card.shell ? card.shell.animationDuration : Style.animationDuration
    }

    // ------------------------------------------------------------ resizing
    // The card's settled size. Content lays out at it at once, but the card —
    // and the frame pocket it publishes — grows or shrinks to it on one eased
    // beat, clipping the content as it goes (Ui/KeyboardPanel's pattern). One
    // clock for body, pocket and content: a longer message never paints past
    // the pocket before the pocket has reached it.
    readonly property real targetWidth: centred ? noticeWidth : chipWidth
    readonly property real targetHeight: centred ? noticeHeight : cardHeight
    // Where the host will place the card once a resize settles, in the host's
    // coordinates. Content is pinned there so it holds still while the card
    // edges move; the default (no pin) suits hosts that never resize.
    property real settledX: x
    property real settledY: y
    readonly property int resizeDuration: shell ? shell.animationDuration : Style.animationDuration
    // Unlike a panel, a notice is often re-targeted while it is still
    // constructing (a launcher's message lands mid-open). Ease as soon as any
    // glyph is on screen; only a card with nothing showing yet snaps.
    readonly property bool resizeAnimated: open && contentTransition.phase > 0.001 && resizeDuration > 0
    // The resize glitch (fx/ResizeGlitch) is the centre notice's alone — the
    // corner chip is a fixed-width frame pocket — and only once the open beat
    // has settled: mid-construction the open glitch already owns the content.
    readonly property bool resizeGlitchEnabled: centred && open && contentTransition.phase > 0.999 && resizeDuration > 0
    readonly property bool resizing: shownWidthAnimation.running || shownHeightAnimation.running
        || resizeGlitch.active

    // From the card as painted right now, so a retarget mid-beat starts from
    // what is on screen, to the settled card (Ui/KeyboardPanel's pattern).
    // It has to start in the same turn the target changes, before the new
    // layout is rendered — fx/ResizeGlitch snapshots the last resting frame.
    // But settledX/Y are the host's bindings on our target and may update
    // after this handler, so the painted rect is held for the turn and the
    // beat re-aimed once the settled position catches up.
    property var _resizeFrom: null

    function beginResizeGlitch() {
        if (!card.resizeGlitchEnabled)
            return;
        if (!card._resizeFrom) {
            card._resizeFrom = Qt.rect(card.x, card.y, card.width, card.height);
            Qt.callLater(card.endResizeTurn);
        }
        const painted = card._resizeFrom;
        resizeGlitch.begin(Qt.rect(painted.x - card.settledX, painted.y - card.settledY, painted.width, painted.height),
                           Qt.rect(0, 0, card.targetWidth, card.targetHeight));
    }

    function endResizeTurn() {
        card._resizeFrom = null;
    }

    onTargetWidthChanged: beginResizeGlitch()
    onTargetHeightChanged: beginResizeGlitch()
    onSettledXChanged: if (card._resizeFrom) beginResizeGlitch()
    onSettledYChanged: if (card._resizeFrom) beginResizeGlitch()
    property real shownWidth: targetWidth
    property real shownHeight: targetHeight

    signal dismissed()

    implicitWidth: shownWidth
    implicitHeight: shownHeight
    // A panel leaves by going, so the card is mapped exactly as long as it has
    // something to say. Attached this was invisible either way — the frame
    // paints the pocket and the card is transparent — but free-standing
    // Ui/BorderSurface keeps painting its body and stroke for as long as it is
    // mapped, so the idle channel showed up as an empty box beside the live
    // one: request the volume chip, get a blank notice at bottom centre too.
    visible: card.open || card.busy
    onOpenChanged: {
        // Never close mid-resize: the pocket keeps the last published size,
        // so the card stops there too, and reopens at the settled size.
        shownWidthAnimation.stop();
        shownHeightAnimation.stop();
        resizeGlitch.stop();
        if (card.open) {
            card.shownWidth = Qt.binding(function() {
                return card.targetWidth;
            });
            card.shownHeight = Qt.binding(function() {
                return card.targetHeight;
            });
        } else {
            card.shownWidth = card.width;
            card.shownHeight = card.height;
        }
        if (card.open) {
            contentTransition.open(contentTransition.phase < 0.001);
            bodyGlitch.open(true);
        } else {
            contentTransition.close();
            bodyGlitch.close();
        }
    }
    Component.onCompleted: {
        contentTransition.stopAt(card.open ? 1 : 0);
        bodyGlitch.stopAt(card.open ? 1 : 0);
    }

    // Free-standing the surface is layered for its construction glitch, and a
    // layer captures children to the item's own bounds — so the shadow has to
    // be a sibling here or its tail would be cut off at the card edge. This is
    // the arrangement the omarchy menu's launcher card uses, and the reason
    // fx/CardShadow documents a sibling form at all.
    CardShadow {
        id: cardShadow

        anchors.fill: surface
        radius: surface.radius
        inset: surface.paintInset
        open: card.open
        active: !card.frameAttached
    }

    BorderSurface {
        id: surface

        anchors.fill: parent
        // The corner chip is a frame pocket, so the frame paints its shell; the
        // centre card is free-standing and carries its own.
        color: card.frameAttached ? "transparent" : Util.alpha(Color.background, 0.97)
        borderSpec: card.frameAttached ? Border.none() : Border.surfaceSpec("panels", "border", Color.panels.border, Math.max(1, Style.space(2)))
        radius: card.radius
        padding: 0
        // Cast as a sibling above instead, for the layer reason given there.
        shadow: false
        // A resize drops the stroke with the shadow and brings both back one
        // beat later (fx/ResizeGlitch). No-op attached: there is no stroke.
        borderShown: !resizeGlitch.chromeHidden
        // Attached, the pocket Chrome/FrameBorder carves IS the background, and
        // FrameBorder constructs it — the card is transparent and only its
        // glyphs need a pass, which is the inner layer below. Free-standing the
        // card owns its background, so the construction has to run over the
        // whole surface or the body simply appears at full strength while only
        // the glyphs resolve. The launcher card does exactly this.
        layer.enabled: !card.frameAttached && contentTransition.layerRequired
        layer.smooth: false

        layer.effect: ContentGlitch {
            sectionReveal: true
            // Free-standing surfaces construct centre-out; there is no rail for
            // the sections to travel away from.
            sectionDirectional: false
            progress: contentTransition.progress
            quality: contentTransition.quality
            resolutionPixels: contentTransition.resolutionPixels
            direction: Qt.vector2d(0, 1)
            seed: contentTransition.seed
            splitStrength: contentTransition.splitStrength
            splitPixels: contentTransition.splitPixels
            corner: card.radius
            cornerPower: card.shell ? card.shell.contentCornerPower : 4
            accent: card.seal
        }

        // The lit-cell overlay FrameBorder runs inside an attached pocket, which
        // a free-standing card hosts itself (fx/BootGlitch: "free-standing ones
        // draw both in CardWindow"). Declared before the content so the cells
        // sit underneath the glyphs, matching FrameBorder and the launcher.
        BootGlitch {
            id: bodyGlitch

            anchors.fill: parent
            visible: !card.frameAttached
            theme: card.glitchTheme
            // The raised profile Chrome/FrameBorder gives the pocket, for the same
            // reason it gives it there: a flat fill cannot reveal source
            // displacement on its own, so the tears have to carry the beat.
            strength: 0.52
            density: 0.24
            split: 0.88
            corner: card.radius
            cornerPower: card.shell ? card.shell.contentCornerPower : 4
            openDuration: card.shell ? card.shell.animationDuration : Style.animationDuration
            resolutionPixels: contentTransition.resolutionPixels
        }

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

        // The layered holder spans the whole card, so the construction pass
        // covers every glyph: an inset holder narrower than its row cut the
        // icon and value off whenever the layer switched on, and they popped
        // in and out instead of joining the glitch.
        Item {
            id: contentLayer

            anchors.fill: parent
            visible: card.contentVisible
            // While the card eases to a new size the content already sits at
            // its settled size, so it is cut to the card's current edge.
            clip: card.resizing || !card.open
            layer.enabled: card.frameAttached && contentTransition.layerRequired
            layer.smooth: false

            // Laid out at the settled size and pinned where the card will settle.
            // The corner chip leans its insets towards its frame join while it has
            // one (see chipInset* above); the centre card is padded evenly on every
            // side.
            Item {
                id: contentHolder

                readonly property real insetLeft: card.centred ? card.noticePaddingX : card.chipInsetLeft
                readonly property real insetRight: card.centred ? card.noticePaddingX : card.chipInsetRight
                readonly property real insetTop: card.centred ? card.noticePaddingY : card.chipInsetTop
                readonly property real insetBottom: card.centred ? card.noticePaddingY : card.chipInsetBottom

                x: card.settledX - card.x + insetLeft
                y: card.settledY - card.y + insetTop
                width: Math.max(0, card.targetWidth - insetLeft - insetRight)
                height: Math.max(0, card.targetHeight - insetTop - insetBottom)
                // Only a growing resize glitches the live content; a shrink
                // leaves it unlayered so fx/ResizeGlitch's snapshot keeps
                // reading the item itself.
                layer.enabled: resizeGlitch.growing
                layer.smooth: false

                layer.effect: ContentGlitch {
                    sectionReveal: true
                    // A resize glitch sweeps away from the edge it uncovers.
                    sectionDirectional: resizeGlitch.growing
                    progress: resizeGlitch.progress
                    quality: contentTransition.quality
                    resolutionPixels: contentTransition.resolutionPixels
                    direction: resizeGlitch.direction
                    seed: resizeGlitch.seed
                    morphMaskEnabled: true
                    // Holder-local pixels to settled-card coordinates.
                    morphOrigin: Qt.vector2d(contentHolder.insetLeft, contentHolder.insetTop)
                    morphFromRect: resizeGlitch.fromVector
                    morphToRect: resizeGlitch.toVector
                    morphEffectRect: resizeGlitch.effectVector
                    morphPixelScale: resizeGlitch.pixelScale
                    splitStrength: contentTransition.splitStrength
                    splitPixels: contentTransition.splitPixels
                    // A squircle here would shave the holder's corners mid-resize.
                    corner: 0
                    cornerPower: card.shell ? card.shell.contentCornerPower : 4
                    accent: card.seal
                }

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

            }

            // Times the content to the moving edge: a grow constructs the strip
            // it uncovers (through the holder's layer above), a shrink
            // dissolves what it drops (drawn here, clipped by this layer).
            // Free-standing it drops the card's stroke and shadow for the beat;
            // attached, Chrome/FrameBorder owns the pocket's chrome.
            ResizeGlitch {
                id: resizeGlitch

                content: contentHolder
                contentOrigin: Qt.point(contentHolder.insetLeft, contentHolder.insetTop)
                paintedSize: Qt.size(card.shownWidth, card.shownHeight)
                duration: card.resizeDuration
                shadow: card.frameAttached ? null : cardShadow
                accent: card.seal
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

    }

    Behavior on shownWidth {
        enabled: card.resizeAnimated

        NumberAnimation {
            id: shownWidthAnimation

            duration: card.resizeDuration
            easing.type: Easing.OutCubic
        }
    }

    Behavior on shownHeight {
        enabled: card.resizeAnimated

        NumberAnimation {
            id: shownHeightAnimation

            duration: card.resizeDuration
            easing.type: Easing.OutCubic
        }
    }

    PanelContentTransition {
        id: contentTransition

        duration: card.shell ? card.shell.animationDuration : Style.animationDuration
        // The default half-duration wait is the frame's: glyphs hold back until
        // FrameBorder has carved the pocket they appear inside. Free-standing
        // there is no pocket to wait for, and the wait read as the card's body
        // popping in and then sitting empty — so take the launcher's much
        // shorter lead-in instead (fx/PanelGlitchTransition.openDelayFactor).
        delayFactor: card.frameAttached ? 0.5 : 0.1
        onClosed: card.dismissed()
    }

}
