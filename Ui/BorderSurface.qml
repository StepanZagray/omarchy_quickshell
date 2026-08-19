import QtQuick
import qs.Commons
import "../fx"

// Squircle surface with Omarchy border specs. The fourth-power superellipse is
// shared with the desktop frame, popup pockets, launcher, and media artwork.
Item {
  id: root

  property color color: "transparent"
  property real radius: 0
  property real cornerPower: 4
  property var borderSpec: Border.none()
  property real padding: 0
  property real topPadding: padding
  property real rightPadding: padding
  property real bottomPadding: padding
  property real leftPadding: padding

  readonly property real borderTop: Border.top(borderSpec)
  readonly property real borderRight: Border.right(borderSpec)
  readonly property real borderBottom: Border.bottom(borderSpec)
  readonly property real borderLeft: Border.left(borderSpec)
  readonly property real contentTopInset: borderTop + topPadding
  readonly property real contentRightInset: borderRight + rightPadding
  readonly property real contentBottomInset: borderBottom + bottomPadding
  readonly property real contentLeftInset: borderLeft + leftPadding
  readonly property bool usesOverlayBorder: Border.needsOverlay(borderSpec)

  SquircleSurface {
    anchors.fill: parent
    color: root.color
    borderColor: Border.canUseNative(root.borderSpec)
      ? Border.color(root.borderSpec) : "transparent"
    borderWidth: Border.canUseNative(root.borderSpec)
      ? Border.uniformWidth(root.borderSpec) : 0
    radius: root.radius
    power: root.cornerPower
  }

  Loader {
    anchors.fill: parent
    active: root.usesOverlayBorder

    sourceComponent: BorderOverlay {
      anchors.fill: parent
      radius: root.radius
      borderSpec: root.borderSpec
    }
  }
}
