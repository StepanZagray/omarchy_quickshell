import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "PolkitModel.js" as PolkitModel
import qs.fx

Item {
  id: root

  // Injected by the service host. Authentication remains active while its
  // presentation is suppressed behind the screensaver.
  property var shell: null
  property string fontFamily: Style.font.menuFamily
  // Bound to the central [polkit] section in shell.toml via Color.qml.
  property color accent: Color.polkit.accent
  property color background: Color.polkit.background
  property color foreground: Color.polkit.text
  property color border: Color.polkit.border
  property color borderError: Color.polkit.borderError
  property var borderSpec: Border.surfaceSpec("polkit", errorFlash ? "border-error" : "border", errorFlash ? borderError : border, Math.max(1, Style.space(2)), "border-alpha")
  property color scrim: Color.polkit.scrim
  readonly property int frameCornerRadius: Style.frameCornerRadius
  readonly property int cornerRadius: Style.contentCornerRadius
  property int contentMargin: Style.spacing.panelPadding
  property int fieldHeight: Math.max(Style.space(42), Style.spacing.controlHeight)

  property bool closing: false
  property bool submitted: false
  property string currentMessage: ""
  property string currentPrompt: ""
  property string currentSupplementary: ""
  property bool responseRequired: false
  property bool responseVisible: false
  property bool failed: false
  property bool errorFlash: false
  // pam_fprintd appears in the polkit PAM stack (a sensor is enrolled).
  property bool fingerprintConfigured: false
  // Lid shut right now — the reader is physically unreachable, so we fall back
  // to the password even when a sensor is enrolled. Refreshed per request.
  property bool laptopClosed: false
  property int shakeOffset: 0

  // `closing` holds the last request's snapshot on screen through the close
  // beat, so nothing in the card changes while it deconstructs; it clears (and
  // the snapshot resets) once the overlay has finished closing.
  readonly property bool dialogVisible: polkitAgent.isActive || closing
  // The open request handed to the overlay: a live request that is not closing.
  readonly property bool presented: polkitAgent.isActive && !closing
  // We show one method at a time. Fingerprint owns the dialog while PAM is
  // waiting on the reader (lid open, sensor enrolled); the moment PAM asks for
  // a password — including immediately when the lid is shut and the clamshell
  // gate skips pam_fprintd — we switch to the password field instead.
  readonly property bool fingerprintMode: fingerprintConfigured && !laptopClosed && dialogVisible && !responseRequired && !submitted && !errorFlash
  readonly property int cardHeight: panel.height > 0 ? Math.min(fieldHeight + contentMargin * 2, panel.height - Style.gapsOut * 2) : fieldHeight + contentMargin * 2
  // Password mode is a wide field; fingerprint mode collapses to a square that
  // just frames the centered sensor icon.
  readonly property int cardWidth: fingerprintMode ? cardHeight : Math.min(Style.space(312), Math.max(Style.space(260), panel.width - Style.gapsOut * 2))

  function authorizationLabel(message) {
    return PolkitModel.authorizationLabel(message)
  }

  function loadPamConfig(raw) {
    fingerprintConfigured = PolkitModel.fingerprintConfiguredFromPamConfig(raw)
  }

  function refreshLidState() {
    if (!laptopClosedProc.running) laptopClosedProc.running = true
  }

  function resetSnapshot() {
    currentMessage = ""
    currentPrompt = ""
    currentSupplementary = ""
    responseRequired = false
    responseVisible = false
    failed = false
    errorFlash = false
    submitted = false
    passwordInput.text = ""
  }

  function syncFromFlow() {
    var flow = polkitAgent.flow
    if (!flow) return

    currentMessage = String(flow.message || "Authentication is needed...")
    currentPrompt = String(flow.inputPrompt || "")
    currentSupplementary = String(flow.supplementaryMessage || "")
    responseRequired = !!flow.isResponseRequired
    responseVisible = !!flow.responseVisible
    failed = !!flow.failed

    if (responseRequired) submitted = false
  }

  function beginFlow() {
    closing = false
    submitted = false
    passwordInput.text = ""
    refreshLidState()
    syncFromFlow()
    Qt.callLater(refocus)
  }

  function refocus() {
    if (!dialogVisible) return
    // In fingerprint mode there is no field to type into — park focus on the
    // key catcher so Escape still cancels; otherwise focus the password field.
    if (fingerprintMode) keyCatcher.forceActiveFocus()
    else passwordInput.forceActiveFocus()
  }

  function submitResponse() {
    var flow = polkitAgent.flow
    if (!flow || !flow.isResponseRequired) return
    submitted = true
    errorFlash = false
    flow.submit(passwordInput.text)
    passwordInput.text = ""
    keyCatcher.forceActiveFocus()
  }

  function cancelRequest() {
    var flow = polkitAgent.flow
    passwordInput.text = ""
    submitted = false
    beginClose()
    if (flow) flow.cancelAuthenticationRequest()
  }

  // Replaces the old fixed 300 ms hold: the overlay keeps its window mapped
  // through its own close beat (Style.animationDuration), and the snapshot is
  // reset when that beat has run out rather than on a separate clock.
  function beginClose() {
    closing = true
    // Nothing to wait for if the card never got past phase 0 (closed within
    // the frame it opened, or reduced motion).
    if (panel.openPhase <= 0.001) Qt.callLater(finishClose)
  }

  function finishClose() {
    if (!closing || panel.openPhase > 0.001) return
    closing = false
    resetSnapshot()
  }

  function triggerFailureFeedback() {
    submitted = false
    errorFlash = true
    passwordInput.text = ""
    errorTimer.restart()
    shakeAnimation.restart()
    Qt.callLater(refocus)
  }

  // A reading dwell, not motion: how long "Wrong" stays up before the field
  // re-arms. Deliberately not derived from Style.animationDuration, which is 0
  // under reduced motion and would make the message unreadable.
  Timer {
    id: errorTimer
    interval: 1200
    repeat: false
    onTriggered: root.errorFlash = false
  }

  // The failure shake: 0.14 / 0.2 / 0.22 of the global beat (35 / 50 / 55 ms
  // at the default 250 ms), so it stays a quick jolt and follows reduced motion.
  SequentialAnimation {
    id: shakeAnimation
    NumberAnimation { target: root; property: "shakeOffset"; to: -Style.space(8); duration: Math.round(Style.animationDuration * 0.14); easing.type: Easing.OutQuad }
    NumberAnimation { target: root; property: "shakeOffset"; to: Style.space(8); duration: Math.round(Style.animationDuration * 0.2); easing.type: Easing.InOutQuad }
    NumberAnimation { target: root; property: "shakeOffset"; to: 0; duration: Math.round(Style.animationDuration * 0.22); easing.type: Easing.OutQuad }
  }
  FileView {
    path: "/etc/pam.d/polkit-1"
    watchChanges: true
    printErrors: false
    onLoaded: root.loadPamConfig(text())
    onLoadFailed: root.fingerprintConfigured = false
    onFileChanged: reload()
  }

  Process {
    id: laptopClosedProc
    command: ["bash", "-c", "omarchy-hw-laptop-closed && echo closed || echo open"]
    stdout: StdioCollector { id: laptopClosedOut; waitForEnd: true }
    onExited: root.laptopClosed = String(laptopClosedOut.text || "").trim() === "closed"
  }

  PolkitAgent {
    id: polkitAgent
    path: "/org/omarchy/PolkitAgent"

    onAuthenticationRequestStarted: root.beginFlow()
    onIsActiveChanged: {
      if (isActive) root.syncFromFlow()
      // Ended without a succeeded/cancelled signal: still run the close beat
      // over the last snapshot, then reset (finishClose).
      else if (!root.closing) root.beginClose()
    }
    onIsRegisteredChanged: {
      if (isRegistered) console.log("omarchy polkit agent registered")
      else console.warn("omarchy polkit agent is not registered; another agent may be running")
    }
  }

  Connections {
    target: polkitAgent.flow

    function onIsResponseRequiredChanged() {
      root.syncFromFlow()
      if (!polkitAgent.flow || !polkitAgent.flow.isResponseRequired) passwordInput.text = ""
      Qt.callLater(root.refocus)
    }

    function onInputPromptChanged() { root.syncFromFlow() }
    function onResponseVisibleChanged() { root.syncFromFlow() }
    function onSupplementaryMessageChanged() { root.syncFromFlow() }
    function onFailedChanged() { root.syncFromFlow() }

    function onAuthenticationFailed() {
      root.syncFromFlow()
      root.triggerFailureFeedback()
    }

    function onAuthenticationSucceeded() {
      root.beginClose()
    }

    function onAuthenticationRequestCancelled() {
      root.beginClose()
    }
  }

  // The polkit card: Ui/OverlayCard owns the open/close construct beat, the
  // shadow, and the eased resize (with the shared resize glitch) between the
  // fingerprint square and the password field.
  OverlayCard {
    id: panel
    shown: root.presented
    // Hidden under the screensaver; authentication itself stays active.
    suppressed: !!(root.shell && root.shell.screensaverActive)
    WlrLayershell.namespace: "omarchy-polkit"
    // Keyboard focus is OverlayCard's: Exclusive for as long as `shown`
    // (a live request), released when the close beat starts.
    cardWidth: root.cardWidth
    cardHeight: root.cardHeight
    cardColor: root.background
    borderSpec: root.borderSpec
    radius: root.frameCornerRadius
    padding: root.contentMargin
    scrim: root.scrim
    accent: root.accent
    horizontalOffset: root.shakeOffset
    onOutsideClicked: root.refocus()
    onCardClicked: root.refocus()
    onOpenPhaseChanged: if (openPhase <= 0.001 && !shown) root.finishClose()

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true

      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          root.cancelRequest()
          event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          if (root.responseRequired) root.submitResponse()
          event.accepted = true
        }
      }
    }

    // Fingerprint mode shows just the sensor icon, centered and alone \u2014 no
    // padlock, no field, no prompt text.
    OpticalGlyph {
      anchors.centerIn: parent
      width: Math.round(root.fieldHeight * 0.7)
      height: width
      visible: root.fingerprintMode
      text: "\udb80\ude37"
      fontFamily: root.fontFamily
      fontSize: Math.round(root.fieldHeight * 0.7)
      color: root.errorFlash ? Color.polkit.textError : root.accent
    }

    Row {
      id: cardRow
      visible: !root.fingerprintMode
      anchors.fill: parent
      anchors.topMargin: panel.card.contentTopInset
      anchors.rightMargin: panel.card.contentRightInset
      anchors.bottomMargin: panel.card.contentBottomInset
      anchors.leftMargin: panel.card.contentLeftInset
      spacing: Style.space(14)

      Text {
        text: "\uf023"
        color: root.errorFlash ? Color.polkit.textError : root.accent
        font.family: root.fontFamily
        font.pixelSize: Style.font.iconLarge
        width: Style.space(26)
        height: root.fieldHeight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }

      Item {
        width: parent.width - Style.space(40)
        height: root.fieldHeight

        TextInput {
          id: passwordInput
          anchors.fill: parent
          verticalAlignment: TextInput.AlignVCenter
          activeFocusOnPress: true
          clip: true
          selectionColor: Util.alpha(root.accent, 0.45)
          selectedTextColor: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.iconLarge
          echoMode: root.responseVisible ? TextInput.Normal : TextInput.Password
          passwordCharacter: "\u2022"
          color: root.errorFlash ? Color.polkit.textError : root.foreground
          cursorVisible: activeFocus && !root.submitted && !root.errorFlash
          readOnly: root.submitted || root.errorFlash
          enabled: root.dialogVisible
          onAccepted: root.submitResponse()
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
              root.cancelRequest()
              event.accepted = true
            }
          }
        }

        Text {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.errorFlash ? "Wrong" : (root.submitted ? "Checking..." : "Enter password")
          color: root.errorFlash ? Color.polkit.textError : root.foreground
          opacity: root.errorFlash ? 1 : 0.36
          font.family: root.fontFamily
          font.pixelSize: Style.font.iconLarge
          elide: Text.ElideRight
          visible: passwordInput.text.length === 0
        }

        Rectangle {
          width: Math.max(1, Style.space(2))
          height: Style.space(24)
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          color: root.errorFlash ? Color.polkit.textError : root.foreground
          visible: passwordInput.visible && passwordInput.activeFocus && passwordInput.text.length === 0 && !root.submitted && !root.errorFlash
        }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton
          enabled: passwordInput.visible
          onClicked: passwordInput.forceActiveFocus()
        }
      }
    }

    // The justification chip sits above the card, outside it, and constructs
    // and deconstructs on the card's own beat (same phase, same glitch).
    outside: [
      Rectangle {
        id: justificationChip
        width: Math.min(justificationText.implicitWidth + Style.space(24), panel.width - Style.gapsOut * 2)
        height: Style.space(28)
        x: Math.round(panel.card.x + (panel.card.width - width) / 2)
        y: panel.card.y - height - Style.space(10)
        radius: root.frameCornerRadius
        color: root.background
        layer.enabled: panel.openPhase < 0.9999
        layer.smooth: false

        layer.effect: ContentGlitch {
          sectionReveal: true
          sectionDirectional: false
          progress: PanelTiming.visibilityAt(panel.openPhase)
          quality: PanelResolution.qualityAt(panel.openPhase)
          resolutionPixels: PanelResolution.pixelsAt(panel.openPhase)
          direction: Qt.vector2d(0, 1)
          splitStrength: 0.52
          splitPixels: 3
          corner: root.frameCornerRadius
          accent: root.accent
        }

        Text {
          id: justificationText
          anchors.fill: parent
          anchors.leftMargin: Style.space(12)
          anchors.rightMargin: Style.space(12)
          text: root.authorizationLabel(root.currentMessage)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideMiddle
        }
      }
    ]
  }
}
