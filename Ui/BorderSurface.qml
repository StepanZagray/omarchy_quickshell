import QtQuick
import qs.Commons
import qs.fx

// Squircle surface with Omarchy border specs. The fourth-power superellipse is
// shared with the desktop frame, panel pockets, launcher, and media artwork.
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
  // Opt-in outward shadow, for surfaces that float clear of everything behind
  // them — panel cards, menus, tooltips, toasts. Off by default because most
  // BorderSurfaces are rows, fields and buttons sitting inside such a card, and
  // those must not each cast their own. A frame-attached pocket also leaves it
  // off: Chrome/WidgetBorder casts that one as part of the frame silhouette.
  // The host needs Style.shadow.spill of room outside this item on every side.
  property bool shadow: false
  // A panel never fades itself. Its border paints at full spec alpha for as
  // long as the surface is mapped, and the surface simply goes when it closes;
  // the construct/deconstruct beat is carried by the content glitch and by the
  // shadow below, which is the one thing allowed to ramp. Frame-attached
  // pockets already worked this way — Chrome/FrameBorder switches their
  // outline on `drawCut` rather than fading it — so free-standing cards now
  // match the frame instead of contradicting it.
  //
  // Drives the shadow's ramp. Leave it alone on surfaces that simply appear
  // with their window; bind it to the panel's open state on ones that
  // construct.
  property bool chromeOpen: true
  // Hides the stroke without touching its width, so insets and the shadow's
  // contact edge stay put. A resizing card drops border and shadow together
  // (fx/ResizeGlitch.chromeHidden), as the frame pocket does.
  property bool borderShown: true

  readonly property real borderTop: Border.top(borderSpec)
  readonly property real borderRight: Border.right(borderSpec)
  readonly property real borderBottom: Border.bottom(borderSpec)
  readonly property real borderLeft: Border.left(borderSpec)
  readonly property real contentTopInset: borderTop + topPadding
  readonly property real contentRightInset: borderRight + rightPadding
  readonly property real contentBottomInset: borderBottom + bottomPadding
  readonly property real contentLeftInset: borderLeft + leftPadding
  readonly property bool usesOverlayBorder: Border.needsOverlay(borderSpec)
  // How far inside these bounds the surface actually paints. Published so a
  // shadow — the one below, or a sibling CardShadow where this surface clips or
  // is layered — can stop exactly where the paint starts instead of at the
  // layout box, which would leave an unpainted hairline between the two.
  readonly property alias paintInset: fill.paintInset

  // Loaded on demand, like the overlay border below: the shell instantiates
  // BorderSurface for rows, cells and buttons by the hundred, and a shadow is
  // wanted on a handful of them. Behind the fill via z, not declaration order,
  // because the fill is declared here and a Loader placed above it would still
  // have to out-rank the caller's children.
  Loader {
    anchors.fill: parent
    z: -1
    active: root.shadow

    sourceComponent: CardShadow {
      anchors.fill: parent
      radius: root.radius
      inset: root.paintInset
      open: root.chromeOpen
    }
  }

  SquircleSurface {
    id: fill

    // Binary, never ramped: shown at full spec alpha or not at all.
    readonly property color strokeColor: root.borderShown ? Border.color(root.borderSpec) : "transparent"

    anchors.fill: parent
    color: root.color
    borderColor: Border.canUseNative(root.borderSpec) ? strokeColor : "transparent"
    // Width is deliberately not animated. paintInset keys off it, and a width
    // that crossed zero would move the silhouette the shadow is masked against
    // mid-fade, pumping the contact edge.
    borderWidth: Border.canUseNative(root.borderSpec)
      ? Border.uniformWidth(root.borderSpec) : 0
    radius: root.radius
    power: root.cornerPower
  }

  Loader {
    anchors.fill: parent
    active: root.usesOverlayBorder
    visible: root.borderShown

    sourceComponent: BorderOverlay {
      anchors.fill: parent
      radius: root.radius
      borderSpec: root.borderSpec
    }
  }
}
