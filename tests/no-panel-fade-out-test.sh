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

# A panel *shell* must never bind its own opacity to its open state. Scoped to
# the shell surfaces by name rather than swept tree-wide on purpose: `opacity:
# x ? n : 0` is legitimate on a lit child (Ui/Button's BorderGlow), on a drag
# affordance, and on content inside an already-open panel. Forbidding it
# everywhere would be noise that gets allowlisted back into uselessness;
# forbidding it on the surfaces that ARE the panel is the actual rule.
forbid_in() {
  local file=$1 pattern=$2 label=$3
  if [[ -f "$shell_dir/$file" ]] && rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-42s %s\n' "$file" "$label"
    failures=$((failures + 1))
  fi
}

forbid_tree() {
  local pattern=$1 label=$2
  local hits
  # Shell QML only: this file names the patterns it forbids.
  hits=$(rg -l --glob '*.qml' \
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

# No panel shell ramps its own opacity off its open/switch state. Ui/KeyboardPanel
# carried exactly this on both its card and its content holder; it evaluated to 1
# in every reachable state, which is precisely why it survived review for so long.
self_fade='opacity:[^\n]*\b(open|opened|revealed|shown|popoutSwitching|chromeOpen|visible)\b[^\n]*\?[^\n]*:\s*0\b'
for shell_surface in \
  Ui/KeyboardPanel.qml \
  Ui/PanelCard.qml \
  Ui/Panel.qml \
  Ui/PanelToolTip.qml \
  Ui/TooltipBubble.qml \
  Ui/BorderSurface.qml \
  Ui/ConfirmDialog.qml \
  plugins/osd/OsdCard.qml \
  Ui/OverlayCard.qml \
  plugins/menu/Menu.qml \
  plugins/clipboard/Clipboard.qml \
  plugins/emojis/Emojis.qml; do
  forbid_in "$shell_surface" "$self_fade" 'panel shell fades itself out'
done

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
