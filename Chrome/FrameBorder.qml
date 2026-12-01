// Desktop frame as one filled path (visual only).
// Attached widget backgrounds are cut into the workspace hole so the frame
// itself changes form instead of drawing a separate widget shell.
// Each frame-attached panel owns an independent pocket slot. Geometry snaps
// to full size immediately; open/close construct the pocket with the same
// binary section + resolution ladder as Omni, swept along the widget's
// established direction. The hole boundary walks every open pocket silhouette
// in a single even-odd fill (no overlay), so the old rectangular hole edge
// cannot seam through an attached panel.

import qs.fx
import QtQuick
import QtQuick.Shapes
import qs.Commons

// Corner curves sample the same superellipse Hyprland uses
// (decoration:rounding_power = 4 → squircle). Drawn via Canvas so coverage
// AA stays clean under Hyprland blur + ignore_alpha (baked-in alpha on Shape
// fringes caused the bright edge speckles).
Item {
    id: fb

    required property var root
    required property var screen
    // When set, widget geometry is only drawn on this monitor.
    property string shellScreenName: ""
    readonly property real pw: width
    readonly property real ph: height
    readonly property int thickness: root.chromeState.frameThickness
    // 4px frame rail on every edge except the bar side (barInset there).
    readonly property int frameEdge: thickness
    readonly property int barInset: root.barInset
    readonly property int cutTop: barInset
    readonly property int cutBottom: frameEdge
    readonly property int cutLeft: frameEdge
    readonly property int cutRight: frameEdge
    readonly property color frameColor: root.chromeState.frameBg
    // Opaque RGB — overall translucency is canvas.opacity so AA fringes are
    // opaque→transparent, then multiplied by opacity (blur-safe).
    readonly property color frameFill: Qt.rgba(frameColor.r, frameColor.g, frameColor.b, 1)
    readonly property color widgetBorderColor: Qt.rgba(0.4, 0.4, 0.5, 0.32)
    readonly property real widgetBorderWidth: 1
    readonly property real widgetBorderFadeLength: 48
    // Soft outward shadow for an attached pocket, drawn entirely by
    // WidgetBorder's one ShaderEffect (shaders/pocketShadow.frag). Free-standing
    // cards cast the same shadow through fx/CardShadow.qml; both read the shared
    // Style.shadow tokens so the two never drift apart.
    readonly property real widgetShadowWidth: Style.shadow.depth
    readonly property real widgetShadowMaxAlpha: Style.shadow.alpha
    readonly property real widgetShadowFalloffStrength: Style.shadow.falloffStrength
    // Where the shadow starts letting go, as a share of the join — 0 is the
    // join's start, at the panel edge. The fade then runs the same length the
    // outline's rail fade does (widgetBorderFadeLength), so shadow and border
    // dissolve over one zone.
    readonly property real widgetShadowJoinHold: 0
    // Hole and frame-attached pockets share frameCornerRadius.
    readonly property real roundingPower: root.theme.contentCornerPower
    readonly property real holeCornerRadius: root.frameCornerRadius
    readonly property real pocketCornerRadius: root.frameCornerRadius
    readonly property int cornerSteps: 48
    // Revision of each owner's entry this frame has already applied, so a
    // reconcile only re-targets owners that actually republished.
    property var appliedRevisions: ({})
    readonly property real holeX: cutLeft
    readonly property real holeY: cutTop
    readonly property real holeW: Math.max(0, pw - cutLeft - cutRight)
    readonly property real holeH: Math.max(0, ph - cutTop - cutBottom)
    readonly property real holeR: Math.min(fb.holeCornerRadius, Math.min(holeW, holeH) / 2)
    readonly property real holeRight: holeX + holeW
    readonly property real holeBottom: holeY + holeH
    readonly property bool drawWidgetCut: pocketA.drawCut || pocketB.drawCut
    readonly property bool pixelatingPockets: pocketA.pixelating || pocketB.pixelating

    // rot: 0=TR, 1=BR, 2=BL, 3=TL — clockwise around the hole.
    // cw=false walks the same quadrant counter-clockwise (free widget corners).
    function strokeSquircleCorner(ctx, sx, sy, r, rot, cw) {
        if (r <= 0.001) {
            ctx.lineTo(sx, sy);
            return ;
        }
        Squircle.traceCorner(ctx, sx, sy, r, rot, cw, fb.roundingPower, fb.cornerSteps);
    }

    function activePockets() {
        const list = [];
        if (pocketA.drawCut)
            list.push(pocketA);

        if (pocketB.drawCut)
            list.push(pocketB);

        return list;
    }

    function pocketKind(pocket) {
        if (pocket.attachBottom && pocket.attachRight)
            return "bottomRight";

        if (pocket.attachRight)
            return "right";

        if (pocket.attachLeft)
            return "left";

        // Glued to the bottom rail and to neither side: the vertical mirror of
        // a top pocket. The OSD's centre notice is the one of these.
        if (pocket.attachBottom)
            return "bottom";

        return "top";
    }

    // Free silhouette of a top-attached pocket, walked so a clockwise hole
    // path can splice it into the top edge (enter at left join, exit at right).
    function strokeTopPocketDetour(ctx, pocket) {
        const L = pocket.widgetLeft;
        const R = pocket.widgetRight;
        const T = pocket.fullTop;
        const B = pocket.widgetBottom;
        const r = pocket.widgetCorner;
        const joinR = Math.min(r, Math.max(0, (R - L) / 2));
        fb.strokeSquircleCorner(ctx, L, T, joinR, 0, true);
        ctx.lineTo(L, B - r);
        fb.strokeSquircleCorner(ctx, L, B, r, 2, false);
        ctx.lineTo(R - r, B);
        fb.strokeSquircleCorner(ctx, R, B, r, 1, false);
        ctx.lineTo(R, T + joinR);
        fb.strokeSquircleCorner(ctx, R, T, joinR, 3, true);
    }

    // Free silhouette of a bottom-attached pocket. The clockwise hole walks the
    // bottom edge right-to-left, so this is strokeTopPocketDetour mirrored in
    // both axes: enter at the right join, up the right side, across the top,
    // down the left side, exit at the left join.
    function strokeBottomPocketDetour(ctx, pocket) {
        const L = pocket.widgetLeft;
        const R = pocket.widgetRight;
        const T = pocket.widgetTop;
        const B = pocket.fullBottom;
        const r = pocket.widgetCorner;
        const joinR = Math.min(r, Math.max(0, (R - L) / 2));
        fb.strokeSquircleCorner(ctx, R, B, joinR, 2, true);
        ctx.lineTo(R, T + r);
        fb.strokeSquircleCorner(ctx, R, T, r, 0, false);
        ctx.lineTo(L + r, T);
        fb.strokeSquircleCorner(ctx, L, T, r, 3, false);
        ctx.lineTo(L, B - joinR);
        fb.strokeSquircleCorner(ctx, L, B, joinR, 1, true);
    }

    // attachLeft: top+left rails glued. Clockwise hole hits the left rail at
    // the BL join, walks free bottom→right→TR, and returns on the top edge.
    function strokeLeftPocketDetour(ctx, pocket) {
        const R = pocket.widgetRight;
        const T = pocket.fullTop;
        const B = pocket.widgetBottom;
        const r = pocket.widgetCorner;
        const joinR = Math.min(r, Math.max(0, (R - pocket.widgetLeft) / 2));
        fb.strokeSquircleCorner(ctx, fb.holeX, B, r, 3, true);
        ctx.lineTo(R - r, B);
        fb.strokeSquircleCorner(ctx, R, B, r, 1, false);
        ctx.lineTo(R, T + joinR);
        fb.strokeSquircleCorner(ctx, R, T, joinR, 3, true);
    }

    // attachRight: top+right rails glued. Clockwise hole leaves the top edge
    // at the TL join, walks free left→bottom→BR, and resumes on the right rail.
    function strokeRightPocketDetour(ctx, pocket) {
        const L = pocket.widgetLeft;
        const T = pocket.fullTop;
        const B = pocket.widgetBottom;
        const r = pocket.widgetCorner;
        fb.strokeSquircleCorner(ctx, L, T, r, 0, true);
        ctx.lineTo(L, B - r);
        fb.strokeSquircleCorner(ctx, L, B, r, 2, false);
        ctx.lineTo(fb.holeRight - r, B);
        fb.strokeSquircleCorner(ctx, fb.holeRight, B, r, 0, true);
    }

    // OSD: bottom+right rails glued. Clockwise hole leaves the right rail at
    // the top join, walks free top→left→BL, and resumes on the bottom edge.
    function strokeBottomRightPocketDetour(ctx, pocket) {
        const L = pocket.widgetLeft;
        const B = pocket.widgetBottom;
        const topY = pocket.widgetTop;
        const r = pocket.widgetCorner;
        fb.strokeSquircleCorner(ctx, fb.holeRight, topY, r, 1, true);
        ctx.lineTo(L + r, topY);
        fb.strokeSquircleCorner(ctx, L, topY, r, 3, false);
        ctx.lineTo(L, B - r);
        fb.strokeSquircleCorner(ctx, L, B, r, 1, true);
    }

    // The bottom edge, walked right-to-left from the path's current point to
    // the BL corner, with every bottom pocket spliced in. Factored out because
    // all three branches of traceFrame converge on it. `fromX` is where the
    // caller left the pen: the bottom-right pocket's left edge when one is
    // open, otherwise the start of the BR corner.
    function strokeBottomEdge(ctx, fromX, bottomPockets) {
        const ix = fb.holeX;
        const ir = fb.holeR;
        const y = fb.holeY + fb.holeH;
        let penX = fromX;
        // Walking right to left, so the nearest pocket is the rightmost one.
        const ordered = bottomPockets.slice().sort(function(a, b) {
            return b.widgetRight - a.widgetRight;
        });
        for (let i = 0; i < ordered.length; i++) {
            const pocket = ordered[i];
            const joinR = Math.min(pocket.widgetCorner, Math.max(0, (pocket.widgetRight - pocket.widgetLeft) / 2));
            // Never step back towards the pen: a segment that reversed along
            // the edge would self-intersect the even-odd fill.
            const enterX = Math.min(penX, Math.max(ix + ir, pocket.widgetRight + joinR));
            ctx.lineTo(enterX, y);
            fb.strokeBottomPocketDetour(ctx, pocket);
            penX = Math.min(penX, pocket.widgetLeft - joinR);
        }
        ctx.lineTo(ix + ir, y);
        fb.strokeSquircleCorner(ctx, ix, y, ir, 2, true);
    }

    // One even-odd path: outer rect minus a hole whose boundary already walks
    // every open pocket silhouette. No second fill — that was the seam along
    // the old rectangular hole edge through attached panels.
    function traceFrame(ctx) {
        const ix = fb.holeX;
        const iy = fb.holeY;
        const iw = fb.holeW;
        const ih = fb.holeH;
        const ir = fb.holeR;
        const pw = fb.pw;
        const ph = fb.ph;
        ctx.moveTo(0, 0);
        ctx.lineTo(pw, 0);
        ctx.lineTo(pw, ph);
        ctx.lineTo(0, ph);
        ctx.closePath();
        if (iw <= 0 || ih <= 0)
            return ;

        const pockets = fb.activePockets();
        let leftPocket = null;
        let rightPocket = null;
        let bottomRightPocket = null;
        const topPockets = [];
        const bottomPockets = [];
        for (let i = 0; i < pockets.length; i++) {
            const pocket = pockets[i];
            const kind = fb.pocketKind(pocket);
            if (kind === "left")
                leftPocket = pocket;
            else if (kind === "right")
                rightPocket = pocket;
            else if (kind === "bottomRight")
                bottomRightPocket = pocket;
            else if (kind === "bottom")
                bottomPockets.push(pocket);
            else
                topPockets.push(pocket);
        }
        topPockets.sort(function(a, b) {
            return a.widgetLeft - b.widgetLeft;
        });
        // Clockwise hole. Each pocket replaces the rectangular span it owns.
        if (leftPocket) {
            const R = leftPocket.widgetRight;
            const joinR = Math.min(leftPocket.widgetCorner, Math.max(0, (R - leftPocket.widgetLeft) / 2));
            // Start on the top edge just past the pocket's TR join.
            ctx.moveTo(R + joinR, iy);
            ctx.lineTo(ix + iw - ir, iy);
            fb.strokeSquircleCorner(ctx, ix + iw, iy, ir, 0, true);
            if (bottomRightPocket) {
                ctx.lineTo(ix + iw, bottomRightPocket.widgetTop - bottomRightPocket.widgetCorner);
                fb.strokeBottomRightPocketDetour(ctx, bottomRightPocket);
            } else {
                ctx.lineTo(ix + iw, iy + ih - ir);
                fb.strokeSquircleCorner(ctx, ix + iw, iy + ih, ir, 1, true);
            }
            fb.strokeBottomEdge(ctx, bottomRightPocket ? bottomRightPocket.widgetLeft : ix + iw - ir, bottomPockets);
            ctx.lineTo(ix, leftPocket.widgetBottom + leftPocket.widgetCorner);
            fb.strokeLeftPocketDetour(ctx, leftPocket);
            ctx.closePath();
            return ;
        }
        ctx.moveTo(ix + ir, iy);
        let topX = ix + ir;
        for (let t = 0; t < topPockets.length; t++) {
            const pocket = topPockets[t];
            const joinR = Math.min(pocket.widgetCorner, Math.max(0, (pocket.widgetRight - pocket.widgetLeft) / 2));
            const enterX = Math.max(ix + ir, pocket.widgetLeft - joinR);
            ctx.lineTo(enterX, iy);
            fb.strokeTopPocketDetour(ctx, pocket);
            topX = pocket.widgetRight + joinR;
        }
        if (rightPocket) {
            const enterX = Math.max(topX, Math.max(ix + ir, rightPocket.widgetLeft - rightPocket.widgetCorner));
            ctx.lineTo(enterX, iy);
            fb.strokeRightPocketDetour(ctx, rightPocket);
            if (bottomRightPocket) {
                ctx.lineTo(ix + iw, bottomRightPocket.widgetTop - bottomRightPocket.widgetCorner);
                fb.strokeBottomRightPocketDetour(ctx, bottomRightPocket);
            } else {
                ctx.lineTo(ix + iw, iy + ih - ir);
                fb.strokeSquircleCorner(ctx, ix + iw, iy + ih, ir, 1, true);
            }
        } else {
            ctx.lineTo(Math.max(topX, ix + iw - ir), iy);
            fb.strokeSquircleCorner(ctx, ix + iw, iy, ir, 0, true);
            if (bottomRightPocket) {
                ctx.lineTo(ix + iw, bottomRightPocket.widgetTop - bottomRightPocket.widgetCorner);
                fb.strokeBottomRightPocketDetour(ctx, bottomRightPocket);
            } else {
                ctx.lineTo(ix + iw, iy + ih - ir);
                fb.strokeSquircleCorner(ctx, ix + iw, iy + ih, ir, 1, true);
            }
        }
        fb.strokeBottomEdge(ctx, bottomRightPocket ? bottomRightPocket.widgetLeft : ix + iw - ir, bottomPockets);
        ctx.lineTo(ix, iy + ir);
        fb.strokeSquircleCorner(ctx, ix, iy, ir, 3, true);
        ctx.closePath();
    }

    function requestFramePaint() {
        if (frameCanvas.available)
            frameCanvas.requestPaint();

    }

    function requestPaints() {
        fb.requestFramePaint();
    }

    function paintFrame(canvas) {
        const ctx = canvas.getContext("2d");
        ctx.clearRect(0, 0, canvas.width, canvas.height);
        if (canvas.width <= 0 || canvas.height <= 0)
            return ;

        ctx.beginPath();
        fb.traceFrame(ctx);
        ctx.fillStyle = fb.frameFill;
        // Qt Canvas defaults to WindingFill. The HTML string "evenodd" is
        // ignored, so both CW subpaths filled solid and covered the display.
        ctx.fillRule = Qt.OddEvenFill;
        ctx.fill();
    }

    // Snapshot one owner's published CardWindow geometry into slot-local coords.
    function captureEntryGeometry(e) {
        const attachLeft = e.attachLeft;
        const attachRight = e.attachRight;
        const attachBottom = e.attachBottom;
        const fullLeft = attachLeft ? fb.holeX : Math.max(fb.holeX + fb.holeR, Math.min(fb.holeRight - fb.holeR, e.x));
        const fullRight = attachRight ? fb.holeRight : Math.max(fullLeft, Math.min(fb.holeRight - fb.holeR, e.x + e.width));
        const fullTop = attachBottom ? Math.max(fb.holeY + fb.holeR, Math.min(fb.holeBottom - fb.holeR, e.y)) : fb.holeY;
        const fullBottom = attachBottom ? fb.holeBottom : Math.max(fb.holeY, Math.min(fb.holeBottom - fb.holeR, e.y + e.height));
        return {
            "fullLeft": fullLeft,
            "fullRight": fullRight,
            "fullTop": fullTop,
            "fullBottom": fullBottom,
            "attachRight": attachRight,
            "attachLeft": attachLeft,
            "attachBottom": attachBottom,
            "screenName": e.screen
        };
    }

    // An owner holds a live request on this frame: a visible, non-empty entry
    // for this screen (or for no particular screen).
    function entryOnScreen(e) {
        return !!e && e.visible && e.width > 0 && e.height > 0
            && (!e.screen || !fb.shellScreenName || e.screen === fb.shellScreenName);
    }

    function ownerPublished(owner) {
        return owner !== "" && fb.entryOnScreen(root.chromeState.entry(owner));
    }

    function slotForOwner(owner) {
        if (pocketA.owner === owner)
            return pocketA;

        if (pocketB.owner === owner)
            return pocketB;

        return null;
    }

    // A slot is free once nobody holds it: empty, already ours, or fully shut
    // with an owner that no longer publishes. A slot whose owner is still
    // published is never free, even at reveal 0 — it may have been opened on
    // this very tick and is about to construct.
    function canReuseSlot(slot, owner) {
        return slot.owner === "" || slot.owner === owner
            || (slot.reveal <= 0.001 && !fb.ownerPublished(slot.owner));
    }

    function geometryRect(geo) {
        return PanelMorph.fromEdges(geo.fullLeft, geo.fullTop,
                                    geo.fullRight, geo.fullBottom);
    }

    function slotSharesSpace(slot, geo) {
        if (!slot || slot.reveal <= 0.001)
            return false;

        return PanelMorph.sharesSpace({
            "rect": Qt.rect(slot.widgetLeft, slot.widgetTop,
                            slot.widgetRight - slot.widgetLeft,
                            slot.widgetBottom - slot.widgetTop),
            "attachLeft": slot.attachLeft,
            "attachRight": slot.attachRight,
            "attachBottom": slot.attachBottom,
            "screenName": slot.screenName
        }, {
            "rect": fb.geometryRect(geo),
            "attachLeft": geo.attachLeft,
            "attachRight": geo.attachRight,
            "attachBottom": geo.attachBottom,
            "screenName": geo.screenName
        });
    }

    function acquireSlot(owner, geo) {
        const existing = fb.slotForOwner(owner);
        if (existing)
            return existing;

        // A panel opening in the same display pocket takes over the live slot.
        // Its silhouette is retargeted from the current geometry instead of
        // constructing a second 0→1 pocket beside a 1→0 close.
        if (fb.slotSharesSpace(pocketA, geo))
            return pocketA;

        if (fb.slotSharesSpace(pocketB, geo))
            return pocketB;

        if (fb.canReuseSlot(pocketA, owner))
            return pocketA;

        if (fb.canReuseSlot(pocketB, owner))
            return pocketB;

        // Both slots still belong to unrelated display spaces. Prefer one whose
        // owner has already let go, then the quieter one; snap it shut and
        // reuse it. Shared-space handoffs were handled above.
        const aHeld = fb.ownerPublished(pocketA.owner);
        const bHeld = fb.ownerPublished(pocketB.owner);
        let victim;
        if (aHeld !== bHeld)
            victim = aHeld ? pocketB : pocketA;
        else
            victim = pocketA.reveal <= pocketB.reveal ? pocketA : pocketB;
        victim.setRevealInstant(0);
        victim.owner = "";
        victim.screenName = "";
        return victim;
    }

    function applyEntry(e) {
        const owner = e.owner;
        const geo = fb.captureEntryGeometry(e);
        const slot = fb.acquireSlot(owner, geo);
        const fresh = slot.owner !== owner || slot.reveal <= 0.001;
        const sharedHandoff = slot.owner !== "" && slot.owner !== owner
            && slot.reveal > 0.001 && fb.slotSharesSpace(slot, geo);
        if (sharedHandoff) {
            slot.adoptAndMorph(owner, geo);
        } else if (fresh) {
            slot.owner = owner;
            slot.snapGeometry(geo);
            slot.openFresh();
        } else if (e.live || (slot.reveal < 0.999 && !slot.closing)) {
            // Live publishers drive the pocket frame by frame; and a
            // pocket still constructing snaps with its card, so the open
            // reveal hides the jump instead of a morph discarding it.
            // A live resize of a settled pocket drops border and shadow
            // like a morph does, and they redraw once the shape settles.
            if (e.live && slot.reveal >= 0.999 && !slot.borderOpeningAfterMorph)
                slot.morphBorderOut();
            slot.snapGeometry(geo);
            slot.ensureOpen();
        } else {
            slot.morphGeometry(geo);
            slot.ensureOpen();
        }
    }

    // ChromeState holds one entry per owner. Reconcile them against the two
    // slots: owners that republished since the last sync (in publish order)
    // are applied — same-space owners transfer the live pocket, unrelated
    // positions keep independent slots — and any slot whose owner no longer
    // publishes here closes. An owner whose slot was adopted by a same-space
    // successor holds no slot, so its later clear cannot close the pocket.
    function syncWidgetReveal() {
        const state = root.chromeState;
        if (state.frameWidgetPublishing)
            return;

        const entries = state.frameWidgetEntries || {};
        const applied = fb.appliedRevisions;
        const changed = [];
        for (const owner in entries) {
            const e = entries[owner];
            if (applied[owner] !== e.revision)
                changed.push(e);
        }
        for (const owner in applied) {
            if (entries[owner] === undefined)
                delete applied[owner];
        }
        changed.sort(function(a, b) {
            return a.revision - b.revision;
        });
        for (let i = 0; i < changed.length; i++) {
            const e = changed[i];
            applied[e.owner] = e.revision;
            if (fb.entryOnScreen(e))
                fb.applyEntry(e);
        }
        const slots = [pocketA, pocketB];
        for (let s = 0; s < slots.length; s++) {
            const slot = slots[s];
            if (slot.reveal > 0.001 && !fb.ownerPublished(slot.owner))
                slot.closeAnim();
        }
        fb.requestPaints();
    }

    anchors.fill: parent
    onWidthChanged: fb.requestPaints()
    onHeightChanged: fb.requestPaints()
    onFrameColorChanged: fb.requestFramePaint()
    Component.onCompleted: fb.syncWidgetReveal()

    Connections {
        function onFrameWidgetRevisionChanged() {
            fb.syncWidgetReveal();
        }

        target: root.chromeState
    }

    // Frame fill, pocket body, inverted joins, and shadow form one shader
    // source. Border strokes are siblings below, so they can run their own
    // content-timed path/scale reveal without being pixelated by this layer.
    Item {
        id: shaderScene

        anchors.fill: parent
        // Full-display capture is intentional. A cropped replacement needs a
        // hard compositing boundary against the translucent frame.
        layer.enabled: fb.pixelatingPockets
        layer.smooth: false
        layer.effect: ShaderEffect {
            property var source
            property vector2d uSize: Qt.vector2d(fb.width, fb.height)
            property vector4d uRectA: pocketA.pixelating
                ? Qt.vector4d(pocketA.pixelLeft, pocketA.pixelTop,
                              pocketA.pixelWidth, pocketA.pixelHeight)
                : Qt.vector4d(0, 0, 0, 0)
            property vector4d uRectB: pocketB.pixelating
                ? Qt.vector4d(pocketB.pixelLeft, pocketB.pixelTop,
                              pocketB.pixelWidth, pocketB.pixelHeight)
                : Qt.vector4d(0, 0, 0, 0)
            property real uPixelsA: pocketA.pixelSize
            property real uPixelsB: pocketB.pixelSize
            property real uProgressA: pocketA.visibleReveal
            property real uProgressB: pocketB.visibleReveal
            property real uQualityA: pocketA.constructQuality
            property real uQualityB: pocketB.constructQuality
            property real uSeedA: pocketA.constructSeed
            property real uSeedB: pocketB.constructSeed
            property vector2d uDirectionA: pocketA.constructDirection
            property vector2d uDirectionB: pocketB.constructDirection
            property vector4d uCoreA: pocketA.pixelating
                ? Qt.vector4d(pocketA.coreLeft, pocketA.coreTop,
                              pocketA.coreWidth, pocketA.coreHeight)
                : Qt.vector4d(0, 0, 0, 0)
            property vector4d uCoreB: pocketB.pixelating
                ? Qt.vector4d(pocketB.coreLeft, pocketB.coreTop,
                              pocketB.coreWidth, pocketB.coreHeight)
                : Qt.vector4d(0, 0, 0, 0)
            property real uMorphEnabledA: pocketA.geometryMorphing ? 1 : 0
            property real uMorphEnabledB: pocketB.geometryMorphing ? 1 : 0
            property vector4d uMorphFromA: pocketA.morphFromVector
            property vector4d uMorphFromB: pocketB.morphFromVector
            property vector4d uMorphToA: pocketA.morphToVector
            property vector4d uMorphToB: pocketB.morphToVector
            property vector4d uMorphEffectA: pocketA.morphEffectVector
            property vector4d uMorphEffectB: pocketB.morphEffectVector
            property real uMorphPhaseA: pocketA.morphProgress
            property real uMorphPhaseB: pocketB.morphProgress
            property real uMorphRemovalActiveA: PanelMorph.removalEffectActive(pocketA.morphProgress) ? 1 : 0
            property real uMorphRemovalActiveB: PanelMorph.removalEffectActive(pocketB.morphProgress) ? 1 : 0
            property real uMorphInset: PanelMorph.effectInset()
            property real uMorphOutset: PanelMorph.effectOutset()
            property real uSplitStrength: 0.52
            property real uSplitPixels: 3
            property color uAccent: fb.root.theme.accent

            fragmentShader: "shaders/pocketPixelate.frag.qsb"
        }

        Canvas {
            id: frameCanvas

            anchors.fill: parent
            antialiasing: true
            renderTarget: Canvas.Image
            renderStrategy: Canvas.Immediate
            opacity: fb.frameColor.a
            onAvailableChanged: fb.requestFramePaint()
            onPaint: fb.paintFrame(frameCanvas)
        }

        // A is last so its chrome and the shader's `if A else if B` overlap
        // priority agree during interrupted panel handoffs.
        PocketHost {
            id: pocketB

            anchors.fill: parent
        }

        PocketHost {
            id: pocketA

            anchors.fill: parent
        }
    }

    // Border presentation is intentionally outside shaderScene. The outline
    // draws inward from both frame joins; rail gradients grow the opposite way
    // along the frame from those same panel-side endpoints.
    WidgetBorder {
        anchors.fill: parent
        frame: fb
        pocket: pocketB
        drawShadow: false
        animationProgress: pocketB.borderProgress
    }

    WidgetBorder {
        anchors.fill: parent
        frame: fb
        pocket: pocketA
        drawShadow: false
        animationProgress: pocketA.borderProgress
    }

    // Independent morph slot. Geometry is written only when this slot is
    // assigned to a panel — never rebound to live chromeState entries.
    component PocketHost: Item {
        id: pocket

        property string owner: ""
        property string screenName: ""
        property real fullLeft: 0
        property real fullRight: 0
        property real fullTop: 0
        property real fullBottom: 0
        property bool attachRight: false
        property bool attachLeft: false
        property bool attachBottom: false
        property real reveal: 0
        readonly property real borderProgress: borderTransition.progress
        // A handoff morph (one panel's pocket becoming another's) runs on one
        // eased clock, the rule fx/ResizeGlitch gives a panel's own resize:
        // the edges are interpolated on `morphProgress`, and the shader builds
        // the added area on the same value — the share of the way the edge
        // has travelled — so new area resolves as the edge reaches it.
        property rect morphFromRect: Qt.rect(0, 0, 0, 0)
        property rect morphToRect: Qt.rect(0, 0, 0, 0)
        property rect morphEffectRect: Qt.rect(0, 0, 0, 0)
        property var morphFromEdges: ({ "left": 0, "right": 0, "top": 0, "bottom": 0 })
        property var morphToEdges: ({ "left": 0, "right": 0, "top": 0, "bottom": 0 })
        property real morphProgress: 1
        property real morphSeed: 0
        readonly property bool geometryMorphing: morphAnimation.running
        property int morphGeometryDuration: fb.root.chromeState.frameAnimationDuration
        readonly property vector4d morphFromVector: Qt.vector4d(
            morphFromRect.x, morphFromRect.y,
            morphFromRect.width, morphFromRect.height)
        readonly property vector4d morphToVector: Qt.vector4d(
            morphToRect.x, morphToRect.y,
            morphToRect.width, morphToRect.height)
        readonly property vector4d morphEffectVector: Qt.vector4d(
            morphEffectRect.x, morphEffectRect.y,
            morphEffectRect.width, morphEffectRect.height)
        readonly property real visibleReveal: PanelTiming.visibilityAt(reveal)
        readonly property bool screenMatches: !screenName || !fb.shellScreenName || screenName === fb.shellScreenName
        readonly property real fullWidth: Math.max(0, fullRight - fullLeft)
        readonly property real fullHeight: Math.max(0, fullBottom - fullTop)
        // Full silhouette from the first visible frame — construction is alpha
        // + resolution, not a geometry morph.
        readonly property real revealWidth: fullWidth
        readonly property real widgetLeft: attachRight ? fullRight - revealWidth : attachLeft ? fullLeft : (fullLeft + fullRight - revealWidth) / 2
        readonly property real widgetRight: attachRight ? fullRight : attachLeft ? fullLeft + revealWidth : widgetLeft + revealWidth
        readonly property real widgetTop: attachBottom ? fullBottom - fullHeight : fullTop
        readonly property real widgetBottom: attachBottom ? fullBottom : fullTop + fullHeight
        readonly property real widgetCorner: Math.min(fb.pocketCornerRadius, Math.max(0, (widgetRight - widgetLeft) / 2), Math.max(0, (widgetBottom - widgetTop) / 2))
        readonly property bool drawCut: reveal > 0.001 && screenMatches && widgetRight - widgetLeft > 1 && widgetBottom - widgetTop > 1
        // Geometry paints at full density. pocketPixelate owns fill/join/shadow
        // construction; the sibling WidgetBorder owns stroke-path reveal.
        readonly property real borderAlpha: drawCut ? fb.widgetBorderColor.a : 0
        property bool closing: false
        property bool borderOpeningAfterMorph: false
        property int revealDuration: fb.root.chromeState.frameAnimationDuration
        // Construction region covers the pocket, its free-edge shadow, and the
        // inverted joins. Along a frame rail it ends exactly where each join
        // touches the main frame; the sibling gradient border begins there and
        // must never enlarge this shader rectangle.
        readonly property real joinPad: widgetCorner
        readonly property real railChromePad: joinPad
        readonly property real freeChromePad: fb.widgetShadowWidth + 2
        readonly property real pixelLeft: Math.max(fb.holeX, widgetLeft - (attachLeft ? 0 : railChromePad))
        // The mirror of pixelBottom: the edge opposite the rail is free, so it
        // must reserve the shadow's full reach. A corner pocket's far edge runs
        // along the side rail it is glued to and keeps the join pad.
        readonly property real pixelTop: Math.max(fb.holeY, widgetTop - (attachBottom
                                                                        ? (attachLeft || attachRight
                                                                           ? railChromePad
                                                                           : freeChromePad)
                                                                        : 0))
        readonly property real pixelRight: Math.min(fb.holeRight, widgetRight + (attachRight ? 0 : railChromePad))
        readonly property real pixelBottom: Math.min(fb.holeBottom, widgetBottom + (attachBottom
                                                                                   ? 0
                                                                                   : (attachLeft || attachRight
                                                                                      ? railChromePad
                                                                                      : freeChromePad)))
        readonly property real pixelWidth: Math.max(0, pixelRight - pixelLeft)
        readonly property real pixelHeight: Math.max(0, pixelBottom - pixelTop)
        // The coloured fault pass covers the complete body/join/shadow source.
        readonly property real glitchOutset: PanelMorph.effectOutset()
        // Exact pocket body — section order stays keyed to this so the chrome
        // halo constructs on the same sweep as the fill.
        readonly property real coreLeft: widgetLeft
        readonly property real coreTop: widgetTop
        readonly property real coreWidth: Math.max(0, widgetRight - widgetLeft)
        readonly property real coreHeight: Math.max(0, widgetBottom - widgetTop)
        readonly property real pixelSize: drawCut ? PanelResolution.pixelsAt(reveal) : 1
        readonly property real constructQuality: PanelResolution.qualityAt(reveal)
        readonly property bool constructing: drawCut && (reveal < 0.999
            || pocketGlitch.active || pixelSize > 1.001 || geometryMorphing)
        readonly property bool pixelating: constructing
        readonly property real constructSeed: pocketGlitch.seed
        // Match CardWindow corner sweep (~42° off vertical).
        readonly property real cornerGlitchBias: 0.9
        readonly property vector2d constructDirection: {
            const v = attachBottom ? -1 : 1;
            if (attachLeft)
                return Qt.vector2d(cornerGlitchBias, v);
            if (attachRight)
                return Qt.vector2d(-cornerGlitchBias, v);
            return Qt.vector2d(0, v);
        }

        function setRevealInstant(value) {
            revealBehavior.enabled = false;
            pocket.reveal = value;
            revealBehavior.enabled = true;
            if (value <= 0.001) {
                pocket.closing = false;
                pocket.borderOpeningAfterMorph = false;
                pocketGlitch.stopAt(0);
            }
        }

        function animateRevealTo(value) {
            revealDuration = Math.max(1, Math.round(
                fb.root.chromeState.frameAnimationDuration
                * Math.abs(value - reveal)));
            reveal = value;
        }

        function openFresh() {
            pocket.setRevealInstant(0);
            pocket.closing = false;
            pocket.borderOpeningAfterMorph = false;
            pocketGlitch.open(true);
            borderTransition.stopAt(0);
            borderTransition.open(true);
            pocket.animateRevealTo(1);
        }

        function ensureOpen() {
            if (pocket.closing) {
                const keepBorderDelayed = pocket.borderOpeningAfterMorph;
                pocket.closing = false;
                pocketGlitch.open(false);
                if (!keepBorderDelayed)
                    borderTransition.open(false);
            }
            pocket.animateRevealTo(1);
        }

        function closeAnim() {
            if (pocket.closing)
                return ;

            pocket.closing = true;
            pocket.borderOpeningAfterMorph = false;
            pocketGlitch.close();
            borderTransition.close();
            pocket.animateRevealTo(0);
        }

        function morphBorderOut() {
            // Geometry changes remove border and shadow immediately. Their
            // fresh-open delay keeps them absent during the morph, then redraws
            // both on the settled shape. Real close still reverses from the
            // current progress through closeAnim().
            pocket.borderOpeningAfterMorph = true;
            borderTransition.stopAt(0);
            borderTransition.open(true);
        }

        function assignGeometry(geo) {
            pocket.fullLeft = geo.fullLeft;
            pocket.fullRight = geo.fullRight;
            pocket.fullTop = geo.fullTop;
            pocket.fullBottom = geo.fullBottom;
            pocket.attachRight = geo.attachRight;
            pocket.attachLeft = geo.attachLeft;
            pocket.attachBottom = geo.attachBottom;
            pocket.screenName = geo.screenName;
        }

        function snapGeometry(geo) {
            morphAnimation.stop();
            pocket.assignGeometry(geo);
            const target = fb.geometryRect(geo);
            morphFromRect = Qt.rect(target.x, target.y,
                                    target.width, target.height);
            morphToRect = morphFromRect;
            morphEffectRect = morphFromRect;
            morphProgress = 1;
        }

        function applyMorphEdges() {
            const t = morphProgress;
            const a = morphFromEdges;
            const b = morphToEdges;
            fullLeft = a.left + (b.left - a.left) * t;
            fullRight = a.right + (b.right - a.right) * t;
            fullTop = a.top + (b.top - a.top) * t;
            fullBottom = a.bottom + (b.bottom - a.bottom) * t;
        }

        function morphGeometry(geo) {
            const current = Qt.rect(widgetLeft, widgetTop,
                                    widgetRight - widgetLeft,
                                    widgetBottom - widgetTop);
            const targetValue = fb.geometryRect(geo);
            const target = Qt.rect(targetValue.x, targetValue.y,
                                   targetValue.width, targetValue.height);
            if (!PanelMorph.isUsableRect(target)) {
                pocket.snapGeometry(geo);
                return;
            }

            if (!PanelMorph.isUsableRect(current)) {
                pocket.snapGeometry(geo);
                return;
            }

            const sameTopology = attachLeft === geo.attachLeft
                && attachRight === geo.attachRight
                && attachBottom === geo.attachBottom
                && (!screenName || !geo.screenName || screenName === geo.screenName);
            if (!sameTopology) {
                pocket.snapGeometry(geo);
                return;
            }

            // Geometry publications repeat while the morph is between its
            // current and requested value. Do not restart the same target.
            if (geometryMorphing && !PanelMorph.changed(morphToRect, target)) {
                screenName = geo.screenName;
                return;
            }

            if (!PanelMorph.changed(current, target)) {
                screenName = geo.screenName;
                return;
            }

            pocket.morphBorderOut();
            if (!geometryMorphing)
                morphSeed = Math.random() * 997;
            // A retarget restarts from the edge as painted, on what the beat
            // had left — but never under 40% of it, so a late retarget still
            // eases instead of snapping. Area the old morph already added is
            // inside both rects now, so it stays put.
            const remaining = geometryMorphing
                ? PanelMorph.geometryDurationFactor(morphFromRect, target,
                                                    morphProgress)
                : 1;
            morphAnimation.stop();
            morphGeometryDuration = Math.max(1, Math.round(
                fb.root.chromeState.frameAnimationDuration
                * Math.max(0.4, remaining)));
            morphFromRect = current;
            morphToRect = target;
            morphFromEdges = { "left": fullLeft, "right": fullRight,
                               "top": fullTop, "bottom": fullBottom };
            morphToEdges = { "left": geo.fullLeft, "right": geo.fullRight,
                             "top": geo.fullTop, "bottom": geo.fullBottom };
            const rawEffect = PanelMorph.effectRect(morphFromRect, target);
            const effect = PanelMorph.intersectRect(
                rawEffect, Qt.rect(fb.holeX, fb.holeY,
                                   fb.holeW, fb.holeH));
            morphEffectRect = Qt.rect(effect.x, effect.y,
                                      effect.width, effect.height);
            screenName = geo.screenName;
            morphProgress = 0;
            morphAnimation.restart();
        }

        function adoptAndMorph(nextOwner, geo) {
            pocket.closing = false;
            pocket.setRevealInstant(1);
            pocketGlitch.stopAt(1);
            pocket.owner = nextOwner;
            pocket.morphGeometry(geo);
        }

        // Owner stays until overwritten. Reuse keys off reveal <= 0.001 so an
        // openFresh() instant-zero cannot wipe the owner mid-assign.
        // The frame canvas depends on drawCut and the pocket edges, never on
        // reveal itself (the pocket's construction is the pocketPixelate
        // layer's job). Repainting on every reveal tick re-rasterised and
        // re-uploaded the full-screen canvas on each frame of every open and
        // close: 4-6 ms of GUI-thread work per frame at 2560x1600, more than
        // a whole 240 Hz frame, for no visible change.
        onDrawCutChanged: fb.requestPaints()
        onWidgetLeftChanged: fb.requestPaints()
        onWidgetRightChanged: fb.requestPaints()
        onWidgetTopChanged: fb.requestPaints()
        onWidgetBottomChanged: fb.requestPaints()
        onMorphProgressChanged: {
            if (morphAnimation.running)
                pocket.applyMorphEdges();
            fb.requestPaints();
        }
        onGeometryMorphingChanged: fb.requestPaints()

        // The frame surface owns the panel fill/join/shadow material. Keep this
        // effect quad rectangular, clamped to the workspace hole, and exactly
        // coextensive with the source pass; all border strokes are later siblings.
        BootGlitch {
            id: pocketGlitch

            x: pocket.pixelLeft
            y: pocket.pixelTop
            width: Math.max(0, pocket.pixelRight - pocket.pixelLeft)
            height: Math.max(0, pocket.pixelBottom - pocket.pixelTop)
            visible: pocket.drawCut
            theme: fb.root.theme
            // A flat frame fill cannot reveal source displacement by itself.
            // Raise the same sparse overlay to the non-frame profile so RGB
            // tears remain legible through the panel interior and chrome.
            strength: 0.52
            density: 0.24
            split: 0.88
            corner: 0
            cornerPower: fb.root.contentCornerPower
            originX: x
            originY: y
            // A handoff morph's cells step down the open ladder on the beat's
            // clock (OutCubic inverted from morphProgress), like its blocks.
            resolutionPixels: pocket.geometryMorphing
                ? PanelResolution.pixelsAt(1 - Math.pow(1 - pocket.morphProgress, 1 / 3))
                : pocket.pixelSize
            externallyActive: pocket.geometryMorphing
            morphMaskEnabled: pocket.geometryMorphing
            morphProgress: pocket.morphProgress
            morphFromRect: pocket.morphFromVector
            morphToRect: pocket.morphToVector
            morphInset: PanelMorph.effectInset()
            morphOutset: pocket.glitchOutset
        }

        WidgetBorder {
            anchors.fill: parent
            frame: fb
            pocket: pocket
            animationProgress: pocket.borderProgress
            drawOutline: false
            drawFades: false
        }

        PanelContentTransition {
            id: borderTransition

            // Border motion has its own beat: wait for one global animation,
            // then draw the outline and grow its rails over half that time.
            duration: Math.max(1, Math.round(
                fb.root.chromeState.frameAnimationDuration / 2))
            delayFactor: 2
            onOpened: pocket.borderOpeningAfterMorph = false
        }

        Behavior on reveal {
            id: revealBehavior

            NumberAnimation {
                duration: pocket.revealDuration
                easing.type: Easing.Linear
            }

        }

        // The handoff clock: edges and added area both ride it (see
        // morphProgress). The edge eases as a panel's own resize does.
        NumberAnimation {
            id: morphAnimation

            target: pocket
            property: "morphProgress"
            from: 0
            to: 1
            duration: pocket.morphGeometryDuration
            easing.type: Easing.OutCubic
            onFinished: {
                pocket.morphProgress = 1;
                pocket.applyMorphEdges();
            }
        }

    }

}
