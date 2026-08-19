#!/usr/bin/env bash
set -euo pipefail

NAV_MODEL_PATH=$(cd "$(dirname "${BASH_SOURCE[0]}")/../plugins/system-menu" && pwd)/Model.js
export NAV_MODEL_PATH

node <<'NODE'
const model = require(process.env.NAV_MODEL_PATH)

function equal(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(`${label}: expected ${expected}, got ${actual}`)
  }
}

const enabled = value => ({ available: value })

equal(model.nextEnabledIndex([enabled(true), enabled(false), enabled(true)], 0, 1), 2,
  "forward navigation skips disabled")
equal(model.nextEnabledIndex([enabled(true), enabled(false), enabled(true)], 2, -1), 0,
  "reverse navigation skips disabled")
equal(model.nextEnabledIndex([enabled(true), enabled(false), enabled(false)], 0, -1), 0,
  "wraparound skips disabled")
equal(model.nextEnabledIndex([enabled(false), enabled(true), enabled(false)], -1, 1), 1,
  "invalid forward selection finds first enabled")
equal(model.nextEnabledIndex([enabled(false), enabled(true), enabled(false)], -1, -1), 1,
  "invalid reverse selection finds last enabled")
equal(model.ensureEnabledIndex([enabled(true), enabled(false), enabled(true)], 1, 1), 2,
  "availability change moves selection forward")
equal(model.ensureEnabledIndex([enabled(true), enabled(false), enabled(true)], 0, 1), 0,
  "enabled selection remains stable")
equal(model.nextEnabledIndex([enabled(false), enabled(false)], 0, 1), -1,
  "all-disabled list has no selection")
equal(model.nextEnabledIndex([{ enabled: true }, { enabled: false }, { enabled: true }], 0, 1), 2,
  "explicitly disabled controls are skipped")

console.log("PASS system menu navigation skips disabled actions")
NODE
