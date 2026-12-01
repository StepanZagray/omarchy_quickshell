import QtQuick

// Shared geometry channel between the desktop frame and every frame-attached
// panel. Geometry is published before visibility so FrameBorder never opens a
// zero-sized pocket on the first frame.
//
// Each owner holds its own entry: a volume chip and a bottom-centre notice are
// two live pockets at once, and one owner's publish or clear never touches
// another's. FrameBorder reconciles every live entry against its pocket slots
// (see FrameBorder.syncWidgetReveal), including the shared-space handoff where
// a panel opening in the same place adopts the previous owner's live slot.
QtObject {
  id: state

  property int frameThickness: 4
  property int frameAnimationDuration: 250
  property color frameBg: "transparent"

  // owner -> { owner, screen, x, y, width, height, attachLeft, attachRight,
  //            attachBottom, live, visible, revision }
  // Mutated in place; consumers synchronize on frameWidgetRevision.
  property var frameWidgetEntries: ({})

  // Mirror of the most recent publish or clear, for readers that only care
  // about the latest event (diagnostics, the lifecycle fixtures). Pocket
  // reconciliation reads frameWidgetEntries, never these.
  // `frameWidgetVisible` is true while ANY owner holds a visible entry.
  property bool frameWidgetVisible: false
  property string frameWidgetOwner: ""
  property real frameWidgetX: 0
  property real frameWidgetY: 0
  property real frameWidgetWidth: 0
  property real frameWidgetHeight: 0
  property bool frameWidgetAttachRight: false
  property bool frameWidgetAttachLeft: false
  property bool frameWidgetAttachBottom: false
  property string frameWidgetScreen: ""
  // `publish()` updates several reactive properties. Consumers synchronize on
  // this revision so a panel handoff never observes the new owner with the old
  // owner's geometry half-way through the assignment sequence.
  property bool frameWidgetPublishing: false
  property int frameWidgetRevision: 0
  // Set while the publisher animates its own geometry and republishes every
  // frame: the pocket then tracks it exactly instead of tweening on its own.
  // Per owner in frameWidgetEntries[owner].live; this mirrors the latest.
  property bool frameWidgetLive: false

  function entry(owner) {
    const e = frameWidgetEntries[owner];
    return e === undefined ? null : e;
  }

  function anyVisible() {
    for (const key in frameWidgetEntries) {
      if (frameWidgetEntries[key].visible)
        return true;
    }
    return false;
  }

  function publish(owner, screenName, x, y, width, height,
                   attachLeft, attachRight, attachBottom, live) {
    const key = String(owner || "");
    frameWidgetPublishing = true;
    const revision = frameWidgetRevision + 1;
    frameWidgetEntries[key] = {
      "owner": key,
      "screen": screenName || "",
      "x": x,
      "y": y,
      "width": width,
      "height": height,
      "attachLeft": !!attachLeft,
      "attachRight": !!attachRight,
      "attachBottom": !!attachBottom,
      "live": !!live,
      "visible": width > 0 && height > 0,
      "revision": revision
    };
    frameWidgetLive = !!live
    frameWidgetOwner = key
    frameWidgetScreen = screenName || ""
    frameWidgetX = x
    frameWidgetY = y
    frameWidgetWidth = width
    frameWidgetHeight = height
    frameWidgetAttachLeft = !!attachLeft
    frameWidgetAttachRight = !!attachRight
    frameWidgetAttachBottom = !!attachBottom
    frameWidgetVisible = anyVisible()
    frameWidgetPublishing = false
    frameWidgetRevision += 1
  }

  // clear(owner) drops that owner's entry only; clear("") drops them all.
  function clear(owner) {
    const key = String(owner || "");
    if (key && frameWidgetEntries[key] === undefined)
      return;

    frameWidgetPublishing = true;
    if (key) {
      delete frameWidgetEntries[key];
    } else {
      for (const k in frameWidgetEntries)
        delete frameWidgetEntries[k];
    }
    frameWidgetLive = false
    frameWidgetVisible = anyVisible()
    frameWidgetPublishing = false
    frameWidgetRevision += 1
  }
}
