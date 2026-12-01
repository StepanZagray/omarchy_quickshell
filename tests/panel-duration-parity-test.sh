#!/usr/bin/env bash
set -euo pipefail

shell_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0

require() {
  local file=$1 pattern=$2 label=$3
  if ! rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-18s %s\n' "$label" "$pattern"
    failures=$((failures + 1))
  fi
}

forbid() {
  local file=$1 pattern=$2 label=$3
  if rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-18s unexpected %s\n' "$label" "$pattern"
    failures=$((failures + 1))
  fi
}

require fx/PanelMorph.js 'var REMOVAL_EFFECT_END = 1;' shrink-effect
require fx/PanelGlitchTransition.qml 'property real closeDurationFactor: 1' panel-close
require fx/PanelContentTransition.qml 'closeDurationFactor: 1' content-close
require fx/BootGlitch.qml 'property real closeDurationFactor: 1' chrome-close
require fx/BootGlitch.qml 'durationMs \* distance' interrupted-close
require Ui/OverlayCard.qml 'closeDurationFactor: 1' overlay-close
require Ui/OverlayCard.qml 'duration: Style\.animationDuration' overlay-duration
require plugins/menu/Menu.qml 'OverlayCard \{' menu-overlay-card
forbid plugins/menu/Menu.qml 'animationDuration: [0-9]' menu-literal-duration
require Chrome/FrameBorder.qml '\* Math\.abs\(value - reveal\)' frame-close
forbid Chrome/FrameBorder.qml 'frameAnimationDuration \* 0\.6' frame-short-close
forbid Ui/KeyboardPanel.qml 'animationDuration \* 0\.47' switch-short-close
require Ui/KeyboardPanel.qml 'root\.chromeShell\.animationDuration' switch-global-close

if ((failures > 0)); then
  printf '\n%d global panel-duration parity check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS panel open, close, expand, and shrink share global duration\n'
