import "../fx"
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons

PopupWindow {
    id: root

    required property Item anchorItem
    required property QtObject bar
    property var owner: null
    property int margin: Style.gapsOut
    property int padding: Style.spacing.panelCardPadding
    property int paddingTop: padding
    property int paddingRight: padding
    property int paddingBottom: padding
    property int paddingLeft: padding
    property int contentWidth: Style.space(280)
    property int contentHeight: Style.space(200)
    property color borderColor: Color.panels.border
    property var borderSpec: Border.localOrSurfaceSpec("panels", "border", borderColor, Color.panels.border, Math.max(1, Style.space(2)))
    property bool open: false
    property bool centerOnBar: false
    property bool alignToFrameRight: true
    property bool alignToFrameLeft: false
    property bool frameAttachLeft: false
    property bool frameAttachRight: true
    property bool frameAttachBottom: false
    // "click" — uses HyprlandFocusGrab so clicking outside dismisses the panel.
    // "hover" — passive overlay; the owning widget controls open via hover.
    property string triggerMode: "click"
    readonly property var coordinatorKey: owner || root
    readonly property var anchorWindow: anchorItem ? anchorItem.QsWindow.window : null
    readonly property var panelScreen: anchorWindow ? anchorWindow.screen : null
    readonly property bool containsMouse: cardHover.hovered
    readonly property real screenW: panelScreen ? panelScreen.width : 0
    readonly property real screenH: panelScreen ? panelScreen.height : 0
    // EdgeSpillWindow is intentionally larger than the visible bar. Placement
    // and available-space calculations consume its visual geometry so a native
    // effect gutter never becomes layout spacing.
    readonly property rect barRect: {
        if (!anchorWindow)
            return Qt.rect(0, 0, 0, 0);

        if ("visualRect" in anchorWindow)
            return anchorWindow.visualRect;

        return Qt.rect(0, 0, anchorWindow.width, anchorWindow.height);
    }
    readonly property real barW: barRect.width
    readonly property real barH: barRect.height
    readonly property real availableCardWidth: screenW > 0 ? Math.max(120, screenW - ((bar && (bar.position === "left" || bar.position === "right")) ? barW : 0) - root.edgeInset * 2) : 0
    readonly property real availableCardHeight: screenH > 0 ? Math.max(120, screenH - ((bar && (bar.position === "top" || bar.position === "bottom")) ? barH : 0) - root.edgeInset * 2) : 0
    readonly property real verticalContentInset: paddingTop + paddingBottom + (frameAttached ? 0 : Border.top(borderSpec) + Border.bottom(borderSpec))
    readonly property var chromeShell: bar && bar.shell ? bar.shell : null
    readonly property bool frameAttached: !!chromeShell && bar.position === "top"
    readonly property real effectiveGap: frameAttached ? -1 : margin
    readonly property real frameLeftInset: frameAttached ? Math.max(0, chromeShell.chromeState.frameThickness - 2) : margin
    readonly property real frameRightInset: frameAttached ? chromeShell.chromeState.frameThickness + 2 : margin
    readonly property real effectiveMargin: frameLeftInset
    readonly property real joinRadius: frameAttached ? chromeShell.frameCornerRadius : 0
    // A free-standing card casts a shadow, and an xdg-popup surface is sized to
    // its content — so the surface is grown by the tail on every side and the
    // card inset back into the middle of it. The extra ring is masked out of the
    // input region below, so it stays purely visual. Frame-attached pockets are
    // cast by Chrome/WidgetBorder and want the surface flush with the content.
    readonly property real shadowSpill: frameAttached ? 0 : Style.shadow.spill
    // How far the *card* must stay from the screen edge. The shadow ring is
    // part of the surface, and the compositor slides a constrained xdg-popup
    // back into view — so a card clamped only to `margin` would be nudged
    // sideways by the overflow the moment it approached an edge. This bounds
    // both the placement below and the size caps the content is fitted to.
    readonly property real edgeInset: Math.max(effectiveMargin, shadowSpill)
    // Card top-left, in the same space as `panelAnchor.rect` — the space the
    // morph rectangles and chrome publications are expressed in.
    readonly property real cardOriginX: panelAnchor.rect.x + shadowSpill
    readonly property real cardOriginY: panelAnchor.rect.y + shadowSpill
    readonly property string chromeOwner: "panel:" + (owner && owner.moduleName ? owner.moduleName : String(coordinatorKey))
    property rect lastContentRect: Qt.rect(0, 0, 0, 0)
    property bool contentMorphQueued: false
    default property alias contentItem: contentHolder.children

    function publishChrome() {
        if (!frameAttached || !chromeShell || !chromeShell.chromeState)
            return ;

        if (!open || !panelScreen || contentWidth <= 0 || contentHeight <= 0) {
            chromeShell.chromeState.clear(chromeOwner);
            return ;
        }
        chromeShell.chromeState.publish(chromeOwner, panelScreen.name, cardOriginX, cardOriginY, contentWidth, contentHeight, frameAttachLeft, frameAttachRight, frameAttachBottom);
    }

    function targetContentRect() {
        const left = card.contentLeftInset + paddingLeft + joinRadius;
        const top = card.contentTopInset + paddingTop;
        const right = card.contentRightInset + paddingRight + joinRadius;
        const bottom = card.contentBottomInset + paddingBottom;
        return Qt.rect(cardOriginX + left, cardOriginY + top,
                       Math.max(0, contentWidth - left - right),
                       Math.max(0, contentHeight - top - bottom));
    }

    function queueContentMorph() {
        if (contentMorphQueued)
            return;

        contentMorphQueued = true;
        Qt.callLater(function() {
            root.contentMorphQueued = false;
            root.updateContentMorph();
        });
    }

    function updateContentMorph() {
        const next = targetContentRect();
        const previous = lastContentRect.width > 0 && lastContentRect.height > 0
            ? lastContentRect : next;
        lastContentRect = next;
        if (!open || contentTransition.phase < 0.999) {
            contentMorph.stopAtTarget(next);
            return;
        }
        contentMorph.retarget(previous, next);
    }

    function fittedContentWidth(width, cap) {
        var desired = Math.max(1, Number(width) || 1);
        var maxWidth = root.availableCardWidth > 0 ? root.availableCardWidth : desired;
        if (cap !== undefined && Number(cap) > 0)
            maxWidth = Math.min(maxWidth, Number(cap));

        return Math.round(Math.min(desired, maxWidth));
    }

    function fittedContentHeight(implicitHeight, cap) {
        var desired = Math.max(root.verticalContentInset, (Number(implicitHeight) || 0) + root.verticalContentInset);
        var maxHeight = root.availableCardHeight > 0 ? root.availableCardHeight : desired;
        if (cap !== undefined && Number(cap) > 0)
            maxHeight = Math.min(maxHeight, Number(cap));

        return Math.round(Math.min(desired, maxHeight));
    }

    function cappedContentHeight(height) {
        var desired = Math.max(root.verticalContentInset, Number(height) || root.verticalContentInset);
        var maxHeight = root.availableCardHeight > 0 ? root.availableCardHeight : desired;
        return Math.round(Math.min(desired, maxHeight));
    }

    function close() {
        if (owner && "close" in owner)
            owner.close();
        else
            root.open = false;
    }

    visible: open || contentTransition.phase > 0.001
    color: "transparent"
    implicitWidth: contentWidth + shadowSpill * 2
    implicitHeight: contentHeight + shadowSpill * 2

    // Keep the shadow ring click-through: without this the surface would eat
    // pointer events for `spill` px around every edge of the card.
    mask: Region {
        x: root.shadowSpill
        y: root.shadowSpill
        width: root.contentWidth
        height: root.contentHeight
    }
    onContentWidthChanged: queueContentMorph()
    onContentHeightChanged: queueContentMorph()
    onOpenChanged: {
        const targetRect = targetContentRect();
        lastContentRect = targetRect;
        contentMorph.stopAtTarget(targetRect);
        if (open)
            contentTransition.open(contentTransition.phase < 0.001);
        else
            contentTransition.close();
        if (open) {
            // PopupWindow anchoring settles asynchronously. Publish the new
            // rectangle before asking the bar to close the previous owner so
            // FrameBorder can transfer a shared-space pocket without a 1→0 gap.
            Qt.callLater(function() {
                if (!root.open)
                    return;

                root.publishChrome();
                if (root.bar)
                    root.bar.requestPopout(root.coordinatorKey);
            });
        } else {
            Qt.callLater(root.publishChrome);
            if (bar && bar.activePopout === coordinatorKey)
                bar.releasePopout(coordinatorKey);
        }
    }
    Component.onCompleted: {
        contentTransition.stopAt(root.open ? 1 : 0);
        lastContentRect = targetContentRect();
        contentMorph.stopAtTarget(lastContentRect);
    }

    // Outside-click dismissal via Hyprland's focus grab. While `active`, input
    // is routed only to the listed windows; clicking anywhere else clears the
    // grab and we close the panel. Skipped for hover-mode panels so the cursor
    // can move freely between the trigger and the panel.
    HyprlandFocusGrab {
        active: root.open && root.triggerMode === "click"
        windows: root.anchorWindow ? [root, root.anchorWindow] : [root]
        onCleared: root.close()
    }

    anchor {
        id: panelAnchor

        window: anchorItem ? anchorItem.QsWindow.window : null
        adjustment: PopupAdjustment.Slide
        edges: Edges.Top | Edges.Left
        gravity: Edges.Bottom | Edges.Right
        rect.width: 1
        rect.height: 1
        onAnchoring: {
            if (!root.anchorItem || !root.bar)
                return ;

            var target = root.anchorItem;
            // The card, not the surface: the surface carries `shadowSpill` of
            // transparent margin that must not enter placement or clamping.
            var panelWidth = root.contentWidth;
            var panelHeight = root.contentHeight;
            var localX = target.width / 2 - panelWidth / 2;
            var localY = target.height + root.effectiveGap;
            if (root.bar.position === "bottom") {
                localY = -panelHeight - root.effectiveGap;
            } else if (root.bar.position === "left") {
                localX = target.width + root.effectiveGap;
                localY = target.height / 2 - panelHeight / 2;
            } else if (root.bar.position === "right") {
                localX = -panelWidth - root.effectiveGap;
                localY = target.height / 2 - panelHeight / 2;
            }
            var window = target.QsWindow.window;
            if (!window)
                return ;

            var edge = root.edgeInset;
            if (root.centerOnBar) {
                var cx = 0;
                var cy = 0;
                if (root.bar.position === "top" || root.bar.position === "bottom") {
                    cx = root.barRect.x + root.barW / 2 - panelWidth / 2;
                    cy = root.bar.position === "bottom" ? root.barRect.y - panelHeight - root.effectiveGap : root.barRect.y + root.barH + root.effectiveGap;
                    cx = Math.max(root.barRect.x + edge, Math.min(cx, root.barRect.x + root.barW - panelWidth - edge));
                } else {
                    cx = root.bar.position === "left" ? root.barRect.x + root.barW + root.effectiveGap : root.barRect.x - panelWidth - root.effectiveGap;
                    cy = root.barRect.y + root.barH / 2 - panelHeight / 2;
                    cy = Math.max(root.barRect.y + edge, Math.min(cy, root.barRect.y + root.barH - panelHeight - edge));
                }
                panelAnchor.rect.x = Math.round(cx) - root.shadowSpill;
                panelAnchor.rect.y = Math.round(cy) - root.shadowSpill;
                Qt.callLater(root.publishChrome);
                root.queueContentMorph();
                return ;
            }
            var point = window.contentItem.mapFromItem(target, localX, localY);
            if (root.frameAttached) {
                if (root.alignToFrameLeft)
                    point.x = root.frameLeftInset;
                else if (root.alignToFrameRight)
                    point.x = root.barRect.x + root.barW - root.frameRightInset - panelWidth;
            }
            if (root.bar.position === "top" || root.bar.position === "bottom")
                point.x = Math.max(root.barRect.x + edge, Math.min(point.x, root.barRect.x + root.barW - panelWidth - edge));
            else
                point.y = Math.max(root.barRect.y + edge, Math.min(point.y, root.barRect.y + root.barH - panelHeight - edge));
            panelAnchor.rect.x = Math.round(point.x) - root.shadowSpill;
            panelAnchor.rect.y = Math.round(point.y) - root.shadowSpill;
            Qt.callLater(root.publishChrome);
            root.queueContentMorph();
        }
    }

    BorderSurface {
        id: card

        x: root.shadowSpill
        y: root.shadowSpill
        width: root.contentWidth
        height: root.contentHeight
        color: root.frameAttached ? "transparent" : Color.panels.background
        borderSpec: root.frameAttached ? Border.none() : root.borderSpec
        // Frame-attached, Chrome/WidgetBorder casts this as part of the frame
        // silhouette; free-standing, it casts its own into the spill ring the
        // surface was grown by above.
        shadow: !root.frameAttached
        chromeOpen: root.open
        padding: 0
        radius: root.chromeShell ? root.chromeShell.frameCornerRadius : Style.frameCornerRadius
        opacity: 1

        Item {
            id: contentHolder

            anchors.fill: parent
            anchors.topMargin: card.contentTopInset + root.paddingTop
            anchors.rightMargin: card.contentRightInset + root.paddingRight + root.joinRadius
            anchors.bottomMargin: card.contentBottomInset + root.paddingBottom
            anchors.leftMargin: card.contentLeftInset + root.paddingLeft + root.joinRadius
            visible: contentTransition.contentVisible
            layer.enabled: contentTransition.layerRequired || contentMorph.active
            layer.smooth: false

            layer.effect: ContentGlitch {
                sectionReveal: true
                // Frame pockets retain their top-origin sweep; free-standing
                // cards construct from their true surface centre.
                sectionDirectional: root.frameAttached
                progress: contentMorph.active ? contentMorph.progress : contentTransition.progress
                quality: contentMorph.active ? contentMorph.quality : contentTransition.quality
                resolutionPixels: contentMorph.active ? contentMorph.resolutionPixels : contentTransition.resolutionPixels
                direction: Qt.vector2d(0, 1)
                seed: contentMorph.active ? contentMorph.seed : contentTransition.seed
                splitStrength: contentTransition.splitStrength
                splitPixels: contentTransition.splitPixels
                corner: root.frameAttached ? 0 : (root.chromeShell ? root.chromeShell.contentCornerRadius : Style.contentCornerRadius)
                cornerPower: root.chromeShell ? root.chromeShell.contentCornerPower : 4
                accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
                morphMaskEnabled: contentMorph.active
                morphOrigin: Qt.vector2d(root.cardOriginX + contentHolder.x,
                                         root.cardOriginY + contentHolder.y)
                morphFromRect: Qt.vector4d(contentMorph.fromRect.x,
                                           contentMorph.fromRect.y,
                                           contentMorph.fromRect.width,
                                           contentMorph.fromRect.height)
                morphToRect: Qt.vector4d(contentMorph.toRect.x,
                                         contentMorph.toRect.y,
                                         contentMorph.toRect.width,
                                         contentMorph.toRect.height)
                morphEffectRect: Qt.vector4d(contentMorph.effectRect.x,
                                             contentMorph.effectRect.y,
                                             contentMorph.effectRect.width,
                                             contentMorph.effectRect.height)
                morphInset: contentMorph.inset
                morphOutset: contentMorph.outset
            }

        }

        ShaderEffectSource {
            id: previousContentSource

            sourceItem: contentHolder
            live: !contentMorph.active
            recursive: true
            hideSource: false
            visible: false
            sourceRect: Qt.rect(0, 0,
                                Math.max(1, contentMorph.fromRect.width),
                                Math.max(1, contentMorph.fromRect.height))
            textureSize: Qt.size(Math.max(1, Math.ceil(contentMorph.fromRect.width)),
                                 Math.max(1, Math.ceil(contentMorph.fromRect.height)))
        }

        ContentGlitch {
            x: contentMorph.fromRect.x - root.cardOriginX
            y: contentMorph.fromRect.y - root.cardOriginY
            width: contentMorph.fromRect.width
            height: contentMorph.fromRect.height
            visible: contentMorph.active && contentMorph.hasRemoval
            source: previousContentSource
            sectionReveal: true
            sectionDirectional: root.frameAttached
            progress: contentMorph.progress
            quality: contentMorph.quality
            resolutionPixels: contentMorph.resolutionPixels
            direction: Qt.vector2d(0, 1)
            seed: contentMorph.seed
            splitStrength: contentTransition.splitStrength
            splitPixels: contentTransition.splitPixels
            corner: root.frameAttached ? 0 : (root.chromeShell ? root.chromeShell.contentCornerRadius : Style.contentCornerRadius)
            cornerPower: root.chromeShell ? root.chromeShell.contentCornerPower : 4
            accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
            morphMaskEnabled: true
            morphDiscardStable: true
            morphOrigin: Qt.vector2d(contentMorph.fromRect.x,
                                     contentMorph.fromRect.y)
            morphFromRect: Qt.vector4d(contentMorph.fromRect.x,
                                       contentMorph.fromRect.y,
                                       contentMorph.fromRect.width,
                                       contentMorph.fromRect.height)
            morphToRect: Qt.vector4d(contentMorph.toRect.x,
                                     contentMorph.toRect.y,
                                     contentMorph.toRect.width,
                                     contentMorph.toRect.height)
            morphEffectRect: Qt.vector4d(contentMorph.effectRect.x,
                                         contentMorph.effectRect.y,
                                         contentMorph.effectRect.width,
                                         contentMorph.effectRect.height)
            morphInset: contentMorph.inset
            morphOutset: contentMorph.outset
        }

        HoverHandler {
            id: cardHover
        }

    }

    PanelContentTransition {
        id: contentTransition

        duration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
        onClosed: root.publishChrome()
    }

    PanelMorphTransition {
        id: contentMorph

        duration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
    }

}
