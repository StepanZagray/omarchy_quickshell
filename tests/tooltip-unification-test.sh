#!/usr/bin/env bash
set -euo pipefail

shell_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0

require() {
  local file=$1 pattern=$2
  if ! rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-24s missing %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}

forbid() {
  local file=$1 pattern=$2
  if rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-24s still contains %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}

require Ui/qmldir '^TooltipBubble 1\.0 TooltipBubble\.qml$'
require Ui/TooltipBubble.qml 'radius: Style\.frameCornerRadius'
require Ui/TooltipBubble.qml 'fontSize: Style\.font\.bodySmall'
require Ui/TooltipBubble.qml 'horizontalPadding: Style\.spacing\.controlPaddingX'
require Ui/TooltipBubble.qml 'verticalPadding: Style\.spacing\.controlPaddingY'
require Ui/PanelToolTip.qml 'contentItem: TooltipBubble \{'
require Ui/Button.qml '^    PanelToolTip \{'
forbid Ui/Button.qml '^\s*ToolTip \{'
require plugins/bar/Bar.qml '^            TooltipBubble \{'
forbid plugins/bar/Bar.qml 'id: tooltipLabel'

if ((failures > 0)); then
  printf '\n%d tooltip unification check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS all tooltip hosts share TooltipBubble chrome\n'
