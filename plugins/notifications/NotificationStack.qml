// NotificationStack — stackModel, the toast stack as drawn: panelModel row
// for row plus the cards still playing their close beat, and the departure
// timer that drops those once the beat is over. Mirrors `service.panelModel`;
// read by NotificationToasts.

import QtQuick
import qs.Commons

Item {
  id: stack

  required property Item service

  // ---------------------------------------------------------- toast stack
  //
  // What is on screen is not quite panelModel. A row leaves panelModel the
  // moment it is dismissed or expires — archived, dismissed at the server,
  // every index after it shifted — but its card still has to play the house
  // close beat (a panel never fades itself out) before the cards below slide
  // up into its place. stackModel mirrors panelModel row for row and adds
  // those leaving cards: a mirrored row is marked `leaving` when its panelModel
  // row goes, and is dropped once the close beat has had its full duration.
  // The non-leaving rows are exactly panelModel's rows, in panelModel's order.
  // Only the panel UI reads this; every service function keeps speaking
  // panelModel indices.
  property alias stackModel: stackModel
  ListModel { id: stackModel }

  readonly property var stackRoles: [
    "id", "originalId", "app", "appIcon", "summary", "body", "image", "glyph",
    "exec", "urgency", "expireTimeout", "timestamp"
  ]
  property int stackSerial: 0
  // { key, due } for every leaving row, in due order.
  property var stackDepartures: []

  // stackModel position of the panelModel row at panelIndex — or, for
  // panelIndex === panelModel.count before an insert, where an append lands.
  function stackIndexForPanel(panelIndex) {
    // The newest toast goes on top even when every card shown is leaving.
    if (panelIndex <= 0) return 0
    var seen = 0
    for (var i = 0; i < stackModel.count; i++) {
      if (stackModel.get(i).leaving) continue
      if (seen === panelIndex) return i
      seen++
    }
    return stackModel.count
  }

  // panelModel index of a card, or -1 for a card that is already leaving.
  function panelIndexForStack(stackIndex) {
    if (stackIndex < 0 || stackIndex >= stackModel.count) return -1
    if (stackModel.get(stackIndex).leaving) return -1
    var seen = 0
    for (var i = 0; i < stackIndex; i++)
      if (!stackModel.get(i).leaving) seen++
    return seen
  }

  function stackRowFor(panelIndex) {
    var source = stack.service.panelModel.get(panelIndex)
    var row = { key: ++stackSerial, leaving: false }
    for (var r = 0; r < stackRoles.length; r++) row[stackRoles[r]] = source[stackRoles[r]]
    return row
  }

  function mirrorInserted(first, last) {
    var at = stackIndexForPanel(first)
    for (var i = first; i <= last; i++) stackModel.insert(at++, stackRowFor(i))
  }

  function mirrorRemoved(first, last) {
    // panelModel has already dropped the rows, but stackModel still holds
    // them as its first..last-th non-leaving rows. Collect before marking.
    var targets = []
    for (var i = first; i <= last; i++) targets.push(stackIndexForPanel(first + targets.length))
    var due = Date.now() + stackLeaveMs()
    for (var t = 0; t < targets.length; t++) {
      if (targets[t] >= stackModel.count) continue
      stackModel.setProperty(targets[t], "leaving", true)
      stackDepartures = stackDepartures.concat([{ key: stackModel.get(targets[t]).key, due: due }])
    }
    scheduleDepartures()
  }

  function mirrorChanged(first, last) {
    for (var i = first; i <= last; i++) {
      var at = stackIndexForPanel(i)
      if (at >= stackModel.count) continue
      var source = stack.service.panelModel.get(i)
      for (var r = 0; r < stackRoles.length; r++) {
        var role = stackRoles[r]
        if (stackModel.get(at)[role] !== source[role]) stackModel.setProperty(at, role, source[role])
      }
    }
  }

  function mirrorReset() {
    var due = Date.now() + stackLeaveMs()
    for (var i = 0; i < stackModel.count; i++) {
      if (stackModel.get(i).leaving) continue
      stackModel.setProperty(i, "leaving", true)
      stackDepartures = stackDepartures.concat([{ key: stackModel.get(i).key, due: due }])
    }
    for (var p = 0; p < stack.service.panelModel.count; p++) stackModel.append(stackRowFor(p))
    scheduleDepartures()
  }

  // The close beat's full length. A card interrupted mid-open closes from
  // where it got to, sooner than this, and simply holds its (empty) slot for
  // the rest. The departure timer and the beat's animation run on different
  // clocks, so the row is held an eighth of a beat past it (~2 frames at the
  // 250 ms base): dropping it on the beat's last tick could unmap the card
  // before its final, fully deconstructed frame is presented. Zero under
  // reduced motion, like the beat itself.
  function stackLeaveMs() {
    return Math.ceil(Style.animationDuration * 9 / 8)
  }

  function scheduleDepartures() {
    if (stackDepartures.length === 0) {
      departureTimer.stop()
      return
    }
    var next = stackDepartures[0].due
    for (var i = 1; i < stackDepartures.length; i++) next = Math.min(next, stackDepartures[i].due)
    departureTimer.interval = Math.max(0, next - Date.now())
    departureTimer.restart()
  }

  function runDepartures() {
    var now = Date.now()
    var keep = []
    var gone = {}
    for (var i = 0; i < stackDepartures.length; i++) {
      if (stackDepartures[i].due <= now) gone[stackDepartures[i].key] = true
      else keep.push(stackDepartures[i])
    }
    stackDepartures = keep
    for (var j = stackModel.count - 1; j >= 0; j--) {
      var row = stackModel.get(j)
      if (row.leaving && gone[row.key]) stackModel.remove(j)
    }
    scheduleDepartures()
  }

  Timer {
    id: departureTimer
    repeat: false
    onTriggered: stack.runDepartures()
  }

  Connections {
    target: stack.service.panelModel
    function onRowsInserted(parent, first, last) { stack.mirrorInserted(first, last) }
    function onRowsRemoved(parent, first, last) { stack.mirrorRemoved(first, last) }
    function onDataChanged(topLeft, bottomRight, roles) { stack.mirrorChanged(topLeft.row, bottomRight.row) }
    function onModelReset() { stack.mirrorReset() }
  }
}
