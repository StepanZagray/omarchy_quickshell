// Compact icon-only specialization of the canonical panel Button. Used at the
// right edge of rows for inline actions such as connect, copy, forget, and
// unpair. `hoverColor` remains as the semantic override for destructive or
// otherwise specially-colored actions.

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
    bordered: true
}
