import QtQuick

// Shared geometry channel between the desktop frame and every frame-attached
// popup. Geometry is published before visibility so FrameBorder never opens a
// zero-sized pocket on the first frame.
QtObject {
  id: state

  property int frameThickness: 4
  property int frameAnimationDuration: 300
  property color frameBg: "transparent"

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
  // this revision so a popup handoff never observes the new owner with the old
  // owner's geometry half-way through the assignment sequence.
  property bool frameWidgetPublishing: false
  property int frameWidgetRevision: 0

  function publish(owner, screenName, x, y, width, height,
                   attachLeft, attachRight, attachBottom) {
    frameWidgetPublishing = true
    frameWidgetOwner = owner
    frameWidgetScreen = screenName || ""
    frameWidgetX = x
    frameWidgetY = y
    frameWidgetWidth = width
    frameWidgetHeight = height
    frameWidgetAttachLeft = !!attachLeft
    frameWidgetAttachRight = !!attachRight
    frameWidgetAttachBottom = !!attachBottom
    frameWidgetVisible = width > 0 && height > 0
    frameWidgetPublishing = false
    frameWidgetRevision += 1
  }

  function clear(owner) {
    if (!owner || frameWidgetOwner === owner) {
      frameWidgetPublishing = true
      frameWidgetVisible = false
      frameWidgetPublishing = false
      frameWidgetRevision += 1
    }
  }
}
