#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
shell_dir="$repo"
source_commit=0584eb5196887652bc5274ceef808bd586640c17
failures=0

require() {
  local file=$1 pattern=$2 label=$3
  if ! rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-12s %s\n' "$label" "$pattern"
    failures=$((failures + 1))
  fi
}

forbid() {
  local file=$1 pattern=$2 label=$3
  if rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-12s unexpected %s\n' "$label" "$pattern"
    failures=$((failures + 1))
  fi
}

same_as_source() {
  local source_file=$1 port_file=$2 label=$3
  if ! cmp -s <(git -C "$repo" show "$source_commit:$source_file") "$shell_dir/$port_file"; then
    printf 'FAIL %-12s %s differs from %s\n' "$label" "$port_file" "$source_file"
    failures=$((failures + 1))
  fi
}

# Calendar panel layout keeps its two visual-free content containers.
require plugins/panels/clock/Panel.qml 'fittedContentWidth\(300\)' calendar
require plugins/panels/clock/Panel.qml 'paddingLeft: 0' calendar
require plugins/panels/clock/Panel.qml 'paddingRight: 0' calendar
require plugins/panels/clock/CalendarBody.qml 'id: selectedDateCard' calendar
require plugins/panels/clock/CalendarBody.qml 'id: calendarGridCard' calendar
require plugins/panels/clock/CalendarBody.qml 'height: calendarPlate\.implicitHeight$' calendar-spacing
forbid plugins/panels/clock/CalendarBody.qml 'height: calendarPlate\.implicitHeight \+ 16' calendar-spacing
require plugins/panels/clock/CalendarBody.qml '^                padding: 4$' calendar-spacing
require plugins/panels/clock/CalendarBody.qml '^                    padding: 2$' calendar-spacing
require plugins/panels/clock/CalendarBody.qml 'width: parent\.width - parent\.leftPadding - parent\.rightPadding' calendar-spacing
require plugins/panels/clock/CalendarBody.qml 'width: \(parent\.width - parent\.leftPadding - parent\.rightPadding\) / 7' calendar-spacing
forbid plugins/panels/clock/CalendarBody.qml 'InteractiveContainer \{' calendar-container
forbid plugins/panels/clock/CalendarBody.qml 'id: selectedDateHover' calendar-container
forbid plugins/panels/clock/CalendarBody.qml 'id: calendarGridHover' calendar-container
forbid plugins/panels/clock/CalendarBody.qml 'radius: body\.root\.contentCornerRadius' calendar-container
forbid plugins/panels/clock/CalendarBody.qml 'fill: Style\.panelHoverFill' calendar-container
require Commons/Style.qml 'readonly property color panelHoverFill: Util\.alpha\(Color\.foreground, 0\.04\)' panel-hover
# Slider rows are Ui/InteractiveContainer now, so the shared component owns
# the quiet hover wash instead of each panel repeating the token.
require Ui/InteractiveContainer.qml 'property color fill: Style\.panelHoverFill' slider-hover
require plugins/panels/audio/Panel.qml 'InteractiveContainer \{' slider-hover
require plugins/panels/monitor/Panel.qml 'InteractiveContainer \{' slider-hover
require plugins/panels/clock/CalendarBody.qml 'id: dayButton' calendar
require plugins/panels/clock/CalendarBody.qml 'CalendarButton \{' calendar
require plugins/panels/clock/CalendarBody.qml 'selected: dayCell\.isSelected' calendar
forbid plugins/panels/clock/CalendarBody.qml 'active: dayCell\.isToday' calendar
require plugins/panels/clock/CalendarBody.qml 'readonly property bool todaySelected:' calendar
require plugins/panels/clock/CalendarBody.qml 'selected: body\.todaySelected' calendar
require plugins/panels/clock/CalendarBody.qml 'hasCursor: dayCell\.isSelected && body\.keyboardNavigation' calendar-keys
require plugins/panels/clock/CalendarButton.qml '^Button \{' calendar
require plugins/panels/clock/CalendarButton.qml 'background: "transparent"' calendar
require plugins/panels/clock/CalendarButton.qml 'bordered: lit' calendar
require plugins/panels/clock/CalendarBody.qml '^                Button \{' calendar-nav
forbid plugins/panels/clock/CalendarBody.qml 'id: dayMouse' calendar
require plugins/panels/clock/CalendarState.qml 'return root\.selectedDay \+ " " \+ months\[selected\.getMonth\(\)\]' calendar
require plugins/panels/clock/Panel.qml 'focusTarget: keyCatcher' calendar-keys
require plugins/panels/clock/Panel.qml 'calendarBody\.kbdHandle\(event\)' calendar-keys
forbid plugins/panels/clock/CalendarBody.qml 'HJKL / ARROWS' calendar

