// Compact icon-only specialization of the canonical panel Button. Used at the
// right edge of rows for inline actions such as connect, copy, forget, and
// unpair. `hoverColor` remains as the semantic override for destructive or
// otherwise specially-colored actions.
//
// Ghost form: a 22px target carrying the canonical outline and glow ring is
// mostly border, so this drops the chrome and speaks through ink. Nothing at
// rest but dimmed ink; hover/cursor lights it with an accent wash and accent
// ink.

import QtQuick
import qs.Commons

Button {
    id: root

    property color hoverColor: Color.accent2
    property real size: Math.max(Style.space(22), fontSize + Style.spacing.sm * 2)

    accent: hoverColor
    fontSize: Style.font.icon
    iconSize: fontSize
    horizontalPadding: 0
    verticalPadding: 0
    implicitWidth: size
    implicitHeight: size
    bordered: false
    restBorder: false
    glowEnabled: false
    background: "transparent"
    targetedFill: Util.alpha(root.accent, 0.16)
    // Rests at reduced ink so a row's trailing action reads as secondary to
    // the row's own label until it is targeted.
    opacity: !enabled ? 0.4 : (lit ? 1 : 0.62)
}
