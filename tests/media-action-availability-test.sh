#!/usr/bin/env bash
set -euo pipefail

MEDIA_MODEL_PATH=$(cd "$(dirname "${BASH_SOURCE[0]}")/../plugins/services/media" && pwd)/MediaModel.js
export MEDIA_MODEL_PATH

node <<'NODE'
const model = require(process.env.MEDIA_MODEL_PATH)

function equal(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(`${label}: expected ${expected}, got ${actual}`)
  }
}

const player = {
  canGoPrevious: false,
  canTogglePlaying: true,
  canPlay: false,
  canPause: false,
  canGoNext: true
}

equal(model.canHandleAction(player, "previous"), false,
  "disabled previous action stays unavailable to keyboard input")
equal(model.canHandleAction(player, "playPause"), true,
  "space can toggle a controllable player")
equal(model.canHandleAction(player, "next"), true,
  "enabled next action remains available")
equal(model.canHandleAction(null, "playPause"), false,
  "missing player exposes no keyboard action")

console.log("PASS media keyboard actions match button availability")
NODE
