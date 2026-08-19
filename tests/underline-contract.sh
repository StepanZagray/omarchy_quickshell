#!/usr/bin/env bash
set -euo pipefail

shell_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0

require() {
  local file=$1 pattern=$2
  if ! rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-34s %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}

require Ui/GlitchUnderline.qml 'PopupGlitchTransition \{'
require Ui/GlitchUnderline.qml 'ContentGlitch \{'
require Ui/GlitchUnderline.qml 'sectionReveal: true'
require Ui/GlitchUnderline.qml 'sectionDirectional: false'
require Ui/GlitchUnderline.qml 'sectionAxisOnly: true'
require Ui/GlitchUnderline.qml 'property real glitchOverflow: Style\.space\(3\)'
require Ui/GlitchUnderline.qml 'property real visualYOffset: -2'
require Ui/GlitchUnderline.qml 'property real glitchBlockPixels: Style\.space\(8\)'
require Ui/GlitchUnderline.qml 'property real glitchResolutionAcceleration: 2'
require Ui/GlitchUnderline.qml 'property int animationDuration: Math\.round\(Style\.animationDuration / 2\)'
require Ui/GlitchUnderline.qml 'resolutionPhase: 1 - Math\.pow\(1 - transition\.phase'
require Ui/GlitchUnderline.qml 'quality: PopupResolution\.qualityAt\(root\.resolutionPhase\)'
require Ui/GlitchUnderline.qml 'resolutionPixels: Math\.min\(PopupResolution\.pixelsAt\(root\.resolutionPhase\)'
require Ui/GlitchUnderline.qml 'property real glitchTearFrequency: 0\.95'
require Ui/GlitchUnderline.qml 'property real glitchTearPixels: Style\.space\(3\)'
require Ui/GlitchUnderline.qml 'property real glitchTearStripPixels: 1'
require Ui/GlitchUnderline.qml 'property color glitchAccent: Color\.accent2'
require Ui/GlitchUnderline.qml 'property real glitchAccentStrength: 1'
require Ui/GlitchUnderline.qml 'property color glitchLight: "#ffffff"'
require Ui/GlitchUnderline.qml 'property real glitchLightShare: 0\.1'
require Ui/GlitchUnderline.qml 'property real glitchAccentShare: 0\.45'
require Ui/GlitchUnderline.qml 'stripsTrackResolution: true'
require Ui/GlitchUnderline.qml 'effectiveExtent / 3'
require Ui/GlitchUnderline.qml 'property real glitchResolveStart: 0\.18'
require Ui/GlitchUnderline.qml 'property real glitchResolveEnd: 0\.72'
require Ui/GlitchUnderline.qml 'property real glitchSplitStrength: 0'
require Ui/GlitchUnderline.qml 'width: root\.vertical \? root\.thickness \+ root\.glitchOverflow \* 2 : root\.effectiveExtent'
require Ui/GlitchUnderline.qml 'height: root\.vertical \? root\.effectiveExtent : root\.thickness \+ root\.glitchOverflow \* 2'
require Ui/GlitchUnderline.qml 'y: \(root\.vertical \? 0 : -root\.glitchOverflow\) \+ root\.visualYOffset'
require Ui/GlitchUnderline.qml 'radius: root\.thickness / 2'
require Ui/GlitchUnderline.qml 'tearFrequency: root\.glitchTearFrequency'
require Ui/GlitchUnderline.qml 'tearPixels: root\.glitchTearPixels'
require Ui/GlitchUnderline.qml 'tearStripPixels: root\.glitchTearStripPixels'
require Ui/GlitchUnderline.qml 'crossResolutionPixels: root\.glitchCrossResolutionPixels'
require Ui/GlitchUnderline.qml 'glitchAccent: root\.glitchAccent'
require Ui/GlitchUnderline.qml 'glitchAccentStrength: root\.glitchAccentStrength'
require Ui/GlitchUnderline.qml 'glitchLight: root\.glitchLight'
require Ui/GlitchUnderline.qml 'glitchLightShare: root\.glitchLightShare'
require Ui/GlitchUnderline.qml 'glitchAccentShare: root\.glitchAccentShare'
require Ui/GlitchUnderline.qml 'glitchResolveStart: root\.glitchResolveStart'
require Ui/GlitchUnderline.qml 'glitchResolveEnd: root\.glitchResolveEnd'
forbid() {
  local file=$1 pattern=$2
  if rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-34s forbidden: %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}
forbid Ui/GlitchUnderline.qml 'root\.extent \* transition\.progress'
require Ui/GlitchUnderline.qml 'closeDurationFactor: 1'
require Ui/qmldir '^GlitchUnderline 1\.0 GlitchUnderline\.qml$'

require fx/ContentGlitch.qml 'property bool sectionAxisOnly: false'
require fx/ContentGlitch.qml 'property real tearFrequency: 0\.22'
require fx/ContentGlitch.qml 'property real tearPixels: -1'
require fx/ContentGlitch.qml 'property real tearStripPixels: 5'
require fx/ContentGlitch.qml 'property real crossResolutionPixels: -1'
require fx/ContentGlitch.qml 'property bool stripsTrackResolution: false'
require fx/ContentGlitch.qml 'property color glitchAccent: "transparent"'
require fx/ContentGlitch.qml 'property real glitchAccentStrength: 0'
require fx/ContentGlitch.qml 'property color glitchLight: "transparent"'
require fx/ContentGlitch.qml 'property real glitchLightShare: 0'
require fx/ContentGlitch.qml 'property real glitchAccentShare: 0'
require fx/ContentGlitch.qml 'property real glitchResolveStart: 0\.18'
require fx/ContentGlitch.qml 'property real glitchResolveEnd: 0\.72'
require fx/shaders/contentGlitch.frag 'paletteRoll < lightShare'
require fx/shaders/contentGlitch.frag 'paletteRoll < lightShare \+ accentShare'
require fx/shaders/contentGlitch.frag 'mix\(initialSectionColor, uAccent\.rgb, resolve\)'
require fx/shaders/contentGlitch.frag 'stripSize = max\(stripSize, block\)'

require plugins/bar/Bar.qml 'GlitchUnderline \{'
require plugins/bar/Bar.qml 'extent: slot\.panelIndicatorContentExtent \* 0\.8'
require plugins/bar/widgets/Workspaces.qml 'GlitchUnderline \{'
require plugins/bar/widgets/Workspaces.qml 'extent: workspaceButton\.labelWidth \* 0\.8'
require plugins/services/media/BarWidget.qml 'openPanelIndicatorWidth: indicatorRow\.implicitWidth'

if ((failures > 0)); then
  printf '\n%d underline contract check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS all bar underlines use the shared 80%% shader-only centre-out glitch reveal\n'
