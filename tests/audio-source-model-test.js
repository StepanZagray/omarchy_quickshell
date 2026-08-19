const assert = require("node:assert/strict")
const model = require("../plugins/panels/audio/Model.js")

const analog = {
  name: "alsa_input.pci-0000_00_1f.3.analog-stereo",
  isSink: false,
  isStream: false,
  // PwNodeType.Audio | PwNodeType.Source.
  type: 9,
  audio: {}
}
const virtual = {
  name: "easyeffects_source",
  isSink: false,
  isStream: false,
  // EasyEffects publishes Audio/Source/Virtual. This Quickshell build only
  // recognizes the exact Audio/Source class, leaving the node Untracked.
  type: 0
}
const playback = {
  name: "alsa_output.pci-0000_00_1f.3.analog-stereo",
  isSink: true,
  isStream: false,
  audio: {}
}

assert.deepEqual(
  model.sourceTrackCandidates([analog, virtual, playback]),
  [analog, virtual],
  "a non-default virtual microphone must stay tracked while its metadata binds"
)

assert.deepEqual(
  model.sourceTrackCandidates([analog, virtual, playback]).filter(model.isAudioSource),
  [analog, virtual],
  "the EasyEffects virtual source must remain displayable when it is not the default"
)

virtual.audio = {}
assert.equal(
  model.isAudioSource(virtual),
  true,
  "a bound EasyEffects virtual source must remain displayable"
)

console.log("audio source model tests passed")
