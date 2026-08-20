import QtQuick
import qs.Commons

// Canonical tooltip chrome. PanelToolTip supplies the Qt popup behavior,
// while custom popup hosts such as the bar can reuse this exact visual.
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
  radius: Style.frameCornerRadius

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
