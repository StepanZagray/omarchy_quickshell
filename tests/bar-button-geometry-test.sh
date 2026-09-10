#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

require_line() {
  local file="$1"
  local pattern="$2"
  if ! grep -Fq "$pattern" "$root_dir/$file"; then
    echo "missing toolbar geometry contract in $file: $pattern" >&2
    exit 1
  fi
}

require_line Ui/WidgetButton.qml 'property real minimumHorizontalExtent: Style.space(16)'
require_line Ui/WidgetButton.qml 'Math.max(minimumHorizontalExtent, fixedWidth)'
require_line Ui/WidgetButton.qml 'Math.max(minimumHorizontalExtent, label.implicitWidth + scaledLeftMargin + scaledRightMargin)'
require_line shell.toml 'size-horizontal  = 26'
require_line Commons/Style.qml 'readonly property int sizeHorizontal: root.barToken("size-horizontal", 26)'
require_line shell.qml '? bar.barSize : Style.bar.sizeHorizontal'
require_line Chrome/FrameBorder.qml 'readonly property int cutTop: barInset'
require_line plugins/bar/Bar.qml 'component BarPanel: EdgeSpillWindow'
require_line plugins/bar/Bar.qml 'visualThickness: root.barSize'
require_line plugins/bar/widgets/Workspaces.qml 'columnSpacing: 0'
require_line plugins/bar/widgets/Workspaces.qml 'horizontalMargin: 0'
require_line plugins/bar/widgets/Tray.qml 'Math.max(Style.bar.iconSlot, root.barSize)'
require_line plugins/bar/Bar.qml 'anchors.top: parent.top'
require_line plugins/bar/Bar.qml 'anchors.top: centerAnchorModule.top'

echo "PASS toolbar buttons are 16px-minimum, gapless, and top-aligned"
