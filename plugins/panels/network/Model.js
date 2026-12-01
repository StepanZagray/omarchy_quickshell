function parseNetworkStatus(raw) {
  var parts = String(raw || "disconnected\t\t\t").replace(/\r?\n+$/, "").split("\t")
  return {
    kind: parts[0] || "disconnected",
    label: parts[1] || "",
    signalStrength: parts[2] ? parseInt(parts[2], 10) : -1,
    frequency: parts[3] || ""
  }
}

function wifiIconFor(strength) {
  var icons = ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"]
  var index = Math.max(0, Math.min(4, Math.ceil(strength / 20) - 1))
  return icons[index]
}

function connectionIcon(kind, signalStrength) {
  if (kind === "wifi") return wifiIconFor(signalStrength)
  if (kind === "ethernet") return "󰈀"
  return "󰤮"
}

// Internet reachability, as distinct from link state. An associated Wi-Fi or a
// wired link says nothing about whether packets reach the internet: a captive
// portal holds every request until the user registers in a browser, and a
// network can equally be up while nothing gets through at all.
var internetOnline = "online"
var internetPortal = "portal"
var internetOffline = "offline"
var internetUnknown = "unknown"

// NetworkManager's connectivity enum reduced to the verdicts the panel acts on.
// Limited and None both mean the link is up and nothing is getting through,
// which is the same thing to the user as a probe that never came back.
function nmInternetStatus(connectivity, enums) {
  var values = enums || {}
  if (connectivity === values.Portal) return internetPortal
  if (connectivity === values.Limited || connectivity === values.None) return internetOffline
  if (connectivity === values.Full) return internetOnline
  return internetUnknown
}

// Two sources, neither of them sufficient alone. NetworkManager only re-checks
// every connectivity.interval seconds (300 by default) and calls a portal that
// drops packets merely "limited" -- waiting for it is how a sign-in page goes
// unoffered. The panel's probe is first-hand and on demand, but it reads one
// HTTP answer and can be fooled by a portal that mimics a check response.
//
// So: a portal seen by either source is a portal, because missing a real one
// costs the user the only way in, while a spurious one costs a glance at a
// banner -- and the panel makes NetworkManager re-check as soon as the two
// disagree, so a portal cleared in the browser does not linger.
function internetStatus(connected, nmStatus, probeVerdict) {
  if (!connected) return internetOffline
  if (probeVerdict === internetPortal || nmStatus === internetPortal) return internetPortal
  if (probeVerdict === internetOnline) return internetOnline
  // One unreachable check host is not proof of an unreachable internet: the
  // probe only gets to say "no internet" when NetworkManager is not reporting
  // a live one.
  if (probeVerdict === internetOffline) return nmStatus === internetOnline ? internetOnline : internetOffline
  return nmStatus || internetUnknown
}

// `omarchy-network-portal` output. An unrecognized or missing state means the
// probe could not reach a verdict, and the caller keeps whatever it had.
function parsePortalProbe(raw) {
  var next = parseKeyValue(raw)
  var state = next.state || ""
  if (state !== internetPortal && state !== internetOffline && state !== internetOnline) state = ""
  return {
    state: state,
    url: state === internetPortal ? (next.url || "") : ""
  }
}

// The hero line under the network name. Silent while the connection works:
// this is a warning, not a status readout.
function internetNotice(connected, status, isOpenWifi) {
  if (!connected) return ""
  if (status === internetPortal) return isOpenWifi ? "PUBLIC WI-FI · SIGN-IN REQUIRED" : "SIGN-IN REQUIRED"
  if (status === internetOffline) return "CONNECTED · NO INTERNET"
  return ""
}

// The banner only exists where sign-in is the answer, and says a different
// thing for each of the two ways that happens: a portal answering for the
// network (do this now), and a link that carries nothing (this might be why).
function signInLabel(status, checking) {
  if (checking) return "Checking for sign-in…"
  if (status === internetOffline) return "Try the sign-in page"
  return "Open the sign-in page"
}