# MediaPopup geometry, typography, color roles, and August 5 art reload fix.
require plugins/services/media/BarWidget.qml 'fittedContentWidth\(Style\.space\(448\)\)' media
require plugins/services/media/BarWidget.qml 'fittedContentHeight\(Style\.space\(144\)\)' media
require plugins/services/media/BarWidget.qml 'paddingRight: -Style\.space\(4\)' media
require plugins/services/media/BarWidget.qml 'spacing: Style\.space\(16\)' media
require plugins/services/media/BarWidget.qml 'function reloadCoverArt\(' media
require plugins/services/media/BarWidget.qml 'radius: Math\.min\(width, height\) / 3' media-art-squircle
require plugins/services/media/BarWidget.qml 'radius: artFrame\.effectiveRadius' media-art-squircle
require plugins/services/media/BarWidget.qml 'power: artFrame\.power' media-art-squircle
require plugins/services/media/BarWidget.qml 'visible: root\.artUrl === "" \|\| coverArt\.status !== Image\.Ready' media-art-fallback
require plugins/services/media/BarWidget.qml '^import QtQuick\.Effects$' media-glow
require plugins/services/media/BarWidget.qml 'id: artGlow' media-glow
require plugins/services/media/BarWidget.qml 'id: glowTransition' media-glow-transition
require plugins/services/media/BarWidget.qml 'duration: root\.visualTheme\.animationDuration' media-glow-transition
require plugins/services/media/BarWidget.qml 'delayFactor: 1' media-glow-transition
require plugins/services/media/BarWidget.qml 'glowTransition\.open\(glowTransition\.phase < 0\.001\)' media-glow-transition
require plugins/services/media/BarWidget.qml 'glowTransition\.close\(\)' media-glow-transition
require plugins/services/media/BarWidget.qml 'id: glowSource' media-glow-shape
require plugins/services/media/BarWidget.qml 'anchors\.fill: artFrame' media-glow-shape
require plugins/services/media/BarWidget.qml 'anchors\.margins: Style\.space\(16\)' media-glow-shape
require plugins/services/media/BarWidget.qml 'sourceItem: artFrame' media-glow-shape
require plugins/services/media/BarWidget.qml 'source: glowSource' media-glow
require plugins/services/media/BarWidget.qml 'visible: glowSource\.visible' media-glow
require plugins/services/media/BarWidget.qml 'opacity: glowTransition\.progress' media-glow
require plugins/services/media/BarWidget.qml 'brightness: 0\.35' media-glow
require plugins/services/media/BarWidget.qml 'blurEnabled: true' media-glow
require plugins/services/media/BarWidget.qml 'blur: 1' media-glow
require plugins/services/media/BarWidget.qml 'blurMax: 64' media-glow
require plugins/services/media/BarWidget.qml 'blurMultiplier: 0' media-glow
require plugins/services/media/BarWidget.qml 'saturation: 0\.5' media-glow
require plugins/services/media/BarWidget.qml 'color: root\.visualTheme\.inkDeep' media
require plugins/services/media/BarWidget.qml 'font\.family: root\.mediaIconFont' media
require plugins/services/media/BarWidget.qml 'animationDuration: Style\.animationDuration' media
require plugins/services/media/BarWidget.qml 'function triggerPress\(button\)' media-handoff
require plugins/services/media/BarWidget.qml 'registerClickTarget\(root\)' media-handoff
require plugins/services/media/BarWidget.qml 'unregisterClickTarget\(root\)' media-handoff
require plugins/services/media/BarWidget.qml 'onBarChanged: syncClickRegistration\(\)' media-handoff
require plugins/services/media/BarWidget.qml '^  KeyboardPanel \{' media-keys
require plugins/services/media/BarWidget.qml 'focusTarget: keyCatcher' media-keys
require plugins/services/media/BarWidget.qml 'Qt\.Key_Space' media-keys
require plugins/services/media/BarWidget.qml 'runAction\("playPause"\)' media-keys
require plugins/services/media/BarWidget.qml 'Qt\.Key_Left' media-keys
require plugins/services/media/BarWidget.qml 'runAction\("previous"\)' media-keys
require plugins/services/media/BarWidget.qml 'Qt\.Key_Right' media-keys
require plugins/services/media/BarWidget.qml 'runAction\("next"\)' media-keys

