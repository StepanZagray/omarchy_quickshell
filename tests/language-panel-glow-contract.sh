#!/usr/bin/env bash
# Keeps keyboard-language rows aligned with the other panel lists while the
# clipped viewport still owns any outward glow overflow.
set -euo pipefail

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
failures=0

require() {
  local file="$1"
  local pattern="$2"
  local label="$3"
  if ! rg -q -U --multiline-dotall --regexp "$pattern" "$root_dir/$file"; then
    printf 'FAIL %-24s %s does not contain /%s/\n' "$label" "$file" "$pattern" >&2
    failures=$((failures + 1))
  fi
}

reject() {
  local file="$1"
  local pattern="$2"
  local label="$3"
  if rg -q -U --multiline-dotall --regexp "$pattern" "$root_dir/$file"; then
    printf 'FAIL %-24s %s unexpectedly contains /%s/\n' "$label" "$file" "$pattern" >&2
    failures=$((failures + 1))
  fi
}

# One metric owns the shader quad and cursor-scroll overflow calculations.
require Commons/Style.qml \
  'readonly property QtObject borderGlow: QtObject \{.*?readonly property real depth: root\.space\(8\).*?readonly property real spill: depth \+ 2.*?\}' shared-token
require fx/BorderGlow.qml \
  'property real depth: Style\.borderGlow\.depth' shader-depth
require fx/BorderGlow.qml \
  'readonly property real spill: depth \+ 2' shader-spill

# Preserve viewport clipping for real scrolling, with no list-container inset.
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'readonly property real rowGlowSpill: Style\.borderGlow\.spill' panel-spill
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'Flickable \{.*?id: panelFlick.*?clip: true' viewport-clip
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'ScrollBar\.vertical: ScrollBar \{.*?id: panelScrollBar' scrollbar-id
require plugins/bar/widgets/KeyboardLanguageContent.qml \
  'id: layoutList.*?x: 0.*?width: Math\.max\(0, parent\.width - root\.scrollBarWidth\)' zero-list-inset

# The ordinary row gap remains; this contract is about padding around the list.
require plugins/bar/widgets/KeyboardLanguageContent.qml \
  'id: layoutList.*?height: implicitHeight.*?spacing: Style\.spacing\.md' zero-list-padding

# Cursor auto-scroll considers the painted halo, not only the ListItem bounds.
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'const rowPosition = row\.mapToItem\(panelFlick\.contentItem, 0, 0\)' cursor-map
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'const rowTop = rowPosition\.y - rowGlowSpill' cursor-top
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'const rowBottom = rowPosition\.y \+ row\.height \+ rowGlowSpill' cursor-bottom
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'panelFlick\.contentY = Math\.max\(0, rowTop\)' cursor-top-clamp
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'const maxContentY = Math\.max\(0, panelFlick\.contentHeight - panelFlick\.height\)' cursor-range
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'panelFlick\.contentY = Math\.min\(maxContentY, rowBottom - panelFlick\.height\)' cursor-bottom-clamp
require plugins/bar/widgets/KeyboardLayoutPanel.qml \
  'onCursorActiveChanged: if \(cursorActive\) Qt\.callLater\(scrollCursorIntoView\)' cursor-activation
reject plugins/bar/widgets/KeyboardLanguageContent.qml \
  'XKB LAYOUTS?' no-layout-count-footer
reject tools/design-lab/pages/KeyboardLanguagePage.qml \
  'XKB LAYOUTS?' no-layout-count-preview

if ((failures > 0)); then
  printf '\n%d language-panel glow contract check(s) failed\n' "$failures" >&2
  exit 1
fi

printf 'PASS language-panel glow stays inside the clipped viewport\n'
