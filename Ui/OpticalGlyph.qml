import QtQuick
import qs.Commons

Item {
  id: root

  property string text: ""
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.body
  property int fontWeight: Font.Normal
  property real fontLetterSpacing: 0
  property color color: Color.foreground
  property int renderType: Text.NativeRendering
  property bool centerPaintedVertically: false
  property bool debugBounds: false

  readonly property int renderedFontSize: Math.max(1, Math.round(fontSize))
  readonly property real tightWidth: Math.max(1, glyphMetrics.tightBoundingRect.width)
  readonly property real tightHeight: Math.max(1, glyphMetrics.tightBoundingRect.height)
  // Snapping happens in device pixels, not logical ones: at a fractional
  // output scale (1.6 on the laptop) a whole logical pixel is not a whole
  // device pixel, and the rasterizer snaps the glyph to the device grid.
  readonly property real pixelRatio: Math.max(1, Screen.devicePixelRatio)
  function snap(v) { return Math.round(v * pixelRatio) / pixelRatio; }
  readonly property real horizontalCorrection: glyph.implicitWidth / 2 - (glyphMetrics.tightBoundingRect.x + tightWidth / 2)
  // Baseline that centers the painted box in this item, snapped to a whole
  // pixel. The rasterizer snaps the baseline anyway; letting it do so after
  // the fact leaves the painted box up to half a pixel off center, which is
  // enough to move a glyph a full row when its ink height and the item's
  // height disagree on parity.
  readonly property real centeredBaseline:
    snap((height - tightHeight) / 2 - glyphMetrics.tightBoundingRect.y)
  readonly property real centeredGlyphY: centeredBaseline - glyph.baselineOffset
  readonly property real paintedCenterX: glyph.x + glyphMetrics.tightBoundingRect.x + tightWidth / 2
  readonly property real paintedCenterY: glyph.y + glyph.baselineOffset
    + glyphMetrics.tightBoundingRect.y + tightHeight / 2
  readonly property real baselineY: glyph.y + glyph.baselineOffset

  implicitWidth: glyph.implicitWidth
  implicitHeight: glyph.implicitHeight

  TextMetrics {
    id: glyphMetrics
    font.family: root.fontFamily
    font.pixelSize: root.renderedFontSize
    font.weight: root.fontWeight
    font.letterSpacing: root.fontLetterSpacing
    text: root.text
  }

  Text {
    id: glyph
    // Center the pixels that the glyph actually paints, rather than the font's
    // asymmetric line box. This keeps every Nerd Font icon centered in the
    // same square toolbar canvas without per-icon offsets.
    x: root.snap((root.width - implicitWidth) / 2 + root.horizontalCorrection)
    anchors.verticalCenter: root.centerPaintedVertically ? undefined : parent.verticalCenter
    y: root.centerPaintedVertically ? root.centeredGlyphY : y
    text: root.text
    color: root.color
    font.family: root.fontFamily
    font.pixelSize: root.renderedFontSize
    font.weight: root.fontWeight
    font.letterSpacing: root.fontLetterSpacing
    renderType: root.renderType
  }

  Rectangle {
    visible: root.debugBounds
    anchors.fill: parent
    color: "transparent"
    border.width: 1
    border.color: "#4488ff"
  }

  Rectangle {
    visible: root.debugBounds
    x: 0
    y: Math.round(root.baselineY)
    width: parent.width
    height: 1
    color: "#44ff88"
  }
}
