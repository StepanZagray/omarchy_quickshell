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

require Ui/IndicatorLine.qml 'PanelGlitchTransition \{'
require Ui/IndicatorLine.qml 'ContentGlitch \{'
require Ui/IndicatorLine.qml 'sectionReveal: true'
require Ui/IndicatorLine.qml 'sectionDirectional: false'
require Ui/IndicatorLine.qml 'sectionAxisOnly: true'
require Ui/IndicatorLine.qml 'property real glitchOverflow: Style\.space\(3\)'
require Ui/IndicatorLine.qml 'property real visualYOffset: 1'
require Ui/IndicatorLine.qml 'property real glitchBlockPixels: Style\.space\(8\)'
require Ui/IndicatorLine.qml 'property real glitchResolutionAcceleration: 2'
require Ui/IndicatorLine.qml 'property int animationDuration: Math\.round\(Style\.animationDuration / 2\)'
require Ui/IndicatorLine.qml 'resolutionPhase: 1 - Math\.pow\(1 - transition\.phase'
require Ui/IndicatorLine.qml 'quality: PanelResolution\.qualityAt\(root\.resolutionPhase\)'
require Ui/IndicatorLine.qml 'resolutionPixels: Math\.min\(PanelResolution\.pixelsAt\(root\.resolutionPhase\)'
require Ui/IndicatorLine.qml 'property real glitchTearFrequency: 0\.95'
require Ui/IndicatorLine.qml 'property real glitchTearPixels: Style\.space\(3\)'
require Ui/IndicatorLine.qml 'property real glitchTearStripPixels: 1'
require Ui/IndicatorLine.qml 'property color glitchAccent: Color\.accent2'
require Ui/IndicatorLine.qml 'property real glitchAccentStrength: 1'
require Ui/IndicatorLine.qml 'property color glitchLight: "#ffffff"'
require Ui/IndicatorLine.qml 'property real glitchLightShare: 0\.1'
require Ui/IndicatorLine.qml 'property real glitchAccentShare: 0\.45'
require Ui/IndicatorLine.qml 'stripsTrackResolution: true'
require Ui/IndicatorLine.qml 'effectiveExtent / 3'
require Ui/IndicatorLine.qml 'property real glitchResolveStart: 0\.18'
require Ui/IndicatorLine.qml 'property real glitchResolveEnd: 0\.72'
require Ui/IndicatorLine.qml 'property real glitchSplitStrength: 0'
require Ui/IndicatorLine.qml 'width: root\.vertical \? root\.effectiveWidth \+ root\.glitchOverflow \* 2 : root\.effectiveExtent'
require Ui/IndicatorLine.qml 'height: root\.vertical \? root\.effectiveExtent : root\.thickness \+ root\.glitchOverflow \* 2'
require Ui/IndicatorLine.qml 'y: \(root\.vertical \? 0 : -root\.glitchOverflow\) \+ root\.visualYOffset'
require Ui/IndicatorLine.qml 'radius: root\.vertical \? root\.effectiveWidth / 2 : root\.thickness / 2'
require Ui/IndicatorLine.qml 'tearFrequency: root\.glitchTearFrequency'
require Ui/IndicatorLine.qml 'tearPixels: root\.glitchTearPixels'
require Ui/IndicatorLine.qml 'tearStripPixels: root\.glitchTearStripPixels'
require Ui/IndicatorLine.qml 'crossResolutionPixels: root\.glitchCrossResolutionPixels'
require Ui/IndicatorLine.qml 'glitchAccent: root\.glitchAccent'
require Ui/IndicatorLine.qml 'glitchAccentStrength: root\.glitchAccentStrength'
require Ui/IndicatorLine.qml 'glitchLight: root\.glitchLight'
require Ui/IndicatorLine.qml 'glitchLightShare: root\.glitchLightShare'
require Ui/IndicatorLine.qml 'glitchAccentShare: root\.glitchAccentShare'
require Ui/IndicatorLine.qml 'glitchResolveStart: root\.glitchResolveStart'
require Ui/IndicatorLine.qml 'glitchResolveEnd: root\.glitchResolveEnd'
forbid() {
  local file=$1 pattern=$2
  if rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-34s forbidden: %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}