// The bar pill only ever has room for the verdict itself.
function barTroubleHint(status) {
  if (status === internetPortal) return "Sign-in required"
  if (status === internetOffline) return "No internet"
  return ""
}

// A captive portal hijacks the first plain-HTTP page the browser asks for.
// neverssl.com is a deliberately HTTP-only page that exists for exactly that,
// so opening it is the one request every portal reliably redirects to its
// sign-in form -- an HTTPS URL would just fail its certificate check instead.
// It is the fallback: the probe usually knows the portal's own address.
var registrationUrl = "http://neverssl.com"

// The portal's own redirect target beats the decoy when the probe saw one: it
// is the sign-in form itself, already carrying whatever session the gateway
// handed out.
function signInUrl(portalUrl) {
  var url = String(portalUrl || "")
  return url.indexOf("http://") === 0 || url.indexOf("https://") === 0 ? url : registrationUrl
}

function registrationCommand(portalUrl) {
  return ["omarchy-launch-browser", signInUrl(portalUrl)]
}

function formatHeaderSpeed(mbps) {
  var v = parseInt(mbps, 10)
  if (!v || v < 0) return ""
  if (v >= 1000) return (v / 1000).toFixed(v % 1000 === 0 ? 0 : 1) + "gbit"
  return v + "mbit"
}

function formatHeaderFreq(mhz) {
  var v = parseFloat(mhz)
  if (!v) return ""

  if (v >= 2400 && v < 2500) return "2.4ghz"
  if (v >= 4900 && v < 5925) return "5ghz"
  if (v >= 5925 && v < 7125) return "6ghz"
  if (v >= 57000 && v < 71000) return "60ghz"

  var ghz = v / 1000
  return ghz.toFixed(ghz % 1 === 0 ? 0 : 1) + "ghz"
}

// Wi-Fi band state belongs in the selector section, not beside the hero name.
// Ethernet has no equivalent selector, so keep its negotiated link speed here.
function headerDetail(info) {
  var value = info || {}
  if (value.type === "ethernet") return formatHeaderSpeed(value.speed || "")
  return ""
}

function bandLabel(band) {
  if (band === "auto") return "Auto"
  if (!band) return ""
  return band + "ghz"
}

// Under Automatic the pills are hidden, so the header carries the live band
// instead -- "WI-FI BAND: 2.4GHZ". Once a band is pinned the pills are on
// screen and say it themselves, so the header drops back to a plain label.
function bandSectionTitle(selected, current) {
  if (selected !== "auto") return "WI-FI BAND"

  var label = bandLabel(current)
  if (label === "") return "WI-FI BAND"

  return "WI-FI BAND: " + label.toUpperCase()
}

function bandTooltip(band) {
  if (band === "auto") return "Let Wi-Fi pick the band"
  if (!band) return ""
  return "Stay on " + bandLabel(band)
}

function parseBandStatus(raw) {
  var next = parseKeyValue(raw)
  var tokens = String(next.available || "").split(" ")
  var available = []

  for (var i = 0; i < tokens.length; i++) {
    if (tokens[i] !== "") available.push(tokens[i])
  }

  return {
    band: next.band || "",
    selected: next.selected || "auto",
    available: available
  }
}

function decodeIwSsid(value) {
  var raw = String(value || "")

  try {
    var encoded = ""

    for (var i = 0; i < raw.length; i++) {
      if (raw[i] === "\\" && raw[i + 1] === "x" && /^[0-9a-f]{2}$/i.test(raw.substring(i + 2, i + 4))) {
        var hex = raw.substring(i + 2, i + 4)
        var byte = parseInt(hex, 16)
        encoded += byte < 32 || byte === 127 ? encodeURIComponent(raw.substring(i, i + 4)) : "%" + hex
        i += 3
      } else {
        encoded += encodeURIComponent(raw[i])
      }
    }

    return decodeURIComponent(encoded)
  } catch (error) {
    return raw
  }
}

