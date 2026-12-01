#!/usr/bin/env bash
set -euo pipefail

shell_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0

require() {
  local file=$1 pattern=$2 label=$3
  if ! rg -q -U -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-20s %s\n' "$label" "$pattern"
    failures=$((failures + 1))
  fi
}

forbid() {
  local file=$1 pattern=$2 label=$3
  if rg -q -U -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-20s unexpected %s\n' "$label" "$pattern"
    failures=$((failures + 1))
  fi
}

# The frame owns an attached panel's silhouette. Its effect quad must therefore
# be rectangular: a panel squircle clip cuts away the two inverted rail joins.
require Chrome/FrameBorder.qml 'corner: 0' frame-rectangular

# Neither source pixelation nor the colored overlay may enter the fixed frame.
# Every WidgetBorder stroke is a later presentation pass and therefore cannot
# be sampled by the shader even where it lies on the hole boundary.
require Chrome/FrameBorder.qml 'pixelLeft: Math\.max\(fb\.holeX,' hole-clamp
require Chrome/FrameBorder.qml 'pixelTop: Math\.max\(fb\.holeY,' hole-clamp
require Chrome/FrameBorder.qml 'pixelRight: Math\.min\(fb\.holeRight,' hole-clamp
require Chrome/FrameBorder.qml 'pixelBottom: Math\.min\(fb\.holeBottom,' hole-clamp
require Chrome/FrameBorder.qml 'readonly property real railChromePad: joinPad[[:space:]]*$' join-edge-clamp
forbid Chrome/FrameBorder.qml 'railChromePad:[^\n]*\n?[[:space:]]*.*widgetBorderFadeLength' gradient-out-of-shader-bounds
forbid Chrome/FrameBorder.qml 'joinCaptureInset' frame-spill
# The frame canvas does not depend on reveal; repainting it per reveal tick
# re-rasterised and re-uploaded the full-screen canvas every animation frame.
forbid Chrome/FrameBorder.qml 'onRevealChanged: fb\.requestPaints\(\)' no-per-frame-canvas
require Chrome/FrameBorder.qml 'x: pocket\.pixelLeft' glitch-full-left
require Chrome/FrameBorder.qml 'y: pocket\.pixelTop' glitch-full-top
require Chrome/FrameBorder.qml 'pocket\.pixelRight - pocket\.pixelLeft' glitch-full-width
require Chrome/FrameBorder.qml 'pocket\.pixelBottom - pocket\.pixelTop' glitch-full-height
require Chrome/shaders/pocketPixelate.frag 'sampleMin = rect\.xy' chrome-sampling
require Chrome/shaders/pocketPixelate.frag 'local = px - rect\.xy' chrome-sampling

# The unglitched outline draws from both frame/inverted-corner joins and meets
# at the middle of the full path. Rail gradients grow the opposite way along
# the frame, scaling only on their own axis from the same solid endpoints.
require Chrome/FrameBorder.qml 'id: shaderScene' shader-scene
require Chrome/FrameBorder.qml 'pocket: pocket[[:space:]]+animationProgress: pocket\.borderProgress[[:space:]]+drawOutline: false[[:space:]]+drawFades: false' shadow-border-timing
require Chrome/FrameBorder.qml 'pocket: pocket[AB][[:space:]]+drawShadow: false' border-overlay-only
require Chrome/FrameBorder.qml 'PanelContentTransition \{' content-timing
require Chrome/FrameBorder.qml 'duration: Math\.max\(1, Math\.round\([[:space:]]*fb\.root\.chromeState\.frameAnimationDuration / 2\)\)' border-animation-duration
require Chrome/FrameBorder.qml 'delayFactor: 2' border-animation-delay
require Chrome/FrameBorder.qml 'animationProgress: pocket[AB]\.borderProgress' content-timing
require Chrome/FrameBorder.qml 'borderTransition\.open\(true\)' content-open
require Chrome/FrameBorder.qml 'borderTransition\.open\(false\)' content-reverse
require Chrome/FrameBorder.qml 'borderTransition\.close\(\)' content-close
require Chrome/FrameBorder.qml 'function morphBorderOut\([^}]+borderTransition\.stopAt\(0\)[^}]+borderTransition\.open\(true\)' morph-border-instant
forbid Chrome/FrameBorder.qml 'function morphBorderOut\([^}]+borderTransition\.close\(\)' no-morph-border-close
require Chrome/FrameBorder.qml 'function closeAnim\([^}]+borderTransition\.close\(\)' close-border-reversed
require Chrome/FrameBorder.qml 'pocket\.morphBorderOut\(\);[[:space:]]+if \(!geometryMorphing\)' resize-border-hides
forbid Chrome/FrameBorder.qml 'onClosed: pocket\.reopenBorderAfterMorph\(\)' no-close-driven-reopen
forbid Chrome/FrameBorder.qml 'function adoptAndMorph\([^}]+borderTransition\.stopAt\(1\)' handoff-border-stays
require shell.qml 'frameAnimationDuration: shell\.animationDuration' content-duration
require Chrome/WidgetBorder.qml 'function takeFromStart\(' two-ended-draw
require Chrome/WidgetBorder.qml 'leadingOutlinePoints: border\.takeFromStart' two-ended-draw
require Chrome/WidgetBorder.qml 'trailingOutlinePoints: border\.takeFromStart' two-ended-draw
require Chrome/WidgetBorder.qml 'path: border\.leadingOutlinePoints' two-ended-draw
require Chrome/WidgetBorder.qml 'path: border\.trailingOutlinePoints' two-ended-draw
require Chrome/WidgetBorder.qml 'presentationProgress: Math\.max\(0, Math\.min\(1, animationProgress\)\)' shared-border-progress
require Chrome/WidgetBorder.qml 'shadowAlpha: frame\.widgetShadowMaxAlpha \* presentationProgress' shadow-fade
require Chrome/WidgetBorder.qml 'outlineRevealLength: outlineLength \* presentationProgress / 2' outline-progress
forbid Chrome/WidgetBorder.qml 'opacity: border\.animationProgress' no-border-fade
require Chrome/WidgetBorder.qml 'createLinearGradient\(' gradient-restored
require Chrome/WidgetBorder.qml 'xScale: rail\.vertical \? 1 : border\.animationProgress' horizontal-scale
require Chrome/WidgetBorder.qml 'yScale: rail\.vertical \? border\.animationProgress : 1' vertical-scale
require Chrome/WidgetBorder.qml 'origin\.x: rail\.vertical \? rail\.width / 2 : \(rail\.startSolid \? 0 : rail\.width\)' corner-origin
require Chrome/WidgetBorder.qml 'origin\.y: rail\.vertical \? \(rail\.startSolid \? 0 : rail\.height\) : rail\.height / 2' corner-origin

# Content lives on a second Wayland surface. Its shader quad is also rectangular
# when frame-attached; free-standing cards retain their outer squircle mask.
require Ui/PanelCard.qml 'corner: root\.frameAttached \? 0 :' panel-content
require Ui/KeyboardPanel.qml 'corner: root\.frameAttached \? 0 :' panel-content
require plugins/osd/OsdCard.qml 'corner: card\.frameAttached \? 0 :' osd-content

if ((failures > 0)); then
  printf '\n%d frame shader coverage check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS frame shader excludes content-timed border presentation\n'
