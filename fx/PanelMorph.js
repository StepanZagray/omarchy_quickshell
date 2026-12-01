.pragma library

var REMOVAL_EFFECT_END = 1;
var MORPH_EFFECT_INSET = 8;
var MORPH_EFFECT_OUTSET = 8;

// Geometry helpers shared by panel content and the desktop-frame pocket.
// Rectangles are plain { x, y, width, height } objects so the same functions
// can be exercised without constructing a visual QML item.

function copyRect(rect) {
    return {
        "x": Number(rect && rect.x) || 0,
        "y": Number(rect && rect.y) || 0,
        "width": Math.max(0, Number(rect && rect.width) || 0),
        "height": Math.max(0, Number(rect && rect.height) || 0)
    };
}

function isUsableRect(rect) {
    if (!rect)
        return false;

    const x = Number(rect.x);
    const y = Number(rect.y);
    const width = Number(rect.width);
    const height = Number(rect.height);
    return isFinite(x) && isFinite(y) && isFinite(width) && isFinite(height)
        && width > 0.5 && height > 0.5;
}

function fromEdges(left, top, right, bottom) {
    return {
        "x": left,
        "y": top,
        "width": Math.max(0, right - left),
        "height": Math.max(0, bottom - top)
    };
}

function right(rect) {
    return rect.x + rect.width;
}

function bottom(rect) {
    return rect.y + rect.height;
}

function effectInset() {
    return MORPH_EFFECT_INSET;
}

function effectOutset() {
    return MORPH_EFFECT_OUTSET;
}

function intersectRect(rect, boundsRect) {
    const value = copyRect(rect);
    const bounds = copyRect(boundsRect);
    return fromEdges(Math.max(value.x, bounds.x),
                     Math.max(value.y, bounds.y),
                     Math.min(right(value), right(bounds)),
                     Math.min(bottom(value), bottom(bounds)));
}

function changed(fromRect, toRect, epsilon) {
    const a = copyRect(fromRect);
    const b = copyRect(toRect);
    const e = epsilon === undefined ? 0.5 : Math.max(0, epsilon);
    return Math.abs(a.x - b.x) > e
        || Math.abs(a.y - b.y) > e
        || Math.abs(a.width - b.width) > e
        || Math.abs(a.height - b.height) > e;
}

// Removal stays active for the same full global beat as addition. At phase 1
// the target geometry is settled and the live source passes through natively.
function removalEffectActive(phase) {
    const value = Math.max(0, Math.min(1, Number(phase) || 0));
    return value < REMOVAL_EFFECT_END;
}

function horizontalOverlap(aRect, bRect) {
    const a = copyRect(aRect);
    const b = copyRect(bRect);
    return Math.max(0, Math.min(right(a), right(b)) - Math.max(a.x, b.x));
}

// Side-attached pockets with the same attachment topology occupy the same
// display space even when their dimensions differ. Pockets that only run along
// a rail — top-centre, bottom-centre — must also overlap horizontally; this
// keeps a left/centre/right handoff independent. `attachBottom` alone is not
// enough to claim the space: it used to imply the bottom-right corner, but a
// bottom-centre pocket (the OSD notice) shares the rail with anything else on
// it and may sit nowhere near it.
function sharesSpace(current, next) {
    if (!current || !next)
        return false;

    if (current.screenName && next.screenName
            && current.screenName !== next.screenName)
        return false;

    if (!!current.attachLeft !== !!next.attachLeft
            || !!current.attachRight !== !!next.attachRight
            || !!current.attachBottom !== !!next.attachBottom)
        return false;

    if (current.attachLeft || current.attachRight)
        return true;

    return horizontalOverlap(current.rect, next.rect) > 0.5;
}

function unionRect(aRect, bRect) {
    const a = copyRect(aRect);
    const b = copyRect(bRect);
    const x = Math.min(a.x, b.x);
    const y = Math.min(a.y, b.y);
    const r = Math.max(right(a), right(b));
    const d = Math.max(bottom(a), bottom(b));
    return fromEdges(x, y, r, d);
}

function hasAddition(fromRect, toRect) {
    const a = copyRect(fromRect);
    const b = copyRect(toRect);
    return b.x < a.x - 0.5 || b.y < a.y - 0.5
        || right(b) > right(a) + 0.5
        || bottom(b) > bottom(a) + 0.5;
}

function hasRemoval(fromRect, toRect) {
    const a = copyRect(fromRect);
    const b = copyRect(toRect);
    return b.x > a.x + 0.5 || b.y > a.y + 0.5
        || right(b) < right(a) - 0.5
        || bottom(b) < bottom(a) - 0.5;
}

// The share of the beat a morph retargeted at `phase` (its eased progress)
// had left; Chrome/FrameBorder floors it so a late retarget still eases.
function geometryDurationFactor(fromRect, toRect, phase) {
    const elapsed = Math.max(0, Math.min(1, Number(phase) || 0));
    return Math.max(0, 1 - elapsed);
}

function includeRect(bounds, rect) {
    if (!bounds)
        return copyRect(rect);

    return unionRect(bounds, rect);
}

// Bounding rectangle of the changed edge strips. Each strip reaches `inset`
// pixels into retained geometry and `outset` pixels beyond the panel silhouette
// so its border, shadow, and inverted join participate in the same fault. The
// shader performs the exact strip union; this bound only limits work and
// normalizes reveal order. Frame callers clamp it to the workspace hole.
function effectRect(fromRect, toRect, inset, outset) {
    const a = copyRect(fromRect);
    const b = copyRect(toRect);
    if (!isUsableRect(fromRect) || !isUsableRect(toRect))
        return b;

    const inner = Math.max(0, inset === undefined ? MORPH_EFFECT_INSET : inset);
    const outer = Math.max(0, outset === undefined ? MORPH_EFFECT_OUTSET : outset);
    const union = unionRect(a, b);
    const aRight = right(a);
    const bRight = right(b);
    const aBottom = bottom(a);
    const bBottom = bottom(b);
    let bounds = null;

    if (Math.abs(a.x - b.x) > 0.5) {
        const edgeNear = Math.min(a.x, b.x);
        const edgeFar = Math.max(a.x, b.x);
        bounds = includeRect(bounds, fromEdges(edgeNear - outer,
                                               union.y - outer,
                                               edgeFar + inner,
                                               bottom(union) + outer));
    }
    if (Math.abs(aRight - bRight) > 0.5) {
        const edgeNear = Math.min(aRight, bRight);
        const edgeFar = Math.max(aRight, bRight);
        bounds = includeRect(bounds, fromEdges(edgeNear - inner,
                                               union.y - outer,
                                               edgeFar + outer,
                                               bottom(union) + outer));
    }
    if (Math.abs(a.y - b.y) > 0.5) {
        const edgeNear = Math.min(a.y, b.y);
        const edgeFar = Math.max(a.y, b.y);
        bounds = includeRect(bounds, fromEdges(union.x - outer,
                                               edgeNear - outer,
                                               right(union) + outer,
                                               edgeFar + inner));
    }
    if (Math.abs(aBottom - bBottom) > 0.5) {
        const edgeNear = Math.min(aBottom, bBottom);
        const edgeFar = Math.max(aBottom, bBottom);
        bounds = includeRect(bounds, fromEdges(union.x - outer,
                                               edgeNear - inner,
                                               right(union) + outer,
                                               edgeFar + outer));
    }

    return bounds || copyRect(b);
}
