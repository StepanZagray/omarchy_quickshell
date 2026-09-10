#!/usr/bin/env bash
# A shell panel or popup never fades itself out. Shadows and lit children may
# still ramp — they are the exceptions, and this pins both halves of the rule.
set -euo pipefail

shell_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0

require() {
  local file=$1 pattern=$2
  if ! rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-42s missing %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}

forbid_tree() {
  local pattern=$1 label=$2
  local hits
  # Shell QML only: the stale swarm worktrees under tools/design-lab/out are
  # frozen candidates, and this file names the patterns it forbids.
  hits=$(rg -l --glob '*.qml' --glob '!tools/design-lab/out/**' --glob '!desktop/**' \
    -- "$pattern" "$shell_dir" 2>/dev/null || true)
  if [[ -n "$hits" ]]; then
    printf 'FAIL %-42s %s\n' "$label" "reintroduced in:"
    printf '  %s\n' $hits
    failures=$((failures + 1))
  fi
}

# The border fade is gone from the kit and from every call site.
forbid_tree 'fadeBorder' 'panel border fade'
forbid_tree 'chromeProgress' 'panel chrome fade progress'

# The stroke paints at full spec alpha — no progress multiplier on the way in.
require Ui/BorderSurface.qml 'borderColor: Border\.canUseNative\(root\.borderSpec\) \? strokeColor : "transparent"'

# Qt's Basic style fades ToolTip out by default; the shell disables it.
require Ui/PanelToolTip.qml 'exit: null'

# The exceptions survive: a free-standing card's shadow still ramps off the
# shared chrome beat, and the frame's pocket outline stays binary rather than
# fading.
require fx/CardShadow.qml 'uMaxAlpha: shadow\.maxAlpha \* presentation\.progress'
require fx/CardShadow.qml 'onOpenChanged: open \? presentation\.open\(true\) : presentation\.close\(\)'
require Chrome/FrameBorder.qml 'borderAlpha: drawCut \? fb\.widgetBorderColor\.a : 0'

if ((failures > 0)); then
  printf '\n%d panel fade-out check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS panels and popups do not fade themselves out\n'
