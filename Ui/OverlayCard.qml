import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.fx

// The shell's free-standing modal card: a full-screen overlay layer with one
// centred BorderSurface in it — the launcher (plugins/menu), the clipboard,
// emoji, reminder, polkit and Wi-Fi QR overlays, and Ui/SpeedTestOverlay
// (network and disk speed tests). It owns everything about
// how such a card comes and goes and changes size, so every overlay moves
// the same way:
//
//   open/close  the frame panel's beat: the card body constructs through
//               ContentGlitch (centre-out sections, fx/PanelGlitchTransition
//               in its free-standing profile) with fx/BootGlitch at the
//               frame pocket's raised profile and the sibling fx/CardShadow
//               ramping off `shown`; the content then constructs on its own,
//               as a frame panel's does inside its pocket
//               (fx/PanelContentTransition: half a beat behind the body,
//               sweeping down from the top). Closing takes both down together.
//               The window stays mapped until the close beat has run out;
//               the card never fades itself.
//   resize      the card eases to a new `cardWidth`/`cardHeight` (OutCubic,
//               one `duration`) once the open beat has settled. The content
//               is laid out at the target size at once, pinned where the
//               settled card will be, and clipped by the moving card;
//               fx/ResizeGlitch drops border and shadow for the beat (they
//               come back one beat later) and, unless `contentGlitch` is
//               off, constructs the strip a grow uncovers and dissolves the
//               rows a shrink drops.
//
// A host sets the target size and drops its content in as children:
//
//   OverlayCard {
//       id: overlay
//       WlrLayershell.namespace: "omarchy-clipboard"
//       shown: root.opened
//       cardWidth: root.cardWidth
//       cardHeight: root.cardHeight
//       cardColor: root.background
//       borderSpec: root.borderSpec
//       padding: root.contentMargin
//       onOutsideClicked: root.close()
//
//       Item {                          // children fill the target card:
//           anchors.fill: parent        // padding is NOT applied for you —
//           anchors.margins: overlay.card.contentTopInset  // use the insets
//       }
//   }
//
// Children are parented to an item the size of the *target* card (border and
// padding included, so a ConfirmDialog with `anchors.fill: parent` still
// covers the whole card); offset them by `card.content*Inset` themselves.
// Things that live outside the card (polkit's justification chip) go in
// `outside`, which fills the window above the card.
PanelWindow {
    id: overlay

    // ---- Presentation ------------------------------------------------------
    // Open request. true constructs the card; false runs the close beat and
    // unmaps the window when it is done.
    property bool shown: false
    // Unmaps at once regardless of the beat (e.g. polkit under the screensaver).
    property bool suppressed: false
    // Target size of the card, in logical px. Changes ease once the open beat
    // has settled; while closed or opening they snap.
    property real cardWidth: Style.space(640)
    property real cardHeight: Style.space(400)
    // Pin the card's top edge (px from the window top). -1 keeps it centred
    // on its painted height, so a resize grows/shrinks about the centre.
    property real cardTop: -1
    // Added to the centred x (polkit's shake).
    property real horizontalOffset: 0

    // ---- Surface -----------------------------------------------------------
    property color cardColor: Color.panels.background
    property var borderSpec: Border.none()
    property real radius: Style.frameCornerRadius
    property real cornerPower: 4
    property real padding: 0
    // Whether the card casts fx/CardShadow. A card-less overlay (a transparent,
    // borderless card whose content floats on the scrim: wifiqr, the speed
    // test dials) turns it off, or the shadow would draw the box it lacks.
    property bool castShadow: true
    // Full-window paint behind the card while mapped. The default is an
    // invisible wash: it keeps the whole surface hit-testable without dimming.
    property color scrim: Qt.rgba(0, 0, 0, 0.001)

    // ---- Motion ------------------------------------------------------------
    // The global beat (Style.animationDuration, 0 under reduced motion).
    property int duration: Style.animationDuration
    property color accent: Color.accent
    // Whether a resize glitches the content (constructs the strip a grow
    // uncovers, dissolves the rows a shrink drops). Off for a live-filtered
    // list (launcher, clipboard, emojis): the list takes each keystroke at
    // once and only the card moves, its edge easing over the settled rows
    // and its border and shadow dropping for the beat, as a frame panel's.
    property bool contentGlitch: true
    // fx/BootGlitch reads accent, ink and animationDuration off this.
    property var glitchTheme: defaultGlitchTheme

    // ---- Content -----------------------------------------------------------
    default property alias content: holder.data
    property alias outside: outsideLayer.data

    // ---- Read-only state ---------------------------------------------------
    // The painted card (a Ui/BorderSurface): content insets, x/y, size.
    readonly property alias card: card
    // The size the content is laid out at: the target while shown, frozen
    // when the close beat starts so nothing reflows mid-deconstruct.
    readonly property real layoutWidth: _layoutWidth
    readonly property real layoutHeight: _layoutHeight
    // Painted card size this frame.
    readonly property real shownWidth: _shownWidth
    readonly property real shownHeight: _shownHeight
    // True while a size change is easing (rather than snapping).
    readonly property bool resizeAnimated: shown && transition.phase > 0.999 && contentTransition.phase > 0.999 && duration > 0
    readonly property bool resizing: widthAnimation.running || heightAnimation.running || resizeGlitch.active
    // The open/close beat's phase: 0 gone, 1 fully open.
    readonly property real openPhase: transition.phase

    signal outsideClicked()
    signal cardClicked()

    property real _layoutWidth: cardWidth
    property real _layoutHeight: cardHeight
    property real _shownWidth: _layoutWidth
    property real _shownHeight: _layoutHeight

    Behavior on _shownWidth {
        enabled: overlay.resizeAnimated

        NumberAnimation {
            id: widthAnimation

            duration: overlay.duration
            easing.type: Easing.OutCubic
        }
    }

    Behavior on _shownHeight {
        enabled: overlay.resizeAnimated

        NumberAnimation {
            id: heightAnimation

            duration: overlay.duration
            easing.type: Easing.OutCubic
        }
    }

    function _xFor(w) {
        return Math.round((width - w) / 2 + horizontalOffset);
    }

    function _yFor(h) {
        return cardTop >= 0 ? cardTop : Math.max(Style.gapsOut, Math.round((height - h) / 2));
    }

    // Where the card sits once the resize lands; the content is pinned there.
    readonly property point _settledOrigin: Qt.point(_xFor(_layoutWidth), _yFor(_layoutHeight))

    // From the card as painted right now, so a retarget mid-beat starts from
    // what is on screen, to the settled card (fx/ResizeGlitch).
    function _beginResize() {
        if (resizeAnimated)
            resizeGlitch.begin(Qt.rect(card.x - _settledOrigin.x, card.y - _settledOrigin.y, card.width, card.height),
                               Qt.rect(0, 0, _layoutWidth, _layoutHeight));
    }

    onLayoutWidthChanged: _beginResize()
    onLayoutHeightChanged: _beginResize()

    onShownChanged: {
        // Never resize across the open/close beat: closing freezes the card
        // where it is painted (and the layout where it was heading), opening
        // snaps to the target.
        widthAnimation.stop();
        heightAnimation.stop();
        resizeGlitch.stop();
        if (shown) {
            _layoutWidth = Qt.binding(function() { return overlay.cardWidth; });
            _layoutHeight = Qt.binding(function() { return overlay.cardHeight; });
            _shownWidth = Qt.binding(function() { return overlay._layoutWidth; });
            _shownHeight = Qt.binding(function() { return overlay._layoutHeight; });
            const fresh = transition.phase < 0.001;
            transition.open(fresh);
            bootGlitch.open(fresh);
            contentTransition.open(contentTransition.phase < 0.001);
        } else {
            _layoutWidth = _layoutWidth;
            _layoutHeight = _layoutHeight;
            _shownWidth = card.width;
            _shownHeight = card.height;
            transition.close();
            bootGlitch.close();
            contentTransition.close();
        }
    }

    Component.onCompleted: {
        transition.stopAt(shown ? 1 : 0);
        bootGlitch.stopAt(shown ? 1 : 0);
        contentTransition.stopAt(shown ? 1 : 0);
    }

    visible: !suppressed && (shown || transition.phase > 0.001)
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    QtObject {
        id: defaultGlitchTheme

        readonly property color accent: overlay.accent
        readonly property color ink: Color.foreground
        readonly property int animationDuration: overlay.duration
    }

    PanelGlitchTransition {
        id: transition

        duration: overlay.duration
        closeDurationFactor: 1
        freeStanding: true
    }

    // The content's own beat, the one a frame panel's glyphs run inside the
    // pocket (Ui/PanelCard, Ui/KeyboardPanel): it waits half a beat for the
    // body, then sweeps in from the top.
    PanelContentTransition {
        id: contentTransition

        duration: overlay.duration
    }

    Rectangle {
        anchors.fill: parent
        color: overlay.scrim
    }

    MouseArea {
        anchors.fill: parent
        enabled: overlay.shown
        onClicked: overlay.outsideClicked()
    }

    // A sibling rather than the card's own `shadow`, because the card is
    // layered for the construction glitch and a layer clips to item bounds —
    // the tail would be cut off at the card edge.
    CardShadow {
        id: cardShadow

        anchors.fill: card
        radius: card.radius
        inset: card.paintInset
        active: overlay.castShadow
        open: overlay.shown
    }

    BorderSurface {
        id: card

        x: overlay._xFor(width)
        y: overlay._yFor(height)
        width: overlay._shownWidth
        height: overlay._shownHeight
        // Content is laid out at the target size; mid-resize (and through the
        // close beat, where the layout is frozen) the card is the window onto it.
        clip: overlay.resizing || !overlay.shown
        radius: overlay.radius
        cornerPower: overlay.cornerPower
        color: overlay.cardColor
        borderSpec: overlay.borderSpec
        // Border and shadow drop together for a resize and return one beat later.
        borderShown: !resizeGlitch.chromeHidden
        chromeOpen: overlay.shown
        shadow: false
        padding: overlay.padding
        layer.enabled: transition.layerRequired
        layer.smooth: false

        layer.effect: ContentGlitch {
            sectionReveal: true
            // A free-standing card constructs from its centre; there is no
            // rail for the sections to travel away from.
            sectionDirectional: false
            progress: transition.progress
            quality: transition.quality
            resolutionPixels: transition.resolutionPixels
            direction: Qt.vector2d(0, 1)
            seed: transition.seed
            splitStrength: transition.splitStrength
            splitPixels: transition.splitPixels
            corner: overlay.radius
            cornerPower: overlay.cornerPower
            accent: overlay.accent
        }

        BootGlitch {
            id: bootGlitch

            anchors.fill: parent
            theme: overlay.glitchTheme
            // The raised profile every panel surface uses (Chrome/FrameBorder's
            // pocket, Ui/PanelCard): a flat fill cannot show displacement alone.
            strength: 0.52
            density: 0.24
            split: 0.88
            openDuration: overlay.duration
            corner: overlay.radius
            cornerPower: overlay.cornerPower
            resolutionPixels: transition.resolutionPixels
        }

        // Swallow clicks on the card so they don't reach the dismissal area.
        MouseArea {
            anchors.fill: parent
            onClicked: overlay.cardClicked()
        }

    }

    // The content sits over the card rather than inside it, so the body's
    // construct layer never resamples it: it has its own pass below. Same
    // origin and clip as the card.
    Item {
        id: contentClip

        x: card.x
        y: card.y
        width: card.width
        height: card.height
        clip: card.clip

        Item {
            id: holder

            // Pinned to the settled card and sized from the target, so a resize
            // never relayouts the content on every frame of the beat.
            x: overlay._settledOrigin.x - card.x
            y: overlay._settledOrigin.y - card.y
            width: overlay._layoutWidth
            height: overlay._layoutHeight
            // The open/close pass, and a growing resize. A shrink leaves it
            // untouched so fx/ResizeGlitch's snapshot keeps reading the item
            // itself (toggling a layer on swaps the snapshot onto the layer);
            // a resize only starts once the open pass has settled.
            visible: contentTransition.contentVisible
            layer.enabled: contentTransition.layerRequired || (overlay.contentGlitch && resizeGlitch.growing)
            layer.smooth: false

            layer.effect: ContentGlitch {
                sectionReveal: true
                // Open/close sweeps down from the top, as in a frame pocket;
                // a resize glitch sweeps away from the edge it uncovers.
                sectionDirectional: contentTransition.layerRequired || resizeGlitch.growing
                progress: resizeGlitch.growing ? resizeGlitch.progress : contentTransition.progress
                quality: contentTransition.quality
                resolutionPixels: contentTransition.resolutionPixels
                direction: resizeGlitch.growing ? resizeGlitch.direction : Qt.vector2d(0, 1)
                seed: resizeGlitch.growing ? resizeGlitch.seed : contentTransition.seed
                morphMaskEnabled: resizeGlitch.growing
                // Holder-local pixels are settled-card coordinates already.
                morphOrigin: Qt.vector2d(0, 0)
                morphFromRect: resizeGlitch.fromVector
                morphToRect: resizeGlitch.toVector
                morphEffectRect: resizeGlitch.effectVector
                morphPixelScale: resizeGlitch.pixelScale
                splitStrength: contentTransition.splitStrength
                splitPixels: contentTransition.splitPixels
                // The holder is the whole card: its silhouette for the open
                // pass; square mid-resize, where the moving card clips it.
                corner: resizeGlitch.growing ? 0 : overlay.radius
                cornerPower: overlay.cornerPower
                accent: overlay.accent
            }
        }

        // Times the content to the moving edge: a grow constructs the strip it
        // uncovers (through the holder's layer above), a shrink dissolves the
        // rows it drops (drawn here).
        ResizeGlitch {
            id: resizeGlitch

            content: holder
            contentOrigin: Qt.point(0, 0)
            paintedSize: Qt.size(overlay._shownWidth, overlay._shownHeight)
            duration: overlay.duration
            shadow: cardShadow
            dissolveDeparting: overlay.contentGlitch
            accent: overlay.accent
        }
    }

    Item {
        id: outsideLayer

        anchors.fill: parent
    }
}
