import QtQuick
import qs.Commons

// Canonical tooltip chrome. PanelToolTip supplies the Qt panel behavior,
// while custom panel hosts such as the bar can reuse this exact visual.
BorderSurface {
  id: root

  property string text: ""
  property color foreground: Color.tooltip.text
  property color background: Color.tooltip.background
  property color borderColor: Color.tooltip.border
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.bodySmall
  property real horizontalPadding: Style.spacing.controlPaddingX
  property real verticalPadding: Style.spacing.controlPaddingY

  readonly property var tooltipBorderSpec: Border.localOrSurfaceSpec("tooltip", "border", borderColor, Color.tooltip.border, Style.normalBorderWidth)

  implicitWidth: label.implicitWidth
    + Border.left(tooltipBorderSpec) + Border.right(tooltipBorderSpec)
    + horizontalPadding * 2
  implicitHeight: label.implicitHeight
    + Border.top(tooltipBorderSpec) + Border.bottom(tooltipBorderSpec)
    + verticalPadding * 2
  color: background
  borderSpec: tooltipBorderSpec
  // A tooltip always floats clear of whatever it labels. Hosts must leave
  // Style.shadow.spill of room around the bubble — PanelToolTip does by
  // rendering in the window overlay, and the bar grows its panel surface.
  shadow: true
  // A chip inside the workspace, not a panel shell: content radius.
  radius: Style.cornerRadius

  Text {
    id: label

    anchors.centerIn: parent
    text: root.text
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
  }
}
