#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

fail() {
  printf 'fluid-contract: %s\n' "$1" >&2
  exit 1
}

count_pattern() {
  local file="$1" pattern="$2"
  local count
  count="$(rg -c "$pattern" "$file" 2>/dev/null || true)"
  printf '%s\n' "${count:-0}"
}

# --- one fixed-screen renderer per output, shared by its controls --------
[[ "$(count_pattern shell.qml '^  FluidSurface \{')" == 1 ]] \
  || fail "shell must create exactly one FluidSurface manager"
[[ "$(count_pattern Ui/FluidSurface.qml '^[[:space:]]+ShaderEffect \{')" == 1 ]] \
  || fail "each output delegate must own exactly one ShaderEffect"
rg -q 'model: root\.effectsEnabled \? Quickshell\.screens : \[\]' Ui/FluidSurface.qml \
  || fail "FluidSurface must unload every output delegate when effects are disabled"
rg -q 'required property var modelData' Ui/FluidSurface.qml \
  || fail "each renderer must receive its output before completion"
rg -q '^[[:space:]]+screen: modelData$' Ui/FluidSurface.qml \
  || fail "each PanelWindow must stay bound to its Variants output"
[[ "$(count_pattern Ui/FluidSurface.qml 'Hyprland\.focusedMonitor|screen: targetScreen|activeScreenName')" == 0 ]] \
  || fail "renderer must not move a live PanelWindow between outputs"
rg -q 'WlrLayershell\.layer: WlrLayer\.Top' Ui/FluidSurface.qml \
  || fail "shared field must render below Overlay button content"
rg -q 'WlrLayershell\.layer: WlrLayer\.Overlay' plugins/bar/Bar.qml \
  || fail "bar button content must render above the shared field"
rg -q 'property var uMask: maskTexture' Ui/FluidSurface.qml \
  || fail "renderer must consume the shared cutout mask"
rg -q 'uSelectedStop0: "#ffffff"' Ui/FluidSurface.qml \
  || fail "selected palette must begin with pure white"
rg -q 'uSelectedStop1: Color\.color1' Ui/FluidSurface.qml \
  || fail "selected palette must place color1 second"
rg -q 'property color color1: urgent' Commons/Color.qml \
  || fail "theme palette must expose color1 independently from semantic red"
rg -q 'uSelectedStop2: Color\.accent1' Ui/FluidSurface.qml \
  || fail "selected palette must place accent1 third"
rg -q 'uSelectedStop3: Color\.accent2' Ui/FluidSurface.qml \
  || fail "selected palette must end with accent2"
rg -q 'uSelectedSplits: Qt\.vector3d\(0\.05, 0\.075, 0\.5375\)' Ui/FluidSurface.qml \
  || fail "selected palette must use 5/2.5/46.25/46.25 proportions"
rg -q 'outputEdgeCoverage = smoothstep\(1\.0, 2\.5' Ui/shaders/fluidShader.frag \
  || fail "production shader must suppress output-edge texture bleed"
[[ "$(count_pattern Ui/FluidSurface.qml 'destination-out')" == 0 ]] \
  || fail "mask must not punch a rectangular box behind button text"

# --- controls publish themselves, they do not render ---------------------
[[ "$(count_pattern Ui/Button.qml 'ShaderEffect \{')" == 0 ]] \
  || fail "Button must not instantiate a per-control shader"
rg -q 'FluidField\.registerButton\(root\)' Ui/Button.qml \
  || fail "Button must register with FluidField"
rg -q 'function _fluidWindowOrigin\(window\)' Ui/Button.qml \
  || fail "Button must resolve shell-window placement for shared screen coordinates"
rg -q 'on_FluidScreenChanged: FluidField\.buttonChanged\(\)' Ui/Button.qml \
  || fail "Button must refresh output masks when it changes monitor"
rg -q 'onHotChanged: FluidField\.buttonChanged\(\)' Ui/Button.qml \
  || fail "hovering a selected button must refresh its output renderer"
[[ "$(count_pattern Ui/Button.qml 'var .* = .*\.mapToGlobal\(')" == 0 ]] \
  || fail "Button must not trust Wayland mapToGlobal for cross-window cutouts"
rg -q 'singleton FluidField 1\.0 FluidField\.qml' Ui/qmldir \
  || fail "FluidField singleton must be registered in qmldir"
rg -q 'FluidMaskPublisher 1\.0 FluidMaskPublisher\.qml' Ui/qmldir \
  || fail "reusable fluid mask publisher must be registered in qmldir"
rg -q 'fluid-effects = true' shell.toml \
  || fail "shell.toml must expose the fluid-effects switch"
rg -q 'fluidEffectsEnabled: boolToken\(styleOverrides\["fluid-effects"\], true\)' Commons/Style.qml \
  || fail "Style must parse the fluid-effects switch"
rg -q 'Style\.fluidEffectsEnabled \? "transparent" : root\._hoverFill' Ui/Button.qml \
  || fail "hovered buttons must retain a solid fill when fluid effects are off"
rg -q 'selectedCoverage: root\.checked \? 1 : 0' Ui/ToggleSwitch.qml \
  || fail "checked switches must publish a selected fluid mask"
rg -q '^              Button \{' plugins/bar/widgets/KeyboardLayoutPanel.qml \
  && rg -q 'id: languageBadge' plugins/bar/widgets/KeyboardLayoutPanel.qml \
  && rg -q 'selected: true' plugins/bar/widgets/KeyboardLayoutPanel.qml \
  && rg -q 'interactive: false' plugins/bar/widgets/KeyboardLayoutPanel.qml \
  || fail "current keyboard language badge must reuse selected Button chrome"
rg -q 'property bool interactive: true' Ui/Button.qml \
  && rg -q 'enabled: root\.enabled && root\.interactive' Ui/Button.qml \
  || fail "presentation-only Buttons must not expose pointer interaction"

# --- no legacy naming anywhere -------------------------------------------
if rg -i -l --glob '!tests/fluid-contract.sh' '\boil\b|oilfield|oilgradient|oilstages' \
     Ui shell.qml Commons fluid-preview 2>/dev/null | rg -q .; then
  fail "legacy oil/gradient naming must not survive"
fi

# --- the two shaders must not drift --------------------------------------
for shader in Ui/shaders/fluidShader.frag Ui/shaders/fluidDebug.frag; do
  rg -q 'for \(int i = 0; i < 4; \+\+i\)' "$shader" \
    || fail "$shader must use four fbm octaves"
  rg -q 'sum / 0\.9375' "$shader" \
    || fail "$shader must normalize all four octave amplitudes"
  done

# fluidDebug.frag is derived from fluidShader.frag: the shared helper block
# must be identical once comments and blank lines are stripped.
python3 - <<'PY' || exit 1
import re, sys

def code(path):
    src = open(path).read()
    start = src.index('float hash21')
    end = src.index('vec4 ramp')
    body = src[start:end]
    body = re.sub(r'//[^\n]*', '', body)
    return [l.strip() for l in body.splitlines() if l.strip()]

a = code('Ui/shaders/fluidShader.frag')
b = code('Ui/shaders/fluidDebug.frag')
if a != b:
    print('fluid-contract: fluidDebug.frag helpers have drifted from fluidShader.frag',
          file=sys.stderr)
    sys.exit(1)
PY

printf 'fluid-contract: ok\n'
