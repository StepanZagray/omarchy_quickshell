#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

require_line() {
  local file="$1"
  local pattern="$2"
  if ! grep -Fq "$pattern" "$root_dir/$file"; then
    echo "missing bar icon centering contract in $file: $pattern" >&2
    exit 1
  fi
}

require_line Ui/OpticalGlyph.qml 'anchors.horizontalCenterOffset: root.horizontalCorrection'
# The painted box is centered by placing the glyph on a whole-pixel baseline,
# not by a vertical center anchor: anchors round the centering offset, and the
# rasterizer rounds the baseline afterwards, each costing up to half a pixel.
require_line Ui/OpticalGlyph.qml 'Math.round((height - tightHeight) / 2 - glyphMetrics.tightBoundingRect.y)'
require_line Ui/OpticalGlyph.qml 'readonly property real centeredGlyphY: centeredBaseline - glyph.baselineOffset'
require_line Ui/OpticalGlyph.qml 'y: root.centerPaintedVertically ? root.centeredGlyphY : y'
require_line Ui/OpticalGlyph.qml 'font.weight: root.fontWeight'
require_line Ui/WidgetButton.qml 'OpticalGlyph {'
require_line Ui/WidgetButton.qml 'centerPaintedVertically: true'
require_line Ui/WidgetButton.qml 'property real labelOffsetY: 0'
# The label shares the hover surface's box so the two cannot disagree on parity.
require_line Ui/WidgetButton.qml 'y: root.contentItem.y + root.labelOffsetY'
require_line Ui/WidgetButton.qml 'height: root.contentItem.height'
require_line Ui/BarIconButton.qml 'centerPaintedVertically: true'
require_line Ui/BarIconButton.qml 'anchors.centerIn: root.contentItem'
require_line Ui/BarIconButton.qml 'property real iconOffsetX: 0'
require_line Ui/BarIconButton.qml 'property real iconOffsetY: 0'
require_line Ui/BarIconButton.qml 'anchors.horizontalCenterOffset: root.iconOffsetX'
require_line Ui/BarIconButton.qml 'anchors.verticalCenterOffset: root.iconOffsetY'
require_line Ui/BarIconButton.qml 'anchors.fill: parent'
require_line plugins/menu/BarWidget.qml 'OpticalGlyph {'
require_line plugins/menu/BarWidget.qml 'centerPaintedVertically: true'
require_line plugins/services/media/BarWidget.qml 'OpticalGlyph {'
require_line plugins/services/media/BarWidget.qml 'centerPaintedVertically: true'
require_line plugins/panels/monitor/Panel.qml 'iconOffsetX: Quickshell.screens.length > 1 ? -Style.space(1) : 0'

# Painted-pixel centering plus a whole-pixel baseline lands every glyph on the
# bar's center by itself, so a vertical nudge is a regression unless it is a
# deliberate optical correction. The only ones earned so far are the two all-caps
# labels, which have no descender and read low against the icons beside them.
# Anything else is a hand-tuned compensation for a bug that should be fixed at
# its source instead -- that is what the clock and monitor nudges turned out to be.
unexpected_nudges="$(
  grep -rnE '(labelOffsetY|iconOffsetY):[[:space:]]*[^0]' \
      "$root_dir/plugins" "$root_dir/Ui" --include='*.qml' \
    | grep -v 'property real' \
    | grep -vE 'widgets/KeyboardLayout\.qml:[0-9]+:[[:space:]]*labelOffsetY: -Style\.space\(1\)' \
    || true
)"
if [[ -n "$unexpected_nudges" ]]; then
  echo "unexpected vertical nudge on a bar glyph:" >&2
  echo "$unexpected_nudges" >&2
  exit 1
fi

# The two all-caps labels stay lifted together; drifting apart is the regression.
require_line plugins/bar/widgets/KeyboardLayout.qml 'labelOffsetY: -Style.space(1)'
require_line plugins/services/media/BarWidget.qml 'y: -Style.space(1)'

if [[ "$(grep -Fc 'centerPaintedVertically: true' "$root_dir/plugins/services/media/BarWidget.qml")" -lt 2 ]]; then
  echo "media toolbar icon and label must both use painted-pixel centering" >&2
  exit 1
fi

echo "bar icon centering contract: ok"
