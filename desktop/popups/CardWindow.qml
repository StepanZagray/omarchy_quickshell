// Tier-B popup shell. Full-screen overlay PanelWindow + positioned surface,
// click-outside dismiss, Esc dismiss. Widgets own all visible content.

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../fx"

// Usage:
//   CardWindow {
//       theme: root
//       revealed: root.aetherState.aetherVisible
//       onDismiss: root.aetherState.aetherVisible = false
//       onKeyPressed: function(event) { ... widget keys ... }
//       Item { ... body ... }
//   }
PanelWindow {
    id: card

    required property var theme
    property bool revealed: false
    property real cardWidth: 460
    // -1 -> auto-size from content implicit height; otherwise fixed.
    property real cardHeight: -1
    // Writable so popups can override for debugging, e.g. animationDuration: 800.
    // Defaults to theme.animationDuration when not set by the caller.
    property int animationDuration: card.theme && card.theme.animationDuration !== undefined ? card.theme.animationDuration : (card.theme && card.theme.chromeState.frameAnimationDuration !== undefined ? card.theme.chromeState.frameAnimationDuration : 200)
    property int animationEasing: Easing.InOutCubic
    property real contentTravel: 10
    property real contentOpenDelayFactor: 0.1
    property real contentOpenDurationFactor: 1
    property real closeDurationFactor: 0.6
    property real contentCloseDurationFactor: closeDurationFactor
    // Near-diagonal for corner-attached widgets (~42° off vertical). Pure
    // vertical for centred top/bottom attachments.
    readonly property real _cornerGlitchBias: 0.9
    property vector2d contentGlitchDirection: {
        const v = card.frameAttachBottom ? -1 : 1;
        if (card.frameAttachLeft)
            return Qt.vector2d(card._cornerGlitchBias, v);
        if (card.frameAttachRight)
            return Qt.vector2d(-card._cornerGlitchBias, v);
        return Qt.vector2d(0, v);
    }
    property real contentGlitchSplit: contentTransition.splitStrength
    // Geometry stays fixed; free-standing cards are constructed by the shared
    // binary section mask instead of scale or opacity interpolation.
    property real revealScaleFrom: 1
    property bool revealFades: false
    property string layerNamespace: "omarchy-card"
    // Body inset inside the card surface. Override per popup, e.g.
    // bodyPaddingTop: theme.space1 for a tighter top edge on frame widgets.
    property int bodyPaddingTop: card.theme.popupPadY
    property int bodyPaddingBottom: card.theme.popupPadY
    property int bodyPaddingLeft: card.theme.popupPadX
    property int bodyPaddingRight: card.theme.popupPadX
    property int bodySpacing: card.theme.popupSectionGap
    readonly property int bodyPaddingVertical: bodyPaddingTop + bodyPaddingBottom
    property bool frameAttached: false
    property bool frameAttachRight: false
    property bool frameAttachLeft: false
    property bool frameAttachBottom: false
    property string frameScreenName: ""
    // OSD toasts must not steal keyboard focus from the active window.
    property bool exclusiveFocus: true
    // When false, the fullscreen overlay stays click-through (toast-style).
    property bool captureInput: true
    // Anchored placement. anchored=true places widgets below the top bar,
    // centred on anchorBarX; anchored=false centres the card on screen.
    // The Scale origin tracks the trigger so a clamped card still feels
    // rooted in the icon the user clicked.
    property bool anchored: true
    property real anchorBarX: 0
    property real anchorGap: card.theme.popupAnchorGap
    readonly property real frameInset: 0
    readonly property real frameTopInset: frameAttached && !frameAttachBottom ? -1 : 0
    readonly property real frameRightInset: frameAttached && frameAttachRight ? 2 : 0
    readonly property real frameLeftInset: frameAttached && frameAttachLeft ? 2 : 0
    readonly property real frameBottomInset: frameAttached && frameAttachBottom ? 2 : 0
    // Integer so body margins stay pixel-aligned. Fractional insets put radius:N
    // rects on half-pixels and stair-step their corners (very visible on OSD).
    readonly property int joinRadius: frameAttached ? card.frameCornerRadius : 0
    readonly property color surfaceColor: frameAttached ? theme.chromeState.frameBg : theme.bg
    readonly property real frameCornerRadius: theme.frameCornerRadius
    readonly property real contentCornerRadius: theme.contentCornerRadius
    readonly property real contentCornerPower: theme.contentCornerPower
    readonly property real contentReveal: contentTransition.progress
    readonly property bool _anchored: anchored
    // PanelWindow can report 0×0 for a frame before the screen geometry lands.
    // Never paint (or publish frame chrome) until placement inputs are real.
    readonly property bool _layoutReady: width > 0 && height > 0 && surface.width > 0 && surface.height > 0
    default property alias bodyData: bodyContainer.data
    property real _reveal: 0
    property bool _closing: false

    signal dismiss()
    signal keyPressed(var event)

    function animateReveal(toValue, durationFactor) {
        revealAnim.stop();
        revealAnim.from = card._reveal;
        revealAnim.to = toValue;
        revealAnim.duration = Math.max(1, card.animationDuration * durationFactor);
        revealAnim.easing.type = card.animationEasing;
        revealAnim.start();
    }

    function animateContentReveal(toValue, durationFactor) {
        if (toValue > 0.5)
            contentTransition.open(contentTransition.phase < 0.001, durationFactor);
        else
            contentTransition.close(durationFactor);
    }

    function animateContentOpen() {
        card.animateContentReveal(1, card.contentOpenDurationFactor);
    }

    // Frame-attached popups have no background of their own — FrameBorder's
    // pocket is their background, and it hosts the glitch instead. Firing here
    // too would just double the density over the same cells.
    function openBootGlitch() {
        if (card.frameAttached)
            return ;

        // A normal open starts fully coarse. If close is interrupted, reverse
        // smoothly from the current quality instead of jumping back to zero.
        bootGlitch.open(card._reveal < 0.001);
    }

    function closeBootGlitch() {
        if (!card.frameAttached)
            bootGlitch.close();

    }

    function publishFrameSurface() {
        if (!card.frameAttached || !card.theme || card.theme.chromeState.frameWidgetVisible === undefined)
            return ;

        // Shell geometry + visibility follow `revealed`, not content `_reveal`,
        // so FrameBorder can morph the desktop frame independently.
        if (card._layoutReady && card.revealed) {
            // Publish geometry before visibility. FrameBorder reacts to
            // frameWidgetVisible synchronously; width/height must already
            // be set or the first open after reload skips the frame morph.
            card.theme.chromeState.frameWidgetOwner = card.layerNamespace;
            card.theme.chromeState.frameWidgetX = surface.x;
            card.theme.chromeState.frameWidgetY = surface.y;
            card.theme.chromeState.frameWidgetWidth = surface.width;
            card.theme.chromeState.frameWidgetHeight = surface.height;
            card.theme.chromeState.frameWidgetAttachRight = card.frameAttachRight;
            card.theme.chromeState.frameWidgetAttachLeft = card.frameAttachLeft;
            card.theme.chromeState.frameWidgetAttachBottom = card.frameAttachBottom;
            card.theme.chromeState.frameWidgetScreen = card.frameScreenName.length > 0 ? card.frameScreenName : (card.screen ? card.screen.name : card.theme.chromeState.frameWidgetScreen);
            card.theme.chromeState.frameWidgetVisible = true;
        } else if (!card.revealed && card.theme.chromeState.frameWidgetOwner === card.layerNamespace) {
            card.theme.chromeState.frameWidgetVisible = false;
        }
    }

    visible: revealed || _closing || _reveal > 0.001 || revealAnim.running
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: (captureInput && (revealed || _closing || revealAnim.running) && _layoutReady) ? null : emptyRegion
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: layerNamespace
    WlrLayershell.keyboardFocus: (revealed && _layoutReady && exclusiveFocus) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onRevealedChanged: {
        if (!card.revealed) {
            card._closing = true;
            card.animateContentReveal(0, card.contentCloseDurationFactor);
            card.closeBootGlitch();
            card.animateReveal(0, card.closeDurationFactor);
            closeHoldTimer.restart();
        } else {
            closeHoldTimer.stop();
            card._closing = false;
            if (card._layoutReady) {
                card.animateReveal(1, 1);
                card.animateContentOpen();
                card.openBootGlitch();
            }
        }
        card.publishFrameSurface();
    }
    on_LayoutReadyChanged: {
        if (!card.revealed || !card._layoutReady)
            return ;

        if (card._reveal < 0.001) {
            card.animateReveal(1, 1);
            card.openBootGlitch();
        }

        if (contentTransition.phase < 0.001)
            card.animateContentOpen();

        card.publishFrameSurface();
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Region {
        id: emptyRegion
    }

    MouseArea {
        anchors.fill: parent
        enabled: card.captureInput && card.revealed && card._layoutReady
        onClicked: card.dismiss()
    }

    Item {
        id: surface

        width: card.cardWidth
        height: card.cardHeight > 0 ? card.cardHeight : (bodyCol.implicitHeight + card.bodyPaddingVertical)
        onXChanged: card.publishFrameSurface()
        onYChanged: card.publishFrameSurface()
        onWidthChanged: card.publishFrameSurface()
        onHeightChanged: card.publishFrameSurface()
        x: {
            let px = 0;
            if (!card._anchored) {
                px = (parent.width - width) / 2;
            } else if (card.frameAttached && card.frameAttachRight) {
                px = parent.width - width - card.theme.chromeState.frameThickness - card.frameRightInset;
            } else if (card.frameAttached && card.frameAttachLeft) {
                px = card.theme.chromeState.frameThickness - card.frameLeftInset;
            } else {
                const xAnchor = card.anchorBarX > 0 ? card.anchorBarX : parent.width / 2;
                px = Math.max(card.anchorGap, Math.min(parent.width - width - card.anchorGap, xAnchor - width / 2));
            }
            return Math.round(px);
        }
        y: {
            let py = 0;
            if (!card._anchored) {
                py = (parent.height - height) / 2;
            } else if (card.frameAttached && card.frameAttachBottom) {
                py = parent.height - height - card.theme.chromeState.frameThickness - card.frameBottomInset;
            } else {
                const gap = card.frameAttached ? card.frameTopInset : card.anchorGap;
                py = card.theme.barHeight + gap;
            }
            return Math.round(py);
        }
        // Geometry and host opacity remain fixed. The whole free-standing
        // surface is constructed by the binary section layer below.
        opacity: 1
        focus: card.revealed && card._layoutReady
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                card.dismiss();
                event.accepted = true;
                return ;
            }
            card.keyPressed(event);
        }

        SquircleClipHost {
            anchors.fill: parent
            root: card.theme
            shell: true
            radius: card.frameAttached ? 0 : -1

            Item {
                anchors.fill: parent
                layer.enabled: card.visible && !card.frameAttached
                               && contentTransition.layerRequired
                layer.smooth: false
                layer.effect: ContentGlitch {
                    sectionReveal: true
                    progress: contentTransition.progress
                    quality: contentTransition.quality
                    resolutionPixels: contentTransition.resolutionPixels
                    seed: contentTransition.seed
                    splitStrength: card.contentGlitchSplit
                    splitPixels: contentTransition.splitPixels
                    visualScale: 1
                    corner: card.frameCornerRadius
                    cornerPower: card.contentCornerPower
                    accent: card.theme.accent
                }

                SquircleSurface {
                    readonly property real fade: card.revealFades ? card._reveal : 1

                    visible: !card.frameAttached
                    anchors.fill: parent
                    color: Qt.rgba(card.surfaceColor.r, card.surfaceColor.g, card.surfaceColor.b, card.surfaceColor.a * fade)
                    borderColor: Qt.rgba(card.theme.sep.r, card.theme.sep.g, card.theme.sep.b, card.theme.sep.a * fade)
                    borderWidth: 1
                    radius: card.frameCornerRadius
                    power: card.contentCornerPower
                }

                // Declared before the body so the cells sit underneath the content.
                // Origin is surface coords, which on a fullscreen layer-shell panel are
                // screen coords — the same space FrameBorder's pocket glitch uses, so a
                // popup that changes attachment keeps one continuous lattice.
                BootGlitch {
                    id: bootGlitch

                    anchors.fill: parent
                    visible: !card.frameAttached
                    theme: card.theme
                    corner: card.frameCornerRadius
                    cornerPower: card.contentCornerPower
                    visualScale: 1
                    resolutionPixels: contentTransition.resolutionPixels
                    originX: surface.x
                    originY: surface.y
                }

                // Swallow clicks so the dismiss MouseArea doesn't fire on body taps.
                MouseArea {
                    anchors.fill: parent
                }

                Column {
                    id: bodyCol

                    anchors.fill: parent
                    anchors.leftMargin: card.bodyPaddingLeft + card.joinRadius
                    anchors.rightMargin: card.bodyPaddingRight + card.joinRadius
                    anchors.topMargin: card.bodyPaddingTop
                    anchors.bottomMargin: card.bodyPaddingBottom
                    spacing: card.bodySpacing

                    Item {
                        id: bodyContainer

                        width: parent.width
                        height: childrenRect.height
                        // Capture the established body host directly. Avoid a padded
                        // sourceRect or nested sizing wrapper: both make childrenRect
                        // geometry fragile during first layout.
                        layer.enabled: card.visible && card.frameAttached
                                       && contentTransition.layerRequired
                        layer.smooth: false
                        layer.effect: ContentGlitch {
                            // Same Omni binary construction as free-standing cards,
                            // swept along the widget's established open direction.
                            sectionReveal: true
                            sectionDirectional: true
                            progress: contentTransition.progress
                            quality: contentTransition.quality
                            resolutionPixels: contentTransition.resolutionPixels
                            direction: card.contentGlitchDirection
                            seed: contentTransition.seed
                            splitStrength: card.contentGlitchSplit
                            splitPixels: contentTransition.splitPixels
                            visualScale: 1
                            corner: card.contentCornerRadius
                            cornerPower: card.contentCornerPower
                            accent: card.theme.accent
                        }
                    }

                }

                transform: Scale {
                    origin.x: {
                        if (!card.frameAttached)
                            return surface.width / 2;

                        if (card.frameAttached && card.frameAttachRight)
                            return surface.width;

                        if (card.frameAttached && card.frameAttachLeft)
                            return 0;

                        const xAnchor = card.anchorBarX > 0 ? card.anchorBarX : card.width / 2;
                        return Math.max(0, Math.min(surface.width, xAnchor - surface.x));
                    }
                    origin.y: {
                        if (!card.frameAttached)
                            return surface.height / 2;

                        if (card.frameAttached && card.frameAttachBottom)
                            return surface.height;

                        return 0;
                    }
                    xScale: card._layoutReady ? (card.frameAttached ? 1 : (card.revealScaleFrom + (1 - card.revealScaleFrom) * card._reveal)) : card.revealScaleFrom
                    yScale: card._layoutReady ? (card.frameAttached ? 1 : (card.revealScaleFrom + (1 - card.revealScaleFrom) * card._reveal)) : card.revealScaleFrom
                }
            }
        }

    }

    Connections {
        function onFrameWidgetVisibleChanged() {
            if (card.revealed && card.frameAttached && !card.theme.chromeState.frameWidgetVisible)
                card.publishFrameSurface();

        }

        function onFrameWidgetOwnerChanged() {
            if (!card.revealed || !card.frameAttached)
                return ;

            if (card.theme.chromeState.frameWidgetOwner !== card.layerNamespace && !card.theme.chromeState.frameWidgetVisible)
                card.publishFrameSurface();

        }

        target: card.theme.chromeState
    }

    NumberAnimation {
        id: revealAnim

        target: card
        property: "_reveal"
        duration: card.animationDuration
    }

    PopupGlitchTransition {
        id: contentTransition

        duration: card.animationDuration
        closeDurationFactor: card.contentCloseDurationFactor
        // Omni-strength construction for every card; frame widgets skip the
        // open delay so pocket and content start on the same beat.
        freeStanding: true
        openDelayFactor: card.frameAttached ? 0 : card.contentOpenDelayFactor
    }

    Timer {
        id: closeHoldTimer

        interval: Math.round(card.animationDuration * card.closeDurationFactor) + 40
        repeat: false
        onTriggered: card._closing = false
    }

}
