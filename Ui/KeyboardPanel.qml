// Layer-shell panel attached to a bar widget icon, designed for
// click-driven AND keyboard-driven panels (e.g. SUPER+CTRL+W summon).
// Built on PanelWindow with a brief WlrKeyboardFocus.Exclusive prime followed
// by OnDemand rather than PopupWindow (xdg-popup). The prime acquires focus
// both when the surface maps and when it reopens while still mapped for its
// fade-out. xdg-popups don't get that — they only receive keys after a
// click/hover routes focus through their parent surface — so keyboard-summoned
// panels fell flat without it.
// Exclusive would also grant map-time focus, but it makes Hyprland route
// *every* pointer event to the exclusive surface no matter which output
// the cursor is over, which leaves clicks on any other monitor unable to
// reach the dismissal surfaces below.
// API is a subset of Common.PanelCard: anchorItem, owner, bar, open,
// padding, margin, contentWidth/Height, centerOnBar, default contentItem.
// Missing on purpose (for now): triggerMode ("hover"), containsMouse.
// Positioning: full-screen layer-shell with the card placed inside at
// `cardOrigin`. We use the bar window's height/width for the perpendicular
// axis (away-from-bar) because mapToItem on the anchor returns
// bar-content-relative coords with internal layout offsets baked in
// (e.g. ~13px from the bar's vertical centering of its widget row). The
// parallel axis (along-the-bar) uses the anchor's content x/y since the
// bar spans full screen on that axis.

import "../fx"
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons

