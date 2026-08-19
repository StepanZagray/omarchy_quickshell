const model = require("../plugins/bar/BarModel.js")

function equal(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(`${label}: expected ${expected}, got ${actual}`)
  }
}

const left = { region: "left", moduleName: "omarchy.workspaces" }
const center = { region: "center", moduleName: "", dropOnly: true }
const right = { region: "right", moduleName: "omarchy.media" }

let target = model.nearestDropTarget([
  { slot: left, x: 0, y: 0, width: 120, height: 32 },
  { slot: center, x: 484, y: 0, width: 56, height: 32 },
  { slot: right, x: 900, y: 0, width: 100, height: 32 }
], { x: 512, y: 16 }, false)

equal(target.slot, center, "horizontal bar exposes an empty center target")
equal(target.slot.region, "center", "center target resolves to the center layout")

target = model.nearestDropTarget([
  { slot: left, x: 0, y: 0, width: 32, height: 120 },
  { slot: center, x: 0, y: 484, width: 32, height: 56 },
  { slot: right, x: 0, y: 900, width: 32, height: 100 }
], { x: 16, y: 512 }, true)

equal(target.slot, center, "vertical bar exposes an empty center target")

console.log("PASS empty bar center remains a drag destination")
