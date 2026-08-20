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

# --- one renderer, shared by every control -------------------------------
[[ "$(count_pattern shell.qml '^  FluidSurface \{')" == 1 ]] \
  || fail "shell must create exactly one FluidSurface"
[[ "$(count_pattern Ui/FluidSurface.qml '^    ShaderEffect \{')" == 1 ]] \
  || fail "FluidSurface must own exactly one ShaderEffect"
rg -q 'Hyprland\.focusedMonitor' Ui/FluidSurface.qml \
  || fail "renderer must follow the focused monitor"
rg -q 'property var uMask: maskTexture' Ui/FluidSurface.qml \
  || fail "renderer must consume the shared cutout mask"
[[ "$(count_pattern Ui/FluidSurface.qml 'destination-out')" == 0 ]] \
  || fail "mask must not punch a rectangular box behind button text"

# --- controls publish themselves, they do not render ---------------------
[[ "$(count_pattern Ui/Button.qml 'ShaderEffect \{')" == 0 ]] \
  || fail "Button must not instantiate a per-control shader"
rg -q 'FluidField\.registerButton\(root\)' Ui/Button.qml \
  || fail "Button must register with FluidField"
rg -q 'function _fluidWindowOrigin\(window\)' Ui/Button.qml \
  || fail "Button must resolve shell-window placement for shared screen coordinates"
[[ "$(count_pattern Ui/Button.qml 'var .* = .*\.mapToGlobal\(')" == 0 ]] \
  || fail "Button must not trust Wayland mapToGlobal for cross-window cutouts"
rg -q 'singleton FluidField 1\.0 FluidField\.qml' Ui/qmldir \
  || fail "FluidField singleton must be registered in qmldir"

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