function parseKeyValue(raw) {
  var next = {}
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (!line) continue
    var idx = line.indexOf("\t")
    if (idx === -1) continue
    var key = line.substring(0, idx)
    var value = line.substring(idx + 1)
    next[key] = key === "ssid" ? decodeIwSsid(value) : value.trim()
  }
  return next
}

function throughputState(previous, next, now) {
  var prev = previous || {}
  var sample = next || {}
  var iface = sample.iface || ""
  var rx = parseFloat(sample.rx_bytes || "0")
  var tx = parseFloat(sample.tx_bytes || "0")
  var previousTime = Number(prev.prevSampleTime || 0)

  if (iface !== (prev.prevIface || "") || previousTime === 0) {
    return {
      prevIface: iface,
      prevRxBytes: rx,
      prevTxBytes: tx,
      prevSampleTime: now,
      downloadRate: 0,
      uploadRate: 0
    }
  }

  var downloadRate = Number(prev.downloadRate || 0)
  var uploadRate = Number(prev.uploadRate || 0)
  var dt = now - previousTime
  if (dt > 0) {
    downloadRate = Math.max(0, (rx - Number(prev.prevRxBytes || 0)) / dt)
    uploadRate = Math.max(0, (tx - Number(prev.prevTxBytes || 0)) / dt)
  }

  return {
    prevIface: iface,
    prevRxBytes: rx,
    prevTxBytes: tx,
    prevSampleTime: now,
    downloadRate: downloadRate,
    uploadRate: uploadRate
  }
}

function pingSampleValue(raw) {
  var value = parseFloat(raw)
  if (!isFinite(value) || value < 0) return null
  return value
}

function appendPingSample(samples, raw, limit) {
  var values = Array.isArray(samples) ? samples.slice() : []

  values.push(pingSampleValue(raw))
  while (values.length > limit) values.shift()

  return values
}

function averagePingLatency(samples, limit) {
  var values = Array.isArray(samples) ? samples : []
  var sampleLimit = Math.max(1, parseInt(limit, 10) || values.length || 1)
  var total = 0
  var count = 0

  for (var i = Math.max(0, values.length - sampleLimit); i < values.length; i++) {
    var value = values[i]
    if (typeof value !== "number" || !isFinite(value) || value < 0) continue
    total += value
    count++
  }

  return count > 0 ? total / count : -1
}

function pingPacketLossPercent(samples) {
  var values = Array.isArray(samples) ? samples : []
  if (values.length === 0) return 0

  var lost = 0
  for (var i = 0; i < values.length; i++) {
    if (values[i] === null) lost++
  }

  return Math.round((lost / values.length) * 100)
}

function formatPacketLoss(percent, hasSamples) {
  if (hasSamples === false) return "--"

  var value = parseInt(percent, 10)
  if (!value || value < 0) return "0%"
  return value + "%"
}

function pingLatencyState(previous, next, limit, averageLimit) {
  var prev = previous || {}
  var sample = next || {}
  var iface = sample.iface || ""
  var window = Math.max(1, parseInt(limit, 10) || 5)
  var averageWindow = Math.max(1, parseInt(averageLimit, 10) || window)
  var reset = iface === "" || iface !== (prev.pingIface || "")
  var routerSamples = reset ? [] : prev.routerPingSamples
  var internetSamples = reset ? [] : prev.internetPingSamples

  routerSamples = sample.router_ping_ms === undefined ? [] : appendPingSample(routerSamples, sample.router_ping_ms, window)
  internetSamples = sample.internet_ping_ms === undefined ? [] : appendPingSample(internetSamples, sample.internet_ping_ms, window)

  return {
    pingIface: iface,
    routerPingSamples: routerSamples,
    internetPingSamples: internetSamples,
    routerPingLatency: averagePingLatency(routerSamples, averageWindow),
    internetPingLatency: averagePingLatency(internetSamples, averageWindow),
    internetPingPacketLoss: pingPacketLossPercent(internetSamples)
  }
}

