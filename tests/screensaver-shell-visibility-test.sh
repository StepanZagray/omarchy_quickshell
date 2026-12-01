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

# The host suppresses only after Hyprland confirms a real screensaver window.
require plugins/services/idle/Service.qml 'screensaverActive: screensaverWindowCount > 0'
require shell.qml 'screensaverActive: !!idleService && idleService\.screensaverActive === true'
forbid plugins/services/idle/Service.qml 'resetScreensaverWindows'

# Every host-owned visual class is unmapped, including third-party panels.
require shell.qml 'model: shell\.screensaverActive \? \[\] : Quickshell\.screens'
require shell.qml 'active: !shell\.screensaverActive && shell\.activeBarId === shell\.defaultBarId'
require shell.qml 'active: !shell\.screensaverActive && !shell\.pluginReloading'
require shell.qml 'active: !shell\.screensaverActive'
require shell.qml 'openPanelIds = \(\{\}\)'
require shell.qml 'chromeState\.clear\(""\)'
require shell.qml 'if \(shell\.screensaverActive\) return false'

# Service-owned overlays cannot draw above the saver. The session lock is
# intentionally exempt so the saver-to-lock transition remains functional.
require plugins/notifications/NotificationToasts.qml 'service\.shell\.screensaverActive'
require plugins/polkit/PolkitAgent.qml 'root\.shell\.screensaverActive'
forbid plugins/lock/Service.qml 'screensaverActive'

if ((failures > 0)); then
  printf '\n%d screensaver visibility contract check(s) failed\n' "$failures"
  exit 1
fi

node - "$shell_dir" <<'NODE'
const path = require("path")
const shellDir = process.argv[2]
const model = require(path.join(shellDir, "plugins/services/idle/IdleModel.js"))

let state = model.screensaverWindowsAfter({}, "0x1", true)
if (state.count !== 1) throw new Error("first screensaver window was not tracked")

state = model.screensaverWindowsAfter(state.windows, "0x2", true)
if (state.count !== 2) throw new Error("second screensaver window was not tracked")

state = model.screensaverWindowsAfter(state.windows, "0x1", false)
if (state.count !== 1) throw new Error("shell would restore before every output closed")

state = model.screensaverWindowsAfter(state.windows, "0x2", false)
if (state.count !== 0) throw new Error("shell would remain hidden after the final output closed")
NODE

printf 'PASS shell surfaces unmap while a screensaver window is active\n'
