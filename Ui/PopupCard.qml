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
    property int padding: Style.spacing.popupPadding
    property int paddingTop: padding
    property int paddingRight: padding
    property int paddingBottom: padding
    property int paddingLeft: padding
    property int contentWidth: Style.space(280)
    property int contentHeight: Style.space(200)
    property color borderColor: Color.popups.border
    property var borderSpec: Border.localOrSurfaceSpec("popups", "border", borderColor, Color.popups.border, Math.max(1, Style.space(2)))
    property bool open: false
    property bool centerOnBar: false
    property bool alignToFrameRight: true
    property bool alignToFrameLeft: false
    property bool frameAttachLeft: false
    property bool frameAttachRight: true
    property bool frameAttachBottom: false
    // "click" — uses HyprlandFocusGrab so clicking outside dismisses the popup.
    // "hover" — passive overlay; the owning widget controls open via hover.
    property string triggerMode: "click"
    readonly property var coordinatorKey: owner || root
    readonly property var anchorWindow: anchorItem ? anchorItem.QsWindow.window : null
    readonly property var popupScreen: anchorWindow ? anchorWindow.screen : null
    readonly property bool containsMouse: cardHover.hovered
    readonly property real screenW: popupScreen ? popupScreen.width : 0
    readonly property real screenH: popupScreen ? popupScreen.height : 0
    readonly property real barW: anchorWindow ? anchorWindow.width : 0
    readonly property real barH: anchorWindow ? anchorWindow.height : 0
    readonly property real availableCardWidth: screenW > 0 ? Math.max(120, screenW - ((bar && (bar.position === "left" || bar.position === "right")) ? barW : 0) - root.effectiveMargin * 2) : 0
    readonly property real availableCardHeight: screenH > 0 ? Math.max(120, screenH - ((bar && (bar.position === "top" || bar.position === "bottom")) ? barH : 0) - root.effectiveMargin * 2) : 0
    readonly property real verticalContentInset: paddingTop + paddingBottom + (frameAttached ? 0 : Border.top(borderSpec) + Border.bottom(borderSpec))
    readonly property var chromeShell: bar && bar.shell ? bar.shell : null
    readonly property bool frameAttached: !!chromeShell && bar.position === "top"
    readonly property real effectiveGap: frameAttached ? -1 : margin
    readonly property real frameLeftInset: frameAttached ? Math.max(0, chromeShell.chromeState.frameThickness - 2) : margin
    readonly property real frameRightInset: frameAttached ? chromeShell.chromeState.frameThickness + 2 : margin
    readonly property real effectiveMargin: frameLeftInset
    readonly property real joinRadius: frameAttached ? chromeShell.frameCornerRadius : 0
    readonly property string chromeOwner: "popup:" + (owner && owner.moduleName ? owner.moduleName : String(coordinatorKey))
    property rect lastContentRect: Qt.rect(0, 0, 0, 0)
    property bool contentMorphQueued: false
    default property alias contentItem: contentHolder.children

    function publishChrome() {
        if (!frameAttached || !chromeShell || !chromeShell.chromeState)
            return ;

        if (!open || !popupScreen || contentWidth <= 0 || contentHeight <= 0) {
            chromeShell.chromeState.clear(chromeOwner);
            return ;
        }
        chromeShell.chromeState.publish(chromeOwner, popupScreen.name, popupAnchor.rect.x, popupAnchor.rect.y, contentWidth, contentHeight, frameAttachLeft, frameAttachRight, frameAttachBottom);
    }

    function targetContentRect() {
        const left = card.contentLeftInset + paddingLeft + joinRadius;
        const top = card.contentTopInset + paddingTop;
        const right = card.contentRightInset + paddingRight + joinRadius;
        const bottom = card.contentBottomInset + paddingBottom;
        return Qt.rect(popupAnchor.rect.x + left, popupAnchor.rect.y + top,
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
    implicitWidth: contentWidth
    implicitHeight: contentHeight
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
    // grab and we close the popup. Skipped for hover-mode popups so the cursor
    // can move freely between the trigger and the popup.
    HyprlandFocusGrab {
        active: root.open && root.triggerMode === "click"
        windows: root.anchorWindow ? [root, root.anchorWindow] : [root]
        onCleared: root.close()
    }

    anchor {
        id: popupAnchor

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
            var popupWidth = root.implicitWidth;
            var popupHeight = root.implicitHeight;
            var localX = target.width / 2 - popupWidth / 2;
            var localY = target.height + root.effectiveGap;
            if (root.bar.position === "bottom") {
                localY = -popupHeight - root.effectiveGap;
            } else if (root.bar.position === "left") {
                localX = target.width + root.effectiveGap;
                localY = target.height / 2 - popupHeight / 2;
            } else if (root.bar.position === "right") {
                localX = -popupWidth - root.effectiveGap;
                localY = target.height / 2 - popupHeight / 2;
            }
            var window = target.QsWindow.window;
            if (!window)
                return ;

            if (root.centerOnBar) {
                var cx = 0;
                var cy = 0;
                if (root.bar.position === "top" || root.bar.position === "bottom") {
                    cx = window.width / 2 - popupWidth / 2;
                    cy = root.bar.position === "bottom" ? -popupHeight - root.effectiveGap : window.height + root.effectiveGap;
                    cx = Math.max(root.effectiveMargin, Math.min(cx, window.width - popupWidth - root.effectiveMargin));
                } else {
                    cx = root.bar.position === "left" ? window.width + root.effectiveGap : -popupWidth - root.effectiveGap;
                    cy = window.height / 2 - popupHeight / 2;
                    cy = Math.max(root.effectiveMargin, Math.min(cy, window.height - popupHeight - root.effectiveMargin));
                }
                popupAnchor.rect.x = Math.round(cx);
                popupAnchor.rect.y = Math.round(cy);
                Qt.callLater(root.publishChrome);
                root.queueContentMorph();
                return ;
            }
            var point = window.contentItem.mapFromItem(target, localX, localY);
            if (root.frameAttached) {
                if (root.alignToFrameLeft)
                    point.x = root.frameLeftInset;
                else if (root.alignToFrameRight)
                    point.x = window.width - root.frameRightInset - popupWidth;
            }
            if (root.bar.position === "top" || root.bar.position === "bottom")
                point.x = Math.max(root.effectiveMargin, Math.min(point.x, window.width - popupWidth - root.effectiveMargin));
            else
                point.y = Math.max(root.effectiveMargin, Math.min(point.y, window.height - popupHeight - root.effectiveMargin));
            popupAnchor.rect.x = Math.round(point.x);
            popupAnchor.rect.y = Math.round(point.y);
            Qt.callLater(root.publishChrome);
            root.queueContentMorph();
        }
    }

    BorderSurface {
        id: card

        anchors.fill: parent
        color: root.frameAttached ? "transparent" : Color.popups.background
        borderSpec: root.frameAttached ? Border.none() : root.borderSpec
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
                morphOrigin: Qt.vector2d(popupAnchor.rect.x + contentHolder.x,
                                         popupAnchor.rect.y + contentHolder.y)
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
            x: contentMorph.fromRect.x - popupAnchor.rect.x
            y: contentMorph.fromRect.y - popupAnchor.rect.y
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

    PopupContentTransition {
        id: contentTransition

        duration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
        onClosed: root.publishChrome()
    }

    PopupMorphTransition {
        id: contentMorph

        duration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
    }

}
