import QtQuick
import qs.Commons

// The shell's one row arrival: a row the model just inserted eases in over
// 0.6 of a beat. Owned by the delegate, not the view's `add` Transition, which
// leaves rows inserted during other transitions or off screen parked at
// opacity 0 — a blank band in the list. Ui/ListItem runs it on itself when it
// is the delegate; a wrapper delegate carries its own:
//
//   delegate: Item {
//       id: entry
//       ListView.onAdd: arrive.restart()
//       RowFadeIn { id: arrive; target: entry }
//   }
NumberAnimation {
    property: "opacity"
    from: 0
    to: 1
    duration: Math.round(Style.animationDuration * 0.6)
    easing.type: Easing.OutCubic
}