forbid Ui/IndicatorLine.qml 'root\.extent \* transition\.progress'
require Ui/IndicatorLine.qml 'closeDurationFactor: 1'
require Ui/IndicatorLine.qml 'property bool animateInitial: false'
require Ui/qmldir '^IndicatorLine 1\.0 IndicatorLine\.qml$'
# The list-row selection rail is the same line turned vertical, with the
# construction reveal it would have shown had it been resident at startup —
# and visually the same mark as the bar's: accent1 ink, default glitch
# palette shares, 2px stroke, 80% of the content extent.
require Ui/ListItem.qml 'IndicatorLine \{'
require Ui/ListItem.qml 'vertical: true'
# A resident row that becomes current plays the intro; a row born already lit
# (model churn recreating the current row) snaps instead of replaying it.
require Ui/ListItem.qml 'animateInitial: !root\._bornLit'
require Ui/ListItem.qml 'color: root\.accent1'
require Ui/ListItem.qml 'thickness: Style\.space\(2\)'
require Ui/ListItem.qml 'extent: root\.height'
forbid Ui/ListItem.qml 'glitchLightShare|glitchAccentShare|glitchAccentStrength'
# The cursor is the active-colored/glowing vertical line reduced to the
# compact/large row-specific geometry, while selection uses the full-height
# accent glow.
require Ui/IndicatorLine.qml 'property bool hover: false'
require Ui/IndicatorLine.qml 'property real hoverWidth: thickness'
require Ui/IndicatorLine.qml 'property real hoverHeight: thickness'
require Ui/IndicatorLine.qml 'readonly property color lineColor: color'
require Ui/IndicatorLine.qml 'property bool _hoverGeometryActive: false'
require Ui/IndicatorLine.qml 'readonly property real effectiveWidth: vertical && _hoverGeometryActive \? hoverWidth : thickness'
require Ui/IndicatorLine.qml 'readonly property real effectiveExtent: vertical && _hoverGeometryActive \? hoverHeight : Math\.max\(minimumExtent, extent\)'
require Ui/IndicatorLine.qml 'if \(!root\.hover && root\.shown\)'
require Ui/IndicatorLine.qml 'onClosed: root\._hoverGeometryActive = false'
require Ui/ListItem.qml 'hover: root\.hasCursor && !root\.current'
require Ui/ListItem.qml 'hoverWidth: root\.large \? Style\.space\(4\) : Style\.space\(3\)'
require Ui/ListItem.qml 'hoverHeight: root\.large \? Math\.max\(0, root\.height - Style\.space\(32\)\) : Style\.space\(3\)'
# Glow ownership lives in the primitive: all list rails, bar panel indicators,
# and workspace indicators inherit the exact same effect. Callers must not
# wrap individual indicators and accidentally create duplicate halos.
require Ui/IndicatorLine.qml 'BorderGlow \{'
require Ui/IndicatorLine.qml 'opacity: transition\.phase \* paintedLine\.color\.a'
require Ui/IndicatorLine.qml 'color: paintedLine\.color'
forbid Ui/ListItem.qml 'BorderGlow \{'
forbid plugins/bar/Bar.qml 'BorderGlow \{'
forbid plugins/bar/widgets/Workspaces.qml 'BorderGlow \{'
if [[ $(rg -c '^[[:space:]]*BorderGlow[[:space:]]*\{' "$shell_dir/Ui/IndicatorLine.qml") -ne 1 ]]; then
  printf 'FAIL %-34s expected exactly one shared BorderGlow\n' 'Ui/IndicatorLine.qml'
  failures=$((failures + 1))
fi

# Native edge windows distinguish their visual bar from a transparent effect
# gutter. The window owns spill, exclusion, input, and parking geometry so no
# indicator caller can regress to a surface-edge clip.
require Ui/qmldir '^EdgeSpillWindow 1\.0 EdgeSpillWindow\.qml$'
require Ui/EdgeSpillWindow.qml 'property real spill: Style\.borderGlow\.spill'
require Ui/EdgeSpillWindow.qml 'visualThickness \+ spill'
require Ui/EdgeSpillWindow.qml 'readonly property rect visualRect:'
require Ui/EdgeSpillWindow.qml 'exclusiveZone = Math\.round\(visualThickness\)'
require Ui/EdgeSpillWindow.qml 'exclusionMode = reserveSpace && !parked \? ExclusionMode\.Normal : ExclusionMode\.Ignore'
require Ui/EdgeSpillWindow.qml 'mask: Region \{'
require Ui/EdgeSpillWindow.qml '\? -root\.nativeThickness : 0'
require plugins/bar/Bar.qml 'component BarPanel: EdgeSpillWindow'
require plugins/bar/Bar.qml 'visualThickness: root\.barSize'
require plugins/bar/Bar.qml 'visualData: Loader \{'
forbid plugins/bar/Bar.qml 'component BarPanel: PanelWindow'
require Ui/PanelCard.qml '"visualRect" in anchorWindow'
require Ui/KeyboardPanel.qml '"visualRect" in anchorWindow'
require tests/indicator-glow-edge-visual/shell.qml 'delegate: EdgeSpillWindow \{'

# Rows are the standard four-band layout: indicator, icon, content, end icon.
# Spacing lives in ListItem's tokens so it can be retuned in one place.
require Ui/ListItem.qml 'property alias icon: iconSlot\.data'
require Ui/ListItem.qml 'property alias content: contentSlot\.data'
require Ui/ListItem.qml 'property alias endIcon: endSlot\.data'
require Ui/ListItem.qml 'property real slotGap'
require Ui/ListItem.qml 'property real iconSlotWidth'
# Two row sizes: compact bar-panel rows, large launcher/menu rows.
require Ui/ListItem.qml 'property string size: "compact"'
require Ui/ListItem.qml 'readonly property bool large: size === "large"'
require Ui/ListItem.qml 'readonly property int labelFontSize'
require plugins/menu/Menu.qml 'size: "large"'
# `content` must NOT be the default property: inline MouseArea/HoverHandler
# children have to keep covering the whole row.
forbid Ui/ListItem.qml 'default property alias content'
require Ui/qmldir '^InteractiveContainer 1\.0 InteractiveContainer\.qml$'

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

require plugins/bar/Bar.qml 'IndicatorLine \{'
require plugins/bar/Bar.qml 'extent: slot\.panelIndicatorContentExtent \* 0\.8'
require plugins/bar/widgets/Workspaces.qml 'IndicatorLine \{'
require plugins/bar/widgets/Workspaces.qml 'extent: workspaceButton\.labelWidth \* 0\.8'
require plugins/services/media/BarWidget.qml 'openPanelIndicatorWidth: indicatorRow\.implicitWidth'

if ((failures > 0)); then
  printf '\n%d underline contract check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS all bar underlines use the shared 80%% shader-only centre-out glitch reveal\n'
