function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value))
}

function canPublishGeometry(panelWidth, panelHeight, x, y, width, height) {
  var values = [panelWidth, panelHeight, x, y, width, height].map(Number)
  if (!values.every(Number.isFinite)) return false

  var pw = values[0]
  var ph = values[1]
  var cardX = values[2]
  var cardY = values[3]
  var cardWidth = values[4]
  var cardHeight = values[5]
  var tolerance = 0.5

  return pw > tolerance && ph > tolerance
    && cardWidth > tolerance && cardHeight > tolerance
    && cardX >= -tolerance && cardY >= -tolerance
    && cardX + cardWidth <= pw + tolerance
    && cardY + cardHeight <= ph + tolerance
}

// The widest glyph `iconFor` can return. The progress OSD sizes its icon
// column to it so the bar keeps its place as the icon changes.
var widestIcon = ""

function iconFor(name, percent) {
  var n = String(name || "").toLowerCase()
  if (n === "volume-muted" || n === "volume-mute" || n === "muted" || n === "mute") return ""
  if (n === "volume-low") return ""
  if (n === "volume-medium") return ""
  if (n === "volume-high" || n === "volume") return ""
  if (n === "microphone-muted" || n === "microphone-off" || n === "mic-muted" || n === "mic-off") return "󰍭"
  if (n === "microphone" || n === "mic") return "󰍬"
  if (n === "keyboard" || n === "keyboard-brightness") return "󰌌"
  if (n === "caps-lock" || n === "capslock" || n === "caps") return "󰪛"
  if (n === "brightness" || n === "display") return "󰍹"
  if (n === "touchpad") return "󰟸"
  if (n === "touch" || n === "touchscreen") return "󰝁"
  if (n === "reboot" || n === "restart") return "󰜉"
  if (n === "shutdown" || n === "power" || n === "poweroff") return "󰐥"
  if (n === "logout" || n === "sign-out" || n === "leave") return "󰍃"
  if (n === "media" || n === "player") return "󰝚"
  if (n === "media-source" || n === "player-source") return "󰝚"
  if (n === "media-play" || n === "player-play") return "󰐊"
  if (n === "media-pause" || n === "player-pause") return "󰏤"
  if (n === "media-next" || n === "player-next") return "󰒭"
  if (n === "media-previous" || n === "player-previous") return "󰒮"
  if (n.length > 0) return name
  // No icon named and no meter: a message-only notice carries no glyph. The
  // percent ladder below is for unnamed meters only.
  if (percent < 0) return ""
  if (percent <= 0) return ""
  if (percent <= 33) return ""
  if (percent <= 66) return ""
  return ""
}

// Only volume and brightness meters use the bottom-right chip. Every text
// message and every other request uses the bottom-centre notice, including
// shutdown, microphone mute, caps lock, and pointer-device status.
var systemIconKeys = [
  "volume", "volume-low", "volume-medium", "volume-high",
  "volume-muted", "volume-mute", "muted", "mute",
  "brightness", "display", "keyboard", "keyboard-brightness"
]

function channelFor(iconName, hasProgress) {
  var n = String(iconName || "").toLowerCase()
  return hasProgress && systemIconKeys.indexOf(n) >= 0 ? "system" : "notice"
}

function stateForShow(iconName, rawMessage, rawValue, rawMax, rawProgressText, rawDuration) {
  var maxValue = Math.max(1, parseInt(rawMax || "100", 10))
  var parsedValue = parseInt(rawValue || "0", 10)
  var hasProgress = rawValue !== "" && !isNaN(parsedValue) && rawMessage === ""
  var value = hasProgress ? clamp(parsedValue, 0, maxValue) : 0
  var percent = hasProgress ? Math.round(value * 100 / maxValue) : -1
  var parsedDuration = parseInt(rawDuration || "1200", 10)

  var iconKey = String(iconName || "").toLowerCase()

  return {
    iconKey: iconKey,
    channel: channelFor(iconKey, hasProgress),
    maxValue: maxValue,
    hasProgress: hasProgress,
    value: value,
    message: String(rawMessage || (hasProgress ? (rawProgressText || percent + "%") : "")),
    icon: iconFor(iconName, percent),
    duration: isNaN(parsedDuration) ? 1200 : Math.max(0, parsedDuration)
  }
}

if (typeof module !== "undefined") {
  module.exports = {
    widestIcon: widestIcon,
    canPublishGeometry: canPublishGeometry,
    iconFor: iconFor,
    channelFor: channelFor,
    stateForShow: stateForShow
  }
}
