function isProxyPlayer(player) {
  var dbusName = String(player && player.dbusName || "").toLowerCase()
  var desktopEntry = String(player && player.desktopEntry || "").toLowerCase()
  return dbusName.indexOf("playerctld") !== -1 || desktopEntry === "playerctld"
}

function hasMetadata(player) {
  return !!(player && (player.trackTitle || player.trackArtist || player.identity || player.desktopEntry))
}

function hasTrackMetadata(player) {
  return !!(player && (player.trackTitle || player.trackArtist || player.trackAlbum || player.trackArtUrl))
}

function playerCanControl(player) {
  return !!(player && (player.canTogglePlaying || player.canPlay || player.canPause || player.canGoNext || player.canGoPrevious))
}

function canHandleAction(player, action) {
  if (!player) return false
  if (action === "next") return !!player.canGoNext
  if (action === "previous") return !!player.canGoPrevious
  if (action === "play") return !!(player.canPlay || player.canTogglePlaying)
  if (action === "pause") return !!(player.canPause || player.canTogglePlaying)
  if (action === "playPause") return !!(player.canTogglePlaying || player.canPlay || player.canPause)
  return false
}

function canCycleSource(player) {
  return !!(player && hasMetadata(player) && (player.isPlaying || player.canPlay))
}

function nodeProps(node) {
  return node && node.ready && node.properties ? node.properties : {}
}

function isPlaybackStream(node) {
  if (!node || !node.isStream) return false
  if (node.isSink === true) return true

  var mediaClass = String(node.type || "")
  return mediaClass.indexOf("Stream/Output/Audio") !== -1
    || mediaClass.indexOf("AudioOutStream") !== -1
    || mediaClass.indexOf("Output") !== -1
}

function streamLabelKey(label) {
  var key = String(label || "").toLowerCase()
  key = key.replace(/^pipewire alsa \[/, "")
  key = key.replace(/\]$/, "")
  key = key.replace(/^alsa playback \[/, "")
  key = key.replace(/[^a-z0-9]+/g, "")
  return key
}

function rawStreamLabel(node) {
  if (!node) return ""
  var p = nodeProps(node)
  return p["application.name"]
    || node.description
    || p["media.name"]
    || p["node.name"]
    || node.name
}

function playerAppLabel(player) {
  if (!player) return ""
  var dbus = String(player.dbusName || "")
  dbus = dbus.replace(/^org\.mpris\.MediaPlayer2\./, "")
  dbus = dbus.replace(/\.instance[0-9]+$/, "")
  return player.desktopEntry || player.identity || dbus
}

// The PipeWire node the player is actually pushing audio through, or null.
// One matching rule, used both to answer "does this player have a stream"
// and "which stream is it" — a peak meter reading a different node than the
// availability check believes in is a bug waiting to happen.
function playbackStreamFor(player, playbackStreams) {
  var playerKey = streamLabelKey(playerAppLabel(player))
  if (!playerKey) return null

  var streams = Array.isArray(playbackStreams) ? playbackStreams : []
  var appMatch = null
  var title = String(player && player.trackTitle || "").trim().toLowerCase()

  for (var i = 0; i < streams.length; i++) {
    var streamKey = streamLabelKey(rawStreamLabel(streams[i]))
    if (!streamKey) continue
    if (streamKey !== playerKey
        && streamKey.indexOf(playerKey) === -1
        && playerKey.indexOf(streamKey) === -1)
      continue

    if (!appMatch) appMatch = streams[i]
    if (!title) continue

    // One application can own several output streams — two browser tabs both
    // playing report the same application.name and differ only in media.name.
    // Prefer the stream carrying the track MPRIS is reporting, so a level
    // meter reads the tab the panel is showing rather than whichever node the
    // registry happened to list first. media.name is usually the MPRIS title
    // plus a site suffix ("... - YouTube"), hence the substring test.
    var mediaName = String(nodeProps(streams[i])["media.name"] || "").trim().toLowerCase()
    if (mediaName && (mediaName.indexOf(title) !== -1 || title.indexOf(mediaName) !== -1))
      return streams[i]
  }

  return appMatch
}

function playerHasPlaybackStream(player, playbackStreams) {
  return playbackStreamFor(player, playbackStreams) !== null
}

function playerKey(player) {
  if (!player) return ""
  return String(player.dbusName || player.desktopEntry || player.identity || "")
}

function trackSignature(player) {
  if (!player) return ""
  return [
    player.trackTitle || "",
    player.trackArtist || "",
    player.trackAlbum || "",
    player.trackArtUrl || ""
  ].join("\u001f")
}

function trackChanged(previousSignature, player) {
  return trackSignature(player) !== String(previousSignature || "")
}

function artworkRetryDelay(attempt) {
  var delays = [100, 250, 500, 1000, 2000, 4000]
  var index = Number(attempt)
  if (!isFinite(index) || index < 0 || index >= delays.length) return -1
  return delays[Math.floor(index)]
}

function artworkTrackKey(player) {
  if (!player) return ""
  var uniqueId = player.uniqueId === undefined ? "" : player.uniqueId
  return playerKey(player) + "\u001f" + String(uniqueId)
}

function stableArtworkUrl(cache, player) {
  if (!cache || !player) return ""

  var key = playerKey(player)
  var trackKey = artworkTrackKey(player)
  var reportedUrl = String(player.trackArtUrl || "")
  if (!key || !trackKey) return reportedUrl

  if (reportedUrl) {
    cache[key] = { trackKey: trackKey, url: reportedUrl }
    return reportedUrl
  }

  var remembered = cache[key]
  return remembered && remembered.trackKey === trackKey ? remembered.url : ""
}

function labelFor(player) {
  if (!player) return ""
  return player.trackTitle || player.identity || player.desktopEntry || ""
}

function osdMessage(player, fallback) {
  if (!player) return fallback
  var label = labelFor(player)
  if (label && player.trackArtist) return label + " - " + player.trackArtist
  return label || fallback
}

if (typeof module !== "undefined") {
  module.exports = {
    isProxyPlayer: isProxyPlayer,
    hasMetadata: hasMetadata,
    hasTrackMetadata: hasTrackMetadata,
    playerCanControl: playerCanControl,
    canHandleAction: canHandleAction,
    canCycleSource: canCycleSource,
    nodeProps: nodeProps,
    isPlaybackStream: isPlaybackStream,
    streamLabelKey: streamLabelKey,
    rawStreamLabel: rawStreamLabel,
    playbackStreamFor: playbackStreamFor,
    playerAppLabel: playerAppLabel,
    playerHasPlaybackStream: playerHasPlaybackStream,
    playerKey: playerKey,
    trackSignature: trackSignature,
    trackChanged: trackChanged,
    artworkRetryDelay: artworkRetryDelay,
    artworkTrackKey: artworkTrackKey,
    stableArtworkUrl: stableArtworkUrl,
    labelFor: labelFor,
    osdMessage: osdMessage
  }
}
