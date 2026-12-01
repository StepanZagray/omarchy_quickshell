// NotificationToasts — the on-screen toast column: one overlay PanelWindow
// per output, the card slot delegate (lifetime countdown, open/close beat,
// shadow, construction glitch, text-replacement resize glitch) and the
// NotificationCard itself. Draws `stack.stackModel`; every action goes back
// through `service` in panelModel indices.

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons

import "components"
import qs.fx
import "NotificationLogic.js" as NotificationLogic

Item {
  id: toasts

  required property Item service
  required property Item stack

  // -------------------------------------------------------------- panel UI
  //
  // One PanelWindow per output (Variants on Quickshell.screens) holding the
  // stacked toast cards. Layer is Overlay, exclusionMode Ignore, no
  // keyboard focus — panels are passive surfaces and must never steal input
  // from the focused application.

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: panelWindow
      required property var modelData
      screen: modelData
      // Keep receiving/persisting notifications, but never paint a toast over
      // the confirmed screensaver window. stackModel still holds a dismissed
      // card while it plays its close beat, so the last toast deconstructs
      // before the window goes.
      visible: toasts.stack.stackModel.count > 0 && !(toasts.service.shell && toasts.service.shell.screensaverActive)

      WlrLayershell.namespace: "omarchy-notifications"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"

      readonly property var panelPlacement: NotificationLogic.panelPlacement(
        toasts.service.barPosition, toasts.service.barClearance, Style.gapsOut)

      // Full-screen, fixed-size surface (like the OSD overlay). Adding or
      // removing a toast changes only the content inside; the Wayland surface
      // never resizes, so the compositor can't briefly scale a stale buffer --
      // which is what stretched/squished the cards during count changes.
      anchors { top: true; bottom: true; left: true; right: true }

      // Keep the surface click-through except over the toast column, so the
      // rest of the (invisible) full-screen overlay never eats input.
      mask: Region { item: panelColumn }

      Column {
        id: panelColumn
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: panelWindow.panelPlacement.margins.top
        anchors.rightMargin: panelWindow.panelPlacement.margins.right
        // NotificationCard's fixed width; every card is right-aligned inside.
        width: Style.space(380)
        spacing: Style.space(8)

        // Cards make room for an arrival and close the gap a departure leaves
        // by sliding, on the shell's one motion clock. An arriving card takes
        // its place at once (no `add` transition) and constructs there.
        move: Transition {
          NumberAnimation {
            properties: "y"
            duration: Style.animationDuration
            easing.type: Easing.OutCubic
          }
        }

        Repeater {
          model: toasts.stack.stackModel

          // The delegate is a slot Item that owns lifetime timer state and the
          // card's open/close beat. The visuals live in NotificationCard.
          delegate: Item {
            id: cardSlot
            required property int index
            required property string app
            required property string appIcon
            required property string summary
            required property string body
            required property string image
            required property string glyph
            required property int urgency
            required property double expireTimeout
            required property double timestamp
            // Set once the row has left panelModel; never clears. The card is
            // then only a picture of a row that no longer exists.
            required property bool leaving

            width: panelColumn.width
            height: card.implicitHeight

            readonly property real lifetime: toasts.service.durationFor(cardSlot.urgency, cardSlot.expireTimeout)
            property real remainingLifetime: 1.0
            readonly property bool ticking: cardSlot.lifetime > 0 && !card.hovered && !cardSlot.leaving

            // Flips one tick after construction so the shadow and the
            // construction glitch both start from closed and ramp in.
            property bool arrived: false
            readonly property bool shown: cardSlot.arrived && !cardSlot.leaving

            // This card's row in panelModel, which every service call takes.
            function panelIndex() {
              return toasts.stack.panelIndexForStack(cardSlot.index)
            }

            // A client updating this notification in place rewrites the row
            // under the card (see refreshPanel). New text deserves a full look,
            // so the countdown starts over instead of running out the clock the
            // superseded text was already most of the way through. Delegates
            // keep their own row as the model changes around them, so only a
            // real content change lands here.
            onSummaryChanged: cardSlot.remainingLifetime = 1.0
            onBodyChanged: cardSlot.remainingLifetime = 1.0
            onImageChanged: cardSlot.remainingLifetime = 1.0

            Component.onCompleted: {
              contentTransition.stopAt(0)
              card.bodyGlitch.stopAt(0)
            }

            // Construct on arrival; on leaving, the house close beat. The
            // service drops the row once that beat has had its duration, and
            // the column slides the rest up.
            onShownChanged: {
              if (cardSlot.shown) {
                contentTransition.open(contentTransition.phase < 0.001)
                card.bodyGlitch.open(true)
              } else {
                card.stopResize()
                contentTransition.close()
                card.bodyGlitch.close()
              }
            }

            Timer {
              interval: 0
              running: true
              repeat: false
              onTriggered: cardSlot.arrived = true
            }

            Timer {
              interval: 50
              repeat: true
              running: cardSlot.ticking
              onTriggered: {
                if (cardSlot.lifetime <= 0) return
                cardSlot.remainingLifetime -= 50.0 / cardSlot.lifetime
                if (cardSlot.remainingLifetime <= 0) {
                  cardSlot.remainingLifetime = 0
                  toasts.service.expirePanel(cardSlot.panelIndex())
                }
              }
            }

            PanelContentTransition {
              id: contentTransition
              duration: Style.animationDuration
              // Free-standing: no frame pocket to wait for, so the launcher's
              // short lead-in rather than the frame's half-duration hold.
              delayFactor: 0.1
            }

            // Toasts float over the desktop, so they cast. A sibling rather
            // than the card's own `shadow`: the card clips to keep media inside
            // its rounded edge and is layered for its construction glitch, and
            // both would cut the tail off at the card boundary. Declared here so
            // it sits underneath. The shadow is the one part that ramps.
            CardShadow {
              id: cardShadow
              anchors.fill: card
              radius: card.radius
              inset: card.paintInset
              open: cardSlot.shown
            }

            NotificationCard {
              id: card
              anchors.right: parent.right
              app: cardSlot.app
              appIcon: cardSlot.appIcon
              summary: cardSlot.summary
              body: cardSlot.body
              image: cardSlot.image
              urgency: cardSlot.urgency
              timestamp: cardSlot.timestamp
              cornerRadius: toasts.service.cornerRadius
              fontFamily: toasts.service.shell && toasts.service.shell.bar ? toasts.service.shell.bar.fontFamily : ""
              glyph: cardSlot.glyph
              enabled: !cardSlot.leaving
              glitchResolution: contentTransition.resolutionPixels
              // A text replacement on a settled card eases and glitches
              // (fx/ResizeGlitch); before that the open beat covers it. The
              // slot already sits at the new height, so the column's move
              // transition slides the cards below on the same clock.
              resizeAnimated: cardSlot.shown && contentTransition.phase > 0.999
              resizeShadow: cardShadow

              // The whole surface constructs — body, stroke and glyphs — because
              // a free-standing card owns its own background (OsdCard centre,
              // the launcher). Off at rest, so a settled stack is not layered.
              layer.enabled: contentTransition.layerRequired
              layer.smooth: false
              layer.effect: ContentGlitch {
                sectionReveal: true
                // Free-standing surfaces construct centre-out.
                sectionDirectional: false
                progress: contentTransition.progress
                quality: contentTransition.quality
                resolutionPixels: contentTransition.resolutionPixels
                direction: Qt.vector2d(0, 1)
                seed: contentTransition.seed
                splitStrength: contentTransition.splitStrength
                splitPixels: contentTransition.splitPixels
                corner: card.radius
                cornerPower: toasts.service.shell && toasts.service.shell.contentCornerPower !== undefined ? toasts.service.shell.contentCornerPower : 4
                accent: card.glitchTheme.accent
              }

              onCloseRequested: toasts.service.dismissPanel(cardSlot.panelIndex())
              onCardClicked: toasts.service.invokePanelDefault(cardSlot.panelIndex())
            }
          }
        }
      }
    }
  }
}
