import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Ui

// The lock screen surface: blurred wallpaper, the time/date readout, and the
// password field. Drawn full-size on every output by WlSessionLockSurface.
//
// `variant` selects how the three elements are composed. The candidates are
// geometry deltas over one tree rather than four subtrees, so what differs
// between them is the design and nothing else; they stay here as the
// regression surface for the next change (see tools/design-lab/pages/LockPage
// and AGENTS.md "Design lab").
Item {
  id: root

  property string backgroundPath: ""
  property int backgroundVersion: 0
  property bool fingerprintConfigured: false
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  property bool loadBackground: true
  property string passwordText: ""

  // "stack" | "plate" | "ledger" | "hud" — see tools/design-lab/pages/LockPage.qml.
  property string variant: "stack"
  // Overridable so the design lab can pose a fixed time for a still capture.
  property date now: shellClock.date
  property string timeFormat: "HH:mm"
  property string dateFormat: "dddd d MMMM"

  readonly property string timeText: Qt.formatDateTime(now, timeFormat)
  readonly property string dateText: Qt.formatDateTime(now, dateFormat).toUpperCase()
  // The one thing the field itself cannot report: failures survive the
  // keystroke that clears failureMessage, so the count is the only persistent
  // trace that somebody has been trying.
  readonly property string attemptsText: failedAttempts > 0
    ? failedAttempts + " FAILED ATTEMPT" + (failedAttempts === 1 ? "" : "S")
    : ""

  readonly property bool leftAligned: variant === "ledger"
  readonly property bool usesPlate: variant === "plate"
  readonly property bool cornerReadout: variant === "hud"

  // The readout scales off the type ramp, so it tracks [font] base-size like
  // everything else rather than pinning the lock screen to one size.
  readonly property int timeFontSize: Math.round(Style.fontPx(7) * (cornerReadout ? 0.72 : 1))
  readonly property int dateFontSize: cornerReadout ? Style.font.subtitle : Style.font.heading
  readonly property int edgeMargin: Style.space(72)
  readonly property int readoutGap: Style.space(44)
  readonly property int attemptsGap: Style.space(22)
  readonly property int platePadding: Style.space(40)

  // A photograph is not a background: without a wash over it, a light
  // wallpaper eats the readout. The plate carries its own glass, so it needs
  // less.
  readonly property real scrimAlpha: usesPlate ? 0.2 : 0.34

  // Only reserved when there is a count to show: an always-reserved line
  // leaves the plate visibly bottom-heavy for the state the lock is in
  // almost all of the time.
  readonly property real attemptsBlock: attemptsText.length > 0 ? attemptsGap + attempts.height : 0
  readonly property real ledgerGroupHeight: readout.height + readoutGap + passwordField.height + attemptsBlock
  readonly property real plateWidth: Math.max(passwordField.implicitWidth, readout.implicitWidth) + platePadding * 2
  readonly property real plateHeight: platePadding * 2 + readout.height + readoutGap
    + passwordField.height + attemptsBlock

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal wakeRequested()

  // Cache-busts the lock background by appending `?v=`. Adding a query
  // string keeps Image's loader happy while forcing it to reload when the
  // user picks a new background mid-session.
  function fileUrl(path) {
    if (!path) return ""
    var encoded = String(path).split("/").map(encodeURIComponent).join("/")
    return "file://" + encoded + "?v=" + backgroundVersion
  }

  function forcePasswordFocus() {
    passwordField.forceFocus()
  }

  function clearPassword() {
    passwordTextEdited("")
  }

  // Minutes, not seconds: the service blanks the display five seconds after
  // the last input, so a seconds hand would only ever tick against a dark
  // panel while keeping the process awake for it.
  SystemClock {
    id: shellClock
    precision: SystemClock.Minutes
  }

  // A digit carries side bearing inside its monospace advance, so a left-set
  // time reads indented from the rule and date it is supposed to share an
  // edge with. Measured here and taken back out below.
  TextMetrics {
    id: timeMetrics
    font.family: Style.font.family
    font.pixelSize: root.timeFontSize
    font.letterSpacing: -Math.round(root.timeFontSize * 0.03)
    text: root.timeText
  }

  Rectangle {
    anchors.fill: parent
    color: Color.background

    Image {
      id: wallpaper
      anchors.fill: parent
      source: root.loadBackground ? root.fileUrl(root.backgroundPath) : ""
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      sourceSize.width: width
      sourceSize.height: height
    }

    MultiEffect {
      anchors.fill: wallpaper
      source: wallpaper
      autoPaddingEnabled: false
      blurEnabled: root.loadBackground && wallpaper.status === Image.Ready
      blur: 1.0
      blurMax: 128
      blurMultiplier: 1.25
      contrast: -0.08
    }

    Rectangle {
      anchors.fill: parent
      color: Util.alpha(Color.background, root.scrimAlpha)
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onClicked: { root.wakeRequested(); root.forcePasswordFocus() }
      onPositionChanged: root.wakeRequested()
    }

    // ------------------------------------------------------------- plate
    // The "plate" direction gathers the readout and the field into one shell
    // object, so the lock screen reads like the rest of the surfaces instead
    // of like text floating on a photo.
    BorderSurface {
      id: plate
      visible: root.usesPlate
      width: root.plateWidth
      height: root.plateHeight
      x: Math.round((parent.width - width) / 2)
      y: Math.round((parent.height - height) / 2)
      color: Color.lock.background
      borderSpec: Border.surfaceSpec("lock", "border", Color.lock.border, Style.spacing.hairline)
      radius: Style.frameCornerRadius
      shadow: root.usesPlate
    }

    // ----------------------------------------------------------- readout
    Column {
      id: readout

      readonly property bool centerChildren: !root.leftAligned && !root.cornerReadout

      spacing: Style.space(8)
      x: {
        if (root.leftAligned || root.cornerReadout) return root.edgeMargin
        if (root.usesPlate) return Math.round(plate.x + (plate.width - width) / 2)
        return Math.round((parent.width - width) / 2)
      }
      y: {
        if (root.cornerReadout) return root.edgeMargin
        if (root.leftAligned) return Math.round((parent.height - root.ledgerGroupHeight) / 2)
        if (root.usesPlate) return plate.y + root.platePadding
        return Math.round(passwordField.y - root.readoutGap - height)
      }

      // Masthead rule: the ledger direction is the only one whose block has
      // no container to give it a top edge, so it draws its own.
      Rectangle {
        visible: root.leftAligned
        width: passwordField.implicitWidth
        height: Style.spacing.hairline
        color: Util.alpha(Color.lock.text, 0.18)
      }

      Text {
        x: readout.centerChildren
          ? Math.round((readout.width - width) / 2)
          : -Math.round(timeMetrics.tightBoundingRect.x)
        text: root.timeText
        color: Color.lock.text
        font.family: Style.font.family
        font.pixelSize: root.timeFontSize
        // Monospace at display size sits loose; pulling the tracking in keeps
        // the digits reading as one figure rather than four glyphs.
        font.letterSpacing: -Math.round(root.timeFontSize * 0.03)
      }

      Text {
        x: readout.centerChildren ? Math.round((readout.width - width) / 2) : 0
        text: root.dateText
        color: Style.secondaryText(Color.lock.text)
        font.family: Style.font.family
        font.pixelSize: root.dateFontSize
        font.letterSpacing: Style.spaceReal(Style.sectionHeaderSpacing * 2)
      }
    }

    // ------------------------------------------------------------- field
    LockField {
      id: passwordField

      x: {
        if (root.leftAligned) return root.edgeMargin
        if (root.usesPlate) return Math.round(plate.x + (plate.width - width) / 2)
        return Math.round((parent.width - width) / 2)
      }
      y: {
        if (root.leftAligned) return Math.round(readout.y + readout.height + root.readoutGap)
        if (root.usesPlate) return Math.round(plate.y + root.platePadding + readout.height + root.readoutGap)
        return Math.round((parent.height - height) / 2)
      }
      // Inside the plate the field is a pocket in an already-glass surface,
      // so it recesses instead of stacking a second sheet of glass.
      color: root.usesPlate ? Util.alpha(Color.background, 0.45) : Color.lock.background

      fingerprintConfigured: root.fingerprintConfigured
      authenticatingPassword: root.authenticatingPassword
      failureMessage: root.failureMessage
      inputEnabled: root.inputEnabled
      passwordText: root.passwordText

      onPasswordTextEdited: function(password) { root.passwordTextEdited(password) }
      onSubmitPassword: function(password) { root.submitPassword(password) }
      onClearFailureRequested: root.clearFailureRequested()
      onWakeRequested: root.wakeRequested()
    }

    // ---------------------------------------------------------- attempts
    Text {
      id: attempts

      x: root.leftAligned ? root.edgeMargin : Math.round(passwordField.x + (passwordField.width - width) / 2)
      y: Math.round(passwordField.y + passwordField.height + root.attemptsGap)
      text: root.attemptsText
      visible: root.attemptsText.length > 0
      color: Color.lock.textError
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      font.letterSpacing: Style.spaceReal(Style.sectionHeaderSpacing * 1.5)
    }
  }
}
