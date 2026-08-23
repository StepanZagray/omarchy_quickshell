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
require_line Ui/OpticalGlyph.qml 'anchors.verticalCenterOffset: root.verticalCorrection'
require_line Ui/OpticalGlyph.qml 'font.weight: root.fontWeight'
require_line Ui/WidgetButton.qml 'OpticalGlyph {'
require_line Ui/WidgetButton.qml 'centerPaintedVertically: true'
require_line Ui/WidgetButton.qml 'property real labelOffsetY: 0'
require_line Ui/WidgetButton.qml 'anchors.verticalCenterOffset: root.labelOffsetY'
require_line Ui/BarIconButton.qml 'centerPaintedVertically: true'
require_line Ui/BarIconButton.qml 'anchors.centerIn: root.contentItem'
require_line Ui/BarIconButton.qml 'property real iconOffsetX: 0'
require_line Ui/BarIconButton.qml 'property real iconOffsetY: 0'
require_line Ui/BarIconButton.qml 'anchors.horizontalCenterOffset: root.iconOffsetX'
require_line Ui/BarIconButton.qml 'anchors.verticalCenterOffset: root.iconOffsetY'
require_line Ui/BarIconButton.qml 'anchors.fill: parent'
require_line plugins/menu/BarWidget.qml 'OpticalGlyph {'
require_line plugins/menu/BarWidget.qml 'centerPaintedVertically: true'
require_line plugins/panels/clock/BarWidget.qml 'labelOffsetY: root.vertical ? 0 : Style.space(1)'
require_line plugins/services/media/BarWidget.qml 'OpticalGlyph {'
require_line plugins/services/media/BarWidget.qml 'centerPaintedVertically: true'

if [[ "$(grep -Fc 'centerPaintedVertically: true' "$root_dir/plugins/services/media/BarWidget.qml")" -lt 2 ]]; then
  echo "media toolbar icon and label must both use painted-pixel centering" >&2
  exit 1
fi

echo "bar icon centering contract: ok"
