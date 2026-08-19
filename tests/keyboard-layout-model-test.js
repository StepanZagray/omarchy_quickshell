const assert = require("node:assert/strict")
const model = require("../plugins/bar/widgets/KeyboardLayoutModel.js")

assert.equal(
  model.switchCommand(1),
  "hyprctl switchxkblayout all 1",
  "panel selection must switch every keyboard instead of guessing one device"
)

assert.equal(model.shortLabel("Ukrainian", { Ukrainian: "uk" }), "UA")

console.log("keyboard layout model tests passed")