// Outside-click dismissal: an overlay MouseArea catches clicks, with the
// QsWindow.mask subtracting the bar strip so clicks on the bar still
// reach the bar widgets (activePopout coordinator hands off to another
// panel if the user clicks a different bar icon).
PanelWindow {
    // --- screen + lifetime ---------------------------------------------------
    // Keyboard focus follows `open` (NOT `visible`). The window remains
    // mapped during the fade-out so the opacity animation has something to
    // animate, but keyboard/click ownership must release the moment the
    // logical close fires — otherwise the user is locked out for 140ms.
    // --- popout coordination (same-bar single-popout model) -----------------
    // --- outside-click dismissal --------------------------------------------
    // The panel surface only spans the anchor's screen, and the compositor
    // hit-tests pointer input per output, so `dismissArea` above can never see
    // a click on another monitor. Give every other output a transparent twin
    // whose only job is to catch that click. They exist only while the panel is
    // logically open (not during the fade-out, matching `dismissArea.enabled`).
    // --- card ----------------------------------------------------------------

    id: root

    required property Item anchorItem
    required property QtObject bar
    property var owner: null
    property int margin: Style.gapsOut
    property int padding: Style.spacing.panelCardPadding
    property int paddingTop: Style.space(8)
    property int paddingRight: -8
    property int paddingBottom: Style.space(20)
    property int paddingLeft: Style.space(0)
    property int contentWidth: Style.space(280)
    property int contentHeight: Style.space(200)
    property var borderSpec: Border.surfaceSpec("panels", "border", Color.panels.border, Math.max(1, Style.space(2)))
    property bool centerOnBar: false
    // Top-bar panels live in the frame's upper-right corner by default. The
    // calendar opts out and stays centred, matching the previous desktop shell.
    property bool alignToFrameRight: true
    property bool alignToFrameLeft: false
    property bool frameAttachLeft: false
    property bool frameAttachRight: true
    property bool frameAttachBottom: false
    property bool open: false
    property int gap: Style.gapsOut // distance between bar edge and panel
    property bool popoutSwitching: false
    property bool popoutSwitchClosing: false
    property bool focusPrimed: false
    // Item that should take keyboard focus once the panel maps. Typically a
    // PanelKeyCatcher inside the panel content. Layer-shell grants focus to the
    // surface during the Exclusive prime, but Qt still needs an active-focus
    // target inside the surface for Keys.onPressed handlers to fire. Schedule
    // the focus through Qt.callLater so it runs after the surface is fully
    // mapped and child items have completed layout.
    property Item focusTarget: null
    default property alias contentItem: contentHolder.children
    readonly property var coordinatorKey: owner || root
    readonly property var anchorWindow: anchorItem ? anchorItem.QsWindow.window : null
    readonly property string barPos: bar ? bar.position : "top"
    readonly property var chromeShell: bar && bar.shell ? bar.shell : null
    readonly property bool frameAttached: !!chromeShell && barPos === "top"
    readonly property real effectiveGap: frameAttached ? -1 : gap
    readonly property real frameLeftInset: frameAttached ? Math.max(0, chromeShell.chromeState.frameThickness - 2) : margin
    readonly property real frameRightInset: frameAttached ? chromeShell.chromeState.frameThickness + 2 : margin
    readonly property real effectiveMargin: frameLeftInset
    readonly property real joinRadius: frameAttached ? chromeShell.frameCornerRadius : 0
    readonly property string chromeOwner: "panel:" + (owner && owner.moduleName ? owner.moduleName : String(coordinatorKey))
    property rect lastContentRect: Qt.rect(0, 0, 0, 0)
    property bool contentMorphQueued: false
    // Clickable region is the whole screen. Clicks in the bar strip are
    // forwarded to registered bar buttons so switching between panel icons
    // works in one click even when the overlay surface is above the bar.
    readonly property real _barStripSize: {
        if (!bar)
            return 0;

        var actual = (root.barPos === "top" || root.barPos === "bottom") ? root.barH : root.barW;
        return Math.max(bar.barSize, actual) + root.gap;
    }
    // Anchor item's position within the bar's content surface. For a
    // full-width top bar, the content x maps directly to screen x; the y
    // returned here has the bar's internal padding baked in (e.g. ~13px
    // from vertical centering of the widget row), which is why `cardOrigin`
    // below uses `barH` for the perpendicular axis instead of this y.
    readonly property point anchorScreenPos: {
        anchorWatcher.transform; // reactive dependency
        if (!anchorItem || !anchorWindow)
            return Qt.point(0, 0);

        return anchorItem.mapToItem(anchorWindow.contentItem, 0, 0);
    }
    readonly property real anchorW: anchorItem ? anchorItem.width : 0
    readonly property real anchorH: anchorItem ? anchorItem.height : 0
    readonly property real screenW: screen ? screen.width : 0
    readonly property real screenH: screen ? screen.height : 0
    readonly property real availableCardWidth: screenW > 0 ? Math.max(120, screenW - ((barPos === "left" || barPos === "right") ? barW + gap + effectiveMargin : effectiveMargin * 2)) : 0
    readonly property real availableCardHeight: screenH > 0 ? Math.max(120, screenH - ((barPos === "top" || barPos === "bottom") ? barH + gap + margin : margin * 2)) : 0
    readonly property real verticalContentInset: paddingTop + paddingBottom + (frameAttached ? 0 : Border.top(borderSpec) + Border.bottom(borderSpec))
    // Desired top-left of the card in screen coordinates. For the
    // perpendicular axis (away-from-bar) we anchor to the bar window's edge
    // directly — not the anchor item's y/x — because mapToItem(barContent)
    // returns coordinates in the bar's content space, which can be offset
    // from the bar surface's screen-anchored corner by internal layout
    // (centering wrappers, padding). The bar's surface IS aligned to its
    // anchored screen edge, so using `barW`/`barH` gives the right edge
    // regardless of how the bar's internal widgets are positioned. For the
    // parallel axis (along the bar) the anchor item's reported position is
    // still consistent with the bar content origin, so it's accurate for
    // centering the card under the icon.
    readonly property rect barRect: {
        if (!anchorWindow)
            return Qt.rect(0, 0, screenW, 0);

        if ("visualRect" in anchorWindow)
            return anchorWindow.visualRect;

        return Qt.rect(0, 0, anchorWindow.width, anchorWindow.height);
    }
    readonly property real barW: barRect.width
    readonly property real barH: barRect.height
    readonly property real nativeBarW: anchorWindow ? anchorWindow.width : screenW
    readonly property real nativeBarH: anchorWindow ? anchorWindow.height : 0
    readonly property point cardOrigin: {
        if (!anchorItem || !bar)
            return Qt.point(margin, margin);

        var x = 0, y = 0;
        if (centerOnBar && (barPos === "top" || barPos === "bottom")) {
            x = screenW / 2 - contentWidth / 2;
            y = barPos === "bottom" ? screenH - barH - contentHeight - effectiveGap : barH + effectiveGap;
        } else if (centerOnBar) {
            x = barPos === "left" ? barW + effectiveGap : screenW - barW - contentWidth - effectiveGap;
            y = screenH / 2 - contentHeight / 2;
        } else if (barPos === "bottom") {
            x = anchorScreenPos.x + anchorW / 2 - contentWidth / 2;
            y = screenH - barH - contentHeight - effectiveGap;
        } else if (barPos === "left") {
            x = barW + effectiveGap;
            y = anchorScreenPos.y + anchorH / 2 - contentHeight / 2;
        } else if (barPos === "right") {
            x = screenW - barW - contentWidth - effectiveGap;
            y = anchorScreenPos.y + anchorH / 2 - contentHeight / 2;
        } else {
            // "top" (default)
            x = anchorScreenPos.x + anchorW / 2 - contentWidth / 2;
            y = barH + effectiveGap;
        }
        if (frameAttached && barPos === "top" && !centerOnBar) {
            if (alignToFrameLeft)
                x = frameLeftInset;
            else if (alignToFrameRight)
                x = screenW - frameRightInset - contentWidth;
        }
        x = Math.max(effectiveMargin, Math.min(x, screenW - contentWidth - effectiveMargin));
        y = Math.max(effectiveMargin, Math.min(y, screenH - contentHeight - effectiveMargin));
        return Qt.point(Math.round(x), Math.round(y));
    }

    function publishChrome() {
        if (!frameAttached || !chromeShell || !chromeShell.chromeState)
            return ;

        if (!open || !screen || card.width <= 0 || card.height <= 0) {
            chromeShell.chromeState.clear(chromeOwner);
            return ;
        }
        chromeShell.chromeState.publish(chromeOwner, screen.name, card.x, card.y, card.width, card.height, frameAttachLeft, frameAttachRight, frameAttachBottom);
    }

    function targetContentRect() {
        const origin = cardOrigin;
        const left = card.contentLeftInset + paddingLeft + joinRadius;
        const top = card.contentTopInset + paddingTop;
        const right = card.contentRightInset + paddingRight + joinRadius;
        const bottom = card.contentBottomInset + paddingBottom;
        return Qt.rect(origin.x + left, origin.y + top,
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
        if (!open || contentTransition.phase < 0.999 || popoutSwitching) {
            contentMorph.stopAtTarget(next);
            return;
        }
        contentMorph.retarget(previous, next);
    }

    function close() {
        if (owner && "close" in owner)
            owner.close();
        else
            root.open = false;
    }

    function beginFocusPrime() {
        if (open && backingWindowVisible)
            focusPrimeTimer.restart();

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

    screen: anchorWindow ? anchorWindow.screen : null
    visible: open || contentTransition.phase > 0.001 || popoutSwitching
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-keyboard-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    // Prime with Exclusive on every open, then settle on OnDemand. Hyprland
    // focuses OnDemand when a surface first maps, but not when an already-mapped
    // fade-out surface changes from None back to OnDemand. Exclusive also takes
    // focus when the previously focused application has constrained the pointer.
    // The brief prime covers both cases; OnDemand then releases compositor-wide
    // pointer hit-testing so clicks can reach the dismissal windows below.
    WlrLayershell.keyboardFocus: open ? (focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None
    onBackingWindowVisibleChanged: beginFocusPrime()
    onContentWidthChanged: queueContentMorph()
    onContentHeightChanged: queueContentMorph()
    onCardOriginChanged: queueContentMorph()
    // Coordinate on `open`, not `visible`. `visible` lags into the fade-out
    // animation, which made ownership transfer to a sibling panel race.
    onOpenChanged: {
        const targetRect = targetContentRect();
        lastContentRect = targetRect;
        contentMorph.stopAtTarget(targetRect);
        if (open)
            contentTransition.open(contentTransition.phase < 0.001);
        else
            contentTransition.close();
        publishChrome();
        if (open) {
            focusPrimed = false;
            beginFocusPrime();
            if (focusTarget)
                Qt.callLater(function() {
                if (root.open && root.focusTarget)
                    root.focusTarget.forceActiveFocus();

            });

        } else {
            focusPrimeTimer.stop();
            focusPrimed = false;
        }
        if (!bar)
            return ;

        if (open) {
            popoutSwitchClosing = false;
            popoutSwitching = bar.activePopout && bar.activePopout !== coordinatorKey;
            bar.requestPopout(coordinatorKey);
            if (popoutSwitching)
                popoutSwitchTimer.restart();

        } else {
            popoutSwitchClosing = !!(owner && owner.popoutSwitchClosing);
            popoutSwitching = false;
            if (bar.activePopout === coordinatorKey)
                bar.releasePopout(coordinatorKey);

            if (popoutSwitchClosing)
                closeSwitchTimer.restart();

        }
    }
    Component.onCompleted: {
        contentTransition.stopAt(root.open ? 1 : 0);
        lastContentRect = targetContentRect();
        contentMorph.stopAtTarget(lastContentRect);
    }

    // Full-screen layer-shell. The visible card is positioned inside via
    // `cardOrigin`. The `mask` below makes the bar area click-through (so
    // the user can click another bar icon while the panel is open and the
    // activePopout coordinator swaps to that panel); everywhere else, the
    // overlay catches the click and dismisses via the MouseArea below.
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Track every layout change between the bar's contentItem and the
    // anchor item. `transform` updates whenever any item in that chain
    // moves/resizes, which is what makes the position binding below
    // actually reactive — mapToItem on its own is a one-shot.
    TransformWatcher {
        id: anchorWatcher

        a: anchorWindow ? anchorWindow.contentItem : null
        b: anchorItem
    }

    Timer {
        id: focusPrimeTimer

        // Leave enough time for multiple Qt/Wayland commit cycles after the
        // backing window becomes visible while keeping the compositor-wide
        // Exclusive phase imperceptibly short. This interval is covered by the
        // immediate hide/re-summon acceptance case.
        interval: 75
        onTriggered: {
            if (root.open) {
                root.focusPrimed = true;
            }
        }
    }

    Timer {
        id: popoutSwitchTimer

        interval: 150
        onTriggered: root.popoutSwitching = false
    }

    Timer {
        id: closeSwitchTimer

        interval: 1
        onTriggered: root.popoutSwitchClosing = false
    }

    // Catches clicks anywhere in the clickable region (i.e. everywhere on
    // screen except the bar strip, which is masked out). The card has its
    // own MouseArea below so clicks on it don't bubble up here. Disabled
    // during the fade-out so the dying overlay doesn't swallow clicks that
    // were meant for the apps behind it.
    MouseArea {
        id: dismissArea

        property bool hoveringBar: false

        function inBarRegion(px, py) {
            if (root.barPos === "bottom")
                return py >= root.screenH - root._barStripSize;

            if (root.barPos === "left")
                return px <= root._barStripSize;

            if (root.barPos === "right")
                return px >= root.screenW - root._barStripSize;

            return py <= root._barStripSize;
        }

        function barPoint(px, py) {
            if (root.barPos === "bottom")
                return Qt.point(px, py - (root.screenH - root.nativeBarH));

            if (root.barPos === "right")
                return Qt.point(px - (root.screenW - root.nativeBarW), py);

            return Qt.point(px, py);
        }

        function pressTargetAt(px, py) {
            if (!root.anchorWindow || !root.anchorWindow.contentItem || !root.bar || !root.bar.clickTargets)
                return null;

            var p = barPoint(px, py);
            var targets = root.bar.clickTargets;
            for (var i = targets.length - 1; i >= 0; i--) {
                var target = targets[i];
                if (!target || !target.triggerPress || target.visible === false || target.opacity === 0 || !target.mapToItem)
                    continue;

                if (root.bar.targetBelongsToWindow && !root.bar.targetBelongsToWindow(target, root.anchorWindow))
                    continue;

                var pos = root.anchorWindow.itemPosition(target);
                if (p.x >= pos.x && p.x <= pos.x + target.width && p.y >= pos.y && p.y <= pos.y + target.height)
                    return target;

            }
            return null;
        }

        function forwardBarClick(px, py, button) {
            if (button !== Qt.LeftButton && button !== Qt.RightButton && button !== Qt.MiddleButton)
                return false;

            var target = pressTargetAt(px, py);
            if (!target)
                return false;

            target.triggerPress(button);
            return true;
        }

        anchors.fill: parent
        enabled: root.open
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        cursorShape: hoveringBar ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: function(mouse) {
            hoveringBar = inBarRegion(mouse.x, mouse.y);
        }
        onExited: hoveringBar = false
        onClicked: function(mouse) {
            // While Exclusive is priming, Hyprland may route a click from another
            // output here with translated coordinates. Never interpret that as a
            // click on this output's bar.
            if (root.focusPrimed && inBarRegion(mouse.x, mouse.y) && forwardBarClick(mouse.x, mouse.y, mouse.button))
                return ;

            root.close();
        }
    }

    // Keyboard focus is None: these must catch the pointer without taking focus
    // from the panel when the cursor merely crosses onto their output.
    Variants {
        model: root.open ? Quickshell.screens : []

        delegate: Component {
            PanelWindow {
                required property var modelData

                screen: modelData
                // Compare by output name: the anchor screen must be known before any
                // twin maps, or a twin would cover the panel's own output.
                visible: root.open && !!root.screen && modelData.name !== root.screen.name
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.namespace: "omarchy-keyboard-panel-dismiss"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    onPressed: root.close()
                }

            }

        }

    }

    BorderSurface {
        id: card

        x: root.cardOrigin.x
        y: root.cardOrigin.y
        width: root.contentWidth
        height: root.contentHeight
        color: root.frameAttached ? "transparent" : Color.panels.background
        borderSpec: root.frameAttached ? Border.none() : root.borderSpec
        // A frame-attached card is a pocket in the desktop frame, and
        // Chrome/WidgetBorder already casts the whole silhouette's shadow.
        // Free-standing, it floats clear and casts its own. The surrounding
        // layer-shell surface is full-screen, so the tail always has room.
        shadow: !root.frameAttached
        chromeOpen: root.open
        padding: 0
        radius: root.chromeShell ? root.chromeShell.frameCornerRadius : Style.frameCornerRadius
        opacity: root.popoutSwitching ? (root.open ? 1 : 0) : 1
        onXChanged: root.publishChrome()
        onYChanged: root.publishChrome()
        onWidthChanged: root.publishChrome()
        onHeightChanged: root.publishChrome()

        // Swallow clicks on the card so they don't bubble to the dismissal
        // MouseArea behind us.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: contentHolder

            anchors.fill: parent
            anchors.topMargin: card.contentTopInset + root.paddingTop
            anchors.rightMargin: card.contentRightInset + root.paddingRight + root.joinRadius
            anchors.bottomMargin: card.contentBottomInset + root.paddingBottom
            anchors.leftMargin: card.contentLeftInset + root.paddingLeft + root.joinRadius
            visible: contentTransition.contentVisible
            opacity: root.popoutSwitching ? (root.open ? 1 : 0) : 1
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
                morphOrigin: Qt.vector2d(card.x + contentHolder.x,
                                         card.y + contentHolder.y)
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

            Behavior on opacity {
                enabled: root.popoutSwitching

                NumberAnimation {
                    duration: root.chromeShell
                        ? root.chromeShell.animationDuration
                        : Style.animationDuration
                    easing.type: Easing.OutCubic
                }

            }

        }

        // This source stays one rendered frame warm while idle. On contraction
        // it freezes before the next scenegraph frame, preserving content that
        // has just left the live layout long enough to run the closing glitch.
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
            x: contentMorph.fromRect.x - card.x
            y: contentMorph.fromRect.y - card.y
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

    mask: Region {
        width: root.screenW
        height: root.screenH
    }

}
