import qs.fx
import QtQuick
import qs.Commons

Item {
  id: root

  property bool opened: false
  property string message: ""
  property string cancelText: "Cancel"
  property string confirmText: "Confirm"
  // Cancel is always the preselected action: a dialog only ever guards
  // something destructive, so Return on a dialog nobody read must be the
  // harmless half. Reasserted on every open below.
  property int selectedIndex: 0
  property color background: Color.background
  property color foreground: Color.foreground
  property color scrim: Util.alpha(Color.background, 0.7)
  property color selectedBackground: Util.alpha(Color.foreground, 0.08)
  property color selectedText: Color.accent
  property string fontFamily: Style.font.family
  // The dialog card is a panel shell; inner action controls keep their own
  // content geometry below.
  property int cornerRadius: Style.frameCornerRadius
  // The scrim covers the host, so it takes the host's silhouette rather than a
  // square: a plain rectangle darkened the backdrop outside the host card's
  // squircle corners. Hosts whose dialog fills a rounded card leave this at
  // the card radius (the default matches the dialog card's); 0 for a host
  // with square bounds.
  property real scrimRadius: cornerRadius
  property real scrimCornerPower: 4

  // The card's natural size, published so a host can size itself around the
  // dialog. The card itself is centred in whatever area the dialog fills.
  readonly property real cardTargetHeight: card.contentTopInset + card.contentBottomInset
    + messageText.implicitHeight + Style.space(20) + Style.space(34)
  implicitWidth: Style.space(370) + Style.space(32)
  implicitHeight: cardTargetHeight + Style.space(32)

  // Hosts clear their target together with `opened`; the closing card keeps
  // showing what it asked rather than a half-empty sentence.
  property string shownMessage: ""
  onMessageChanged: if (opened) shownMessage = message

  signal canceled()
  signal confirmed()

  // Semantic entry points, so a host that already owns key dispatch (a panel
  // behind Ui/PanelKeyCatcher, which turns keys into signals before anything
  // sees the event) can hand the dialog its own vocabulary instead of
  // re-deciding which index Return means.
  function toggleSelection() {
    root.selectedIndex = root.selectedIndex === 0 ? 1 : 0
  }

  function activateSelection() {
    // The card stays mapped through its close beat; it must never act then.
    if (!root.opened) return
    if (root.selectedIndex === 0) root.canceled()
    else root.confirmed()
  }

  function handleKey(event) {
    if (!root.opened) return false

    if (event.key === Qt.Key_Escape) {
      root.canceled()
      return true
    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      root.toggleSelection()
      return true
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      root.activateSelection()
      return true
    }

    return false
  }

  // Mapped for as long as anything is still constructing or deconstructing:
  // the card leaves through the reverse content glitch and the scrim/shadow
  // ramp down with it, so `opened` alone would cut all three on one frame.
  visible: opened || contentTransition.contentVisible || contentTransition.running || scrimLayer.level > 0.001

  // Reopening must not inherit the last run's cursor. Without this a confirmed
  // destructive action leaves the selection parked on Confirm, and the next
  // Return triggers it before the message has been read.
  onOpenedChanged: {
    if (root.opened) {
      root.shownMessage = root.message
      root.selectedIndex = 0
      // A fresh open lands at the settled height; only a message change
      // while shown animates it.
      root._snapHeight()
      contentTransition.open(contentTransition.phase < 0.001)
    } else {
      // Close from what is on screen: the reverse glitch takes the card as it
      // stands rather than finishing a resize under it.
      heightAnimation.stop()
      resizeGlitch.stop()
      card.shownHeight = card.height
      contentTransition.close()
    }
  }
  Component.onCompleted: {
    shownMessage = message
    contentTransition.stopAt(root.opened ? 1 : 0)
  }

  function _snapHeight() {
    heightAnimation.stop()
    resizeGlitch.stop()
    card.shownHeight = Qt.binding(function() { return root.cardTargetHeight })
  }

  // Resize glitch (fx/ResizeGlitch, as Ui/KeyboardPanel): the height eases,
  // and the strip a message change uncovers constructs — or the strip it
  // drops dissolves — in binary sections as the edge passes, while the
  // card's border and shadow drop for the beat. It runs on the content item,
  // never on the card's own layer, so it cannot fight the open/close beat; it
  // only starts once that beat has settled. Rects are card-local: the content
  // is top-anchored inside the card, so a centred card that grows both ways
  // still only changes at its bottom edge here. No chrome shell reaches this
  // dialog, so the beat is the shared token.
  readonly property int resizeDuration: Style.animationDuration
  readonly property bool resizeAnimated: root.opened && contentTransition.phase > 0.999
    && resizeDuration > 0
  readonly property bool resizeGlitchActive: resizeGlitch.active

  // From the card as painted, so a retarget mid-beat starts from the screen.
  function beginResizeGlitch() {
    if (resizeAnimated)
      resizeGlitch.begin(Qt.rect(0, 0, card.width, card.height),
                         Qt.rect(0, 0, card.width, root.cardTargetHeight))
  }
  onCardTargetHeightChanged: beginResizeGlitch()

  // House panel beat: a short lead-in, then the shared section glitch over one
  // global duration; closing reverses it. The free-standing lead-in (0.1) is
  // the launcher's — there is no frame pocket to wait for.
  PanelContentTransition {
    id: contentTransition

    duration: Style.animationDuration
    delayFactor: 0.1
  }

  // The scrim is the dialog's cast shadow over its host, not a surface of its
  // own, so it takes the shadow's exemption from the no-fade rule: it ramps in
  // with the open and back out across the close glitch. The card itself never
  // fades — it leaves through the reverse content glitch below.
  SquircleSurface {
    id: scrimLayer

    property real level: root.opened ? 1 : 0

    anchors.fill: parent
    color: root.scrim
    radius: root.scrimRadius
    power: root.scrimCornerPower
    opacity: level

    Behavior on level {
      NumberAnimation {
        // In: over the glitch lead-in and first half of the build. Out:
        // across the whole reverse glitch, so both finish together.
        duration: root.opened ? Math.round(Style.animationDuration * 0.5) : Style.animationDuration
        easing.type: Easing.OutCubic
      }
    }
  }

  // Outside the card: dismiss. Only while logically open — a closing dialog
  // must not swallow the click that follows it.
  MouseArea {
    anchors.fill: parent
    enabled: root.opened
    onClicked: root.canceled()
  }

  // A sibling, not BorderSurface.shadow: the card below is layered through the
  // content glitch, and a layer clips its children to the card's bounds.
  CardShadow {
    id: cardShadow

    anchors.fill: card
    radius: card.radius
    inset: card.paintInset
    open: root.opened
  }

  BorderSurface {
    id: card

    property real shownHeight: root.cardTargetHeight

    width: Math.min(parent.width - Style.space(32), Style.space(370))
    // Grows with the wrapped message so narrow hosts (like the menu card)
    // don't squeeze the text into the buttons. A message that rewraps while
    // shown eases to its new height instead of snapping.
    height: shownHeight
    anchors.centerIn: parent
    color: root.background
    borderSpec: Border.flat(root.selectedText, Style.normalBorderWidth)
    borderShown: !resizeGlitch.chromeHidden
    shadow: false
    padding: Style.space(18)
    radius: root.cornerRadius
    // Content is laid out at the target height; mid-resize the card is the
    // window onto it.
    clip: heightAnimation.running || root.resizeGlitchActive
    layer.enabled: contentTransition.layerRequired
    layer.smooth: false
    layer.effect: ContentGlitch {
      sectionReveal: true
      // Free-standing: construct centre-out.
      sectionDirectional: false
      progress: contentTransition.progress
      quality: contentTransition.quality
      resolutionPixels: contentTransition.resolutionPixels
      direction: Qt.vector2d(0, 1)
      seed: contentTransition.seed
      splitStrength: contentTransition.splitStrength
      splitPixels: contentTransition.splitPixels
      corner: card.radius
      cornerPower: card.cornerPower
      accent: root.selectedText
    }

    Behavior on shownHeight {
      enabled: root.resizeAnimated

      NumberAnimation {
        id: heightAnimation

        duration: root.resizeDuration
        easing.type: Easing.OutCubic
      }
    }

    MouseArea { anchors.fill: parent; onClicked: {} }

    Item {
      id: dialogContent

      x: card.contentLeftInset
      y: card.contentTopInset
      width: Math.max(0, card.width - card.contentLeftInset - card.contentRightInset)
      height: Math.max(0, root.cardTargetHeight - card.contentTopInset - card.contentBottomInset)

      // Only a grow glitches the live content; a shrink leaves it unlayered
      // so fx/ResizeGlitch's snapshot keeps reading the item itself.
      layer.enabled: resizeGlitch.growing
      layer.smooth: false
      layer.effect: ContentGlitch {
        sectionReveal: true
        sectionDirectional: true
        progress: resizeGlitch.progress
        direction: resizeGlitch.direction
        seed: resizeGlitch.seed
        morphMaskEnabled: true
        // Content-local pixels to card-local coordinates.
        morphOrigin: Qt.vector2d(dialogContent.x, dialogContent.y)
        morphFromRect: resizeGlitch.fromVector
        morphToRect: resizeGlitch.toVector
        morphEffectRect: resizeGlitch.effectVector
        morphPixelScale: resizeGlitch.pixelScale
        // The card's own clip owns the silhouette; a content-level corner
        // would nick the square action buttons for the length of the beat.
        corner: 0
        accent: root.selectedText
      }

      Text {
        id: messageText
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        text: root.shownMessage
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.title
        wrapMode: Text.WordWrap
      }

      Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: Style.space(10)

        Repeater {
          model: [root.cancelText, root.confirmText]

          BorderSurface {
            required property int index
            required property string modelData

            readonly property bool selected: root.selectedIndex === index
            readonly property bool destructive: index === 1

            width: Style.space(88)
            height: Style.space(34)
            color: selected
              ? (destructive ? Util.alpha(Color.urgent, 0.22) : root.selectedBackground)
              : "transparent"
            borderSpec: Border.flat(destructive
              ? (selected ? Color.urgent : Util.alpha(Color.urgent, 0.56))
              : (selected ? root.selectedText : Util.alpha(root.foreground, 0.38)), Style.normalBorderWidth)
            radius: 0

            Text {
              anchors.centerIn: parent
              text: modelData
              color: destructive ? (selected ? Color.urgent : root.foreground) : (selected ? root.selectedText : root.foreground)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              anchors.fill: parent
              // Still mapped while the card glitches out: a click landing in
              // the close beat must not confirm (e.g. clear history).
              enabled: root.opened
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: root.selectedIndex = index
              onClicked: {
                if (!root.opened) return
                if (index === 0) root.canceled()
                else root.confirmed()
              }
            }
          }
        }
      }
    }

    // Times the content to the moving edge: a grow constructs the strip it
    // uncovers (through the content layer above), a shrink dissolves the
    // lines it drops (drawn here, over the live content).
    ResizeGlitch {
      id: resizeGlitch

      content: dialogContent
      contentOrigin: Qt.point(dialogContent.x, dialogContent.y)
      paintedSize: Qt.size(card.width, card.height)
      duration: root.resizeDuration
      shadow: cardShadow
      accent: root.selectedText
    }
  }
}
