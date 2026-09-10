// Which PipeWire node the media panel's level strip meters.
//
// The panel shows ONE player, so it must meter that player's stream. Two
// browser tabs playing at once produce two Stream/Output/Audio nodes with an
// identical application.name, so app-name matching alone picks whichever the
// registry listed first — which is a coin flip, and half the time the strip
// reports a video the panel is not showing.
const path = require("node:path")

const model = require(path.join(__dirname, "../plugins/services/media/MediaModel.js"))

function stream(appName, mediaName) {
  return {
    ready: true,
    isStream: true,
    properties: { "application.name": appName, "media.name": mediaName }
  }
}

function check(condition, label) {
  if (!condition) throw new Error(label)
}

const zenEssence = stream("Zen", "Essence of calculus - YouTube")
const zenSlope = stream("Zen", "What does area have to do with slope? - YouTube")
const spotify = stream("Spotify", "Long Season")

const streams = [zenEssence, zenSlope, spotify]

check(model.playbackStreamFor({
  dbusName: "org.mpris.MediaPlayer2.firefox.instance_1_1879",
  identity: "Zen",
  trackTitle: "What does area have to do with slope?"
}, streams) === zenSlope,
  "a player picks the stream carrying its own track, not its app's first stream")

check(model.playbackStreamFor({
  identity: "Zen",
  trackTitle: "Essence of calculus"
}, streams) === zenEssence,
  "the sibling tab still resolves to its own stream")

// No title to disambiguate with, or a title that matches nothing: still land
// on the app, because returning null here would tell the panel the player has
// no stream at all and silence a strip that should be running.
check(model.playbackStreamFor({ identity: "Zen" }, streams) === zenEssence,
  "with no track title the app match is still returned")
check(model.playbackStreamFor({
  identity: "Zen",
  trackTitle: "something no stream is playing"
}, streams) === zenEssence,
  "an unmatched title falls back to the app match rather than to null")

check(model.playbackStreamFor({ identity: "Spotify", trackTitle: "Long Season" }, streams) === spotify,
  "a different application is not captured by another app's streams")

// The title test refines an app match; it must never override one. A player
// whose track title happens to read like another application's stream still
// belongs to its own app, so the app gate has to be checked first — reordering
// the two would let Spotify's meter follow a browser tab.
check(model.playbackStreamFor({
  identity: "Spotify",
  trackTitle: "Essence of calculus"
}, streams) === spotify,
  "a title matching another app's stream does not escape the app gate")

check(model.playbackStreamFor({ identity: "mpv", trackTitle: "x" }, streams) === null,
  "a player with no stream at all resolves to null")
check(model.playbackStreamFor(null, streams) === null,
  "no player resolves to null")

// The boolean the source list uses must keep agreeing with the node the meter
// reads — they are the same rule and must not drift apart.
check(model.playerHasPlaybackStream({ identity: "Zen" }, streams) === true,
  "playerHasPlaybackStream still reports a stream for a matched app")
check(model.playerHasPlaybackStream({ identity: "mpv" }, streams) === false,
  "playerHasPlaybackStream still reports no stream for an unmatched app")

// An unbound node has no properties; the matcher must not throw on one.
check(model.playbackStreamFor({ identity: "Zen", trackTitle: "x" },
  [{ ready: false, isStream: true, name: "Zen" }]) !== null,
  "an unbound node is matched by name without reading properties")

console.log("media-stream-match-test: ok")
