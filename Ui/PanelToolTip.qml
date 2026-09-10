import QtQuick
import QtQuick.Controls
import qs.Commons

// Styled wrapper around Qt Quick Controls ToolTip. Drop-in: declare inside
// the hovered item and bind `visible` to the hover state, e.g.
//   PanelToolTip {
//     visible: mouse.containsMouse
//     text: "Forget network"
//   }
//
// Defaults pull from [tooltip] in shell.toml via Color.tooltip.*. Override
// the panel* properties per-instance only when you need a tooltip that
// intentionally diverges from the theme.
//
// Property names are prefixed `panel*` to avoid clashing with ToolTip's
// built-in `background`/`font` properties.
ToolTip {
  id: root

  property color panelForeground: Color.tooltip.text
  property color panelBackground: Color.tooltip.background
  property color panelBorder: Color.tooltip.border
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.bodySmall

  delay: 400
  padding: 0
  background: null
  // A popup does not fade itself out. Qt's Basic style ships a 150ms opacity
  // exit on ToolTip; the shell drops it so a tooltip leaves the moment the
  // pointer does. The enter fade stays: the objection is to lingering.
  exit: null

  contentItem: TooltipBubble {
    text: root.text
    foreground: root.panelForeground
    background: root.panelBackground
    borderColor: root.panelBorder
    fontFamily: root.fontFamily
    fontSize: root.fontSize
  }
}
