const model = require("../plugins/bar/BarModel.js")

function ids(entries) {
  return entries.map(model.entryId)
}

function equal(actual, expected, label) {
  const left = JSON.stringify(actual)
  const right = JSON.stringify(expected)
  if (left !== right) throw new Error(`${label}: expected ${right}, got ${left}`)
}

const entries = [
  "omarchy.tray",
  "omarchy.indicators",
  "omarchy.media",
  "omarchy.audio",
  "omarchy.network"
]

let sections = model.splitEntriesAfter(entries, "omarchy.indicators")
equal(ids(sections.leading), ["omarchy.tray", "omarchy.indicators"],
  "utility and hidden indicators stay before the separator")
equal(ids(sections.trailing), ["omarchy.media", "omarchy.audio", "omarchy.network"],
  "main toolbar buttons stay after the separator")

sections = model.splitEntriesAfter(entries, "omarchy.missing")
equal(ids(sections.leading), [], "a missing indicators module does not create an empty leading group")
equal(ids(sections.trailing), entries, "a missing indicators module preserves the right toolbar")

console.log("PASS right separator follows hidden toolbar indicators")
