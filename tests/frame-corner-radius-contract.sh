#!/usr/bin/env bash
set -euo pipefail

shell_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0

require() {
  local file=$1 pattern=$2
  if ! rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-45s missing %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}

# One radius token owns the desktop aperture, attached pockets, free-standing
# panels, and smaller popup shells. Content controls intentionally continue to
# use Style.contentCornerRadius / the legacy Style.cornerRadius alias.
require Commons/Style.qml 'readonly property int frameCornerRadius:'
require Chrome/FrameBorder.qml 'holeCornerRadius: root\.frameCornerRadius'
require Chrome/FrameBorder.qml 'pocketCornerRadius: root\.frameCornerRadius'
require Ui/PopupCard.qml 'radius: root\.chromeShell \? root\.chromeShell\.frameCornerRadius : Style\.frameCornerRadius'
require Ui/KeyboardPanel.qml 'radius: root\.chromeShell \? root\.chromeShell\.frameCornerRadius : Style\.frameCornerRadius'
require Ui/ConfirmDialog.qml 'property int cornerRadius: Style\.frameCornerRadius'
require Ui/Dropdown.qml 'radius: Style\.frameCornerRadius'
require Ui/MultiSelect.qml 'radius: Style\.frameCornerRadius'
require Ui/SearchableDropdown.qml 'radius: Style\.frameCornerRadius'
require Ui/TooltipBubble.qml 'radius: Style\.frameCornerRadius'
require Ui/PanelToolTip.qml 'contentItem: TooltipBubble'
require plugins/bar/Bar.qml 'TooltipBubble \{'
require plugins/menu/Menu.qml 'cornerRadius: root\.frameCornerRadius'
require plugins/clipboard/Clipboard.qml 'cornerRadius: root\.frameCornerRadius'
require plugins/panels/tailscale/Panel.qml 'radius: Style\.frameCornerRadius'
require plugins/polkit/PolkitAgent.qml 'radius: root\.frameCornerRadius'
require plugins/notifications/Service.qml 'cornerRadius: Style\.frameCornerRadius'
require plugins/osd/Osd.qml 'Style\.frameCornerRadius'
require plugins/reminders/ReminderFlow.qml 'cornerRadius: Style\.frameCornerRadius'

if ((failures > 0)); then
  printf '\n%d frame corner-radius contract check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS frame, panels, and popup shells share frameCornerRadius\n'
