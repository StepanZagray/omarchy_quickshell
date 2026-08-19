const fs = require("node:fs")
const path = require("node:path")

const mediaDir = path.resolve(__dirname, "../plugins/services/media")
const model = require(path.join(mediaDir, "MediaModel.js"))
const widget = fs.readFileSync(path.join(mediaDir, "BarWidget.qml"), "utf8")

function equal(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(`${label}: expected ${expected}, got ${actual}`)
  }
}

function matches(pattern, label) {
  if (!pattern.test(widget)) throw new Error(label)
}

equal(model.artworkRetryDelay(0), 100,
  "the first failed startup load retries quickly")
equal(model.artworkRetryDelay(3), 1000,
  "repeated failures back off")
equal(model.artworkRetryDelay(6), -1,
  "artwork retrying is bounded")

const artworkCache = {}
const repeatedTrack = {
  dbusName: "org.mpris.MediaPlayer2.firefox.instance_1",
  uniqueId: 17,
  trackArtUrl: "file:///tmp/firefox-mpris/track.png"
}

equal(model.stableArtworkUrl(artworkCache, repeatedTrack), repeatedTrack.trackArtUrl,
  "a valid MPRIS artwork URL is remembered")
repeatedTrack.trackArtUrl = ""
equal(model.stableArtworkUrl(artworkCache, repeatedTrack), "file:///tmp/firefox-mpris/track.png",
  "same-track metadata refresh keeps the last valid artwork URL")
repeatedTrack.uniqueId += 1
equal(model.stableArtworkUrl(artworkCache, repeatedTrack), "",
  "a genuinely new track never inherits stale artwork")

matches(/onStatusChanged:[\s\S]*Image\.Error[\s\S]*scheduleCoverArtRetry/,
  "the production Image must retry a failed same-URL load")
matches(/function reloadCoverArt\([\s\S]*coverArt\.source = "";[\s\S]*Qt\.callLater/,
  "the production reload must defer restoring an unchanged URL")
matches(/function onIsPlayingChanged\(\)[\s\S]*reloadCoverArt/,
  "replaying the same media must explicitly refresh its unchanged art URL")
matches(/readonly property string artUrl: mediaService \? mediaService\.artUrl : ""/,
  "the widget must use the service's stable artwork URL")

console.log("PASS media artwork recovers after startup failure and same-URL replay")