# Button owns the canonical action treatment across panels: persistent
# selection is filled while hover/cursor emphasis is outline-only.
require Ui/Button.qml 'property color accent: Color\.accent2' buttons
require Ui/Button.qml 'readonly property bool targeted: hot \|\| _showFocusRing' buttons
require Ui/Button.qml 'readonly property bool filled: selected \|\| active' buttons
require Ui/Button.qml 'readonly property bool lit: filled \|\| targeted' buttons
require Ui/Button.qml 'Style\.normalFillFor\(root\.foreground, root\.accent\)' buttons
require Ui/Button.qml 'Util\.alpha\(root\.accent, 0\.20\)' buttons
require Ui/Button.qml 'color: root\.filled \? root\._litFill : \(root\.targeted \? "transparent" : root\.background\)' buttons
require Ui/Button.qml '_contentColor: root\.lit \? root\.accent : root\.foreground' buttons
require Ui/Button.qml 'Border\.flat\(root\._borderColor, root\._borderWidth\)' buttons
require Ui/Button.qml 'font\.letterSpacing: root\.letterSpacing' buttons
require Ui/PanelActionButton.qml '^Button \{' buttons
require Ui/ButtonGroup.qml 'property color accent: Color\.accent2' buttons
forbid plugins/bar/widgets/KeyboardLayoutPanel.qml 'onHovered:' keyboard-keys
forbid plugins/panels/bluetooth/Panel.qml 'hoverColor: root\.bar\.foreground' buttons

# Project-local styling is the final override layer while the standard
# machine path remains available to stock Omarchy commands.
require Commons/Color.qml 'property var projectShellValues: \(\{\}\)' style-config
require Commons/Color.qml 'for \(var pk in projectShellValues\) merged\[pk\] = projectShellValues\[pk\]' style-config
require Commons/Color.qml 'path: root\.home \+ "/\.config/quickshell/shell\.toml"' style-config
require shell.toml '^\[bar\]$' style-config

# PowerMenuPopup / QuickPowerBody presentation.
require plugins/system-menu/SystemMenu.qml 'fittedContentWidth\(Style\.space\(240\)\)' power
require plugins/system-menu/SystemMenu.qml 'paddingLeft: -Style\.space\(4\)' power
require plugins/system-menu/SystemMenu.qml 'spacing: Style\.space\(4\)' power
require plugins/system-menu/SystemMenu.qml 'fontFamily: root\.mono' power

# OsdPopup geometry and historical color/motion treatment. The card markup
# lives in plugins/osd/OsdCard.qml since the OSD split into a frame-corner
# system chip and a bottom-centre notice card; Osd.qml is now the router.
require plugins/osd/OsdCard.qml 'chipPad: Style\.space\(12\)' osd
require plugins/osd/OsdCard.qml 'barSlot: Style\.space\(120\)' osd
require plugins/osd/OsdCard.qml 'cardHeight: chipHeight \+ Style\.space\(8\)' osd
require plugins/osd/OsdCard.qml 'Style\.secondaryText\(card\.ink\)' osd
forbid plugins/osd/OsdCard.qml 'Behavior on width' osd
# The two placements must stay routed by icon key, never by message text.
# Which key lands where is asserted directly in tests/osd-model-test.js,
# including that media transport is a notice rather than a system readout.
require plugins/osd/OsdModel.js 'function channelFor' osd-routing
require plugins/osd/Osd.qml 'OsdModel\.channelFor' osd-routing
# Both OSD cards are cut into the frame: the chip into the bottom-right corner,
# the notice into the bottom rail (attachBottom alone).
require plugins/osd/Osd.qml 'publish\(noticeChromeOwner, screen\.name, noticeCard\.x, noticeCard\.y, noticeCard\.width, noticeCard\.height, false, false, true\)' osd-frame
require Chrome/FrameBorder.qml 'function strokeBottomPocketDetour' osd-frame
require Chrome/FrameBorder.qml 'return "bottom"' osd-frame
require Chrome/WidgetBorder.qml 'readonly property bool attachBottom:' osd-frame
# The notice's free top edge must reserve the shadow's reach, not a join pad,
# or its construction rect would clip its own shadow.
require Chrome/FrameBorder.qml 'pixelTop: Math\.max\(fb\.holeY, widgetTop - \(attachBottom' osd-frame
forbid Chrome/FrameBorder.qml 'pixelTop: Math\.max\(fb\.holeY, widgetTop - \(attachBottom \? railChromePad : 0\)\)' osd-frame

# Panel content has its own delayed full-duration timeline. Both directions
# deliberately use the global duration rather than the historical short close.
require fx/PanelContentTransition.qml 'duration: Style\.animationDuration' content-motion
require fx/PanelContentTransition.qml 'delayFactor: 0\.5' content-motion
require fx/PanelContentTransition.qml 'closeDurationFactor: 1' content-motion
require fx/PanelContentTransition.qml 'contentVisible: phase > 0\.0001' content-motion
forbid fx/PanelContentTransition.qml 'closeDelay' content-motion
require Ui/PanelCard.qml 'PanelContentTransition \{' content-motion
require Ui/KeyboardPanel.qml 'PanelContentTransition \{' content-motion
require plugins/osd/OsdCard.qml 'PanelContentTransition \{' content-motion
require plugins/osd/OsdCard.qml 'direction: Qt\.vector2d\(0, 1\)' content-motion