function formatBytes(bytes) {
  var n = Number(bytes)
  if (!isFinite(n) || n < 0) n = 0
  if (n < 1024) return Math.round(n) + " B"
  if (n < 1024 * 1024) return (n / 1024).toFixed(1) + " KB"
  if (n < 1024 * 1024 * 1024) return (n / (1024 * 1024)).toFixed(1) + " MB"
  return (n / (1024 * 1024 * 1024)).toFixed(2) + " GB"
}

function formatRate(bytesPerSec) {
  return formatBytes(bytesPerSec) + "/s"
}

// `hasSamples` false means no probe has come back yet, which is different from
// a probe that timed out. The rows stay mounted through that gap and read "--"
// so the grid doesn't reflow a second after the panel opens.
function formatPingLatency(ms, hasSamples) {
  if (hasSamples === false) return "--"

  var value = parseFloat(ms)
  if (!isFinite(value) || value < 0) return "Timeout"
  return value.toFixed(value > 0 && value < 10 ? 1 : 0) + " ms"
}

function wifiRow(network) {
  if (!network) return null
  // Primitives only: rows become list-model data, so a WifiNetwork here puts a
  // live QObject wrapper in every delegate's var property. NetworkManager churn
  // (scans, AP removals) can destroy the object while a delegate is still
  // incubating, which segfaults quickshell in wrap_slowPath on the dangling
  // wrapper. Callers that need the object resolve it via networkForSsid().
  return {
    connected: !!network.connected,
    stateChanging: !!network.stateChanging,
    known: !!network.known,
    ssid: network.name || "",
    signal: Math.round((network.signalStrength || 0) * 100),
    security: network.security
  }
}

// The keys a row is placed by, as { connected, known, signal }.
function wifiPlace(row) {
  return {
    connected: !!row.connected,
    known: !!row.known,
    signal: row.signal || 0
  }
}

// Each row comes back carrying the `place` it was sorted by: its live state,
// unless `held` (SSID -> place) froze it. NetworkManager rewrites a row's keys
// partway through a transition -- a new network turns known the moment its
// profile is saved, long before it is connected, and a disconnecting one stops
// being connected before it has let go -- so a row the user is acting on is
// placed by the keys it had when they acted, and moves once, when that settles.
// Sections and gaps follow `place` too: a row must never sit in one section
// while the header above it is computed from another.
function sortWifiRows(rows, held) {
  var holds = held || {}
  var nets = Array.isArray(rows) ? rows.map(function(row) {
    var placed = {}
    for (var key in row) placed[key] = row[key]
    placed.place = Object.prototype.hasOwnProperty.call(holds, row.ssid) ? holds[row.ssid] : wifiPlace(row)
    return placed
  }) : []
  nets.sort(function(a, b) {
    if (a.place.connected !== b.place.connected) return a.place.connected ? -1 : 1
    if (a.place.known !== b.place.known) return a.place.known ? -1 : 1
    if (a.place.signal !== b.place.signal) return b.place.signal - a.place.signal
    // Equal signal is common, and NetworkManager's own order shifts between
    // scans; without a final key those rows trade places on every scan.
    return a.ssid < b.ssid ? -1 : a.ssid > b.ssid ? 1 : 0
  })
  return nets
}

function wifiSectionTitle(wifiNetworks, index) {
  var networks = Array.isArray(wifiNetworks) ? wifiNetworks : []
  if (index < 0 || index >= networks.length) return ""

  var net = networks[index]
  if (!net) return ""

  var previous = networks[index - 1]
  if (net.place.known && index === 0) return "KNOWN NETWORKS"
  if (!net.place.known && (index === 0 || (previous && previous.place.known))) return "OTHER NETWORKS"
  return ""
}

