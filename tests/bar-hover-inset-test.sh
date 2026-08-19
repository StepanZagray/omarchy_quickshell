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
require_line Ui/WidgetButton.qml 'property real contentTopPadding: Style.space(2)'
require_line Ui/WidgetButton.qml 'property real contentBottomPadding: Style.space(4)'
require_line Ui/WidgetButton.qml 'readonly property alias contentItem: buttonSurface'
require_line Ui/WidgetButton.qml 'anchors.leftMargin: root.contentHorizontalPadding'
require_line Ui/WidgetButton.qml 'anchors.topMargin: root.contentTopPadding'
require_line Ui/WidgetButton.qml 'anchors.bottomMargin: root.contentBottomPadding'
require_line Ui/WidgetButton.qml 'anchors.centerIn: root.contentItem'
require_line Ui/WidgetButton.qml 'anchors.margins: -root.hitSlop'
require_line Ui/BarIconButton.qml 'anchors.centerIn: root.contentItem'
require_line plugins/menu/BarWidget.qml 'anchors.fill: button.contentItem'
require_line plugins/menu/BarWidget.qml 'fixedWidth: vertical ? -1 : barSize - contentTopPadding - contentBottomPadding'
require_line plugins/services/media/BarWidget.qml 'anchors.leftMargin: 0'
require_line plugins/services/media/BarWidget.qml 'anchors.rightMargin: 0'
require_line plugins/services/media/BarWidget.qml 'anchors.bottomMargin: Style.space(4)'
require_line plugins/services/media/BarWidget.qml 'anchors.centerIn: indicatorSurface'
require_line plugins/services/media/BarWidget.qml 'id: indicatorMouse'

echo "PASS toolbar squirects contain centered content with asymmetric padding"