# Frame-attached pockets keep their directional sweep. Every free-standing
# card uses ContentGlitch's centre-out section ordering.
require Ui/PanelCard.qml 'sectionDirectional: root\.frameAttached' panel-origin
forbid Ui/PanelCard.qml 'sectionDirectional: true' panel-origin
require Ui/KeyboardPanel.qml 'sectionDirectional: root\.frameAttached' panel-origin
forbid Ui/KeyboardPanel.qml 'sectionDirectional: true' panel-origin
require plugins/osd/OsdCard.qml 'sectionDirectional: card\.frameAttached' osd-origin
forbid plugins/osd/OsdCard.qml 'sectionDirectional: true' osd-origin
require plugins/menu/Menu.qml 'sectionDirectional: false' menu-origin
forbid plugins/menu/Menu.qml 'sectionDirectional: true' menu-origin

# WidgetBorder deliberately diverges: border strokes live outside the pocket
# shader and use the content-timed two-ended path/axis-scale treatment.
require Chrome/WidgetBorder.qml 'property real animationProgress: 1' frame-border-motion
require Chrome/WidgetBorder.qml 'xScale: rail\.vertical \? 1 : border\.animationProgress' frame-border-motion
require Chrome/WidgetBorder.qml 'trailingOutlinePoints: border\.takeFromStart' frame-border-motion
same_as_source desktop/fx/Squircle.js fx/Squircle.js squircle
same_as_source desktop/fx/SquircleSurface.qml fx/SquircleSurface.qml squircle
# PanelGlitchTransition deliberately diverges from the historical source by
# normalizing close to the same global duration as open.
require fx/PanelGlitchTransition.qml 'property real closeDurationFactor: 1' motion
# ContentGlitch deliberately extends the historical source effect with a
# screen-space geometry-delta mask. Unchanged pixels bypass the effect while
# added/removed strips include an 8px inset and an 8px outward chrome band.
require fx/ContentGlitch.qml 'morphMaskEnabled: false' morph-motion
require fx/ContentGlitch.qml 'morphDiscardStable: false' morph-motion
require fx/shaders/contentGlitch.frag 'void morphZones\(' morph-motion
require fx/PanelMorph.js 'var MORPH_EFFECT_INSET = 8;' morph-band
require fx/PanelMorph.js 'var MORPH_EFFECT_OUTSET = 8;' morph-band
require Chrome/FrameBorder.qml 'PanelMorph\.intersectRect\(' morph-band
require Chrome/FrameBorder.qml 'uMorphOutset: PanelMorph\.effectOutset\(\)' morph-band
require Chrome/shaders/pocketPixelate.frag 'uMorphOutset' morph-band
require fx/BootGlitch.qml 'uMorphOutset: fx\.morphOutset' morph-band
require fx/shaders/bootGlitch.frag 'uMorphOutset' morph-band
require Ui/PanelCard.qml 'PanelMorphTransition \{' morph-motion
require Ui/KeyboardPanel.qml 'PanelMorphTransition \{' morph-motion
require Chrome/ChromeState.qml 'frameWidgetRevision \+= 1' morph-motion
require Chrome/FrameBorder.qml 'slot\.adoptAndMorph\(owner, geo\)' morph-motion
require Chrome/FrameBorder.qml 'PanelMorph\.sharesSpace\(' morph-motion
require Chrome/shaders/pocketPixelate.frag 'uMorphInset' morph-motion
require fx/BootGlitch.qml 'morphMaskEnabled: false' morph-motion
require Chrome/FrameBorder.qml 'uMorphRemovalActiveA: PanelMorph\.removalEffectActive' shrink-chrome
require Chrome/FrameBorder.qml 'PanelMorph\.geometryDurationFactor\(morphFromRect, target,' shrink-chrome
require Chrome/shaders/pocketPixelate.frag 'uMorphRemovalActiveA' shrink-chrome
require fx/BootGlitch.qml 'uMorphRemovalActive: PanelMorph\.removalEffectActive' shrink-chrome
require fx/shaders/bootGlitch.frag 'uMorphRemovalActive' shrink-chrome
require fx/ContentGlitch.qml 'uMorphRemovalActive: PanelMorph\.removalEffectActive' shrink-content
require fx/shaders/contentGlitch.frag 'uMorphRemovalActive' shrink-content

if ((failures > 0)); then
  printf '\n%d ported-panel contract check(s) failed against %s\n' "$failures" "$source_commit"
  exit 1
fi

printf 'PASS all ported-panel presentation contracts match %s\n' "$source_commit"
