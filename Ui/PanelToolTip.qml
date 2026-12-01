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
  // Qt's Basic ToolTip floats 3px off its anchor and clamps 6px from the window
  // edge. The bar's tooltip sits 6px off its target, and the bubble casts a
  // shadow that needs Style.shadow.spill of room — so both are restated here
  // on the shared scale.
  readonly property real anchorGap: Style.space(6)
  x: parent ? Math.round((parent.width - implicitWidth) / 2) : 0
  y: -implicitHeight - anchorGap
  margins: Math.max(Style.space(6), Style.shadow.spill)
  // Qt 6.11's Basic/Fusion ToolTip ships no enter transition, so without this
  // the bubble pops in on one frame. A short OutCubic fade plus a small rise
  // away from the anchor is the arrival beat.
  enter: Transition {
    NumberAnimation {
      property: "opacity"
      from: 0
      to: 1
      duration: Math.round(Style.animationDuration * 0.4)
      easing.type: Easing.OutCubic
    }

    NumberAnimation {
      target: enterShift
      property: "y"
      from: Style.space(4)
      to: 0
      duration: Math.round(Style.animationDuration * 0.4)
      easing.type: Easing.OutCubic
    }
  }
  // A popup does not fade itself out. Qt's Basic style ships a 150ms opacity
  // exit on ToolTip; the shell drops it so a tooltip leaves the moment the
  // pointer does. Only the arrival animates; the objection is to lingering.
  exit: null

  contentItem: TooltipBubble {
    text: root.text
    foreground: root.panelForeground
    background: root.panelBackground
    borderColor: root.panelBorder
    fontFamily: root.fontFamily
    fontSize: root.fontSize
    transform: Translate {
      id: enterShift
    }
  }
}
