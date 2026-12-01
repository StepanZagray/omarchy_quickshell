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

# Every panel content surface uses the established non-frame/Omni profile.
require fx/PanelContentTransition.qml 'freeStanding: true' content-profile
forbid Ui/PanelCard.qml 'freeStanding: !root\.frameAttached' panel-divergence
forbid Ui/KeyboardPanel.qml 'freeStanding: !root\.frameAttached' panel-divergence

# Frame-owned fill, shadow, and inverted-join material cannot share the card
# texture across Wayland surfaces, so their full-frame shader must implement
# the same source pixelation, displaced strips, and RGB channel resampling.
require Chrome/FrameBorder.qml 'uSplitStrength: 0\.52' chrome-rgb
require Chrome/FrameBorder.qml 'uSplitPixels: 3' chrome-rgb
require Chrome/FrameBorder.qml 'uAccent: fb\.root\.theme\.accent' chrome-rgb
require Chrome/FrameBorder.qml 'density: 0\.24' chrome-interior
# The frame interior overlay matches the free-standing card profile (0.88
# since the panel/fx rework); uSplitStrength above is a separate knob.
require Chrome/FrameBorder.qml 'split: 0\.88' chrome-interior
require Ui/PanelCard.qml 'split: 0\.88' chrome-interior
require Chrome/shaders/pocketPixelate.frag 'vec3 straightRgb\(' chrome-rgb
require Chrome/shaders/pocketPixelate.frag 'vec3 split = vec3\(positive\.r, centre\.g, negative\.b\);' chrome-rgb
require Chrome/shaders/pocketPixelate.frag 'if \(block > 1\.001\)' halo-pixelation
forbid Chrome/shaders/pocketPixelate.frag 'if \(inCore && block > 1\.001\)' halo-bypass
require Chrome/shaders/pocketPixelate.frag 'samplePx \+= tearAxis \* tearCells \* block' chrome-displacement
require Chrome/shaders/pocketPixelate.frag 'vec4\(rgb \* alpha, alpha\)' chrome-source-alpha

if ((failures > 0)); then
  printf '\n%d framed/non-frame shader parity check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS framed panels use the non-frame glitch treatment\n'
