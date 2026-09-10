import QtQuick
import qs.Commons

// The beat Chrome/FrameBorder gives an attached pocket's shadow — the density
// half of its `borderTransition`. A free-standing card drives fx/CardShadow off
// this same shape so the two kinds of shadow cannot visibly separate.
//
// Shadows only. A panel never fades its own border or body: the outline is
// binary on both sides of the shell (the frame switches the pocket outline on
// `drawCut`; Ui/BorderSurface paints its stroke at full spec alpha), and the
// construct/deconstruct beat belongs to the content glitch.
//
// Hold for one full global animation while the body constructs, come up over
// half of one, and reverse over that half on close. The delay is why a card's
// shadow arrives after the card; that ordering is the frame's, deliberately.
PanelContentTransition {
    duration: Math.max(1, Math.round(Style.animationDuration / 2))
    delayFactor: 2
}
