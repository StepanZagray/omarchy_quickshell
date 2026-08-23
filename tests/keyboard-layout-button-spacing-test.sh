#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

require_line() {
  local file="$1"
  local pattern="$2"
  if ! grep -Fq "$pattern" "$root_dir/$file"; then
    echo "missing keyboard button spacing contract in $file: $pattern" >&2
    exit 1
  fi
}

require_line Ui/WidgetButton.qml 'property real leftMargin: horizontalMargin'
require_line Ui/WidgetButton.qml 'property real rightMargin: horizontalMargin'
require_line Ui/WidgetButton.qml 'readonly property real scaledLeftMargin: Style.spaceReal(leftMargin)'
require_line Ui/WidgetButton.qml 'readonly property real scaledRightMargin: Style.spaceReal(rightMargin)'
require_line Ui/WidgetButton.qml 'label.implicitWidth + scaledLeftMargin + scaledRightMargin'
require_line Ui/WidgetButton.qml 'anchors.horizontalCenterOffset: (root.scaledLeftMargin - root.scaledRightMargin) / 2'
require_line plugins/bar/widgets/KeyboardLayout.qml 'leftMargin: 8'
require_line plugins/bar/widgets/KeyboardLayout.qml 'rightMargin: 7'
require_line plugins/panels/clock/BarWidget.qml 'leftMargin: 8'
require_line plugins/panels/clock/BarWidget.qml 'rightMargin: 7'

echo "PASS clock and keyboard toolbar labels share scaled 8px left and 7px right spacing"
