import QtQuick
import qs.Commons

// The shell's one list motion, for every ListView, GridView or positioner
// whose rows come and go: a keyed model (Commons/KeyedModel.js) inserts,
// moves and drops rows in place, and these make that read as motion.
// Survivors glide to their new slot over one beat; a row that turns up fades
// in (Ui/RowFadeIn, run by the delegate); a row that drops out goes at once,
// without lingering over the rows closing the gap. There is no per-row glitch.
//
//   ListView {
//       RowMotion { id: motion }
//       move: motion.move
//       displaced: motion.displaced
//   }
//
// Each view needs its own instance: a Transition runs for one view at a time.
QtObject {
    id: motion

    property int duration: Style.animationDuration
    // Ui/RowFadeIn's length: the settle below finishes a fade a move cut off.
    readonly property int fadeDuration: Math.round(duration * 0.6)

    // Opacity is settled on move and displace too: a row re-sorted while its
    // add fade was still running would otherwise stay part-transparent.
    readonly property Transition move: Transition {
        NumberAnimation {
            properties: "x,y"
            duration: motion.duration
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            property: "opacity"
            to: 1
            duration: motion.fadeDuration
            easing.type: Easing.OutCubic
        }
    }

    readonly property Transition displaced: Transition {
        NumberAnimation {
            properties: "x,y"
            duration: motion.duration
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            property: "opacity"
            to: 1
            duration: motion.fadeDuration
            easing.type: Easing.OutCubic
        }
    }
}
