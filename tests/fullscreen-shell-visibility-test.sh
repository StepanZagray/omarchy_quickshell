#!/usr/bin/env bash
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

forbid() {
  local file=$1 pattern=$2
  if rg -q -- "$pattern" "$shell_dir/$file"; then
    printf 'FAIL %-42s unexpected %s\n' "$file" "$pattern"
    failures=$((failures + 1))
  fi
}

# One per-screen predicate on the host, read from Hyprland's internal
# fullscreen state (the workspace flag), so "tiled full screen" — which only
# sets the client-side state — keeps the shell.
require shell.qml 'function screenHasFullscreen\(screen\)'
require shell.qml 'Hyprland\.monitors\.values\.find'
require shell.qml 'candidate\.name === screen\.name'
require shell.qml 'workspace\.hasFullscreen === true'
forbid shell.qml 'fullscreenClient'

# Both native surfaces unmap on that screen; both stay loadable
# under a root that lacks the predicate (fixtures).
require Chrome/ShellVisual.qml 'root\.screenHasFullscreen\(shellVisual\.targetScreen\)'
require shell.qml 'targetScreen: modelData'
require Chrome/ShellVisual.qml 'visible: !fullscreen'
require plugins/bar/Bar.qml 'root\.shell\.screenHasFullscreen\(barWindow\.targetScreen\)'
require plugins/bar/Bar.qml 'targetScreen: modelData'
require plugins/bar/Bar.qml 'screen: barWindow\.targetScreen'
forbid plugins/bar/Bar.qml 'parked: root\.'
require plugins/bar/Bar.qml 'visible: !root\.barHidden && !barWindow\.fullscreen && !remapGuard\.remapping'
forbid Chrome/ShellVisual.qml 'screenHasFullscreen\(shellVisual\.screen\)'
forbid plugins/bar/Bar.qml 'screenHasFullscreen\(barWindow\.screen\)'

# With the frame gone neither OSD card has a pocket, so both draw free-standing.
require plugins/osd/Osd.qml 'frameAttached: !!root\.shell && !!root\.shell\.chromeState && !screenFullscreen'
require plugins/osd/Osd.qml 'chromeState\.clear\(noticeChromeOwner\)'

if ((failures > 0)); then
  printf '\n%d fullscreen visibility contract check(s) failed\n' "$failures"
  exit 1
fi

printf 'PASS bar and frame unmap on a screen with a fullscreen window\n'
