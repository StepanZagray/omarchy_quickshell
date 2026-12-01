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

// Only volume and brightness meters belong in the corner.
for (const key of [
  "volume", "volume-muted", "brightness", "display", "keyboard", "keyboard-brightness"
]) {
  assert.equal(OsdModel.channelFor(key, true), "system", `${key} belongs in the frame-corner chip`)
}

// Media transport is deliberately a notice: a track title is content, not a
// setting the user just changed.
for (const key of [
  "", "\u{f14de}", "download", "Launching", "some-app",
  "media", "player", "media-play", "media-pause", "media-next",
  "media-previous", "media-source", "microphone", "mic-off",
  "caps-lock", "capslock", "touchpad", "touchscreen", "reboot", "shutdown", "logout"
]) {
  assert.equal(OsdModel.channelFor(key, true), "notice", `${JSON.stringify(key)} belongs in the bottom-centre notice`)
}

assert.equal(
  OsdModel.channelFor("VOLUME", true),
  "system",
  "routing is case-insensitive, like every other icon-key lookup"
)

// The launcher's sticky notice: literal glyph, no progress, no dwell.
const launch = OsdModel.stateForShow("\u{f14de}", "Launching Firefox\u2026", "", "100", "", "0")
assert.equal(launch.channel, "notice", "an app-launch message is a notice")
assert.equal(launch.hasProgress, false, "a message-only request has no meter")
assert.equal(launch.duration, 0, "duration 0 means the notice waits to be closed")

// A message with no icon key carries no glyph — not the muted speaker the
// unnamed-meter ladder would pick for percent -1.
const bare = OsdModel.stateForShow("", "Done", "", "100", "", "1200")
assert.equal(bare.icon, "", "a message-only notice without an icon key shows no icon")
assert.equal(OsdModel.iconFor("", -1), "", "no name and no meter means no glyph")
assert.notEqual(OsdModel.iconFor("", 0), "", "an unnamed meter at 0 still shows the muted glyph")

// A download reports progress but is still a notice: routing reads the icon
// key, not the shape of the payload.
const download = OsdModel.stateForShow("\u{f0552}", "", "45", "100", "45%", "8000")
assert.equal(download.channel, "notice", "an unrecognised icon key is a notice even with progress")
assert.equal(download.hasProgress, true, "a value with no message paints the meter")

const volume = OsdModel.stateForShow("volume", "", "67", "100", "", "1200")
assert.equal(volume.channel, "system", "volume stays in the frame-corner chip")
assert.equal(volume.hasProgress, true, "volume paints the meter")

console.log("PASS OSD requests route to the system chip or the notice card by icon key")

for (const key of ["shutdown", "reboot", "logout", "touchpad", "caps-lock", "microphone", "volume", "brightness", "keyboard"]) {
  assert.equal(OsdModel.stateForShow(key, "System message", "", "100", "", "1200").channel,
    "notice", `${key} text belongs at bottom center`)
}
for (const key of ["microphone", "touchpad", "caps-lock", "shutdown"]) {
  assert.equal(OsdModel.stateForShow(key, "", "50", "100", "", "1200").channel,
    "notice", `${key} must stay centered even with a numeric payload`)
}
console.log("PASS only volume and brightness meters use the corner")

// Exercise the actual QML dispatcher as well as the model: it must honor
// next.channel instead of reclassifying the icon and dropping payload state.
const fs = require("node:fs")
const vm = require("node:vm")
const osdQml = fs.readFileSync(require.resolve("../plugins/osd/Osd.qml"), "utf8")
const showSource = osdQml.match(/    function show\([^]*?^    }/m)[0]
const dispatched = []
const context = vm.createContext({
  OsdModel,
  system: { show: state => dispatched.push(["system", state.iconKey]) },
  notice: { show: state => dispatched.push(["notice", state.iconKey]) },
  focusedScreenName: () => "HEADLESS-1"
})
vm.runInContext(showSource, context)
context.show("volume", "", "62", "100", "", "0")
context.show("shutdown", "Shutting down", "", "100", "", "0")
assert.deepEqual(dispatched, [["system", "volume"], ["notice", "shutdown"]])
console.log("PASS QML dispatch honors resolved OSD channels")
