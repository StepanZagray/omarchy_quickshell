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
// API is a subset of Ui/PanelCard (now used only by the Tray): anchorItem, owner, bar, open,
// padding, margin, contentWidth/Height, centerOnBar, default contentItem.
// Missing on purpose (for now): triggerMode ("hover"), containsMouse.
// Positioning: full-screen layer-shell with the card placed inside at
// `cardOrigin`. We use the bar window's height/width for the perpendicular
// axis (away-from-bar) because mapToItem on the anchor returns
// bar-content-relative coords with internal layout offsets baked in
// (e.g. ~13px from the bar's vertical centering of its widget row). The
// parallel axis (along-the-bar) uses the anchor's content x/y since the
// bar spans full screen on that axis.

import qs.fx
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
    // mapped while the content's deconstruct beat plays out, but
    // keyboard/click ownership must release the moment the logical close
    // fires — otherwise the user is locked out for 140ms. The card itself
    // never ramps its own opacity: a panel leaves by going (AGENTS.md).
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
    // The side insets are tuned against the frame join: attached, the content
    // margins add `joinRadius` on both sides. Free-standing there is no join to
    // lean on, so the card keeps its own `padding`, as Ui/PanelCard does.
    property int paddingRight: frameAttached ? -8 : padding
    property int paddingBottom: Style.space(20)
    property int paddingLeft: frameAttached ? Style.space(0) : padding
    property int contentWidth: Style.space(280)
    property int contentHeight: Style.space(200)
    property var borderSpec: Border.surfaceSpec("panels", "border", Color.panels.border, Math.max(1, Style.space(2)))
    property bool centerOnBar: false
    // Top-bar panels live in the frame's upper-right corner by default. The
    // calendar opts out and stays centred, matching the previous desktop shell.
    // A centred card does not run to the right rail; it would otherwise
    // carve a pocket from the card all the way to the frame edge.
    property bool alignToFrameRight: !centerOnBar
    property bool alignToFrameLeft: false
    property bool frameAttachLeft: false
    property bool frameAttachRight: alignToFrameRight && !centerOnBar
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
    // A fullscreen window owns the whole output, so Chrome/ShellVisual unmaps
    // the desktop frame there. With no rail to cut into, a panel that still
    // called itself frame-attached would paint no border, no shadow and a
    // transparent body — a naked content blob floating over the fullscreen
    // app — and would keep publishing a pocket nothing is left to draw.
    readonly property bool screenFullscreen: !!chromeShell
        && typeof chromeShell.screenHasFullscreen === "function"
        && chromeShell.screenHasFullscreen(root.screen)
    readonly property bool frameAttached: !!chromeShell && barPos === "top" && !screenFullscreen
    readonly property real effectiveGap: frameAttached ? -1 : gap
    // Free-standing, the card casts its own shadow (BorderSurface.shadow below)
    // into a surface that stops at the output edge, so it has to keep the
    // tail's room clear or the compositor slices the shadow off flat. This is
    // the contract Ui/PanelCard's `edgeInset` already keeps; `margin` alone is
    // half of Hyprland's gap, which left a detached card 2px off the edge.
    readonly property real freeEdgeInset: Math.max(margin, Style.shadow.spill)
    readonly property real frameLeftInset: frameAttached ? Math.max(0, chromeShell.chromeState.frameThickness - 2) : freeEdgeInset
    readonly property real frameRightInset: frameAttached ? chromeShell.chromeState.frameThickness + 2 : freeEdgeInset
    readonly property real effectiveMargin: frameLeftInset
    readonly property real joinRadius: frameAttached ? chromeShell.frameCornerRadius : 0
    readonly property string chromeOwner: "panel:" + (owner && owner.moduleName ? owner.moduleName : String(coordinatorKey))
    // fx/BootGlitch reads `accent`, `ink` and `animationDuration` off its
    // theme. Resolved here so a host without a chromeShell still loads.
    readonly property QtObject glitchTheme: QtObject {
        readonly property color accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
        readonly property color ink: Color.panels.text
        readonly property int animationDuration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
    }
    // The card's painted size. Content lays out at the target size at once,
    // but the card — and the frame pocket it publishes — grows or shrinks to
    // it on one eased beat, clipping the content as it goes. One clock for
    // body, pocket and content: new rows can never paint outside the panel
    // before the panel has reached them.
    readonly property bool resizeAnimated: open && contentTransition.phase > 0.999
        && !popoutSwitching && resizeDuration > 0
    readonly property int resizeDuration: root.chromeShell ? root.chromeShell.animationDuration : Style.animationDuration
    readonly property bool resizing: shownWidthAnimation.running || shownHeightAnimation.running
        || resizeGlitch.active
    readonly property bool resizeGlitchActive: resizeGlitch.active

    // From the card as painted right now, so a retarget mid-beat starts from
    // what is on screen, to the settled card (fx/ResizeGlitch).
    function beginResizeGlitch() {
        if (resizeAnimated)
            resizeGlitch.begin(Qt.rect(card.x - settledOrigin.x, card.y - settledOrigin.y, card.width, card.height),
                               Qt.rect(0, 0, contentWidth, contentHeight));
    }

    onContentWidthChanged: beginResizeGlitch()
    onContentHeightChanged: beginResizeGlitch()

    property real shownWidth: contentWidth
    property real shownHeight: contentHeight
    Behavior on shownWidth {
        enabled: root.resizeAnimated

        NumberAnimation {
            id: shownWidthAnimation

            duration: root.resizeDuration
            easing.type: Easing.OutCubic
        }
    }

    Behavior on shownHeight {
        enabled: root.resizeAnimated

        NumberAnimation {
            id: shownHeightAnimation

            duration: root.resizeDuration
            easing.type: Easing.OutCubic
        }
    }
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
    readonly property point cardOrigin: originFor(shownWidth, shownHeight)
    // Where the card will sit once a resize settles. Content is pinned here
    // in screen space, so a right-attached or centred card that grows toward
    // the left reveals the content at its moving edge instead of dragging it.
    readonly property point settledOrigin: originFor(contentWidth, contentHeight)

    function originFor(w, h) {
        if (!anchorItem || !bar)
            return Qt.point(margin, margin);

        var x = 0, y = 0;
        if (centerOnBar && (barPos === "top" || barPos === "bottom")) {
            x = screenW / 2 - w / 2;
            y = barPos === "bottom" ? screenH - barH - h - effectiveGap : barH + effectiveGap;
        } else if (centerOnBar) {
            x = barPos === "left" ? barW + effectiveGap : screenW - barW - w - effectiveGap;
            y = screenH / 2 - h / 2;
        } else if (barPos === "bottom") {
            x = anchorScreenPos.x + anchorW / 2 - w / 2;
            y = screenH - barH - h - effectiveGap;
        } else if (barPos === "left") {
            x = barW + effectiveGap;
            y = anchorScreenPos.y + anchorH / 2 - h / 2;
        } else if (barPos === "right") {
            x = screenW - barW - w - effectiveGap;
            y = anchorScreenPos.y + anchorH / 2 - h / 2;
        } else {
            // "top" (default)
            x = anchorScreenPos.x + anchorW / 2 - w / 2;
            y = barH + effectiveGap;
        }
        if (frameAttached && barPos === "top" && !centerOnBar) {
            if (alignToFrameLeft)
                x = frameLeftInset;
            else if (alignToFrameRight)
                x = screenW - frameRightInset - w;
        }
        x = Math.max(effectiveMargin, Math.min(x, screenW - w - effectiveMargin));
        y = Math.max(effectiveMargin, Math.min(y, screenH - h - effectiveMargin));
        return Qt.point(Math.round(x), Math.round(y));
    }

    // Detaching mid-panel (a window went fullscreen while the flyout was up)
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

        if (!open || !screen || card.width <= 0 || card.height <= 0) {
            chromeShell.chromeState.clear(chromeOwner);
            return ;
        }
        // While the resize beat runs the pocket follows this card frame by
        // frame (`live`), rather than starting its own geometry morph.
        chromeShell.chromeState.publish(chromeOwner, screen.name, card.x, card.y, card.width, card.height, frameAttachLeft, frameAttachRight, frameAttachBottom, resizing);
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
    // Coordinate on `open`, not `visible`. `visible` lags into the fade-out
    // animation, which made ownership transfer to a sibling panel race.
    onOpenChanged: {
        // Never close mid-resize: the pocket keeps the last published size,
        // so the card must stop there too, and reopen at the settled size.
        shownWidthAnimation.stop();
        shownHeightAnimation.stop();
        resizeGlitch.stop();
        if (open) {
            shownWidth = Qt.binding(function() { return root.contentWidth; });
            shownHeight = Qt.binding(function() { return root.contentHeight; });
        } else {
            shownWidth = card.width;
            shownHeight = card.height;
        }
        if (open && bar)
            popoutSwitching = !!bar.activePopout && bar.activePopout !== coordinatorKey;
        if (open) {
            contentTransition.open(contentTransition.phase < 0.001);
            bodyGlitch.open(true);
        } else {
            contentTransition.close();
            bodyGlitch.close();
        }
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

        x: root.cardOrigin.x
        y: root.cardOrigin.y
        width: root.shownWidth
        height: root.shownHeight
        // Content is laid out at the target size; mid-resize the card is the
        // window onto it.
        clip: root.resizing || !root.open
        color: root.frameAttached ? "transparent" : Color.panels.detachedBackground
        borderSpec: root.frameAttached ? Border.none() : root.borderSpec
        borderShown: !resizeGlitch.chromeHidden
        // A frame-attached card is a pocket in the desktop frame, and
        // Chrome/WidgetBorder already casts the whole silhouette's shadow.
        // Free-standing it casts its own, as the sibling above — not through
        // BorderSurface.shadow, which sits inside the construction layer.
        shadow: false
        padding: 0
        radius: root.chromeShell ? root.chromeShell.frameCornerRadius : Style.frameCornerRadius
        layer.enabled: !root.frameAttached && contentTransition.layerRequired
        layer.smooth: false
        onXChanged: root.publishChrome()
        onYChanged: root.publishChrome()
        onWidthChanged: root.publishChrome()
        onHeightChanged: root.publishChrome()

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

        // Swallow clicks on the card so they don't bubble to the dismissal
        // MouseArea behind us.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: contentHolder

            // Sized from the target, not the animated card, so a resize never
            // relayouts the content on every frame of the beat.
            readonly property real leftInset: card.contentLeftInset + root.paddingLeft + root.joinRadius
            readonly property real topInset: card.contentTopInset + root.paddingTop

            x: leftInset + root.settledOrigin.x - card.x
            y: topInset + root.settledOrigin.y - card.y
            width: Math.max(0, root.contentWidth - leftInset - card.contentRightInset - root.paddingRight - root.joinRadius)
            height: Math.max(0, root.contentHeight - topInset - card.contentBottomInset - root.paddingBottom)
            visible: contentTransition.contentVisible
            // Only a growing resize glitches the live content; a shrink leaves it
            // untouched so fx/ResizeGlitch's snapshot keeps reading the item itself
            // (toggling a layer on swaps the snapshot onto the live layer).
            layer.enabled: (root.frameAttached && contentTransition.layerRequired) || resizeGlitch.growing
            layer.smooth: false

            layer.effect: ContentGlitch {
                sectionReveal: true
                // Frame pockets retain their top-origin sweep; free-standing
                // cards construct from their true surface centre. A resize
                // glitch always sweeps away from the edge it uncovers.
                sectionDirectional: root.frameAttached || resizeGlitch.growing
                progress: resizeGlitch.growing ? resizeGlitch.progress : contentTransition.progress
                quality: contentTransition.quality
                resolutionPixels: contentTransition.resolutionPixels
                direction: resizeGlitch.growing ? resizeGlitch.direction : Qt.vector2d(0, 1)
                seed: resizeGlitch.growing ? resizeGlitch.seed : contentTransition.seed
                morphMaskEnabled: resizeGlitch.growing
                // Holder-local pixels to settled-card coordinates.
                morphOrigin: Qt.vector2d(contentHolder.leftInset, contentHolder.topInset)
                morphFromRect: resizeGlitch.fromVector
                morphToRect: resizeGlitch.toVector
                morphEffectRect: resizeGlitch.effectVector
                morphPixelScale: resizeGlitch.pixelScale
                splitStrength: contentTransition.splitStrength
                splitPixels: contentTransition.splitPixels
                // A squircle here would shave the holder's corners mid-resize.
                corner: root.frameAttached ? 0 : (resizeGlitch.growing ? 0 : (root.chromeShell ? root.chromeShell.contentCornerRadius : Style.contentCornerRadius))
                cornerPower: root.chromeShell ? root.chromeShell.contentCornerPower : 4
                accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
            }
        }

        // Times the content to the moving edge: a grow constructs the strip
        // it uncovers (through the holder's layer above), a shrink dissolves
        // the rows it drops (drawn here).
        ResizeGlitch {
            id: resizeGlitch

            content: contentHolder
            contentOrigin: Qt.point(contentHolder.leftInset, contentHolder.topInset)
            paintedSize: Qt.size(root.shownWidth, root.shownHeight)
            duration: root.resizeDuration
            shadow: root.frameAttached ? null : cardShadow
            accent: root.chromeShell ? root.chromeShell.chromeTheme.accent : Color.accent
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
        // Switching panels inherits an already-carved pocket (FrameBorder
        // adoptAndMorph), so there is nothing to wait for.
        delayFactor: root.frameAttached ? (root.popoutSwitching ? 0 : 0.5) : 0.1
        onClosed: root.publishChrome()
    }

    mask: Region {
        width: root.screenW
        height: root.screenH
    }

}
