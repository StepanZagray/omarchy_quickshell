// Label math for the keyboard layout widget, kept Qt-free so it can be unit
// tested under node (test/shell.d/keyboard-layout-test.sh).

// xkbcli list prints YAML, and every layout and variant block pairs a brief with
// the description hyprctl reports as the active keymap:
//
//   - layout: 'us'
//     variant: ''
//     brief: 'en'
//     description: English (US)
//
// The models and option groups it also prints carry no brief of their own, and
// a brief never carries past the block it was printed in, so neither reaches
// the table.
function yamlScalar(value) {
  return String(value || "").replace(/^'(.*)'$/, "$1").replace(/^\"(.*)\"$/, "$1")
}

// Parse the layout blocks once into both lookup shapes the widget needs:
// description -> short language code for its bar label, and
// layout+variant -> display metadata for the selector panel.
function layoutData(text) {
  var briefs = {}
  var catalog = {}
  var current = null

  function commit() {
    if (!current || !current.layout || !current.description) return

    var key = current.layout + "::" + current.variant
    catalog[key] = current
    if (current.brief) briefs[current.description] = current.brief
  }

  String(text || "").split("\n").forEach(function (line) {
    var block = line.match(/^- layout: (.*)$/)
    if (block) {
      commit()
      current = {
        layout: yamlScalar(block[1]),
        variant: "",
        brief: "",
        description: ""
      }
      return
    }

    if (/^- /.test(line)) {
      commit()
      current = null
      return
    }
    if (!current) return

    var field = line.match(/^  (variant|brief|description): (.*)$/)
    if (field) current[field[1]] = yamlScalar(field[2])
  })
  commit()

  return { briefs: briefs, catalog: catalog }
}

function layoutBriefs(text) {
  var briefs = {}
  var brief = ""

  String(text || "").split("\n").forEach(function (line) {
    if (/^\s*- /.test(line)) brief = ""

    var field = line.match(/^  (brief|description): (.*)$/)
    if (!field) return

    if (field[1] === "brief") {
      brief = yamlScalar(field[2])
    } else if (brief) {
      briefs[yamlScalar(field[2])] = brief
      brief = ""
    }
  })

  return briefs
}

// Hyprland reports the configured comma-separated layout and variant lists on
// each keyboard. Resolve those stable xkb identifiers into the same full names
// shown by active_keymap, preserving list order because switchxkblayout selects
// a layout by that index.
function layoutOptions(layouts, variants, catalog) {
  var codes = String(layouts || "").split(",").map(function (value) {
    return value.trim()
  }).filter(function (value) {
    return value !== ""
  })
  var variantList = String(variants || "").split(",").map(function (value) {
    return value.trim()
  })

  return codes.map(function (code, index) {
    var variant = variantList[index] || ""
    var metadata = (catalog || {})[code + "::" + variant]
    var description = metadata && metadata.description
      ? metadata.description
      : code.toUpperCase() + (variant ? " (" + variant + ")" : "")
    var briefMap = {}
    if (metadata && metadata.brief) briefMap[description] = metadata.brief

    return {
      index: index,
      code: code,
      variant: variant,
      description: description,
      label: shortLabel(description, briefMap)
    }
  })
}

// A panel choice is global user intent, not a guess about which one of the
// devices Hyprland lists will receive the next keystroke. `all` also keeps
// physical keyboards and input-method virtual keyboards in sync.
function switchCommand(index) {
  return "hyprctl switchxkblayout all " + Math.round(Number(index))
}

// The brief is a short language code rather than a country one, which keeps the
// label sensible for the layouts named after a language: Esperanto reads EO and
// Arabic reads AR. It is the same code GNOME shows in its own indicator.
//
// Layouts missing from the table fall back to the first word of the description,
// which reads as ENG/POR but at least says something.
//
// Nearly every brief is a bare two-letter code, but a few tack a script onto it
// (Burmese (Zawgyi) is my-zwg) and the custom layout's is a word, so drop the
// script and cap the result at the same three characters the fallback gets.
// The widget sits between fixed neighbours on the bar and has no room to grow.
function shortLabel(description, briefs) {
  if (!description) return ""

  // A description like "constructor" reaches an inherited member rather than a
  // brief, so take the lookup only when it hands back the string it promises.
  var brief = (briefs || {})[description]
  var label = typeof brief === "string" && brief ? brief.split("-")[0] : description.split(/\s+/)[0]
  // The bar uses country-style layout badges. xkb's Ukrainian language brief
  // is "uk", while its keyboard layout (and the expected badge) is "ua".
  if (label.toLowerCase() === "uk") return "UA"
  return label.substring(0, 3).toUpperCase()
}

// Hyprland's activelayout event pairs the keyboard that switched with the layout
// it moved to. Quickshell cuts the event into that many fields, so a description
// carrying a comma of its own stays in one piece; a binding old enough to hand
// back only the raw string gets split by hand. The virtual keyboard fcitx5 binds
// to inject announces switches too, and names a keyboard nobody types on.
function eventKeyboardName(event) {
  var parts

  try {
    if (event && event.parse) parts = event.parse(2)
  } catch (error) {
  }

  if (!parts) parts = String(event && event.data ? event.data : "").split(",")

  var name = String(parts[0] || "")
  return name.indexOf("hl-virtual-keyboard") === 0 ? "" : name
}

// Hyprland reports more than keyboards as keyboards. fcitx5 binds a virtual one
// to inject through, which keeps the us layout the input method gave it, and the
// ACPI power button, lid switch and sleep key each arrive carrying the seat's
// layout list without anyone ever typing on them. Both answer to switchxkblayout
// and both can hold the main flag, so a widget that reads or switches whatever
// the seat hands it ends up describing a button. Leave them out and what remains
// is keyboards, which is what the rest of this file can then assume.
//
// Missing a name here costs the accuracy the seat had before, never a keyboard:
// anything unrecognised stays in the list.
var UNTYPED_KEYBOARDS = /^(hl-virtual-keyboard|power-button|sleep-button|lid-switch|video-bus)/

function isTypedKeyboard(name) {
  return !UNTYPED_KEYBOARDS.test(String(name || ""))
}

// Every keyboard on the seat carries the same layout list unless one was given
// its own, but only the one being typed on advances through it. So the
// furthest-advanced is the one worth reading, and a switch names the keyboard it
// moved, which settles a seat holding two real keyboards outright.
//
// The name is taken whenever a keyboard still answers to it, wherever that
// keyboard sits in the list. Comparing positions instead would read the wrong
// keyboard the moment one wrapped from the last layout back to the first, which
// is the ordinary way round a pair of them. Applying a layout to the whole seat
// names a keyboard too, but leaves every one of them on the same layout, so the
// label reads the same whichever of them the name settles on.
function selectKeyboard(typed, namedByEvent) {
  var keyboards = typed || []

  return keyboards.find(function (keyboard) {
    return keyboard.name === namedByEvent
  }) || keyboards.reduce(function (furthest, keyboard) {
    return layoutIndex(keyboard) > layoutIndex(furthest) ? keyboard : furthest
  }, keyboards[0])
}

function layoutIndex(keyboard) {
  return (keyboard && keyboard.active_layout_index) || 0
}

if (typeof module !== "undefined") {
  module.exports = {
    eventKeyboardName: eventKeyboardName,
    isTypedKeyboard: isTypedKeyboard,
    layoutData: layoutData,
    layoutBriefs: layoutBriefs,
    layoutOptions: layoutOptions,
    selectKeyboard: selectKeyboard,
    shortLabel: shortLabel,
    switchCommand: switchCommand
  }
}
