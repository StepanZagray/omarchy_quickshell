import QtQuick
import "PanelMorph.js" as PanelMorph

// The shared resize beat for a card that eases its size (Ui/KeyboardPanel,
// Ui/PanelCard, Ui/ConfirmDialog, Ui/OverlayCard, plugins/osd/OsdCard,
// plugins/notifications/components/NotificationCard). The geometry eases in
// the host; this times the content to the moving edge:
//   grow    the strip the edge uncovers constructs in binary sections. The
//           host layers its live content through ContentGlitch and switches
//           that layer to the values below while `growing`.
//   shrink  the rows the layout already dropped dissolve from a snapshot of
//           the last resting frame, drawn here, only where the card is
//           losing area.
// Both run the open beat's ContentGlitch ladder (32 px blocks down to 1, on
// the beat's clock); sections appear or go as the edge reaches them.
//
// Place it as a sibling of `content`, at the parent's origin, after it (so
// the departing rows paint over the live ones). Rects are in settled-card
// coordinates: the card where the resize will end has its top-left at 0,0.
// Call begin(from, to) when the layout target changes, with the card as
// painted right now and the card where it is going; it returns whether a
// beat started.
Item {
    id: rg

    // The live content: what a grow layers and a shrink snapshots.
    property Item content
    // Where `content`'s top-left sits in settled-card coordinates.
    property point contentOrigin: Qt.point(0, 0)
    // The card's painted size this frame (the host's eased size).
    property size paintedSize: Qt.size(0, 0)
    property int duration: 250
    // Free-standing cards: the sibling CardShadow. A resize drops it and the
    // card's border (bind BorderSurface.borderShown to !chromeHidden) until
    // the shadow starts coming back, one beat later. Frame-attached cards
    // leave this null; Chrome/FrameBorder does the same for the pocket.
    property var shadow: null
    // Off for content that reflows rather than truncates (a filtered list
    // whose surviving rows move): the snapshot would show those rows at their
    // old places while the live ones move, so a shrink just clips instead.
    property bool dissolveDeparting: true
    property bool chromeHidden: false
    property color accent: "white"

    readonly property bool active: beat.running
    property bool shrinking: false
    readonly property bool growing: active && !shrinking
    property rect from: Qt.rect(0, 0, 0, 0)
    property rect to: Qt.rect(0, 0, 0, 0)
    property vector2d direction: Qt.vector2d(0, 1)
    property real seed: 0
    // The open ladder itself: 32 px blocks resolving to 1. ContentGlitch runs
    // it on the beat's clock (OutCubic inverted from `progress`), so a resize
    // goes coarse to fine at the pace of open/close.
    readonly property real pixelScale: 1
    // Progress rides the edge: the share of the from → to distance the card
    // has covered, not the clock, so nothing trails behind a landed edge.
    readonly property real progress: {
        const dw = to.width - from.width;
        const dh = to.height - from.height;
        const fw = Math.abs(dw) > 0.5 ? (paintedSize.width - from.width) / dw : 1;
        const fh = Math.abs(dh) > 0.5 ? (paintedSize.height - from.height) / dh : 1;
        return Math.max(0, Math.min(1, Math.min(fw, fh)));
    }
    readonly property vector4d fromVector: Qt.vector4d(from.x, from.y, from.width, from.height)
    readonly property vector4d toVector: Qt.vector4d(to.x, to.y, to.width, to.height)
    readonly property vector4d effectVector: {
        const r = PanelMorph.effectRect(from, to);
        return Qt.vector4d(r.x, r.y, r.width, r.height);
    }

    property real phase: 1
    property size departingSize: Qt.size(0, 0)
    // The content size the snapshot last rendered at, recorded only at rest
    // (a layout change lands before the host's handler runs).
    property size restingSize: Qt.size(0, 0)

    function begin(fromRect, toRect) {
        if (Math.abs(fromRect.x - toRect.x) < 0.5 && Math.abs(fromRect.y - toRect.y) < 0.5
                && Math.abs(fromRect.width - toRect.width) < 0.5
                && Math.abs(fromRect.height - toRect.height) < 0.5)
            return false;
        const dh = toRect.height - fromRect.height;
        const dw = toRect.width - fromRect.width;
        if (Math.abs(dh) >= Math.abs(dw))
            direction = Qt.vector2d(0, (toRect.y < fromRect.y - 0.5) ? -1 : 1);
        else
            direction = Qt.vector2d((toRect.x < fromRect.x - 0.5) ? -1 : 1, 0);
        // Rows a shrink drops are already gone from the live content; the
        // snapshot keeps the last frame that still had them. A shrink that
        // interrupts a running beat has no clean frame and is clipped instead.
        shrinking = PanelMorph.hasRemoval(fromRect, toRect);
        // A second call in the same turn (width then height) has still not
        // rendered a frame, so the resting snapshot is still the right one.
        if (shrinking && (!beat.running || phase < 0.001))
            departingSize = Qt.size(restingSize.width, restingSize.height);
        from = fromRect;
        to = toRect;
        seed = Math.random() * 997;
        beat.restart();
        if (shadow && shadow.open) {
            chromeHidden = true;
            shadow.dropAndReturn();
        }
        return true;
    }

    function stop() {
        beat.stop();
        phase = 1;
        chromeHidden = false;
    }

    function recordRestingSize() {
        if (!beat.running && content)
            restingSize = Qt.size(content.width, content.height);
    }

    onContentChanged: recordRestingSize()

    Connections {
        target: rg.shadow
        enabled: rg.chromeHidden
        function onProgressChanged() {
            if (rg.shadow.progress > 0.001 && !rg.active)
                rg.chromeHidden = false;
        }
        function onOpenChanged() { rg.chromeHidden = false; }
    }

    Connections {
        target: rg.content
        function onWidthChanged() { Qt.callLater(rg.recordRestingSize); }
        function onHeightChanged() { Qt.callLater(rg.recordRestingSize); }
    }

    NumberAnimation {
        id: beat

        target: rg
        property: "phase"
        from: 0
        to: 1
        duration: Math.max(1, rg.duration)
        easing.type: Easing.Linear
        onFinished: rg.recordRestingSize()
    }

    // A ShaderEffectSource only refreshes while it is in the rendered scene
    // graph, and visible: false (or opacity 0) takes it out. A zero-size clip
    // keeps it rendering every frame while painting nothing. It must read the
    // content itself: a grow layer toggled on would swap it onto the layer,
    // which is why a shrink never layers the live content.
    Item {
        width: 0
        height: 0
        clip: true

        ShaderEffectSource {
            id: snapshot

            sourceItem: rg.dissolveDeparting ? rg.content : null
            live: !rg.active
            hideSource: false
            width: 1
            height: 1
            // Pinned to the resting size, so the layout change that starts a
            // shrink cannot resize (and so clear) the frozen texture.
            sourceRect: Qt.rect(0, 0, Math.max(1, rg.restingSize.width), Math.max(1, rg.restingSize.height))
            textureSize: Qt.size(Math.max(1, Math.ceil(rg.restingSize.width)), Math.max(1, Math.ceil(rg.restingSize.height)))
        }
    }

    ContentGlitch {
        visible: rg.dissolveDeparting && rg.active && rg.shrinking && rg.content !== null
        source: snapshot
        x: (rg.content ? rg.content.x : 0) + rg.from.x
        y: (rg.content ? rg.content.y : 0) + rg.from.y
        width: rg.departingSize.width
        height: rg.departingSize.height
        sectionReveal: true
        sectionDirectional: rg.shrinking
        // Cleared by 80 % of the way: the eased tail is long, and debris
        // under the last row while the edge creeps in reads as a fault.
        progress: Math.min(1, rg.progress * 1.25)
        direction: rg.direction
        seed: rg.seed
        morphMaskEnabled: true
        morphDiscardStable: true
        morphOrigin: Qt.vector2d(rg.contentOrigin.x + rg.from.x, rg.contentOrigin.y + rg.from.y)
        morphFromRect: rg.fromVector
        // Retained = the new content box, not the new card: the card's far
        // padding still overlaps the first departing row.
        morphToRect: Qt.vector4d(rg.to.x, rg.to.y,
                                 rg.contentOrigin.x + (rg.content ? rg.content.width : 0),
                                 rg.contentOrigin.y + (rg.content ? rg.content.height : 0))
        morphEffectRect: rg.effectVector
        morphPixelScale: rg.pixelScale
        accent: rg.accent
    }
}
