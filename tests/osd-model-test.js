const assert = require("node:assert/strict")
const OsdModel = require("../plugins/osd/OsdModel.js")

assert.equal(
  OsdModel.canPublishGeometry(0, 0, -266, -68, 260, 60),
  false,
  "an OSD card must not publish before its panel is laid out"
)

assert.equal(
  OsdModel.canPublishGeometry(1280, 720, -120, 652, 260, 60),
  false,
  "an OSD card must not publish while it is outside the panel"
)

assert.equal(
  OsdModel.canPublishGeometry(1280, 720, 1014, 654, 260, 60),
  true,
  "a settled bottom-right OSD card should publish"
)

assert.equal(
  OsdModel.canPublishGeometry(1280, 720, 1020, 660, 260, 60),
  true,
  "a card exactly touching the panel's bottom-right bounds should publish"
)

assert.equal(
  OsdModel.canPublishGeometry(1280, 720, 1021, 660, 260, 60),
  false,
  "a card beyond the panel's right bound must wait for layout"
)

assert.equal(
  OsdModel.canPublishGeometry(1280, 720, Number.NaN, 654, 260, 60),
  false,
  "non-finite layout geometry must never publish"
)

console.log("PASS OSD geometry publication waits for settled panel bounds")
