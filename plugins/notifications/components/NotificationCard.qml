// Notification card. Pure presentational — no service, Notification, or
// ListModel references. The panel container drives lifetime; the history
// panel drives static rendering. Both use the same component.

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Ui
import "../NotificationLogic.js" as NotificationLogic
import qs.fx

BorderSurface {
  id: root

  property string app: ""
  property string appIcon: ""
  property string summary: ""
  property string body: ""
  property string image: ""
  // Nerd Font glyph rendered in the icon slot when no real icon is set.
  // Used by omarchy-notification-send so user-action toasts (`Silenced
  // notifications` etc.) show their bell/lock/etc. glyph without leaking
  // into the summary text.
  property string glyph: ""
  // NotificationUrgency: Low=0, Normal=1, Critical=2 (upstream).
  property int urgency: 1
  property double timestamp: 0
  property int cornerRadius: 0

  // System monospace font injected by the container. Defaults to the shell
  // token, and `textFontFamily` re-applies it if the container hands us "".
  property string fontFamily: Style.font.family
  readonly property string textFontFamily: fontFamily.length > 0 ? fontFamily : Style.font.family

  readonly property bool hovered: hoverTracker.hovered

  // Construction beat, driven by the toast stack (Service.qml). The stack
  // layers the whole card through fx/ContentGlitch, so body, stroke and
  // glyphs construct and deconstruct together; the lit-cell overlay below
  // rides the same beat, as on every free-standing card (OsdCard, the keyboard
  // panel, the launcher). A static host leaves these at rest.
  property real glitchResolution: 1
  property alias bodyGlitch: bodyGlitch
  readonly property QtObject glitchTheme: QtObject {
    readonly property color accent: root.urgency === 2 ? Color.urgent : Color.notifications.countdown
    readonly property color ink: Color.notifications.text
    readonly property int animationDuration: Style.animationDuration
  }

  // Resize beat (fx/ResizeGlitch), the shell's one resize style: when the
  // text changes under an open card (a replaces_id update), the content is
  // laid out at the new height at once and the card eases its painted height
  // to it, clipping the content; the glitch times the content to the moving
  // bottom edge and drops the stroke and `resizeShadow` for the beat. The
  // stack host enables it once the open beat has settled; a static host
  // leaves it off and the card simply takes its content's height.
  property bool resizeAnimated: false
  // The host's sibling fx/CardShadow, dropped and returned by a resize.
  property var resizeShadow: null
  readonly property int resizeDuration: Style.animationDuration
  readonly property bool resizing: shownHeightAnimation.running || resizeGlitch.active
  // The settled height. implicitHeight stays the target, so a host slot sized
  // from it makes room (or closes it) on its own clock while the card eases.
  property real shownHeight: implicitHeight

  function stopResize() {
    resizeGlitch.stop()
  }

  onImplicitHeightChanged: {
    if (root.resizeAnimated && root.resizeDuration > 0)
      resizeGlitch.begin(Qt.rect(0, 0, root.width, root.height), Qt.rect(0, 0, root.width, root.implicitHeight))
  }

  Behavior on shownHeight {
    enabled: root.resizeAnimated && root.resizeDuration > 0
    NumberAnimation {
      id: shownHeightAnimation
      duration: root.resizeDuration
      easing.type: Easing.OutCubic
    }
  }

  signal closeRequested()
  signal cardClicked()
  // Prefer per-notification media/avatar data, then fall back to the app icon.
  // The `check` flag avoids Qt's missing-texture placeholder for unknown names.
  readonly property string smallIconSource: image.length > 0 ? image : iconSource(appIcon)
  readonly property bool hasGlyph: glyph.length > 0
  readonly property bool compactGlyph: NotificationLogic.shouldRenderCompactGlyph(glyph, smallIconSource, singleLineToast)
  readonly property bool hasSmallIcon: smallIconSource.length > 0
  readonly property bool summaryStartsWithGlyph: NotificationLogic.summaryStartsWithGlyph(summary)
  readonly property bool singleLineToast: sanitizedBody.length === 0
  readonly property bool collapseRedundantIcon: singleLineToast && !hasGlyph && summaryStartsWithGlyph
  readonly property string sanitizedBody: sanitizeBody(body)
  readonly property string styledBody: sanitizedBody.replace(/\r\n|\r|\n/g, "<br/>")

  readonly property color dimColor: Style.tertiaryText(Color.notifications.text)
  readonly property color bodyColor: Style.secondaryText(Color.notifications.text)
  readonly property color accentColor: urgency === 2 ? Color.urgent : (urgency === 0 ? dimColor : Color.notifications.countdown)
  readonly property var cardBorderSpec: Border.surfaceSpec("notifications", "border", Color.notifications.border, Math.max(1, Style.space(2)))
  // Critical cards swap the themed border for the urgent role at the same
  // width; the summary picks up the same colour below.
  readonly property var urgentBorderSpec: Border.flat(Util.alpha(Color.urgent, 0.6), Border.uniformWidth(cardBorderSpec))
  readonly property color summaryColor: urgency === 2 ? Color.urgent : Color.notifications.text

  function sanitizeBody(s) {
    return NotificationLogic.sanitizeBody(s, app, appIcon)
  }

  function iconSource(icon) {
    var value = String(icon || "")
    if (value.length === 0) return ""
    if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
    if (value.charAt(0) === "/") return Util.fileUrl(value)
    return Quickshell.iconPath(value, true)
  }

  implicitWidth: Style.space(380)
  // Add vertical border insets so mainColumn (inset by border on top/left/right)
  // doesn't push content under the bottom edge.
  implicitHeight: mainColumn.implicitHeight + borderTop + borderBottom
  height: shownHeight
  radius: cornerRadius
  color: Color.notifications.background
  borderSpec: urgency === 2 ? urgentBorderSpec : cardBorderSpec
  borderShown: !resizeGlitch.chromeHidden
  clip: true

  // Declared before the content so the lit cells sit underneath the glyphs.
  // Idle outside a beat: BootGlitch only draws while its own animations run.
  BootGlitch {
    id: bodyGlitch
    anchors.fill: parent
    theme: root.glitchTheme
    strength: 0.52
    density: 0.24
    split: 0.88
    corner: root.radius
    openDuration: Style.animationDuration
    resolutionPixels: root.glitchResolution
  }

  HoverHandler { id: hoverTracker }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) {
        root.closeRequested()
      } else {
        root.cardClicked()
      }
    }
  }

  ColumnLayout {
    id: mainColumn
    // Inset by the card border so the content doesn't paint over the card's
    // outer border.
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.topMargin: root.borderTop
    anchors.leftMargin: root.borderLeft
    anchors.rightMargin: root.borderRight
    spacing: 0
    // Only a growing resize glitches the live content; a shrink leaves it
    // unlayered so fx/ResizeGlitch's snapshot keeps reading the item itself.
    layer.enabled: resizeGlitch.growing
    layer.smooth: false
    layer.effect: ContentGlitch {
      sectionReveal: true
      // A resize glitch sweeps away from the edge it uncovers.
      sectionDirectional: true
      progress: resizeGlitch.progress
      resolutionPixels: root.glitchResolution
      direction: resizeGlitch.direction
      seed: resizeGlitch.seed
      morphMaskEnabled: true
      // Column-local pixels to settled-card coordinates.
      morphOrigin: Qt.vector2d(mainColumn.x, mainColumn.y)
      morphFromRect: resizeGlitch.fromVector
      morphToRect: resizeGlitch.toVector
      morphEffectRect: resizeGlitch.effectVector
      morphPixelScale: resizeGlitch.pixelScale
      corner: 0
      accent: root.glitchTheme.accent
    }

    // Text content.
    RowLayout {
      Layout.fillWidth: true
      Layout.leftMargin: Style.space(12)
      Layout.rightMargin: Style.space(12)
      Layout.topMargin: root.singleLineToast ? Style.space(7) : Style.space(10)
      Layout.bottomMargin: root.singleLineToast ? Style.space(7) : Style.space(10)
      spacing: root.collapseRedundantIcon ? 0 : (root.compactGlyph ? Style.space(8) : Style.space(12))

      Item {
        id: smallIconSlot
        Layout.preferredWidth: visible ? Style.space(40) : 0
        Layout.preferredHeight: visible ? Style.space(40) : 0
        Layout.alignment: Qt.AlignVCenter
        // Hide the slot when the icon failed to resolve (themed-icon name
        // not in the user's icon theme) AND we don't have a glyph fallback
        // — prevents rendering Qt's pink broken-image placeholder.
        visible: !root.collapseRedundantIcon && !root.compactGlyph && (root.hasSmallIcon || root.hasGlyph) && (root.hasGlyph || smallIconImage.status !== Image.Error)

        Image {
          id: smallIconImage
          anchors.fill: parent
          source: root.smallIconSource
          sourceSize.width: smallIconSlot.width * Screen.devicePixelRatio
          sourceSize.height: smallIconSlot.height * Screen.devicePixelRatio
          fillMode: Image.PreserveAspectFit
          asynchronous: true
          smooth: true
          visible: !root.hasGlyph || smallIconImage.status === Image.Ready
        }

        // Glyph fallback (Nerd Font character) when no image icon is
        // available. Used by omarchy-notification-send's `-g` flag.
        Text {
          anchors.centerIn: parent
          visible: root.hasGlyph && smallIconImage.status !== Image.Ready
          text: root.glyph
          color: Color.notifications.text
          font.family: root.textFontFamily
          font.pixelSize: Style.font.displayLarge
        }
      }

      Text {
        Layout.alignment: Qt.AlignVCenter
        visible: root.compactGlyph
        text: root.glyph
        color: Color.notifications.text
        font.family: root.textFontFamily
        font.pixelSize: Style.font.icon
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(2)

        Text {
          Layout.fillWidth: true
          visible: root.summary.length > 0
          text: root.summary
          font.family: root.textFontFamily
          color: root.summaryColor
          font.pixelSize: Style.font.subtitle
          font.weight: Font.DemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideRight
          maximumLineCount: 2
        }

        Text {
          Layout.fillWidth: true
          Layout.topMargin: Style.space(2)
          visible: root.sanitizedBody.length > 0
          text: root.styledBody
          textFormat: Text.StyledText
          font.family: root.textFontFamily
          color: root.bodyColor
          font.pixelSize: Style.font.body
          wrapMode: Text.WordWrap
          elide: Text.ElideRight
          maximumLineCount: 3
        }
      }
    }
  }

  // Times the content to the moving edge: a grow constructs the strip the
  // bottom edge uncovers (through mainColumn's layer above), a shrink
  // dissolves the lines it drops (drawn here, clipped by the card).
  ResizeGlitch {
    id: resizeGlitch
    content: mainColumn
    contentOrigin: Qt.point(mainColumn.x, mainColumn.y)
    paintedSize: Qt.size(root.width, root.height)
    duration: root.resizeDuration
    shadow: root.resizeShadow
    accent: root.glitchTheme.accent
  }
}
