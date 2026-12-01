import qs.fx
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
    // A fullscreen window owns the whole output, so Chrome/ShellVisual unmaps
    // the desktop frame there. With no rail to cut into, a card that still
    // called itself frame-attached would paint no border, no shadow and a
    // transparent body, and would keep publishing a pocket nothing draws.
    readonly property bool screenFullscreen: !!chromeShell
        && typeof chromeShell.screenHasFullscreen === "function"
        && chromeShell.screenHasFullscreen(root.panelScreen)
    readonly property bool frameAttached: !!chromeShell && bar.position === "top" && !screenFullscreen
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
    // fx/BootGlitch reads `accent`, `ink` and `animationDuration` off its
    // theme. Resolved here so a host without a chromeShell still loads.
    readonly property QtObject glitchTheme: QtObject {
        readonly property color accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
        readonly property color ink: Color.panels.text
        readonly property int animationDuration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
    }
    // The card's painted height. Content lays out at the target height at
    // once; the card (and the frame pocket it publishes) eases to it while
    // clipping the content, so rows never paint outside the panel first.
    // The surface keeps the larger of the two sizes for the length of the beat.
    readonly property int resizeDuration: chromeShell ? chromeShell.animationDuration : Style.animationDuration
    readonly property bool resizeAnimated: open && contentTransition.phase > 0.999 && resizeDuration > 0
    readonly property bool resizing: shownHeightAnimation.running
    readonly property real surfaceContentHeight: Math.max(contentHeight, shownHeight)
    property real shownHeight: contentHeight

    Behavior on shownHeight {
        enabled: root.resizeAnimated

        NumberAnimation {
            id: shownHeightAnimation

            duration: root.resizeDuration
            easing.type: Easing.OutCubic
        }
    }

    onShownHeightChanged: publishChrome()

    // Resize glitch (fx/ResizeGlitch, as Ui/KeyboardPanel, height-only): the
    // geometry eases, and the strip a resize uncovers (or drops) constructs
    // (or dissolves) in binary sections as the edge passes — the open beat's
    // ContentGlitch at a quarter of its block size. Free-standing, the card's
    // border and shadow drop for the beat; attached, Chrome/FrameBorder does
    // the same for the pocket. Rects are card-local: the content holder rides
    // the card's top, so on every bar edge the strip is at the bottom of the
    // content and the sweep runs top → bottom.
    readonly property bool resizeGlitchActive: resizeGlitch.active

    // From the card as painted right now, so a retarget mid-beat starts from
    // what is on screen. Width snaps on this card; only height morphs.
    function beginResizeGlitch() {
        if (resizeAnimated)
            resizeGlitch.begin(Qt.rect(0, 0, contentWidth, card.height),
                               Qt.rect(0, 0, contentWidth, contentHeight));
    }

    onContentHeightChanged: beginResizeGlitch()

    default property alias contentItem: contentHolder.children

    // Detaching mid-card (a window went fullscreen while the popup was up)
    // must drop the pocket, or the frame would come back carrying a stale one.
    onFrameAttachedChanged: {
        if (!frameAttached && chromeShell && chromeShell.chromeState)
            chromeShell.chromeState.clear(chromeOwner);
        else
            publishChrome();
    }

    function publishChrome() {
        if (!frameAttached || !chromeShell || !chromeShell.chromeState)
            return ;

        if (!open || !panelScreen || contentWidth <= 0 || contentHeight <= 0) {
            chromeShell.chromeState.clear(chromeOwner);
            return ;
        }
        chromeShell.chromeState.publish(chromeOwner, panelScreen.name, cardOriginX, cardOriginY + card.y - shadowSpill, contentWidth, shownHeight, frameAttachLeft, frameAttachRight, frameAttachBottom, resizing);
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
    implicitHeight: surfaceContentHeight + shadowSpill * 2

    // Keep the shadow ring click-through: without this the surface would eat
    // pointer events for `spill` px around every edge of the card.
    mask: Region {
        x: root.shadowSpill
        y: card.y
        width: root.contentWidth
        height: root.shownHeight
    }
    onOpenChanged: {
        // Never keep resizing through a close: the pocket keeps the last
        // published size, so the card freezes there and reopens settled.
        shownHeightAnimation.stop();
        resizeGlitch.stop();
        if (open)
            shownHeight = Qt.binding(function() { return root.contentHeight; });
        else
            shownHeight = card.height;
        if (open) {
            contentTransition.open(contentTransition.phase < 0.001);
            bodyGlitch.open(true);
        } else {
            contentTransition.close();
            bodyGlitch.close();
        }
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
    // A panel torn down while published (plugin reload, bar rebuild, output
    // replug) must take its pocket with it; per-owner entries never expire.
    Component.onDestruction: {
        if (chromeShell && chromeShell.chromeState)
            chromeShell.chromeState.clear(chromeOwner);
    }
    Component.onCompleted: {
        contentTransition.stopAt(root.open ? 1 : 0);
        bodyGlitch.stopAt(root.open ? 1 : 0);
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
            // Placement runs on the surface's card slot; mid-shrink that is
            // still the larger, pre-resize height.
            var panelHeight = root.surfaceContentHeight;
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
        }
    }

    // Free-standing, this card is the surface that owns its own background, so
    // the background is part of what constructs — the arrangement the launcher
    // card uses (plugins/menu/Menu.qml): the whole surface is layered through
    // ContentGlitch, the shadow moves out to a sibling because a layer clips
    // children to item bounds, a BootGlitch overlay rides along, and the open
    // lead-in drops to the launcher's short one. Attached, none of that
    // applies: the pocket Chrome/FrameBorder carves IS the background and
    // FrameBorder constructs it, so only the glyphs need a pass and they wait
    // half a duration for the pocket to finish.
    CardShadow {
        id: cardShadow

        anchors.fill: card
        radius: card.radius
        inset: card.paintInset
        open: root.open
        active: !root.frameAttached
    }

    BorderSurface {
        id: card

        x: root.shadowSpill
        // A bottom bar's card hangs from the bottom of its slot, so it grows
        // and shrinks toward the bar like every other edge.
        y: root.shadowSpill + (root.bar && root.bar.position === "bottom"
            ? root.surfaceContentHeight - root.shownHeight : 0)
        width: root.contentWidth
        height: root.shownHeight
        clip: root.resizing || !root.open
        color: root.frameAttached ? "transparent" : Color.panels.detachedBackground
        borderSpec: root.frameAttached ? Border.none() : root.borderSpec
        borderShown: !resizeGlitch.chromeHidden
        // Frame-attached, Chrome/WidgetBorder casts this as part of the frame
        // silhouette; free-standing it casts its own into the spill ring the
        // surface was grown by above — as the sibling above, not through
        // BorderSurface.shadow, which sits inside the construction layer.
        shadow: false
        padding: 0
        radius: root.chromeShell ? root.chromeShell.frameCornerRadius : Style.frameCornerRadius
        layer.enabled: !root.frameAttached && contentTransition.layerRequired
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
            corner: root.chromeShell ? root.chromeShell.frameCornerRadius : Style.frameCornerRadius
            cornerPower: root.chromeShell ? root.chromeShell.contentCornerPower : 4
            accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
        }

        // The lit-cell overlay FrameBorder runs inside an attached pocket,
        // which a free-standing card hosts itself (fx/BootGlitch: "free-
        // standing ones draw both in CardWindow").
        BootGlitch {
            id: bodyGlitch

            anchors.fill: parent
            visible: !root.frameAttached
            theme: root.glitchTheme
            // The raised profile Chrome/FrameBorder gives the pocket: a flat
            // fill cannot reveal source displacement on its own.
            strength: 0.52
            density: 0.24
            split: 0.88
            corner: card.radius
            cornerPower: root.chromeShell ? root.chromeShell.contentCornerPower : 4
            openDuration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
            resolutionPixels: contentTransition.resolutionPixels
        }

        Item {
            id: contentHolder

            // Sized from the target height, not the animated card, so the
            // content never relayouts on every frame of a resize.
            x: card.contentLeftInset + root.paddingLeft + root.joinRadius
            y: card.contentTopInset + root.paddingTop
            width: Math.max(0, root.contentWidth - x - card.contentRightInset - root.paddingRight - root.joinRadius)
            height: Math.max(0, root.contentHeight - y - card.contentBottomInset - root.paddingBottom)
            visible: contentTransition.contentVisible
            // Only a growing resize glitches the live content; a shrink leaves
            // it untouched so fx/ResizeGlitch's snapshot keeps reading the item itself
            // (toggling a layer on swaps the snapshot onto the live layer).
            // Free-standing, the resize glitch is this content-only pass: a
            // resize waits for the open beat to settle, so the card-level
            // layer above is off for its whole length and the body, border
            // and silhouette stay native.
            layer.enabled: (root.frameAttached && contentTransition.layerRequired) || resizeGlitch.growing
            layer.smooth: false

            layer.effect: ContentGlitch {
                sectionReveal: true
                // Frame pockets retain their top-origin sweep; free-standing
                // cards construct from their true surface centre. A resize
                // glitch always sweeps toward the edge it uncovers.
                sectionDirectional: root.frameAttached || resizeGlitch.growing
                progress: resizeGlitch.growing ? resizeGlitch.progress : contentTransition.progress
                quality: contentTransition.quality
                resolutionPixels: contentTransition.resolutionPixels
                direction: resizeGlitch.growing ? resizeGlitch.direction : Qt.vector2d(0, 1)
                seed: resizeGlitch.growing ? resizeGlitch.seed : contentTransition.seed
                morphMaskEnabled: resizeGlitch.growing
                // Holder-local pixels to card-local coordinates.
                morphOrigin: Qt.vector2d(contentHolder.x, contentHolder.y)
                morphFromRect: resizeGlitch.fromVector
                morphToRect: resizeGlitch.toVector
                morphEffectRect: resizeGlitch.effectVector
                morphPixelScale: resizeGlitch.pixelScale
                splitStrength: contentTransition.splitStrength
                splitPixels: contentTransition.splitPixels
                // The card clips the content while it resizes; a content
                // squircle here would shave the holder's corners mid-beat.
                corner: root.frameAttached ? 0 : (resizeGlitch.growing ? 0 : (root.chromeShell ? root.chromeShell.contentCornerRadius : Style.contentCornerRadius))
                cornerPower: root.chromeShell ? root.chromeShell.contentCornerPower : 4
                accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
            }

        }

        // Times the content to the moving edge: a grow constructs the strip
        // it uncovers (through the holder's layer above), a shrink dissolves
        // the rows it drops (drawn here, over the live content).
        ResizeGlitch {
            id: resizeGlitch

            content: contentHolder
            contentOrigin: Qt.point(contentHolder.x, contentHolder.y)
            paintedSize: Qt.size(root.contentWidth, root.shownHeight)
            duration: root.resizeDuration
            shadow: root.frameAttached ? null : cardShadow
            accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
        }

        HoverHandler {
            id: cardHover
        }

    }

    PanelContentTransition {
        id: contentTransition

        duration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
        // The default half-duration wait is the frame's: glyphs hold back until
        // FrameBorder has carved the pocket they appear inside. Free-standing
        // there is no pocket to wait for, and the wait reads as the card's body
        // appearing whole and then sitting empty — so take the launcher's much
        // shorter lead-in (fx/PanelGlitchTransition.openDelayFactor).
        delayFactor: root.frameAttached ? 0.5 : 0.1
        onClosed: root.publishChrome()
    }


}
