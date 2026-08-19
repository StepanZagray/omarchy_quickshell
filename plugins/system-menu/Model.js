// Pure selection helpers for the system menu. Kept Qt-free so disabled-action
// navigation can be covered by the shell test without creating a UI surface.

function itemEnabled(item) {
  return !!item && item.available !== false && item.enabled !== false
}

function nextEnabledIndex(items, currentIndex, delta) {
  var list = Array.isArray(items) ? items : []
  var count = list.length
  if (count === 0 || delta === 0) return -1

  var direction = delta < 0 ? -1 : 1
  var current = Number(currentIndex)
  var validCurrent = isFinite(current) && current >= 0 && current < count
  var start = validCurrent ? Math.floor(current) : (direction > 0 ? -1 : count)

  for (var offset = 1; offset <= count; offset++) {
    var index = (start + direction * offset + count) % count
    if (itemEnabled(list[index])) return index
  }

  return -1
}

function ensureEnabledIndex(items, currentIndex, direction) {
  var list = Array.isArray(items) ? items : []
  var current = Number(currentIndex)
  if (isFinite(current) && current >= 0 && current < list.length
      && itemEnabled(list[Math.floor(current)]))
    return Math.floor(current)

  return nextEnabledIndex(list, currentIndex, direction < 0 ? -1 : 1)
}

if (typeof module !== "undefined") {
  module.exports = {
    itemEnabled: itemEnabled,
    nextEnabledIndex: nextEnabledIndex,
    ensureEnabledIndex: ensureEnabledIndex
  }
}