function isProtected(security, openSecurity, oweSecurity) {
  // Enhanced Open encrypts the radio link without a shared password.
  // Browser registration is independent of Wi-Fi authentication.
  return security !== openSecurity && security !== oweSecurity
}

// The password arrives on stdin and reaches nmcli through the scriptable
// `connection edit` editor -- argv is world-readable in /proc, so the secret
// must never be an argument (printf is a bash builtin, so no process spawns
// with it either).
var enterpriseConnectScript =
  "u=$(uuidgen); IFS= read -r pw;" +
  " nmcli connection add type wifi con-name \"$1\" ssid \"$1\" connection.uuid \"$u\"" +
  " wifi-sec.key-mgmt wpa-eap 802-1x.eap peap 802-1x.phase2-auth mschapv2" +
  " 802-1x.identity \"$2\" 802-1x.auth-timeout 8 >/dev/null" +
  " && printf 'set 802-1x.password %s\\nsave\\nquit\\n' \"$pw\" | nmcli connection edit uuid \"$u\" >/dev/null" +
  " && nmcli connection up uuid \"$u\"" +
  " || { nmcli connection delete uuid \"$u\" >/dev/null 2>&1; false; }"

function networkFailureReason(reason, reasons, protectedNetwork) {
  var r = reasons || {}
  if (reason === r.NoSecrets) return protectedNetwork === false ? "Connection failed" : "Passphrase required"
  if (reason === r.WifiAuthTimeout) return protectedNetwork === false ? "Connection timed out" : "Wrong password"
  if (reason === r.WifiNetworkLost) return "Network lost"
  if (reason === r.WifiClientDisconnected) return "Disconnected"
  if (reason === r.WifiClientFailed) return "Connection failed"
  return "Failed to connect"
}

// Whether a failed connect should reopen the passphrase prompt. Public
// networks never need one, even when the backend reports NoSecrets.
// An auth timeout on a protected
// network means the passphrase it tried is wrong, so the user needs a chance
// to re-enter it -- connectWithPsk overwrites a saved PSK on submit, and the
// panel deletes the profile a failed first attempt saved (Panel's
// newProfiles), so a retry starts clean.
function shouldRepromptPassphrase(reason, isProtected, reasons) {
  var r = reasons || {}
  return !!isProtected && (reason === r.NoSecrets || reason === r.WifiAuthTimeout)
}

if (typeof module !== "undefined") {
  module.exports = {
    parseNetworkStatus: parseNetworkStatus,
    wifiIconFor: wifiIconFor,
    connectionIcon: connectionIcon,
    nmInternetStatus: nmInternetStatus,
    internetStatus: internetStatus,
    parsePortalProbe: parsePortalProbe,
    internetNotice: internetNotice,
    signInLabel: signInLabel,
    barTroubleHint: barTroubleHint,
    registrationUrl: registrationUrl,
    signInUrl: signInUrl,
    registrationCommand: registrationCommand,
    formatHeaderSpeed: formatHeaderSpeed,
    formatHeaderFreq: formatHeaderFreq,
    headerDetail: headerDetail,
    bandLabel: bandLabel,
    bandSectionTitle: bandSectionTitle,
    bandTooltip: bandTooltip,
    parseBandStatus: parseBandStatus,
    decodeIwSsid: decodeIwSsid,
    parseKeyValue: parseKeyValue,
    throughputState: throughputState,
    pingLatencyState: pingLatencyState,
    pingPacketLossPercent: pingPacketLossPercent,
    formatPacketLoss: formatPacketLoss,
    formatBytes: formatBytes,
    formatRate: formatRate,
    formatPingLatency: formatPingLatency,
    wifiRow: wifiRow,
    wifiPlace: wifiPlace,
    sortWifiRows: sortWifiRows,
    wifiSectionTitle: wifiSectionTitle,
    isProtected: isProtected,
    enterpriseConnectScript: enterpriseConnectScript,
    networkFailureReason: networkFailureReason,
    shouldRepromptPassphrase: shouldRepromptPassphrase
  }
}
