#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

require_line() {
  local file="$1"
  local pattern="$2"
  if ! grep -Fq "$pattern" "$root_dir/$file"; then
    echo "missing toolbar hover contract in $file: $pattern" >&2
    exit 1
  fi
}

require_line Ui/WidgetButton.qml 'property real contentHorizontalPadding: 0'
require_line Ui/WidgetButton.qml 'property real contentTopPadding: Style.space(3)'
require_line Ui/WidgetButton.qml 'property real contentBottomPadding: Style.space(3)'
require_line Ui/WidgetButton.qml 'readonly property alias contentItem: buttonSurface'
require_line Ui/WidgetButton.qml 'anchors.leftMargin: root.contentHorizontalPadding'
require_line Ui/WidgetButton.qml 'anchors.topMargin: root.contentTopPadding'
require_line Ui/WidgetButton.qml 'anchors.bottomMargin: root.contentBottomPadding'
require_line Ui/WidgetButton.qml 'height: root.contentItem.height'
require_line Ui/WidgetButton.qml 'anchors.margins: -root.hitSlop'
require_line Ui/BarIconButton.qml 'anchors.centerIn: root.contentItem'
require_line plugins/menu/BarWidget.qml 'anchors.fill: button.contentItem'
require_line plugins/menu/BarWidget.qml 'fixedWidth: vertical ? -1 : barSize - contentTopPadding - contentBottomPadding'
require_line plugins/services/media/BarWidget.qml 'anchors.leftMargin: 0'
require_line plugins/services/media/BarWidget.qml 'anchors.rightMargin: 0'
# The media button is hand-rolled rather than a WidgetButton, so its squircle
# has to repeat WidgetButton's symmetric 3/3 inset by hand. It used to inset
# 2/4, which put its hover wash a pixel above every neighbour's.
require_line plugins/services/media/BarWidget.qml 'anchors.topMargin: Style.space(3)'
require_line plugins/services/media/BarWidget.qml 'anchors.bottomMargin: Style.space(3)'
require_line plugins/services/media/BarWidget.qml 'height: indicatorSurface.height'
require_line plugins/services/media/BarWidget.qml 'id: indicatorMouse'

echo "PASS toolbar squirects and painted content share one vertical center"
