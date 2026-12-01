import QtQuick
import qs.Commons

// A single-line title viewport. Long titles loop through a duplicated track so
// the reset is visually seamless; short titles stay still and never elide.
Item {
  id: root

  property string text: ""
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.body
  property int fontWeight: Font.Normal
  property real fontLetterSpacing: 0
  property color color: Color.foreground
  property int renderType: Text.NativeRendering
  property bool animate: true
  property int animationDuration: Style.animationDuration

  readonly property int renderedFontSize: Math.max(1, Math.round(fontSize))
  readonly property real textWidth: title.implicitWidth
  readonly property real gap: Style.spacing.mediaTitleGap
  readonly property bool overflowing: root.width > 0
    && root.textWidth > root.width + Style.spacing.hairline
  readonly property real loopDistance: root.textWidth + root.gap
  readonly property bool scrolling: root.animate && root.overflowing
    && !Style.reducedMotion && root.animationDuration > 0
  readonly property int scrollDuration: root.scrolling
    ? Math.max(root.animationDuration * 12,
        Math.round(root.loopDistance / Math.max(1, Style.spacing.controlHeight)
          * root.animationDuration))
    : 0

  implicitWidth: title.implicitWidth
  implicitHeight: title.implicitHeight
  clip: true

  function scheduleReset() {
    resetTimer.restart();
  }

  function resetScroll() {
    marquee.stop();
    track.x = 0;
    if (root.scrolling)
      marquee.start();
  }

  Timer {
    id: resetTimer

    interval: 0
    repeat: false
    onTriggered: root.resetScroll()
  }

  Item {
    id: track

    width: root.loopDistance * 2
    height: root.height

    Text {
      id: title

      width: implicitWidth
      height: root.height
      text: root.text
      color: root.color
      font.family: root.fontFamily
      font.pixelSize: root.renderedFontSize
      font.weight: root.fontWeight
      font.letterSpacing: root.fontLetterSpacing
      renderType: root.renderType
      horizontalAlignment: Text.AlignLeft
      verticalAlignment: Text.AlignVCenter
      wrapMode: Text.NoWrap
      elide: Text.ElideNone
      maximumLineCount: 1
    }

    Text {
      id: repeatedTitle

      visible: root.overflowing
      x: root.textWidth + root.gap
      width: implicitWidth
      height: root.height
      text: root.text
      color: root.color
      font.family: root.fontFamily
      font.pixelSize: root.renderedFontSize
      font.weight: root.fontWeight
      font.letterSpacing: root.fontLetterSpacing
      renderType: root.renderType
      horizontalAlignment: Text.AlignLeft
      verticalAlignment: Text.AlignVCenter
      wrapMode: Text.NoWrap
      elide: Text.ElideNone
      maximumLineCount: 1
    }

    SequentialAnimation on x {
      id: marquee

      loops: Animation.Infinite

      NumberAnimation {
        from: 0
        to: -root.loopDistance
        duration: root.scrollDuration
        easing.type: Easing.Linear
      }
    }
  }

  Connections {
    target: title
    function onImplicitWidthChanged() {
      root.scheduleReset();
    }
  }

  onTextChanged: root.scheduleReset()
  onWidthChanged: root.scheduleReset()
  onAnimateChanged: root.scheduleReset()
  onAnimationDurationChanged: root.scheduleReset()
  onScrollingChanged: root.scheduleReset()
  onScrollDurationChanged: root.scheduleReset()
  Component.onCompleted: root.scheduleReset()
}
